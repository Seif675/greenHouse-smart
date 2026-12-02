import 'package:flutter/foundation.dart';

/// Adresse du backend Symfony (`greenhouse_api`).
///
/// Ordre de priorité :
///  1. adresse saisie dans Réglages > Serveur (enregistrée sur l'appareil) ;
///  2. `--dart-define=API_BASE_URL=https://<service>.onrender.com` au build ;
///  3. Web : même origine que la page (l'app est servie par le backend sur Render, sous /app/) ;
///  4. Émulateur Android : http://10.0.2.2:8000 ; sinon http://127.0.0.1:8000.
class ApiConfig {
  static const String _buildTimeUrl = String.fromEnvironment('API_BASE_URL');

  static String? _override;

  /// Remplace l'adresse du serveur (null ou vide = valeur par défaut).
  static void setOverride(String? url) {
    final trimmed = url?.trim() ?? '';
    _override = trimmed.isEmpty ? null : _normalize(trimmed);
  }

  static String? get override => _override;

  static String get defaultBaseUrl {
    if (_buildTimeUrl.isNotEmpty) return _normalize(_buildTimeUrl);
    if (kIsWeb) {
      final base = Uri.base;
      // Servie par le backend (Docker / Render) sous /app/ : même origine que l'API.
      if (base.path.startsWith('/app')) return base.origin;
      // `flutter run -d chrome` : l'API tourne à part sur le port 8000.
      if (base.host == 'localhost' || base.host == '127.0.0.1') {
        return 'http://127.0.0.1:8000';
      }
      return base.origin;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  static String get baseUrl => _override ?? defaultBaseUrl;

  static String _normalize(String url) {
    var u = url;
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'https://$u';
    }
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    if (u.endsWith('/api')) u = u.substring(0, u.length - 4);
    return u;
  }

  // Authentification (chapitre 14)
  static String get loginEndpoint => '$baseUrl/api/login';
  static String get refreshEndpoint => '$baseUrl/api/token/refresh';
  static String get registerEndpoint => '$baseUrl/api/users';
  static String get meEndpoint => '$baseUrl/api/me';

  // Mot de passe oublié
  static String get forgotPasswordEndpoint => '$baseUrl/api/forgot-password';
  static String get verifyResetCodeEndpoint => '$baseUrl/api/verify-reset-code';
  static String get resetPasswordEndpoint => '$baseUrl/api/reset-password';

  static String get healthEndpoint => '$baseUrl/api/health';
}
