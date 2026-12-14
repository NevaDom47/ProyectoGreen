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

/// Modelo inmutable de horario diario desacoplado de UI para persistencia
/// en Supabase (`provider_schedules`) y caché local móvil.
class UserScheduleSlot {
  final int dayOfWeek;
  final String dayName;
  final bool isActive;
  final int openHour;
  final int openMinute;
  final int closeHour;
  final int closeMinute;

  const UserScheduleSlot({
    required this.dayOfWeek,
    required this.dayName,
    this.isActive = true,
    this.openHour = 8,
    this.openMinute = 0,
    this.closeHour = 18,
    this.closeMinute = 0,
  });

  String get openTimeSql =>
      '${openHour.toString().padLeft(2, '0')}:${openMinute.toString().padLeft(2, '0')}:00';

  String get closeTimeSql =>
      '${closeHour.toString().padLeft(2, '0')}:${closeMinute.toString().padLeft(2, '0')}:00';

  Map<String, dynamic> toJson() => {
        'day_of_week': dayOfWeek,
        'day_name': dayName,
        'is_active': isActive,
        'open_time': openTimeSql,
        'close_time': closeTimeSql,
      };

  factory UserScheduleSlot.fromJson(Map<String, dynamic> json) {
    final openParts = _parseTime(json['open_time'], defaultHour: 8);
    final closeParts = _parseTime(json['close_time'], defaultHour: 18);
    return UserScheduleSlot(
      dayOfWeek: _asInt(json['day_of_week']) ?? 1,
      dayName: (json['day_name'] ?? 'Lunes').toString(),
      isActive: json['is_active'] is bool
          ? json['is_active'] as bool
          : json['is_active']?.toString().toLowerCase() != 'false',
      openHour: openParts[0],
      openMinute: openParts[1],
      closeHour: closeParts[0],
      closeMinute: closeParts[1],
    );
  }

  static List<int> _parseTime(dynamic raw, {required int defaultHour}) {
    final text = (raw ?? '').toString().trim();
    if (text.isEmpty) return <int>[defaultHour, 0];
    final parts = text.split(':');
    if (parts.length < 2) return <int>[defaultHour, 0];
    final h = int.tryParse(parts[0]) ?? defaultHour;
    final m = int.tryParse(parts[1]) ?? 0;
    return <int>[h.clamp(0, 23), m.clamp(0, 59)];
  }

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse((value ?? '').toString());
  }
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
  final String? phone;
  final String? country;
  final String? stateProvince;
  final String? streetAddress;
  final DateTime? birthDate;
  final bool isEmailVerified;
  final bool hasAdultConsent;
  final bool hasAcceptedTerms;
  final DateTime? termsAcceptedAt;
  final DateTime? privacyAcceptedAt;
  final bool hasSeenWelcome;
  final DateTime? onboardingCompletedAt;
  final List<String> completedTutorials;
  final String? profilePictureUrl;
  final bool isBuyerOnboarded;
  final bool isProviderOnboarded;
  final String? commercialName;
  final String? specialty;
  final String? salesType;
  final String? businessDescription;
  final String? bannerPictureUrl;
  final List<UserScheduleSlot> weeklySchedule;
  final DateTime? updatedAt;

  const AuthUserProfile({
    required this.id,
    this.publicCode,
    this.role,
    this.authProvider = 'email',
    this.googleSub,
    this.fullName,
    this.email,
    this.username,
    this.phone,
    this.country,
    this.stateProvince,
    this.streetAddress,
    this.birthDate,
    this.isEmailVerified = false,
    this.hasAdultConsent = false,
    this.hasAcceptedTerms = false,
    this.termsAcceptedAt,
    this.privacyAcceptedAt,
    this.hasSeenWelcome = false,
    this.onboardingCompletedAt,
    this.completedTutorials = const <String>[],
    this.profilePictureUrl,
    this.isBuyerOnboarded = false,
    this.isProviderOnboarded = false,
    this.commercialName,
    this.specialty,
    this.salesType,
    this.businessDescription,
    this.bannerPictureUrl,
    this.weeklySchedule = const <UserScheduleSlot>[],
    this.updatedAt,
  });

  bool get isOnboardingComplete =>
      hasAcceptedTerms &&
      ((role == 'comprador' && isBuyerOnboarded) ||
          (role == 'proveedor' && isProviderOnboarded));

  AuthUserProfile copyWith({
    String? id,
    String? publicCode,
    String? role,
    String? authProvider,
    String? googleSub,
    String? fullName,
    String? email,
    String? username,
    String? phone,
    String? country,
    String? stateProvince,
    String? streetAddress,
    DateTime? birthDate,
    bool? isEmailVerified,
    bool? hasAdultConsent,
    bool? hasAcceptedTerms,
    DateTime? termsAcceptedAt,
    DateTime? privacyAcceptedAt,
    bool? hasSeenWelcome,
    DateTime? onboardingCompletedAt,
    List<String>? completedTutorials,
    String? profilePictureUrl,
    bool? isBuyerOnboarded,
    bool? isProviderOnboarded,
    String? commercialName,
    String? specialty,
    String? salesType,
    String? businessDescription,
    String? bannerPictureUrl,
    List<UserScheduleSlot>? weeklySchedule,
    DateTime? updatedAt,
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
      phone: phone ?? this.phone,
      country: country ?? this.country,
      stateProvince: stateProvince ?? this.stateProvince,
      streetAddress: streetAddress ?? this.streetAddress,
      birthDate: birthDate ?? this.birthDate,
      isEmailVerified: isEmailVerified ?? this.isEmailVerified,
      hasAdultConsent: hasAdultConsent ?? this.hasAdultConsent,
      hasAcceptedTerms: hasAcceptedTerms ?? this.hasAcceptedTerms,
      termsAcceptedAt: termsAcceptedAt ?? this.termsAcceptedAt,
      privacyAcceptedAt: privacyAcceptedAt ?? this.privacyAcceptedAt,
      hasSeenWelcome: hasSeenWelcome ?? this.hasSeenWelcome,
      onboardingCompletedAt:
          onboardingCompletedAt ?? this.onboardingCompletedAt,
      completedTutorials: completedTutorials ?? this.completedTutorials,
      profilePictureUrl: profilePictureUrl ?? this.profilePictureUrl,
      isBuyerOnboarded: isBuyerOnboarded ?? this.isBuyerOnboarded,
      isProviderOnboarded: isProviderOnboarded ?? this.isProviderOnboarded,
      commercialName: commercialName ?? this.commercialName,
      specialty: specialty ?? this.specialty,
      salesType: salesType ?? this.salesType,
      businessDescription: businessDescription ?? this.businessDescription,
      bannerPictureUrl: bannerPictureUrl ?? this.bannerPictureUrl,
      weeklySchedule: weeklySchedule ?? this.weeklySchedule,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory AuthUserProfile.fromJson(Map<String, dynamic> json) {
    final providerMap = _extractEmbeddedMap(json['provider_profiles']);
    return AuthUserProfile(
      id: (json['id'] ?? '').toString(),
      publicCode: _asNullableString(json['public_code']),
      role: _asNullableString(json['role']),
      authProvider: _asNullableString(json['auth_provider']) ?? 'email',
      googleSub: _asNullableString(json['google_sub']),
      fullName: _asNullableString(json['full_name']),
      email: _asNullableString(json['email']),
      username: _asNullableString(json['username']),
      phone: _asNullableString(json['phone']),
      country: _asNullableString(json['country']),
      stateProvince: _asNullableString(json['state_province']),
      streetAddress: _asNullableString(json['street_address']),
      birthDate: _parseDate(json['birth_date']),
      isEmailVerified: _asBool(json['is_email_verified']),
      hasAdultConsent: _asBool(json['has_adult_consent']),
      hasAcceptedTerms: _asBool(json['has_accepted_terms']),
      termsAcceptedAt: _parseDate(json['terms_accepted_at']),
      privacyAcceptedAt: _parseDate(json['privacy_accepted_at']),
      hasSeenWelcome: _asBool(json['has_seen_welcome']),
      onboardingCompletedAt: _parseDate(json['onboarding_completed_at']),
      completedTutorials: _parseStringList(json['completed_tutorials']),
      profilePictureUrl: _asNullableString(json['profile_picture_url']),
      isBuyerOnboarded: _extractOnboarded(json['buyer_profiles']),
      isProviderOnboarded: _extractOnboarded(json['provider_profiles']),
      commercialName: _asNullableString(
        providerMap?['commercial_name'] ?? json['commercial_name'],
      ),
      specialty: _asNullableString(
        providerMap?['specialty'] ?? json['specialty'],
      ),
      salesType: _asNullableString(
        providerMap?['sales_type'] ?? json['sales_type'],
      ),
      businessDescription: _asNullableString(
        providerMap?['business_description'] ?? json['business_description'],
      ),
      bannerPictureUrl: _asNullableString(
        providerMap?['banner_picture_url'] ?? json['banner_picture_url'],
      ),
      weeklySchedule: _extractScheduleList(
        providerMap?['provider_schedules'] ?? json['weekly_schedule'],
      ),
      updatedAt: _parseDate(json['updated_at']),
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
      'phone': phone,
      'country': country,
      'state_province': stateProvince,
      'street_address': streetAddress,
      'birth_date': birthDate?.toIso8601String(),
      'is_email_verified': isEmailVerified,
      'has_adult_consent': hasAdultConsent,
      'has_accepted_terms': hasAcceptedTerms,
      'terms_accepted_at': termsAcceptedAt?.toIso8601String(),
      'privacy_accepted_at': privacyAcceptedAt?.toIso8601String(),
      'has_seen_welcome': hasSeenWelcome,
      'onboarding_completed_at': onboardingCompletedAt?.toIso8601String(),
      'completed_tutorials': completedTutorials,
      'profile_picture_url': profilePictureUrl,
      'updated_at': updatedAt?.toIso8601String(),
      'buyer_profiles': {'is_onboarded': isBuyerOnboarded},
      'provider_profiles': {
        'is_onboarded': isProviderOnboarded,
        'commercial_name': commercialName,
        'specialty': specialty,
        'sales_type': salesType,
        'business_description': businessDescription,
        'banner_picture_url': bannerPictureUrl,
        'provider_schedules':
            weeklySchedule.map((slot) => slot.toJson()).toList(),
      },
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

  static List<String> _parseStringList(dynamic value) {
    if (value is Iterable) {
      return value
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList()
        ..sort();
    }
    return const <String>[];
  }

  static Map<String, dynamic>? _extractEmbeddedMap(dynamic embedded) {
    if (embedded is Map<String, dynamic>) return embedded;
    if (embedded is Map) return Map<String, dynamic>.from(embedded);
    if (embedded is List && embedded.isNotEmpty) {
      final first = embedded.first;
      if (first is Map<String, dynamic>) return first;
      if (first is Map) return Map<String, dynamic>.from(first);
    }
    return null;
  }

  static List<UserScheduleSlot> _extractScheduleList(dynamic raw) {
    if (raw is Iterable) {
      final list = <UserScheduleSlot>[];
      for (final item in raw) {
        if (item is Map<String, dynamic>) {
          list.add(UserScheduleSlot.fromJson(item));
        } else if (item is Map) {
          list.add(UserScheduleSlot.fromJson(Map<String, dynamic>.from(item)));
        }
      }
      list.sort((a, b) => a.dayOfWeek.compareTo(b.dayOfWeek));
      return list;
    }
    return const <UserScheduleSlot>[];
  }

  static bool _extractOnboarded(dynamic embedded) {
    final map = _extractEmbeddedMap(embedded);
    if (map == null) return false;
    return _asBool(map['is_onboarded']);
  }
}
