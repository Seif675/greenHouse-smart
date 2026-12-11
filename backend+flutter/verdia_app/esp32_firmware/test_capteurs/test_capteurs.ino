// Test matériel : DHT11 + capteur de luminosité (sans Wi-Fi ni serveur)
// Ouvrir le Moniteur série à 115200 bauds.
//
// Câblage DHT11 (module 3 broches « VCC DATA GND ») :
//   VCC -> 3V3   DATA -> GPIO 4   GND -> GND
//
// Capteur de luminosité, deux cas gérés automatiquement :
//   - Module I2C BH1750 / GY-302 (broches VCC GND SCL SDA ADDR) :
//       VCC -> 3V3   GND -> GND   SCL -> GPIO 22   SDA -> GPIO 21   ADDR -> rien
//   - Module LDR analogique (broches VCC GND AO DO) :
//       VCC -> 3V3   GND -> GND   AO -> GPIO 34
//
// Bibliothèque requise : « DHT sensor library » (Adafruit) + « Adafruit Unified Sensor ».

#include <Wire.h>
#include <DHT.h>

const int PIN_DHT = 4;
const int PIN_LDR = 34;
const int PIN_SDA = 21;
const int PIN_SCL = 22;

DHT dht(PIN_DHT, DHT11);
uint8_t adresseBH1750 = 0;   // 0 = pas de BH1750 détecté -> lecture analogique

bool presentI2C(uint8_t adr) {
  Wire.beginTransmission(adr);
  return Wire.endTransmission() == 0;
}

void scannerI2C() {
  Serial.println("Recherche des modules I2C...");
  int n = 0;
  for (uint8_t adr = 1; adr < 127; adr++) {
    if (presentI2C(adr)) { Serial.printf("  module trouvé à l'adresse 0x%02X\n", adr); n++; }
  }
  if (n == 0) Serial.println("  aucun module I2C (normal si capteur de lumière analogique)");
}

float lireBH1750() {
  // Mode « mesure unique haute résolution » : 0x20, résultat prêt après ~180 ms
  Wire.beginTransmission(adresseBH1750);
  Wire.write(0x20);
  if (Wire.endTransmission() != 0) return -1;
  delay(180);
  if (Wire.requestFrom((int)adresseBH1750, 2) != 2) return -1;
  uint16_t brut = (Wire.read() << 8) | Wire.read();
  return brut / 1.2f;   // conversion en lux (datasheet BH1750)
}

void setup() {
  Serial.begin(115200);
  delay(1000);
  Serial.println("\n=== Test capteurs : DHT11 + luminosité ===");
  dht.begin();
  Wire.begin(PIN_SDA, PIN_SCL);
  scannerI2C();
  if (presentI2C(0x23)) adresseBH1750 = 0x23;
  else if (presentI2C(0x5C)) adresseBH1750 = 0x5C;
  if (adresseBH1750) Serial.printf("Luminosité : BH1750 détecté (0x%02X)\n", adresseBH1750);
  else {
    Serial.println("Luminosité : pas de BH1750, lecture analogique sur GPIO 34");
    analogSetPinAttenuation(PIN_LDR, ADC_11db);
  }
  Serial.println("Une mesure toutes les 2 s (le DHT11 ne lit pas plus vite)\n");
}

void loop() {
  float t = dht.readTemperature();
  float h = dht.readHumidity();
  if (isnan(t) || isnan(h)) {
    Serial.print("DHT11 : ERREUR de lecture (vérifier VCC/GND et DATA sur GPIO 4)   ");
  } else {
    Serial.printf("DHT11 : %.1f °C  %.0f %%HR   ", t, h);
  }

  if (adresseBH1750) {
    float lux = lireBH1750();
    if (lux < 0) Serial.println("| Lumière : ERREUR I2C");
    else Serial.printf("| Lumière : %.0f lux\n", lux);
  } else {
    int brut = analogRead(PIN_LDR);   // 0..4095
    Serial.printf("| Lumière : brut %d / 4095 (%.0f %%)\n", brut, brut * 100.0f / 4095);
  }
  delay(2000);
}
