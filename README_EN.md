# Smart Greenhouse (ELJNINAA / Verdia)

[Français](README.md) | **English**

**Connected greenhouse: monitoring, remote irrigation, AI leaf diagnosis and a 3D digital twin.**

![3D digital twin of the greenhouse, simulated data](docs/jumeau_numerique.gif)

*Digital twin in demo mode (simulated data): the fan is switched on and the temperature drops.*

## Features

- **Real-time measurements**: temperature, air humidity, soil moisture, light
- **Remote control**: pump, fan, roof vents and lamp, with automatic pump shut-off even when offline
- **Plant disease diagnosis**: a leaf photo (ESP32-CAM or phone) analysed by MobileNetV2 (pre-trained PlantVillage model, ONNX format)
- **3D digital twin** (Three.js), connected to live data or in demo mode
- **Security**: JWT with refresh tokens, one token per ESP32, users only see their own greenhouses
- **Network loss handling**: the ESP32 stores its measurements and sends them when the network is back

**Tech stack:** ESP32 (C++/Arduino), Symfony 7.4, API Platform, PostgreSQL, Flutter, Three.js, ONNX, Docker, Render

## Architecture

```mermaid
flowchart LR
    S[ESP32<br/>sensors + actuators] -->|HTTPS, X-Device-Token| A[Symfony API<br/>Docker on Render]
    C[ESP32-CAM<br/>leaf photo] -->|HTTPS| A
    A -->|pending commands| S
    A <--> D[(PostgreSQL)]
    A --> M[MobileNetV2<br/>ONNX diagnosis]
    F[Flutter app<br/>Android + Web] <-->|HTTPS, JWT| A
    T[3D digital twin] <-->|HTTPS, JWT| A
```

## The app

![Dashboard](docs/app_tableau_de_bord.jpg)

Irrigation command: sent from the app, pending, then executed by the ESP32.

![Valve command](docs/app_commande.jpg)

## The prototype

![ESP32 and DHT11 on a breadboard](docs/prototype.jpg)

![Wiring diagram](docs/cablage_esp32.png)

## Repository contents

| Folder | Contents |
|---|---|
| `backend+flutter/greenhouse_api` | Symfony API, Doctrine, PostgreSQL migrations, ONNX model, tests |
| `backend+flutter/verdia_app` | Flutter app (Android, Web) |
| `backend+flutter/verdia_app/web/twin` | 3D digital twin |
| `backend+flutter/verdia_app/esp32_firmware/station` | ESP32 firmware |
| `backend+flutter/verdia_app/esp32_firmware/esp32cam` | ESP32-CAM firmware |
| `backend+flutter/verdia_app/esp32_firmware/esp32_simulator.py` | ESP32 simulator, to test without a board |
| `Dockerfile`, `render.yaml` | Render deployment: one service for the API and the web app |

## Run locally

**API**

```powershell
cd backend+flutter\greenhouse_api
composer install
# .env.local (not versioned): DATABASE_URL=... , APP_SECRET=...
php bin/console doctrine:migrations:migrate
php -S 127.0.0.1:8000 -t public docker/dev-router.php
```

**App**

```powershell
cd backend+flutter\verdia_app
flutter pub get
flutter run -d chrome
```

**ESP32**: copy `station/secrets.example.h` to `station/secrets.h`, fill in the Wi-Fi and the token shown by the app, then upload `station.ino` (board: *ESP32 Dev Module*, libraries: *ArduinoJson* v7 and *DHT sensor library*).

**Tests**: `php bin/phpunit` for the API, `flutter test` for the app, `python tests/e2e_smoke.py http://127.0.0.1:8000` for the end-to-end scenario.

The full API contract, Render deployment steps and test plan are in the [French README](README.md).

## Team

Project for the *Embedded and Mobile Programming* course, ISIMG, University of Gabès, 2026-2027. Supervisor: Mr. Atef Ftirich.

- Seif El Islam Elanes
- Mohamed Aziz Jammoussi
- Nesrine Fekih Hassen
- Arsalene Ammar
