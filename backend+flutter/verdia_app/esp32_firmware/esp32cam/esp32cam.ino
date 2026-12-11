// esp32cam.ino - Smart Greenhouse : photo des feuilles pour le diagnostic IA des maladies
//
// Carte : « AI Thinker ESP32-CAM » (Outils > Type de carte), PSRAM activée.
// Téléversement : relier GPIO 0 à GND (mode flash) + adaptateur USB-série (U0R, U0T, 5V, GND),
// puis retirer le fil GPIO 0 -> GND et appuyer sur RST pour démarrer.
//
// Fonctionnement :
//  - toutes les 30 min : photo -> POST /api/devices/{id}/diagnoses (image/jpeg brute)
//  - toutes les 10 s  : GET des commandes ; une commande « camera » (bouton « Analyser maintenant »
//    de l'application) déclenche une photo immédiate, puis PATCH /api/commands/{id}
//  - le serveur exécute le modèle IA (MobileNetV2 PlantVillage) et renvoie plante / maladie / confiance.
//
//  - mise à jour par Wi-Fi (OTA) : après le 1er téléversement par câble, choisir le port réseau
//    « esp32cam-serre » dans Outils > Port de l'Arduino IDE (même réseau Wi-Fi que le PC)
//
// Bibliothèque : ArduinoJson (v7). esp_camera et ArduinoOTA sont fournies avec le paquet ESP32.

#include "esp_camera.h"
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <ArduinoOTA.h>
#include "secrets.h"

const unsigned long PERIODE_PHOTO_MS = 30UL * 60UL * 1000UL;   // une photo toutes les 30 min
const unsigned long PERIODE_COMMANDE_MS = 10000;               // commandes toutes les 10 s
const bool UTILISER_FLASH = false;   // LED blanche (GPIO 4) pendant la photo si la serre est sombre
const int PIN_FLASH = 4;

unsigned long dernierePhotoMs = 0;
unsigned long derniereCommandeMs = 0;

// Brochage de la caméra OV2640 sur la carte AI Thinker
#define PWDN_GPIO_NUM 32
#define RESET_GPIO_NUM -1
#define XCLK_GPIO_NUM 0
#define SIOD_GPIO_NUM 26
#define SIOC_GPIO_NUM 27
#define Y9_GPIO_NUM 35
#define Y8_GPIO_NUM 34
#define Y7_GPIO_NUM 39
#define Y6_GPIO_NUM 36
#define Y5_GPIO_NUM 21
#define Y4_GPIO_NUM 19
#define Y3_GPIO_NUM 18
#define Y2_GPIO_NUM 5
#define VSYNC_GPIO_NUM 25
#define HREF_GPIO_NUM 23
#define PCLK_GPIO_NUM 22

bool initCamera() {
  camera_config_t c = {};
  c.ledc_channel = LEDC_CHANNEL_0;
  c.ledc_timer = LEDC_TIMER_0;
  c.pin_d0 = Y2_GPIO_NUM; c.pin_d1 = Y3_GPIO_NUM; c.pin_d2 = Y4_GPIO_NUM; c.pin_d3 = Y5_GPIO_NUM;
  c.pin_d4 = Y6_GPIO_NUM; c.pin_d5 = Y7_GPIO_NUM; c.pin_d6 = Y8_GPIO_NUM; c.pin_d7 = Y9_GPIO_NUM;
  c.pin_xclk = XCLK_GPIO_NUM; c.pin_pclk = PCLK_GPIO_NUM; c.pin_vsync = VSYNC_GPIO_NUM; c.pin_href = HREF_GPIO_NUM;
  c.pin_sccb_sda = SIOD_GPIO_NUM; c.pin_sccb_scl = SIOC_GPIO_NUM;
  c.pin_pwdn = PWDN_GPIO_NUM; c.pin_reset = RESET_GPIO_NUM;
  c.xclk_freq_hz = 20000000;
  c.pixel_format = PIXFORMAT_JPEG;
  c.grab_mode = CAMERA_GRAB_LATEST;
  if (psramFound()) {
    c.frame_size = FRAMESIZE_VGA;     // 640 x 480 : suffisant, le modèle travaille en 224 x 224
    c.jpeg_quality = 12;              // 0 = meilleure qualité ; ~25-40 Ko par photo
    c.fb_count = 2;
    c.fb_location = CAMERA_FB_IN_PSRAM;
  } else {
    c.frame_size = FRAMESIZE_QVGA;
    c.jpeg_quality = 15;
    c.fb_count = 1;
    c.fb_location = CAMERA_FB_IN_DRAM;
  }
  esp_err_t err = esp_camera_init(&c);
  if (err != ESP_OK) {
    Serial.printf("Caméra : erreur d'initialisation 0x%x (nappe bien enfoncée ?)\n", err);
    return false;
  }
  return true;
}

// Mise à jour du programme par Wi-Fi (OTA), lancée une fois le Wi-Fi connecté.
void demarrerOta() {
  static bool demarre = false;
  if (demarre) return;
  ArduinoOTA.setHostname("esp32cam-serre");
#ifdef OTA_PASSWORD
  ArduinoOTA.setPassword(OTA_PASSWORD);
#endif
  ArduinoOTA.onStart([]() { Serial.println("OTA : réception du nouveau programme..."); });
  ArduinoOTA.onEnd([]() { Serial.println("OTA : terminé, redémarrage"); });
  ArduinoOTA.onError([](ota_error_t e) { Serial.printf("OTA : erreur %u\n", e); });
  ArduinoOTA.begin();
  demarre = true;
  Serial.println("OTA prêt : port réseau « esp32cam-serre » dans l'Arduino IDE");
}

bool connecterWifi(unsigned long delaiMs) {
  if (WiFi.status() == WL_CONNECTED) return true;
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  unsigned long debut = millis();
  while (WiFi.status() != WL_CONNECTED) {
    if (millis() - debut > delaiMs) return false;
    delay(500);
  }
  Serial.printf("Wi-Fi connecté, IP : %s\n", WiFi.localIP().toString().c_str());
  demarrerOta();
  return true;
}

bool ouvrir(HTTPClient &http, WiFiClientSecure &tls, WiFiClient &client, const String &url) {
  http.setTimeout(20000);   // le serveur Render peut mettre du temps à se réveiller
  http.setConnectTimeout(10000);
  if (url.startsWith("https://")) {
    tls.setInsecure();      // chiffré, certificat non vérifié (comme la carte station)
    return http.begin(tls, url);
  }
  return http.begin(client, url);
}

// Prend une photo et l'envoie pour analyse. Renvoie true si le serveur a répondu 201.
bool photographierEtAnalyser() {
  if (UTILISER_FLASH) { digitalWrite(PIN_FLASH, HIGH); delay(150); }
  camera_fb_t *fb = esp_camera_fb_get();          // 1re image souvent mal exposée : on la jette
  if (fb) esp_camera_fb_return(fb);
  fb = esp_camera_fb_get();
  if (UTILISER_FLASH) digitalWrite(PIN_FLASH, LOW);
  if (!fb) {
    Serial.println("Caméra : capture impossible");
    return false;
  }
  Serial.printf("Photo : %u octets, envoi pour diagnostic...\n", fb->len);

  HTTPClient http;
  WiFiClientSecure tls;
  WiFiClient client;
  bool ok = false;
  String url = String(API_BASE) + "/devices/" + ID_APPAREIL + "/diagnoses";
  if (ouvrir(http, tls, client, url)) {
    http.addHeader("Content-Type", "image/jpeg");
    http.addHeader("X-Device-Token", DEVICE_TOKEN);
    int code = http.POST(fb->buf, fb->len);
    String reponse = http.getString();
    http.end();
    if (code == 201) {
      JsonDocument doc;
      if (deserializeJson(doc, reponse) == DeserializationError::Ok) {
        const char *plante = doc["plant"] | "?";
        const char *maladie = doc["disease"] | "saine";
        float confiance = doc["confidence"] | 0.0f;
        Serial.printf("Diagnostic : %s - %s (%.0f %%)\n", plante, maladie, confiance * 100);
        Serial.printf("Conseil : %s\n", (const char *)(doc["advice"] | ""));
      }
      ok = true;
    } else {
      Serial.printf("POST diagnoses -> %d %s\n", code, reponse.c_str());
    }
  }
  esp_camera_fb_return(fb);
  return ok;
}

void confirmerCommande(int id, bool ok) {
  HTTPClient http;
  WiFiClientSecure tls;
  WiFiClient client;
  if (!ouvrir(http, tls, client, String(API_BASE) + "/commands/" + id)) return;
  http.addHeader("Content-Type", "application/json");
  http.addHeader("X-Device-Token", DEVICE_TOKEN);
  int code = http.PATCH(ok ? "{\"status\":\"executed\"}" : "{\"status\":\"failed\"}");
  Serial.printf("Commande %d -> %s (HTTP %d)\n", id, ok ? "executed" : "failed", code);
  http.end();
}

// Cherche une commande « camera » en attente (bouton « Analyser maintenant » de l'application).
void traiterCommandes() {
  HTTPClient http;
  WiFiClientSecure tls;
  WiFiClient client;
  String url = String(API_BASE) + "/devices/" + ID_APPAREIL + "/commands?status=pending";
  if (!ouvrir(http, tls, client, url)) return;
  http.addHeader("X-Device-Token", DEVICE_TOKEN);
  int code = http.GET();
  if (code != 200) {
    Serial.printf("GET commandes -> %d\n", code);
    http.end();
    return;
  }
  String reponse = http.getString();
  http.end();

  JsonDocument filtre;
  filtre["items"][0]["id"] = true;
  filtre["items"][0]["actuator"] = true;
  JsonDocument doc;
  if (deserializeJson(doc, reponse, DeserializationOption::Filter(filtre)) != DeserializationError::Ok) return;
  for (JsonObject cmd : doc["items"].as<JsonArray>()) {
    if (strcmp(cmd["actuator"] | "", "camera") != 0) continue;   // les autres commandes sont pour la carte station
    int id = cmd["id"] | 0;
    Serial.printf("Commande %d : photo demandée depuis l'application\n", id);
    bool ok = photographierEtAnalyser();
    dernierePhotoMs = millis();
    confirmerCommande(id, ok);
  }
}

void setup() {
  Serial.begin(115200);
  Serial.println("\n=== ESP32-CAM : diagnostic IA des feuilles ===");
  pinMode(PIN_FLASH, OUTPUT);
  digitalWrite(PIN_FLASH, LOW);
  if (!initCamera()) {
    delay(5000);
    ESP.restart();
  }
  Serial.printf("Caméra prête (PSRAM : %s)\n", psramFound() ? "oui" : "non");
  if (!connecterWifi(20000)) Serial.println("Wi-Fi indisponible : nouvel essai plus tard");
  dernierePhotoMs = millis() - PERIODE_PHOTO_MS + 10000;   // première photo 10 s après le démarrage
}

void loop() {
  ArduinoOTA.handle();   // mise à jour par Wi-Fi
  unsigned long t = millis();
  if (t - dernierePhotoMs >= PERIODE_PHOTO_MS) {
    dernierePhotoMs = t;
    if (connecterWifi(10000)) photographierEtAnalyser();
  }
  if (t - derniereCommandeMs >= PERIODE_COMMANDE_MS) {
    derniereCommandeMs = t;
    if (connecterWifi(10000)) traiterCommandes();
  }
  delay(20);
}
