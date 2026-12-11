// capteurs.cpp - lecture des capteurs de la serre (chapitre 6)
// Bibliothèque requise : "DHT sensor library" (Adafruit) + "Adafruit Unified Sensor"
#include "capteurs.h"
#include <DHT.h>
#include <Wire.h>

static DHT dht(PIN_DHT, DHT11);   // module DHT11 du prototype (mettre DHT22 si besoin)

// Luminosité : module I2C BH1750 / GY-302 (SDA 21, SCL 22) détecté au démarrage,
// sinon LDR analogique sur PIN_LDR.
static uint8_t adresseBH1750 = 0;

static bool presentI2C(uint8_t adr) {
  Wire.beginTransmission(adr);
  return Wire.endTransmission() == 0;
}

static float lireBH1750() {
  Wire.beginTransmission(adresseBH1750);
  Wire.write(0x20);                          // mesure unique, haute résolution
  if (Wire.endTransmission() != 0) return NAN;
  delay(180);
  if (Wire.requestFrom((int)adresseBH1750, 2) != 2) return NAN;
  uint16_t brut = (Wire.read() << 8) | Wire.read();
  return brut / 1.2f;                        // lux (datasheet BH1750)
}

void initCapteurs() {
  dht.begin();
  Wire.begin(PIN_SDA, PIN_SCL);
  if (presentI2C(0x23)) adresseBH1750 = 0x23;
  else if (presentI2C(0x5C)) adresseBH1750 = 0x5C;
  if (adresseBH1750) Serial.printf("Luminosité : BH1750 (I2C 0x%02X)\n", adresseBH1750);
  else Serial.println("Luminosité : LDR analogique (GPIO 34)");
  analogReadResolution(12);              // 0..4095
  analogSetPinAttenuation(PIN_LDR, ADC_11db);
  analogSetPinAttenuation(PIN_SOL, ADC_11db);
}

// Moyenne de plusieurs lectures pour réduire le bruit de l'ADC
static int lireAnalogMoyen(int pin) {
  long somme = 0;
  for (int i = 0; i < 10; i++) {
    somme += analogRead(pin);
    delay(2);
  }
  return somme / 10;
}

Mesure lireMesure() {
  Mesure m;
  m.temperature = dht.readTemperature();
  m.humiditeAir = dht.readHumidity();

  if (adresseBH1750) {
    float lux = lireBH1750();
    m.luminosite = isnan(lux) ? 0 : lux;
  } else {
    // LDR : plus il y a de lumière, plus la tension lue est élevée (LDR côté 3V3).
    int brutLdr = lireAnalogMoyen(PIN_LDR);
    float pourcent = brutLdr * 100.0f / 4095.0f;
    m.luminosite = pourcent * pourcent * 10.0f;   // ~0..100 000 lux (approximation)
  }

  int brutSol = lireAnalogMoyen(PIN_SOL);
  float sol = (float)(SOL_SEC - brutSol) * 100.0f / (float)(SOL_SEC - SOL_HUMIDE);
  m.humiditeSol = constrain(sol, 0.0f, 100.0f);
  return m;
}

// Plages valides (tableau 9.6) : une valeur hors plage signale un capteur défaillant.
bool mesureValide(const Mesure &m) {
  if (isnan(m.temperature) || isnan(m.humiditeAir)) return false;
  if (m.temperature < -10 || m.temperature > 60) return false;
  if (m.humiditeAir < 0 || m.humiditeAir > 100) return false;
  if (m.humiditeSol < 0 || m.humiditeSol > 100) return false;
  return true;
}
