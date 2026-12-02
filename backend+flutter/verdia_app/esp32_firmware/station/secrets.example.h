// secrets.example.h - MODÈLE à copier en "secrets.h" (secrets.h n'est JAMAIS versionné, ENF2)
//
// 1. Dans l'application : Réglages > Mes serres > Ajouter une serre
//    -> l'application affiche API_BASE, DEVICE_TOKEN et ID_APPAREIL à copier ici.
// 2. Renommez ce fichier en secrets.h puis téléversez station.ino.
#pragma once

#define WIFI_SSID "NomDuReseau"
#define WIFI_PASSWORD "MotDePasseDuReseau"

// Production (Render) : https://<votre-service>.onrender.com/api
// Développement      : http://<IP-du-PC>:8000/api
#define API_BASE "https://votre-service.onrender.com/api"

#define DEVICE_TOKEN "jeton-affiche-a-la-creation-de-la-serre"
#define ID_APPAREIL 1

// Optionnel : certificat racine (PEM) du serveur HTTPS pour vérifier son identité.
// Sans lui, la connexion reste chiffrée mais le certificat n'est pas vérifié
// (setInsecure, acceptable pour un TP, pas pour une vraie production).
// #define ROOT_CA "-----BEGIN CERTIFICATE-----\n...\n-----END CERTIFICATE-----\n"
