# Smart Greenhouse (ELJNINAA / Verdia)

**Français** | [English](README_EN.md)

![ESP32](https://img.shields.io/badge/ESP32-E7352C?style=flat&logo=espressif&logoColor=white)
![Symfony](https://img.shields.io/badge/Symfony-000000?style=flat&logo=symfony&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?style=flat&logo=postgresql&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat&logo=flutter&logoColor=white)
![Three.js](https://img.shields.io/badge/Three.js-000000?style=flat&logo=threedotjs&logoColor=white)
![ONNX](https://img.shields.io/badge/ONNX-005CED?style=flat&logo=onnx&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=flat&logo=docker&logoColor=white)

**Une serre qu'on surveille et qu'on arrose depuis son téléphone, qui repère les feuilles malades et qu'on explore en 3D.**
Du capteur ESP32 au cloud, tout est relié : firmware, API, base de données, IA et application.

![Jumeau numérique 3D de la serre, données simulées](docs/jumeau_numerique.gif)

*Jumeau numérique en mode démo (données simulées) : on allume le ventilateur et la température baisse.*

## Innovation

- **Un jumeau numérique pilotable** : la serre en 3D affiche les vraies mesures et permet de tester un scénario, comme une canicule, avant de l'appliquer.
- **Le diagnostic au plus près de la plante** : une ESP32-CAM photographie la feuille et l'IA répond avec la maladie et un conseil.
- **Un arrosage sûr même sans réseau** : l'ESP32 arrête la pompe seul, à la fin de sa durée.

## Fonctionnalités

- **Mesures en temps réel** : température, humidité de l'air, humidité du sol, luminosité
- **Commande à distance** : pompe, ventilateur, ouvrants, lampe, avec arrêt automatique de la pompe même sans réseau
- **Diagnostic des maladies** : photo d'une feuille (ESP32-CAM ou téléphone) analysée par MobileNetV2 (modèle PlantVillage pré-entraîné, format ONNX)
- **Jumeau numérique 3D** (Three.js), relié aux vraies mesures ou en mode démo
- **Sécurité** : JWT avec rafraîchissement, jeton propre à chaque ESP32, chaque utilisateur ne voit que ses serres
- **Tolérance aux coupures** : l'ESP32 garde ses mesures et les renvoie quand le réseau revient

**Technologies :** ESP32 (C++/Arduino), Symfony 7.4, API Platform, PostgreSQL, Flutter, Three.js, ONNX, Docker, Render

## Architecture

```mermaid
flowchart LR
    S[ESP32<br/>capteurs + actionneurs] -->|HTTPS, X-Device-Token| A[API Symfony<br/>Docker sur Render]
    C[ESP32-CAM<br/>photo de feuille] -->|HTTPS| A
    A -->|commandes en attente| S
    A <--> D[(PostgreSQL)]
    A --> M[MobileNetV2<br/>diagnostic ONNX]
    F[Application Flutter<br/>Android + Web] <-->|HTTPS, JWT| A
    T[Jumeau numérique 3D] <-->|HTTPS, JWT| A
```

## L'application

![Tableau de bord](docs/app_tableau_de_bord.jpg)

Commande d'arrosage : envoi depuis l'application, attente, puis exécution par l'ESP32.

![Commande de la vanne](docs/app_commande.jpg)

## Le prototype

![ESP32 et DHT11 sur plaque d'essai](docs/prototype.jpg)

![Schéma de câblage](docs/cablage_esp32.png)

## Contenu du dépôt

| Dossier | Contenu |
|---|---|
| `backend+flutter/greenhouse_api` | API Symfony 7.4 / API Platform / LexikJWT, Doctrine + migrations PostgreSQL |
| `backend+flutter/verdia_app` | Application Flutter (Android, Web…) |
| `backend+flutter/verdia_app/esp32_firmware/station` | Firmware final ESP32 (`station.ino`, `capteurs.*`, `secrets.example.h`) |
| `backend+flutter/verdia_app/esp32_firmware/esp32_simulator.py` | Simulateur d'ESP32 pour tester sans carte |
| `backend+flutter/verdia_app/esp32_firmware/esp32cam` | Firmware ESP32-CAM (photos pour le diagnostic) |
| `backend+flutter/verdia_app/web/twin` | Jumeau numérique 3D |
| `Dockerfile`, `render.yaml` | Déploiement Render : un seul service qui sert l'API (`/api`) et l'app web (`/app/`) |

## Contrat d'API (tableau 9.7)

| Méthode | URL | Accès | Rôle |
|---|---|---|---|
| POST | `/api/users` | public | Inscription `{firstName, lastName, email, plainPassword}` |
| POST | `/api/login` (alias `/auth`) | public | `{email, password}` → `{token, refreshToken, id, firstName, lastName, email}` |
| POST | `/api/token/refresh` | refreshToken | Nouveau JWT (jeton de rafraîchissement à usage unique, 30 j) |
| GET | `/api/me` | JWT | Profil |
| POST | `/api/forgot-password`, `/api/verify-reset-code`, `/api/reset-password` | public | Mot de passe oublié (code à 4 chiffres par e-mail, 15 min, 5 essais) |
| GET / POST | `/api/devices` | JWT | Lister / créer une serre (le jeton ESP32 n'est renvoyé qu'à la création) |
| GET / PUT / DELETE | `/api/devices/{id}` | JWT (propriétaire) | Détail / modifier / supprimer |
| POST | `/api/devices/{id}/regenerate-token` | JWT | Nouveau jeton ESP32 |
| GET | `/api/devices/{id}/measurements?sensor=&from=&to=&limit=` | JWT | Historique |
| POST | `/api/measurements` | X-Device-Token | Envoi des mesures (201, 409 doublon, 422 hors plage) |
| GET | `/api/measurements?deviceId=` | JWT | Dernière valeur par capteur |
| POST | `/api/devices/{id}/commands` | JWT | Créer une commande `{actuator, action, durationSeconds?, value?}` |
| GET | `/api/devices/{id}/commands?status=pending` | X-Device-Token ou JWT | Commandes en attente |
| PATCH | `/api/commands/{id}` | X-Device-Token | `{status: executed\|failed}` |
| GET | `/api/health` | public | État du serveur et de la base |

Documentation OpenAPI interactive : `/api/docs`.

Règles métier : arrosage (`pump`/`valve`) limité à 30 min (ENF4, 10 min par défaut) ; une commande non
récupérée en 10 min passe en `expired` ; un ESP32 est « en ligne » s'il a contacté l'API depuis moins de 3 min ;
chaque utilisateur ne voit que ses serres (EF5).

## Déploiement sur Render

1. Faire un fork de ce dépôt et créer une base PostgreSQL sur Render.
2. Sur <https://dashboard.render.com> : **New + > Blueprint**, choisir le dépôt. Render lit `render.yaml`.
3. Quand Render demande `DATABASE_URL`, coller l'URL de la base en ajoutant les paramètres Doctrine :
   `postgresql://greenhouse_app:<mot-de-passe>@<hôte>/smart_greenhouse?sslmode=require&serverVersion=16&charset=utf8`
   (sur Render, l'*Internal Database URL* de la même région fonctionne aussi).
4. **Apply**. Le premier build prend ~10 min (PHP + Flutter Web). Au démarrage, le conteneur génère les clés JWT,
   lance `doctrine:migrations:migrate` puis Apache.
5. Vérifier `https://<service>.onrender.com/api/health` → `{"status":"ok","database":"connected"}` puis ouvrir
   `https://<service>.onrender.com/` (redirige vers l'application web `/app/`).

Optionnel : pour que « Mot de passe oublié » envoie de vrais e-mails, renseigner `MAILER_DSN`
(ex. Gmail avec un mot de passe d'application). Sans cela, le code est écrit dans les logs Render.

Offre gratuite : le service s'endort après 15 min sans requête ; l'ESP32 (polling toutes les 10 s) le garde éveillé.

## Application Flutter

- Web : servie par Render sur `/app/`, elle appelle l'API de la même origine.
- Android : `flutter build apk --release --dart-define=API_BASE_URL=https://<service>.onrender.com`
  (ou saisir l'adresse dans *Réglages > Serveur API*).
- Écrans : présentation, connexion, inscription, mot de passe oublié, tableau de bord, contrôle des actionneurs,
  historique & alertes, réglages (serres, seuils, serveur, compte).
- Jetons JWT et de rafraîchissement stockés avec `flutter_secure_storage` ; rafraîchissement automatique,
  retour à l'écran de connexion si la session expire.

## ESP32

1. Dans l'app : *Réglages > Mes serres > Ajouter une serre* → copier les 3 lignes affichées.
2. Copier `station/secrets.example.h` en `station/secrets.h`, coller les lignes et le Wi-Fi.
3. Arduino IDE : bibliothèques *ArduinoJson* (v7) et *DHT sensor library* ; carte *ESP32 Dev Module* ; téléverser `station.ino`.

Câblage : DHT11 (prototype) ou DHT22 GPIO 4, LDR GPIO 34, sol GPIO 35, bouton GPIO 13, LED GPIO 18, relais pompe GPIO 26,
ventilateur GPIO 27, ouvrants GPIO 33, lampe GPIO 25. La pompe a sa propre alimentation, jamais celle de l'ESP32.

Sans carte : `python esp32_firmware/esp32_simulator.py --api https://<service>.onrender.com/api --device <id> --token <jeton> --mesure 15`

## Développement local

```powershell
cd backend+flutter\greenhouse_api
composer install
# .env.local (non versionné) : DATABASE_URL=... , APP_SECRET=...
php bin/console doctrine:migrations:migrate
php -S 127.0.0.1:8000 -t public docker/dev-router.php
```

Le front controller est versionné dans `docker/index.php` (copié dans `public/index.php` par le Dockerfile).

Tests :

```powershell
php bin/phpunit                                   # tests Symfony
python tests/e2e_smoke.py http://127.0.0.1:8000   # plan de test bout en bout (T3 à T7, T9, T10)
cd ..\verdia_app; flutter test                     # tests Flutter
```

## Plan de test (tableau 19.4)

| # | Vérifié par |
|---|---|
| T1/T2 Wi-Fi absent puis rétabli | `connecterWifi` avec délai + `assurerWifi` toutes les 10 s, mesures mises en attente |
| T3 Mesure normale | `e2e_smoke.py` (201) + tableau de bord |
| T4 Renvoi après coupure | contrainte unique `(sensor_id, measured_at)` → 409, l'ESP32 retire le lot |
| T5 Valeur hors plage | 422, rien en base |
| T6 Mauvais mot de passe | 401 + message clair dans l'app |
| T7 Commande d'arrosage | statut `pending` puis `executed` (ESP32 ou simulateur) |
| T8 Fin de durée sans réseau | `securitePompe()` côté ESP32 |
| T9 JWT expiré | `/api/token/refresh` automatique dans `ApiClient` |
| T10 Appareil A lit B | 403 `DEVICE_MISMATCH` |
| T11 Base redémarrée | `/api/health` 503, l'ESP32 garde ses mesures et réessaie |
| T12 Sauvegarde | Render PostgreSQL (sauvegardes de l'offre) ou `pg_dump` |

## Contexte

Projet académique réalisé en équipe, ISIMG, Université de Gabès.
