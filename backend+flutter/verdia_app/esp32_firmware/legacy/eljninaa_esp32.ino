/*
 * Firmware ESP32 pour ELJNINAA (Serre connectée)
 *
 * Compatible directement avec l'application Flutter ELJNINAA :
 * - Même réseau Wi-Fi que votre PC / téléphone Android
 * - GET  /status  -> renvoie SSID, RSSI, capteurs et état des moteurs/vanne
 * - POST /control -> reçoit les réglages depuis Flutter (vanne, ventilateur, moteur toit, lampe)
 *
 * Bibliothèques requises dans Arduino IDE :
 * - WiFi.h, WebServer.h, ESPmDNS.h (incluses avec ESP32)
 * - ArduinoJson (par Benoit Blanchon)
 */

#include <WiFi.h>
#include <WebServer.h>
#include <ESPmDNS.h>
#include <ArduinoJson.h>

// 1) Remplacez par le nom et mot de passe de votre Wi-Fi
const char* WIFI_SSID = "VOTRE_WIFI";
const char* WIFI_PASS = "VOTRE_MOT_DE_PASSE_WIFI";

// 2) Broches GPIO (adaptez selon votre câblage)
const int PIN_VALVE_RELAY   = 26; // Électrovanne d'eau
const int PIN_FAN_PWM       = 27; // Ventilateur (PWM ou relais)
const int PIN_ROOF_MOTOR    = 14; // Moteur ouvrant de toit
const int PIN_GROW_LAMP_PWM = 12; // Lampe de culture LED
const int PIN_SOIL_ADC      = 34; // Capteur d'humidité du sol (analogique)

WebServer server(80);

// État courant
bool valveOpen = false;
bool fanOn = false;
int fanSpeed = 0;         // 0 - 100 %
int roofWindow = 0;       // 0 - 100 %
bool growLampOn = false;
int growLampIntensity = 80;

void sendCorsHeaders() {
  server.sendHeader("Access-Control-Allow-Origin", "*");
  server.sendHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  server.sendHeader("Access-Control-Allow-Headers", "Content-Type");
}

void handleOptions() {
  sendCorsHeaders();
  server.send(204);
}

void handleStatus() {
  sendCorsHeaders();

  // Remplacez par la lecture réelle de vos capteurs (ex: DHT22, capteur sol, BH1750)
  float temperature = 24.5;
  float airHumidity = 64.0;
  int rawSoil = analogRead(PIN_SOIL_ADC);
  float soilMoisture = constrain(map(rawSoil, 4095, 1200, 0, 100), 0, 100);
  int lightLux = 18400;

  JsonDocument doc;
  doc["ssid"] = WiFi.SSID();
  doc["rssi"] = WiFi.RSSI();
  doc["ip"] = WiFi.localIP().toString();
  doc["temperature"] = temperature;
  doc["airHumidity"] = airHumidity;
  doc["soilMoisture"] = soilMoisture;
  doc["lightLux"] = lightLux;
  doc["valveOpen"] = valveOpen;
  doc["fanOn"] = fanOn;
  doc["fanSpeed"] = fanSpeed;
  doc["roofWindow"] = roofWindow;
  doc["growLampOn"] = growLampOn;
  doc["growLampIntensity"] = growLampIntensity;

  String json;
  serializeJson(doc, json);
  server.send(200, "application/json", json);
}

void handleControl() {
  sendCorsHeaders();
  if (!server.hasArg("plain")) {
    server.send(400, "application/json", "{\"error\":\"Body JSON manquant\"}");
    return;
  }

  JsonDocument doc;
  DeserializationError err = deserializeJson(doc, server.arg("plain"));
  if (err) {
    server.send(400, "application/json", "{\"error\":\"JSON invalide\"}");
    return;
  }

  if (doc["valveOpen"].is<bool>()) {
    valveOpen = doc["valveOpen"].as<bool>();
    digitalWrite(PIN_VALVE_RELAY, valveOpen ? HIGH : LOW);
  }
  if (doc["fanOn"].is<bool>()) {
    fanOn = doc["fanOn"].as<bool>();
  }
  if (doc["fanSpeed"].is<int>()) {
    fanSpeed = constrain(doc["fanSpeed"].as<int>(), 0, 100);
    analogWrite(PIN_FAN_PWM, fanOn ? map(fanSpeed, 0, 100, 0, 255) : 0);
  }
  if (doc["roofWindow"].is<int>()) {
    roofWindow = constrain(doc["roofWindow"].as<int>(), 0, 100);
    analogWrite(PIN_ROOF_MOTOR, map(roofWindow, 0, 100, 0, 255));
  }
  if (doc["growLampOn"].is<bool>()) {
    growLampOn = doc["growLampOn"].as<bool>();
  }
  if (doc["growLampIntensity"].is<int>()) {
    growLampIntensity = constrain(doc["growLampIntensity"].as<int>(), 0, 100);
    analogWrite(PIN_GROW_LAMP_PWM, growLampOn ? map(growLampIntensity, 0, 100, 0, 255) : 0);
  }

  server.send(200, "application/json", "{\"ok\":true}");
}

void setup() {
  Serial.begin(115200);
  pinMode(PIN_VALVE_RELAY, OUTPUT);
  pinMode(PIN_FAN_PWM, OUTPUT);
  pinMode(PIN_ROOF_MOTOR, OUTPUT);
  pinMode(PIN_GROW_LAMP_PWM, OUTPUT);

  WiFi.begin(WIFI_SSID, WIFI_PASS);
  Serial.print("Connexion Wi-Fi");
  while (WiFi.status() != WL_CONNECTED) {
    delay(500);
    Serial.print(".");
  }
  Serial.println();
  Serial.print("ESP32 connecté ! IP à saisir dans ELJNINAA : ");
  Serial.println(WiFi.localIP());

  if (MDNS.begin("eljninaa")) {
    Serial.println("mDNS actif : http://eljninaa.local");
  }

  server.on("/status", HTTP_GET, handleStatus);
  server.on("/status", HTTP_OPTIONS, handleOptions);
  server.on("/control", HTTP_POST, handleControl);
  server.on("/control", HTTP_OPTIONS, handleOptions);
  server.begin();
}

void loop() {
  server.handleClient();
}
