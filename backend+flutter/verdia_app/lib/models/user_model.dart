/// Modèle aligné sur l'entité `App\Entity\User` (`greenhouse01/src/Entity/User.php`)
/// et sur `JwtUserListener.php`.
///
/// Colonnes de la table `user` :
/// - `id` (int)
/// - `first_name` (`FirstName` / `firstName` / `firstname`)
/// - `last_name` (`LastName` / `lastName` / `lastname`)
/// - `email` (string)
/// - `password` (string, hashé automatiquement par `UserListener::prePersist`)
class UserModel {
  final int? id;
  final String firstName;
  final String lastName;
  final String email;
  final List<String> roles;

  const UserModel({
    this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    this.roles = const ['ROLE_USER'],
  });

  String get fullName {
    final combined = '$firstName $lastName'.trim();
    return combined.isNotEmpty ? combined : email;
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] is int ? json['id'] as int : int.tryParse('${json['id']}'),
      firstName: (json['firstName'] ??
              json['firstname'] ??
              json['FirstName'] ??
              '')
          .toString(),
      lastName: (json['lastName'] ??
              json['lastname'] ??
              json['LastName'] ??
              '')
          .toString(),
      email: (json['email'] ?? '').toString(),
      roles: json['roles'] is List
          ? (json['roles'] as List).map((e) => e.toString()).toList()
          : const ['ROLE_USER'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'firstName': firstName,
      'lastName': lastName,
      'email': email,
      'roles': roles,
    };
  }
}

/// Payload envoyé lors de la création de compte (`POST /api/users`).
class RegisterRequest {
  final String firstName;
  final String lastName;
  final String email;
  final String password;

  const RegisterRequest({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.password,
  });

  Map<String, dynamic> toJson() {
    return {
      'firstName': firstName.trim(),
      'lastName': lastName.trim(),
      'email': email.trim().toLowerCase(),
      'plainPassword': password,
    };
  }
}

/// Payload envoyé lors de la connexion (`POST /api/login`).
/// Correspond à `username_path: email` et `password_path: password` dans `security.yaml`.
class LoginRequest {
  final String email;
  final String password;

  const LoginRequest({
    required this.email,
    required this.password,
  });

  Map<String, dynamic> toJson() {
    return {
      'email': email.trim().toLowerCase(),
      'password': password,
    };
  }
}
