<?php
/**
 * Simulateur HTTP d'ESP32 pour tester la connectivité réelle de l'app ELJNINAA.
 *
 * Lancement :
 *   php -S 0.0.0.0:8085 c:\Users\jammo\greenhouse\verdia_app\esp32_firmware\fake_esp32_server.php
 *
 * Puis dans l'app ELJNINAA (Réglages -> Adresse IP ESP32) :
 *   - Chrome / Web        : 127.0.0.1:8085
 *   - Émulateur Android   : 10.0.2.2:8085
 *   - Téléphone même Wi-Fi: <IP_DE_VOTRE_PC>:8085
 */

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');
header('Content-Type: application/json; charset=utf-8');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

$stateFile = sys_get_temp_dir() . '/eljninaa_fake_esp32_state.json';

$defaultState = [
    'ssid' => 'ELJNINAA_Serre_WiFi',
    'rssi' => -56,
    'temperature' => 24.5,
    'airHumidity' => 64.0,
    'soilMoisture' => 68.0,
    'lightLux' => 18400,
    'valveOpen' => false,
    'fanOn' => true,
    'fanSpeed' => 65,
    'roofWindow' => 35,
    'growLampOn' => false,
    'growLampIntensity' => 80,
];

$state = file_exists($stateFile)
    ? (json_decode(file_get_contents($stateFile), true) ?: $defaultState)
    : $defaultState;

$path = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);

if ($path === '/status' && $_SERVER['REQUEST_METHOD'] === 'GET') {
    // Légères variations réalistes à chaque lecture
    $state['temperature'] = round(max(15.0, min(36.0, $state['temperature'] + (mt_rand(-2, 2) / 10))), 1);
    $state['soilMoisture'] = round(max(25.0, min(90.0, $state['soilMoisture'] + ($state['valveOpen'] ? 0.6 : -0.1))), 1);
    $state['rssi'] = -52 - mt_rand(0, 8);
    file_put_contents($stateFile, json_encode($state));

    echo json_encode($state);
    exit;
}

if ($path === '/control' && $_SERVER['REQUEST_METHOD'] === 'POST') {
    $input = json_decode(file_get_contents('php://input'), true) ?? [];

    foreach (['valveOpen', 'fanOn', 'fanSpeed', 'roofWindow', 'growLampOn', 'growLampIntensity'] as $key) {
        if (array_key_exists($key, $input)) {
            $state[$key] = $input[$key];
        }
    }

    file_put_contents($stateFile, json_encode($state));
    echo json_encode(['ok' => true, 'state' => $state]);
    exit;
}

http_response_code(404);
echo json_encode(['error' => 'Route inconnue. Utilisez GET /status ou POST /control']);
