// capteurs.h - interface du module de mesure (projet Smart Greenhouse, chapitre 6)
#pragma once
#include <Arduino.h>

// Broches (figure 19.2) : ADC1 uniquement, car l'ADC2 est inutilisable avec le Wi-Fi.
const int PIN_DHT = 4;      // DHT11 : température + humidité de l'air
const int PIN_LDR = 34;     // LDR en diviseur avec 10 kOhm : luminosité (si pas de BH1750)
const int PIN_SDA = 21;     // BH1750 / GY-302 (I2C)
const int PIN_SCL = 22;
const int PIN_SOL = 35;     // capteur capacitif d'humidité du sol

// Étalonnage du capteur de sol (à mesurer sur votre capteur : à l'air sec puis dans l'eau)
const int SOL_SEC = 3000;
const int SOL_HUMIDE = 1200;

struct Mesure {
  float temperature;   // °C
  float humiditeAir;   // %
  float luminosite;    // lux (approximation à partir de la LDR)
  float humiditeSol;   // %
};

void initCapteurs();
Mesure lireMesure();
bool mesureValide(const Mesure &m);
