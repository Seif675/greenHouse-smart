# Verdia / ELJNINAA (Flutter)

Application mobile et web de la Smart Greenhouse, reliée à l'API Symfony (`../greenhouse_api`).
Voir le `README.md` à la racine du dépôt pour l'architecture complète et le déploiement Render.

## Structure

- `lib/core/config/api_config.dart` : adresse du serveur (même origine sur le web, `--dart-define=API_BASE_URL`, ou Réglages).
- `lib/services/api_client.dart` : client REST unique (délai, nouvel essai, rafraîchissement JWT, `flutter_secure_storage`).
- `lib/services/auth_service.dart` : connexion `/api/login`, inscription `/api/users`, mot de passe oublié, reprise de session.
- `lib/services/esp32_state.dart` : état de la serre alimenté par l'API (serres, mesures, historique, commandes, seuils, régulation auto).
- `lib/models/greenhouse_models.dart` : `Device`, `Measurement`, `DeviceCommand` (JSON du contrat d'API).
- `lib/pages/` : présentation, connexion, inscription, mot de passe oublié, tableau de bord, contrôle, historique, réglages.
- `esp32_firmware/station/` : firmware final ESP32 ; `esp32_firmware/esp32_simulator.py` : simulateur.
- `esp32_firmware/legacy/` : ancienne version où l'app parlait directement à l'ESP32 (remplacée par l'API).

## Lancer

```powershell
flutter pub get
flutter run -d chrome                     # API attendue sur http://127.0.0.1:8000
flutter build apk --release --dart-define=API_BASE_URL=https://<service>.onrender.com
```
