// station.ino - Smart Greenhouse : mesure, envoi, commandes (chapitres 6, 8, 9, 13 et 19)
//
// Chaîne complète : ESP32 --HTTPS--> API Symfony (Render) <--JWT-- application Flutter
//  - toutes les 10 s : POST /api/measurements (EF1), avec mise en mémoire si le Wi-Fi tombe (EF2)
//  - toutes les 10 s : GET /api/devices/{id}/commands?status=pending puis PATCH /api/commands/{id}
//  - la pompe s'arrête seule à la fin de sa durée, même sans réseau (ENF4, securitePompe)
//
// Bibliothèques (Arduino IDE > Gestionnaire de bibliothèques) :
//   ArduinoJson (Benoit Blanchon, v7), DHT sensor library + Adafruit Unified Sensor
// Carte : "ESP32 Dev Module". Copier secrets.example.h en secrets.h avant de compiler.

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <time.h>
#include "secrets.h"
#include "capteurs.h"

const unsigned long PERIODE_MESURE_MS = 10000;   // une mesure toutes les 10 s (quasi temps réel)
const unsigned long PERIODE_COMMANDE_MS = 10000; // interrogation des commandes toutes les 10 s
const unsigned long DUREE_POMPE_MAX_S = 1800;    // 30 min maximum (ENF4)
unsigned long dernierMesureMs = 0;
unsigned long dernierCommandeMs = 0;

// Actionneurs (figure 19.2, complétée par les actionneurs de l'application)
const int PIN_LED = 18;        // LED d'état
const int PIN_RELAIS = 26;     // relais de la pompe d'arrosage (alimentation séparée !)
const int PIN_VENTIL = 27;     // ventilateur (MOSFET, PWM)
const int PIN_TOIT = 33;       // moteur / servo des ouvrants (PWM)
const int PIN_LAMPE = 25;      // lampe de culture LED (MOSFET, PWM)
const int PIN_BOUTON = 13;     // bouton : arrosage manuel local de 30 s

bool pompeActive = false;
unsigned long finPompeMs = 0;  // arrêt automatique (ENF4)

// ---------- Tampon des mesures non envoyées (EF2) ----------
struct Lot {
  Mesure m;
  time_t horodatage;           // 0 si l'heure NTP n'est pas encore connue
};
const int TAILLE_TAMPON = 15;
Lot tampon[TAILLE_TAMPON];
int nbEnAttente = 0;

void mettreEnAttente(const Mesure &m, time_t t) {
  if (nbEnAttente == TAILLE_TAMPON) {          // plein : on oublie la plus ancienne
    for (int i = 1; i < TAILLE_TAMPON; i++) tampon[i - 1] = tampon[i];
    nbEnAttente--;
  }
  tampon[nbEnAttente++] = {m, t};
}

// ---------- Réseau ----------
bool connecterWifi(unsigned long delaiMs) {
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  unsigned long debut = millis();
  while (WiFi.status() != WL_CONNECTED) {
    if (millis() - debut > delaiMs) return false;   // jamais d'attente infinie (ENF1)
    delay(500);
  }
  return true;
}

bool assurerWifi() {
  static unsigned long dernierEssai = 0;
  if (WiFi.status() == WL_CONNECTED) return true;
  if (millis() - dernierEssai >= 10000) {
    dernierEssai = millis();
    Serial.println("Wi-Fi perdu : nouvelle tentative");
    connecterWifi(8000);
  }
  return WiFi.status() == WL_CONNECTED;
}

// Ouvre une requête HTTP ou HTTPS selon API_BASE (HTTPS obligatoire hors réseau local, ENF3).
bool ouvrir(HTTPClient &http, WiFiClientSecure &clientTls, WiFiClient &client, const String &url) {
  http.setTimeout(8000);
  http.setConnectTimeout(8000);
  if (url.startsWith("https://")) {
#ifdef ROOT_CA
    clientTls.setCACert(ROOT_CA);
#else
    clientTls.setInsecure();   // chiffré, mais certificat non vérifié (voir secrets.h)
#endif
    return http.begin(clientTls, url);
  }
  return http.begin(client, url);
}

void formaterDate(time_t t, char *sortie, size_t taille) {
  struct tm tmUtc;
  gmtime_r(&t, &tmUtc);
  strftime(sortie, taille, "%Y-%m-%dT%H:%M:%SZ", &tmUtc);   // ISO 8601 UTC (chapitre 9)
}

time_t maintenant() {
  time_t t = time(nullptr);
  return t > 1700000000 ? t : 0;   // 0 tant que NTP n'a pas répondu
}

// Envoie un lot. Renvoie le code HTTP (<= 0 : erreur réseau).
int envoyerLot(const Lot &lot) {
  JsonDocument doc;
  doc["deviceId"] = ID_APPAREIL;
  JsonArray lectures = doc["readings"].to<JsonArray>();
  char date[25] = "";
  if (lot.horodatage != 0) formaterDate(lot.horodatage, date, sizeof(date));
  auto ajouter = [&](const char *capteur, float valeur) {
    JsonObject r = lectures.add<JsonObject>();
    r["sensor"] = capteur;
    r["value"] = roundf(valeur * 10) / 10;
    if (date[0] != '\0') r["measuredAt"] = date;
  };
  ajouter("temperature", lot.m.temperature);
  ajouter("air_humidity", lot.m.humiditeAir);
  ajouter("light", lot.m.luminosite);
  ajouter("soil_moisture", lot.m.humiditeSol);

  String corps;
  serializeJson(doc, corps);

  HTTPClient http;
  WiFiClientSecure clientTls;
  WiFiClient client;
  if (!ouvrir(http, clientTls, client, String(API_BASE) + "/measurements")) return -1;
  http.addHeader("Content-Type", "application/json");
  http.addHeader("X-Device-Token", DEVICE_TOKEN);
  int code = http.POST(corps);
  if (code != 201) Serial.printf("Réponse : %s\n", http.getString().c_str());
  http.end();
  return code;
}

void envoyerMesure() {
  Mesure m = lireMesure();
  if (!mesureValide(m)) {
    Serial.println("Mesure invalide (capteur débranché ?), envoi annulé");
    return;
  }
  Serial.printf("T=%.1f°C  HR=%.1f%%  Lum=%.0f lux  Sol=%.1f%%\n",
                m.temperature, m.humiditeAir, m.luminosite, m.humiditeSol);
  mettreEnAttente(m, maintenant());
  viderTampon();
}

// Envoie les lots en attente, du plus ancien au plus récent.
void viderTampon() {
  while (nbEnAttente > 0) {
    int code = envoyerLot(tampon[0]);
    Serial.printf("POST /measurements -> %d (%d en attente)\n", code, nbEnAttente);
    bool aGarder = (code <= 0 || code >= 500 || code == 429);   // réseau ou serveur indisponible
    if (aGarder) return;                                       // on réessaiera au prochain cycle
    // 201 : enregistré ; 409 : déjà enregistré (renvoi) ; 4xx : lot invalide, inutile de réessayer
    for (int i = 1; i < nbEnAttente; i++) tampon[i - 1] = tampon[i];
    nbEnAttente--;
  }
}

// ---------- Commandes ----------
int pwmDepuisPourcent(int pourcent) {
  return map(constrain(pourcent, 0, 100), 0, 100, 0, 255);
}

bool executerCommande(const char *actuator, const char *action, int dureeS, int valeur) {
  bool on = strcmp(action, "on") == 0;
  if (strcmp(actuator, "pump") == 0 || strcmp(actuator, "valve") == 0) {
    if (on) {
      Mesure m = lireMesure();   // Ex. 2 : protection locale contre une commande erronée
      if (mesureValide(m) && m.humiditeSol > 80.0f) {
        Serial.println("Arrosage refusé : sol déjà très humide (> 80 %)");
        return false;
      }
      unsigned long duree = (dureeS > 0 ? dureeS : 600);
      if (duree > DUREE_POMPE_MAX_S) duree = DUREE_POMPE_MAX_S;
      finPompeMs = millis() + duree * 1000UL;
    } else {
      finPompeMs = 0;
    }
    pompeActive = on;
    digitalWrite(PIN_RELAIS, on ? HIGH : LOW);
  } else if (strcmp(actuator, "led") == 0) {
    digitalWrite(PIN_LED, on ? HIGH : LOW);
  } else if (strcmp(actuator, "fan") == 0) {
    analogWrite(PIN_VENTIL, on ? pwmDepuisPourcent(valeur >= 0 ? valeur : 100) : 0);
  } else if (strcmp(actuator, "roof") == 0 || strcmp(actuator, "motor") == 0) {
    analogWrite(PIN_TOIT, on ? pwmDepuisPourcent(valeur >= 0 ? valeur : 100) : 0);
  } else if (strcmp(actuator, "grow_lamp") == 0) {
    analogWrite(PIN_LAMPE, on ? pwmDepuisPourcent(valeur >= 0 ? valeur : 100) : 0);
  } else {
    return false;   // actionneur inconnu sur cette carte
  }
  return true;
}

void confirmerCommande(int id, bool ok) {
  HTTPClient http;
  WiFiClientSecure clientTls;
  WiFiClient client;
  if (!ouvrir(http, clientTls, client, String(API_BASE) + "/commands/" + id)) return;
  http.addHeader("Content-Type", "application/json");
  http.addHeader("X-Device-Token", DEVICE_TOKEN);
  int code = http.PATCH(ok ? "{\"status\":\"executed\"}" : "{\"status\":\"failed\"}");
  Serial.printf("Commande %d -> %s (HTTP %d)\n", id, ok ? "executed" : "failed", code);
  http.end();
}

void traiterCommandes() {
  HTTPClient http;
  WiFiClientSecure clientTls;
  WiFiClient client;
  String url = String(API_BASE) + "/devices/" + ID_APPAREIL + "/commands?status=pending";
  if (!ouvrir(http, clientTls, client, url)) return;
  http.addHeader("X-Device-Token", DEVICE_TOKEN);
  int code = http.GET();
  if (code != 200) {
    Serial.printf("GET commandes -> %d\n", code);
    http.end();
    return;
  }
  String reponse = http.getString();
  http.end();

  JsonDocument doc;
  if (deserializeJson(doc, reponse) != DeserializationError::Ok) return;
  // Réponse de l'API : { "deviceId": 1, "count": n, "items": [ {id, actuator, action, durationSeconds, value}, ... ] }
  JsonArray commandes = doc["items"].is<JsonArray>() ? doc["items"].as<JsonArray>() : doc.as<JsonArray>();
  for (JsonObject cmd : commandes) {
    int id = cmd["id"] | 0;
    const char *actuator = cmd["actuator"] | "";
    if (strcmp(actuator, "camera") == 0) continue;   // photo : traitée par l'ESP32-CAM, pas par cette carte
    const char *action = cmd["action"] | "off";
    int duree = cmd["durationSeconds"] | 0;
    int valeur = cmd["value"].isNull() ? -1 : (int)(cmd["value"] | 0);
    bool ok = executerCommande(actuator, action, duree, valeur);
    confirmerCommande(id, ok);
  }
}

void securitePompe() {
  if (pompeActive && finPompeMs != 0 && (long)(millis() - finPompeMs) >= 0) {   // ENF4
    digitalWrite(PIN_RELAIS, LOW);
    pompeActive = false;
    finPompeMs = 0;
    Serial.println("Arrêt automatique de la pompe (durée écoulée)");
  }
}

void boutonLocal() {
  static bool etatPrecedent = HIGH;
  bool etat = digitalRead(PIN_BOUTON);
  if (etatPrecedent == HIGH && etat == LOW) {   // appui
    executerCommande("pump", pompeActive ? "off" : "on", 30, -1);
    Serial.println(pompeActive ? "Arrosage manuel 30 s" : "Arrosage arrêté (bouton)");
  }
  etatPrecedent = etat;
}

void setup() {
  Serial.begin(115200);
  pinMode(PIN_LED, OUTPUT);
  pinMode(PIN_RELAIS, OUTPUT);
  pinMode(PIN_VENTIL, OUTPUT);
  pinMode(PIN_TOIT, OUTPUT);
  pinMode(PIN_LAMPE, OUTPUT);
  pinMode(PIN_BOUTON, INPUT_PULLUP);
  digitalWrite(PIN_RELAIS, LOW);
  initCapteurs();

  if (connecterWifi(15000)) {
    Serial.printf("Connecté, IP : %s\n", WiFi.localIP().toString().c_str());
  } else {
    Serial.println("Wi-Fi indisponible au démarrage : nouvelles tentatives en tâche de fond");
  }
  configTime(0, 0, "pool.ntp.org", "time.google.com");   // heure UTC pour measuredAt
  dernierMesureMs = millis() - PERIODE_MESURE_MS + 5000;   // première mesure 5 s après le démarrage
}

void loop() {
  securitePompe();   // vérifiée à chaque tour, sans condition réseau
  boutonLocal();
  if (WiFi.status() != WL_CONNECTED) digitalWrite(PIN_LED, (millis() / 250) % 2);   // clignote hors ligne

  unsigned long t = millis();
  if (t - dernierMesureMs >= PERIODE_MESURE_MS) {
    dernierMesureMs = t;
    if (assurerWifi()) {
      envoyerMesure();
    } else {
      Mesure m = lireMesure();
      if (mesureValide(m)) mettreEnAttente(m, maintenant());   // EF2 : rien n'est perdu
      Serial.printf("Hors ligne : %d mesure(s) en attente\n", nbEnAttente);
    }
  }
  if (t - dernierCommandeMs >= PERIODE_COMMANDE_MS) {
    dernierCommandeMs = t;
    if (assurerWifi()) traiterCommandes();
  }
  delay(20);
}
