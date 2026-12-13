/// Estado de resultado tras intentar iniciar sesión con Google.
enum GoogleAuthStatus {
  authenticated,
  oauthBrowserLaunched,
  cancelled,
}

/// Códigos de error de dominio para autenticación.
enum AppAuthErrorCode {
  notConfigured,
  providerDisabled,
  missingToken,
  networkError,
  invalidCredentials,
  emailAlreadyRegistered,
  usernameAlreadyRegistered,
  emailNotConfirmed,
  weakPassword,
  invalidOtp,
  rateLimited,
  invalidRecoveryCode,
  recoveryLocked,
  emailRecoveryRequired,
  unknown,
}

/// Excepción tipada de dominio para el módulo de autenticación.
class AppAuthException implements Exception {
  final AppAuthErrorCode code;
  final String message;
  final Object? cause;

  const AppAuthException(
    this.code,
    this.message, {
    this.cause,
  });

  @override
  String toString() => 'AppAuthException($code): $message';
}

/// Resultado de un intento de autenticación con Google.
class GoogleAuthResult {
  final GoogleAuthStatus status;
  final AuthUserProfile? profile;

  const GoogleAuthResult._({
    required this.status,
    this.profile,
  });

  const GoogleAuthResult.authenticated(AuthUserProfile profile)
      : this._(status: GoogleAuthStatus.authenticated, profile: profile);

  const GoogleAuthResult.oauthBrowserLaunched()
      : this._(status: GoogleAuthStatus.oauthBrowserLaunched);

  const GoogleAuthResult.cancelled()
      : this._(status: GoogleAuthStatus.cancelled);
}

/// Resultado de registro con correo electrónico y contraseña.
class EmailSignUpResult {
  final String email;
  final bool requiresEmailVerification;
  final AuthUserProfile? profile;

  const EmailSignUpResult({
    required this.email,
    required this.requiresEmailVerification,
    this.profile,
  });
}

/// Resultado de registro con nombre de usuario y código de respaldo único.
class UsernameRegistrationResult {
  final AuthUserProfile profile;
  final String recoveryCode;

  const UsernameRegistrationResult({
    required this.profile,
    required this.recoveryCode,
  });
}

/// Resultado de recuperación segura de contraseña con nombre de usuario.
class UsernameRecoveryResult {
  final String newRecoveryCode;

  const UsernameRecoveryResult({
    required this.newRecoveryCode,
  });
}

/// Estado del proceso de verificación para cambiar o asociar correo electrónico.
enum EmailChangeVerificationStatus {
  confirmed,
  pendingPreviousEmailConfirmation,
  pendingVerification,
}

/// Resultado de verificar el cambio o asociación de correo electrónico.
class EmailChangeVerificationResult {
  final EmailChangeVerificationStatus status;
  final AuthUserProfile? profile;
  final String? pendingPreviousEmail;

  const EmailChangeVerificationResult({
    required this.status,
    this.profile,
    this.pendingPreviousEmail,
  });

  bool get isConfirmed =>
      status == EmailChangeVerificationStatus.confirmed && profile != null;
}

/// Modelo inmutable del perfil autenticado sincronizado con `public.users`.
class AuthUserProfile {
  final String id;
  final String? publicCode;
  final String? role;
  final String authProvider;
  final String? googleSub;
  final String? fullName;
  final String? email;
  final String? username;
  final DateTime? birthDate;
  final bool isEmailVerified;
  final bool hasAdultConsent;
  final bool hasAcceptedTerms;
  final DateTime? termsAcceptedAt;
  final DateTime? privacyAcceptedAt;
  final String? profilePictureUrl;
  final bool isBuyerOnboarded;
  final bool isProviderOnboarded;

  const AuthUserProfile({
    required this.id,
    this.publicCode,
    this.role,
    this.authProvider = 'email',
    this.googleSub,
    this.fullName,
    this.email,
    this.username,
    this.birthDate,
    this.isEmailVerified = false,
    this.hasAdultConsent = false,
    this.hasAcceptedTerms = false,
    this.termsAcceptedAt,
    this.privacyAcceptedAt,
    this.profilePictureUrl,
    this.isBuyerOnboarded = false,
    this.isProviderOnboarded = false,
  });

  AuthUserProfile copyWith({
    String? id,
    String? publicCode,
    String? role,
    String? authProvider,
    String? googleSub,
    String? fullName,
    String? email,
    String? username,
    DateTime? birthDate,
    bool? isEmailVerified,
    bool? hasAdultConsent,
    bool? hasAcceptedTerms,
    DateTime? termsAcceptedAt,
    DateTime? privacyAcceptedAt,
    String? profilePictureUrl,
    bool? isBuyerOnboarded,
    bool? isProviderOnboarded,
  }) {
    return AuthUserProfile(
      id: id ?? this.id,
      publicCode: publicCode ?? this.publicCode,
      role: role ?? this.role,
      authProvider: authProvider ?? this.authProvider,
      googleSub: googleSub ?? this.googleSub,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      username: username ?? this.username,
      birthDate: birthDate ?? this.birthDate,
      isEmailVerified: isEmailVerified ?? this.isEmailVerified,
      hasAdultConsent: hasAdultConsent ?? this.hasAdultConsent,
      hasAcceptedTerms: hasAcceptedTerms ?? this.hasAcceptedTerms,
      termsAcceptedAt: termsAcceptedAt ?? this.termsAcceptedAt,
      privacyAcceptedAt: privacyAcceptedAt ?? this.privacyAcceptedAt,
      profilePictureUrl: profilePictureUrl ?? this.profilePictureUrl,
      isBuyerOnboarded: isBuyerOnboarded ?? this.isBuyerOnboarded,
      isProviderOnboarded: isProviderOnboarded ?? this.isProviderOnboarded,
    );
  }

  factory AuthUserProfile.fromJson(Map<String, dynamic> json) {
    return AuthUserProfile(
      id: (json['id'] ?? '').toString(),
      publicCode: _asNullableString(json['public_code']),
      role: _asNullableString(json['role']),
      authProvider: _asNullableString(json['auth_provider']) ?? 'email',
      googleSub: _asNullableString(json['google_sub']),
      fullName: _asNullableString(json['full_name']),
      email: _asNullableString(json['email']),
      username: _asNullableString(json['username']),
      birthDate: _parseDate(json['birth_date']),
      isEmailVerified: _asBool(json['is_email_verified']),
      hasAdultConsent: _asBool(json['has_adult_consent']),
      hasAcceptedTerms: _asBool(json['has_accepted_terms']),
      termsAcceptedAt: _parseDate(json['terms_accepted_at']),
      privacyAcceptedAt: _parseDate(json['privacy_accepted_at']),
      profilePictureUrl: _asNullableString(json['profile_picture_url']),
      isBuyerOnboarded: _extractOnboarded(json['buyer_profiles']),
      isProviderOnboarded: _extractOnboarded(json['provider_profiles']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'public_code': publicCode,
      'role': role,
      'auth_provider': authProvider,
      'google_sub': googleSub,
      'full_name': fullName,
      'email': email,
      'username': username,
      'birth_date': birthDate?.toIso8601String(),
      'is_email_verified': isEmailVerified,
      'has_adult_consent': hasAdultConsent,
      'has_accepted_terms': hasAcceptedTerms,
      'terms_accepted_at': termsAcceptedAt?.toIso8601String(),
      'privacy_accepted_at': privacyAcceptedAt?.toIso8601String(),
      'profile_picture_url': profilePictureUrl,
      'buyer_profiles': {'is_onboarded': isBuyerOnboarded},
      'provider_profiles': {'is_onboarded': isProviderOnboarded},
    };
  }

  static String? _asNullableString(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }

  static bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is String) return value.toLowerCase() == 'true';
    return false;
  }

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
  }

  static bool _extractOnboarded(dynamic embedded) {
    if (embedded is Map<String, dynamic>) {
      return _asBool(embedded['is_onboarded']);
    }
    if (embedded is Map) {
      return _asBool(embedded['is_onboarded']);
    }
    if (embedded is List && embedded.isNotEmpty) {
      final first = embedded.first;
      if (first is Map) {
        return _asBool(first['is_onboarded']);
      }
    }
    return false;
  }
}
