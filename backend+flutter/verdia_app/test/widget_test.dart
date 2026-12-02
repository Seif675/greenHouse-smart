import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verdia_app/core/config/api_config.dart';
import 'package:verdia_app/models/greenhouse_models.dart';
import 'package:verdia_app/pages/onboarding_page.dart';

void main() {
  testWidgets('La page de présentation affiche le premier slide', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: OnboardingPage()));
    expect(find.text('ELJNINAA'), findsWidgets);
    expect(find.text('Suivant'), findsOneWidget);
  });

  test('ApiConfig normalise l’adresse saisie', () {
    ApiConfig.setOverride('mon-api.onrender.com/api/');
    expect(ApiConfig.baseUrl, 'https://mon-api.onrender.com');
    expect(ApiConfig.loginEndpoint, 'https://mon-api.onrender.com/api/login');
    ApiConfig.setOverride(null);
  });

  test('Les modèles lisent le JSON du contrat d’API', () {
    final d = Device.fromJson({
      'id': 3,
      'name': 'Serre A',
      'isActive': true,
      'isOnline': true,
      'lastSeenAt': '2026-09-24T10:15:00+00:00',
      'sensors': [
        {'id': 1, 'type': 'temperature', 'unit': '°C', 'label': 'Température'}
      ],
      'apiToken': 'abc',
    });
    expect(d.name, 'Serre A');
    expect(d.sensors.first.type, 'temperature');
    final m = Measurement.fromJson({
      'id': 501, 'deviceId': 3, 'sensor': 'temperature', 'value': 24.6,
      'unit': '°C', 'measuredAt': '2026-09-24T10:15:00Z'
    });
    expect(m.value, 24.6);
    final c = DeviceCommand.fromJson({
      'id': 7, 'deviceId': 3, 'actuator': 'pump', 'action': 'on',
      'durationSeconds': 600, 'value': null, 'status': 'pending',
      'createdAt': '2026-09-24T10:15:00Z'
    });
    expect(c.isPending, isTrue);
    expect(c.isOn, isTrue);
  });
}
