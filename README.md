# Application Android « L'arbre qui parle »

Application Flutter de l'agriculteur : état des arbres en direct (IA du signal), signal électrique,
historique, photos des feuilles + diagnostic IA, journal des arrosages, demande de photo à l'ESP32-CAM.
Elle lit l'API du serveur du projet (port 8090). Les arrosages se valident sur Telegram (OUI / NON).

## Construire l'APK (PC avec Flutter, comme pour verdia_app)
    cd app_mobile
    flutter pub get
    flutter build apk --release
APK : build\app\outputs\flutter-apk\app-release.apk  → copier sur le téléphone et installer.

## Utiliser
Onglet Réglages : http://<IPv4 du PC>:8090  (ipconfig), même Wi-Fi que le PC, port 8090 ouvert.
