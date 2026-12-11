import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';

/// Erreur renvoyée par l'API (format `{"error": {"code", "message"}}` ou violations API Platform).
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;

  const ApiException(this.message, {this.statusCode, this.code});

  @override
  String toString() => message;
}

/// Serveur injoignable ou délai dépassé.
class NetworkException extends ApiException {
  const NetworkException(super.message);
}

/// Session expirée : le jeton n'a pas pu être rafraîchi, il faut se reconnecter (T9).
class UnauthorizedException extends ApiException {
  const UnauthorizedException(super.message) : super(statusCode: 401);
}

/// Stockage chiffré des jetons (flutter_secure_storage, ENF2).
class TokenStore {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _kToken = 'verdia_jwt';
  static const _kRefresh = 'verdia_refresh';
  static const _kUser = 'verdia_user';

  // Copie en mémoire (et repli si le stockage sécurisé est indisponible).
  static final Map<String, String> _memory = {};

  static Future<String?> _read(String key) async {
    if (_memory.containsKey(key)) return _memory[key];
    try {
      final v = await _storage.read(key: key);
      if (v != null) _memory[key] = v;
      return v;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _write(String key, String? value) async {
    if (value == null) {
      _memory.remove(key);
    } else {
      _memory[key] = value;
    }
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } catch (_) {}
  }

  static Future<String?> get token => _read(_kToken);
  static Future<String?> get refreshToken => _read(_kRefresh);
  static Future<String?> get userJson => _read(_kUser);

  static Future<void> saveTokens(String token, String? refresh) async {
    await _write(_kToken, token);
    if (refresh != null && refresh.isNotEmpty) await _write(_kRefresh, refresh);
  }

  static Future<void> saveUser(String json) => _write(_kUser, json);

  static Future<void> clear() async {
    await _write(_kToken, null);
    await _write(_kRefresh, null);
    await _write(_kUser, null);
  }
}

/// Client REST unique de l'application (chapitre 17) :
/// délai d'attente, nouvel essai, rafraîchissement automatique du JWT, exceptions typées.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const _timeout = Duration(seconds: 15);

  /// Appelé quand la session ne peut plus être rafraîchie (retour à l'écran de connexion).
  VoidCallback? onSessionExpired;

  Future<String?>? _refreshing;

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _request('GET', path, query: query);

  Future<dynamic> post(String path, [Object? body]) =>
      _request('POST', path, body: body);

  Future<dynamic> put(String path, [Object? body]) =>
      _request('PUT', path, body: body);

  Future<dynamic> patch(String path, [Object? body]) =>
      _request('PATCH', path, body: body);

  Future<dynamic> delete(String path) => _request('DELETE', path);

  /// Appel sans JWT (connexion, inscription, mot de passe oublié).
  Future<dynamic> publicPost(String url, Object body,
      {String contentType = 'application/json'}) async {
    final res = await _send(
      () => http.post(
        Uri.parse(url),
        headers: {'Content-Type': contentType, 'Accept': 'application/json'},
        body: jsonEncode(body),
      ),
    );
    return _decodeOrThrow(res);
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    var uri = Uri.parse('${ApiConfig.baseUrl}$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: {...uri.queryParameters, ...query});
    }

    Future<http.Response> doCall(String? token) {
      final headers = <String, String>{
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final encoded = body != null ? jsonEncode(body) : null;
      switch (method) {
        case 'POST':
          return http.post(uri, headers: headers, body: encoded);
        case 'PUT':
          return http.put(uri, headers: headers, body: encoded);
        case 'PATCH':
          return http.patch(uri, headers: headers, body: encoded);
        case 'DELETE':
          return http.delete(uri, headers: headers);
        default:
          return http.get(uri, headers: headers);
      }
    }

    final res = await _authorized(doCall, retry: method == 'GET');
    return _decodeOrThrow(res);
  }

  /// Envoie des octets bruts (photo de feuille pour le diagnostic IA).
  Future<dynamic> postBytes(String path, List<int> bytes, {String contentType = 'image/jpeg'}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    final res = await _authorized(
      (token) => http.post(uri,
          headers: {
            'Accept': 'application/json',
            'Content-Type': contentType,
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: bytes),
      timeout: const Duration(seconds: 60),
    );
    return _decodeOrThrow(res);
  }

  /// Télécharge un contenu binaire protégé par JWT (photo d'un diagnostic).
  Future<Uint8List> getBytes(String path) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    final res = await _authorized(
      (token) => http.get(uri, headers: {if (token != null) 'Authorization': 'Bearer $token'}),
      retry: true,
    );
    if (res.statusCode >= 200 && res.statusCode < 300) return res.bodyBytes;
    throw ApiException('Image indisponible (${res.statusCode}).', statusCode: res.statusCode);
  }

  /// Appel avec le JWT ; en cas de 401, rafraîchit le jeton une fois puis rejoue l'appel.
  Future<http.Response> _authorized(Future<http.Response> Function(String? token) doCall,
      {bool retry = false, Duration? timeout}) async {
    var token = await TokenStore.token;
    var res = await _send(() => doCall(token), retry: retry, timeout: timeout);

    if (res.statusCode == 401) {
      final newToken = await _refreshToken();
      if (newToken == null) {
        await TokenStore.clear();
        onSessionExpired?.call();
        throw const UnauthorizedException(
            'Session expirée, veuillez vous reconnecter.');
      }
      token = newToken;
      res = await _send(() => doCall(token), retry: retry, timeout: timeout);
      if (res.statusCode == 401) {
        await TokenStore.clear();
        onSessionExpired?.call();
        throw const UnauthorizedException(
            'Session expirée, veuillez vous reconnecter.');
      }
    }
    return res;
  }

  /// Un seul rafraîchissement à la fois, même si plusieurs requêtes reçoivent 401.
  Future<String?> _refreshToken() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<String?> _doRefresh() async {
    final refresh = await TokenStore.refreshToken;
    if (refresh == null || refresh.isEmpty) return null;
    try {
      final res = await http
          .post(
            Uri.parse(ApiConfig.refreshEndpoint),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({'refreshToken': refresh}),
          )
          .timeout(_timeout);
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final token = data['token'] as String?;
      if (token == null) return null;
      await TokenStore.saveTokens(token, data['refreshToken'] as String?);
      return token;
    } catch (_) {
      return null;
    }
  }

  Future<http.Response> _send(Future<http.Response> Function() call,
      {bool retry = false, Duration? timeout}) async {
    final limit = timeout ?? _timeout;
    try {
      return await call().timeout(limit);
    } catch (_) {
      if (retry) {
        try {
          await Future.delayed(const Duration(milliseconds: 800));
          return await call().timeout(limit);
        } catch (_) {}
      }
      throw NetworkException(
          'Impossible de joindre le serveur (${ApiConfig.baseUrl}).');
    }
  }

  dynamic _decodeOrThrow(http.Response res) {
    dynamic data;
    if (res.body.trim().isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {
        data = null;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    throw ApiException(
      extractErrorMessage(data, fallback: 'Erreur serveur (${res.statusCode}).'),
      statusCode: res.statusCode,
      code: data is Map && data['error'] is Map
          ? (data['error']['code']?.toString())
          : null,
    );
  }

  static String extractErrorMessage(dynamic data, {required String fallback}) {
    if (data is! Map) return fallback;
    final err = data['error'];
    if (err is Map && err['message'] != null) {
      final details = err['details'];
      if (details is List && details.isNotEmpty && details.first is Map) {
        final m = (details.first as Map)['message'];
        if (m != null) return m.toString();
      }
      return err['message'].toString();
    }
    final violations = data['violations'];
    if (violations is List && violations.isNotEmpty) {
      final first = violations.first;
      if (first is Map && first['message'] != null) {
        return first['message'].toString();
      }
    }
    for (final key in ['message', 'detail', 'hydra:description', 'description']) {
      final val = data[key];
      if (val != null && val.toString().trim().isNotEmpty) return val.toString();
    }
    if (err is String && err.trim().isNotEmpty) return err;
    return fallback;
  }
}
