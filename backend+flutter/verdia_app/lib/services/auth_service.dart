import 'dart:convert';

import '../core/config/api_config.dart';
import '../models/user_model.dart';
import 'api_client.dart';

class AuthException implements Exception {
  final String message;
  final int? statusCode;

  const AuthException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class AuthResult {
  final String token;
  final UserModel user;

  const AuthResult({required this.token, required this.user});
}

/// Authentification auprès de l'API Symfony (LexikJWT + jeton de rafraîchissement).
class AuthService {
  Future<String?> getToken() => TokenStore.token;

  Future<UserModel?> getSavedUser() async {
    final raw = await TokenStore.userJson;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return UserModel.fromJson(decoded);
    } catch (_) {}
    return null;
  }

  /// Restaure la session au démarrage : vérifie le jeton auprès de /api/me
  /// (rafraîchi automatiquement s'il a expiré).
  Future<UserModel?> restoreSession() async {
    final token = await TokenStore.token;
    if (token == null || token.isEmpty) return null;
    try {
      final data = await ApiClient.instance.get('/api/me');
      if (data is Map<String, dynamic>) {
        final user = UserModel.fromJson(data);
        await TokenStore.saveUser(jsonEncode(user.toJson()));
        return user;
      }
    } on UnauthorizedException {
      return null;
    } on NetworkException {
      // Hors ligne : on garde l'utilisateur enregistré.
      return getSavedUser();
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> logout() => TokenStore.clear();

  /// Connexion : `POST /api/login` -> `{ token, refreshToken, id, firstName, lastName, email }`.
  Future<AuthResult> login(LoginRequest request) async {
    try {
      final data = await ApiClient.instance
          .publicPost(ApiConfig.loginEndpoint, request.toJson());
      if (data is! Map<String, dynamic>) {
        throw const AuthException('Réponse serveur invalide.');
      }
      final token = (data['token'] ?? '').toString();
      if (token.isEmpty) {
        throw const AuthException('Réponse serveur invalide : token manquant.');
      }
      final user = UserModel.fromJson(data);
      await TokenStore.saveTokens(token, data['refreshToken']?.toString());
      await TokenStore.saveUser(jsonEncode(user.toJson()));
      return AuthResult(token: token, user: user);
    } on AuthException {
      rethrow;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        throw const AuthException('E-mail ou mot de passe incorrect.',
            statusCode: 401);
      }
      throw AuthException(e.message, statusCode: e.statusCode);
    }
  }

  /// Inscription : `POST /api/users` (API Platform).
  Future<UserModel> register(RegisterRequest request) async {
    try {
      final data = await ApiClient.instance.publicPost(
        ApiConfig.registerEndpoint,
        request.toJson(),
        contentType: 'application/ld+json',
      );
      return UserModel.fromJson(
          data is Map<String, dynamic> ? data : <String, dynamic>{});
    } on ApiException catch (e) {
      throw AuthException(e.message, statusCode: e.statusCode);
    }
  }

  /// Mot de passe oublié, étape 1 : envoi du code à 4 chiffres.
  /// Renvoie le code uniquement si le serveur est en mode développement sans e-mail.
  Future<String?> forgotPassword(String email) async {
    try {
      final data = await ApiClient.instance.publicPost(
          ApiConfig.forgotPasswordEndpoint, {'email': email.trim().toLowerCase()});
      if (data is Map && data['devCode'] != null) return data['devCode'].toString();
      return null;
    } on ApiException catch (e) {
      throw AuthException(e.message, statusCode: e.statusCode);
    }
  }

  /// Étape 2 : vérification du code.
  Future<void> verifyResetCode({required String email, required String code}) async {
    try {
      await ApiClient.instance.publicPost(ApiConfig.verifyResetCodeEndpoint,
          {'email': email.trim().toLowerCase(), 'code': code});
    } on ApiException catch (e) {
      throw AuthException(e.message, statusCode: e.statusCode);
    }
  }

  /// Étape 3 : nouveau mot de passe.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    try {
      await ApiClient.instance.publicPost(ApiConfig.resetPasswordEndpoint, {
        'email': email.trim().toLowerCase(),
        'code': code,
        'newPassword': newPassword,
      });
    } on ApiException catch (e) {
      throw AuthException(e.message, statusCode: e.statusCode);
    }
  }
}
