/// Matches `AuthUser` & `RegisterInput` from `src/app/core/auth/auth.service.ts`.
class AuthUser {
  const AuthUser({
    required this.userId,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.roles,
    required this.accessToken,
    required this.accessTokenExpiresAtUtc,
    this.profileImageUrl,
  });

  final String userId;
  final String email;
  final String firstName;
  final String lastName;
  final List<String> roles;
  final String accessToken;
  final String accessTokenExpiresAtUtc;
  final String? profileImageUrl;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      userId: (json['userId'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      firstName: (json['firstName'] ?? '').toString(),
      lastName: (json['lastName'] ?? '').toString(),
      roles: (json['roles'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      accessToken: (json['accessToken'] ?? '').toString(),
      accessTokenExpiresAtUtc: (json['accessTokenExpiresAtUtc'] ?? '').toString(),
      profileImageUrl: json['profileImageUrl'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'email': email,
        'firstName': firstName,
        'lastName': lastName,
        'roles': roles,
        'accessToken': accessToken,
        'accessTokenExpiresAtUtc': accessTokenExpiresAtUtc,
        if (profileImageUrl != null) 'profileImageUrl': profileImageUrl,
      };

  String get fullName => '$firstName $lastName'.trim();

  String get initial => firstName.isNotEmpty ? firstName.substring(0, 1).toUpperCase() : '?';

  bool hasAnyRole(Iterable<String> requiredRoles) =>
      roles.any((r) => requiredRoles.contains(r));

  bool get isHost => hasAnyRole(const ['Host', 'Admin']);

  /// Staff roles (`Admin`, `Finance`, `Support`) whose operations panels are web-only.
  bool get isWebOnlyStaff => hasAnyRole(const ['Admin', 'Finance', 'Support']);

  /// True when access token expires within [buffer] (30s for SignalR / proactive refresh).
  bool isExpiringWithin(Duration buffer) {
    final expiry = DateTime.tryParse(accessTokenExpiresAtUtc)?.toUtc();
    if (expiry == null) return false;
    return expiry.difference(DateTime.now().toUtc()) < buffer;
  }

  AuthUser copyWith({
    String? userId,
    String? email,
    String? firstName,
    String? lastName,
    List<String>? roles,
    String? accessToken,
    String? accessTokenExpiresAtUtc,
    String? profileImageUrl,
  }) {
    return AuthUser(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      roles: roles ?? this.roles,
      accessToken: accessToken ?? this.accessToken,
      accessTokenExpiresAtUtc: accessTokenExpiresAtUtc ?? this.accessTokenExpiresAtUtc,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
    );
  }
}

class RegisterInput {
  const RegisterInput({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.password,
    required this.preferredLanguage,
    required this.phone,
    required this.accountType,
  });

  final String firstName;
  final String lastName;
  final String email;
  final String password;
  final String preferredLanguage; // 'ar' | 'en'
  final String phone; // E.164 e.g. '+2010...'
  final String accountType; // 'customer' | 'owner'

  Map<String, dynamic> toJson() => {
        'firstName': firstName,
        'lastName': lastName,
        'email': email,
        'password': password,
        'preferredLanguage': preferredLanguage,
        'phone': phone,
        'accountType': accountType,
      };
}
