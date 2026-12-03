import 'package:url_launcher/url_launcher.dart';

import '../core/config/api_config.dart';
import 'api_client.dart';

/// Ouvre le jumeau numérique 3D (page web servie par le backend sous /app/twin/).
///
/// Le JWT est passé dans le fragment `#` de l'URL : il n'est jamais envoyé au
/// serveur dans la requête, et la page le retire de la barre d'adresse dès
/// l'ouverture. Le jeton de rafraîchissement n'est PAS transmis (il est à usage
/// unique : le partager déconnecterait l'application).
Future<bool> openDigitalTwin({int? deviceId}) async {
  final token = await TokenStore.token;
  final base = ApiConfig.baseUrl;
  final params = <String, String>{
    if (token != null && token.isNotEmpty) 'token': token,
    if (deviceId != null) 'device': '$deviceId',
    'api': base,
  };
  final fragment = Uri(queryParameters: params).query;
  final url = Uri.parse('$base/app/twin/#$fragment');
  return launchUrl(
    url,
    mode: LaunchMode.externalApplication,
    webOnlyWindowName: '_blank',
  );
}
