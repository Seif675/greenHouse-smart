// secrets.example.h - MODÈLE à copier en "secrets.h" (secrets.h n'est JAMAIS versionné)
// L'ESP32-CAM utilise le MÊME jeton et le MÊME numéro que la carte « station » de la serre :
// copiez simplement les lignes de station/secrets.h.
#pragma once

#define WIFI_SSID "NomDuReseau"
#define WIFI_PASSWORD "MotDePasseDuReseau"
#define API_BASE "https://votre-service.onrender.com/api"
#define DEVICE_TOKEN "jeton-affiche-a-la-creation-de-la-serre"
#define ID_APPAREIL 1

// Optionnel : mot de passe demandé par l'Arduino IDE pour la mise à jour par Wi-Fi (OTA)
// #define OTA_PASSWORD "choisir-un-mot-de-passe"
