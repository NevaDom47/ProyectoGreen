import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/auth_user_profile.dart';

/// Contrato abstracto del repositorio de autenticación (Supabase + Google).
abstract class IAuthRepository {
  Future<void> initialize();
  bool get isInitialized;
  String? get currentAuthUserId;
  Stream<AuthUserProfile?> get onSignedInProfile;
  Stream<bool> get onPasswordRecovery;
  Future<GoogleAuthResult> signInWithGoogle();
  Future<EmailSignUpResult> signUpWithEmail({
    required String email,
    required String password,
  });
  Future<AuthUserProfile> verifySignupEmailOtp({
    required String email,
    required String token,
  });
  Future<void> resendSignupConfirmation({required String email});
  Future<UsernameRegistrationResult> registerWithUsername({
    required String username,
    required String password,
  });
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  });
  Future<AuthUserProfile> signInWithUsername({
    required String username,
    required String password,
  });
  Future<void> sendPasswordRecoveryEmail({required String email});
  Future<void> verifyPasswordRecoveryOtp({
    required String email,
    required String token,
  });
  Future<void> updateRecoveredPassword({required String newPassword});
  Future<UsernameRecoveryResult> resetPasswordWithUsername({
    required String username,
    required String recoveryCode,
    required String newPassword,
  });
  Future<AuthUserProfile?> fetchCurrentUserProfile({bool refreshAuthUser = false});
  Future<DateTime?> fetchProfileUpdatedAt();
  Future<void> requestEmailChange({required String newEmail});
  Future<EmailChangeVerificationResult> verifyEmailChangeOtp({
    required String newEmail,
    required String token,
  });
  Future<void> resendEmailChange({required String newEmail});
  Future<EmailChangeVerificationResult> confirmEmailChangeFromLink({
    required String expectedNewEmail,
  });
  Future<void> persistLegalConsent({required DateTime acceptedAt});
  Future<DateTime?> persistWelcomeSeen();
  Future<DateTime?> persistAgeVerification({
    required DateTime birthDate,
    required bool hasAdultConsent,
  });
  Future<DateTime?> persistSelectedRole({required String role});
  Future<AuthUserProfile?> completeBuyerOnboarding({
    required String fullName,
    required String phone,
    required String country,
    required String stateProvince,
    String streetAddress = '',
    String? profilePictureUrl,
    DateTime? birthDate,
    bool? hasAdultConsent,
  });
  Future<AuthUserProfile?> completeProviderOnboarding({
    required String commercialName,
    required String phone,
    required String specialty,
    required String salesType,
    required String businessDescription,
    required String country,
    required String stateProvince,
    required String streetAddress,
    List<UserScheduleSlot> weeklySchedule = const <UserScheduleSlot>[],
    String? profilePictureUrl,
    String? bannerPictureUrl,
    DateTime? birthDate,
    bool? hasAdultConsent,
  });
  Future<DateTime?> markTutorialsSeen(List<String> tutorialKeys);
  Future<String?> uploadProfileImage({
    required String localFilePath,
    required String kind,
  });
  Future<void> persistAccountProfile({String? fullName, String? phone});
  Future<void> deleteAccount();
  Future<void> signOut();
}

/// Implementación oficial conectada a Supabase Auth y Google Sign-In.
class SupabaseAuthRepository implements IAuthRepository {
  static const List<String> _googleScopes = <String>['email', 'profile'];
  static const String _profileSelectColumns =
      'id,public_code,role,auth_provider,google_sub,full_name,email,username,'
      'phone,country,state_province,street_address,birth_date,'
      'is_email_verified,has_adult_consent,has_accepted_terms,'
      'terms_accepted_at,privacy_accepted_at,has_seen_welcome,'
      'onboarding_completed_at,completed_tutorials,profile_picture_url,'
      'updated_at,buyer_profiles(is_onboarded),'
      'provider_profiles(commercial_name,specialty,sales_type,'
      'business_description,banner_picture_url,is_onboarded,'
      'provider_schedules(day_of_week,day_name,is_active,open_time,close_time))';

  final StreamController<AuthUserProfile?> _signedInController =
      StreamController<AuthUserProfile?>.broadcast();
  final StreamController<bool> _passwordRecoveryController =
      StreamController<bool>.broadcast();

  StreamSubscription<AuthState>? _authStateSub;
  bool _isInitialized = false;
  Future<void>? _initFuture;
  bool _googleSignInInitialized = false;
  Future<void>? _googleInitFuture;

  @override
  bool get isInitialized => _isInitialized;

  @override
  String? get currentAuthUserId =>
      _isInitialized ? Supabase.instance.client.auth.currentUser?.id : null;

  @override
  Stream<AuthUserProfile?> get onSignedInProfile => _signedInController.stream;

  @override
  Stream<bool> get onPasswordRecovery => _passwordRecoveryController.stream;

  bool get _isNativeMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<void> initialize() {
    if (_isInitialized) return Future<void>.value();
    return _initFuture ??= _doInitialize();
  }

  Future<void> _doInitialize() async {
    if (!SupabaseConfig.isConfigured) {
      throw const AppAuthException(
        AppAuthErrorCode.notConfigured,
        'Supabase no está configurado. Verifica SUPABASE_URL y SUPABASE_PUBLISHABLE_KEY.',
      );
    }

    try {
      await Supabase.initialize(
        url: SupabaseConfig.supabaseUrl,
        publishableKey: SupabaseConfig.supabasePublishableKey,
      );
      _isInitialized = true;

      _authStateSub ??= Supabase.instance.client.auth.onAuthStateChange.listen(
        (authState) async {
          if (authState.event == AuthChangeEvent.passwordRecovery &&
              authState.session != null) {
            if (!_passwordRecoveryController.isClosed) {
              _passwordRecoveryController.add(true);
            }
          } else if (authState.event == AuthChangeEvent.signedIn &&
              authState.session != null) {
            final profile = await fetchCurrentUserProfile();
            if (!_signedInController.isClosed) {
              _signedInController.add(profile);
            }
          } else if (authState.event == AuthChangeEvent.signedOut) {
            if (!_signedInController.isClosed) {
              _signedInController.add(null);
            }
          }
        },
        onError: (_) {
          // Los errores en el stream OAuth se gestionan en el flujo activo.
        },
      );
    } catch (e) {
      _initFuture = null;
      if (e is AppAuthException) rethrow;
      throw AppAuthException(
        AppAuthErrorCode.unknown,
        'No se pudo inicializar la conexión con Supabase.',
        cause: e,
      );
    }
  }

  Future<void> _ensureGoogleSignInInitialized() {
    if (_googleSignInInitialized) return Future<void>.value();
    return _googleInitFuture ??= _doInitGoogleSignIn();
  }

  Future<void> _doInitGoogleSignIn() async {
    final webClientId = SupabaseConfig.googleWebClientId.trim();
    final iosClientId = SupabaseConfig.googleIosClientId.trim();
    try {
      await GoogleSignIn.instance.initialize(
        clientId: iosClientId.isNotEmpty ? iosClientId : null,
        serverClientId: webClientId.isNotEmpty ? webClientId : null,
      );
      _googleSignInInitialized = true;
    } catch (e) {
      _googleInitFuture = null;
      rethrow;
    }
  }

  @override
  Future<GoogleAuthResult> signInWithGoogle() async {
    await initialize();

    if (_isNativeMobile && SupabaseConfig.hasGoogleWebClientId) {
      return _signInWithNativeGoogle();
    }
    return _signInWithSupabaseOAuth();
  }

  Future<GoogleAuthResult> _signInWithNativeGoogle() async {
    try {
      await _ensureGoogleSignInInitialized();

      final googleAccount = await GoogleSignIn.instance.authenticate(
        scopeHint: _googleScopes,
      );
      final idToken = googleAccount.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AppAuthException(
          AppAuthErrorCode.missingToken,
          'Google no devolvió un ID Token válido. Verifica el Web Client ID (serverClientId).',
        );
      }

      String? accessToken;
      try {
        final authorization =
            await googleAccount.authorizationClient.authorizationForScopes(
              _googleScopes,
            ) ??
            await googleAccount.authorizationClient.authorizeScopes(
              _googleScopes,
            );
        accessToken = authorization.accessToken;
      } catch (_) {
        // El accessToken es opcional para signInWithIdToken cuando idToken es válido.
      }

      final response = await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );

      final user = response.user ?? Supabase.instance.client.auth.currentUser;
      if (user == null) {
        throw const AppAuthException(
          AppAuthErrorCode.unknown,
          'Supabase no devolvió una sesión válida para esta cuenta de Google.',
        );
      }

      final profile =
          await fetchCurrentUserProfile() ?? _fallbackProfileFromAuthUser(user);
      return GoogleAuthResult.authenticated(profile);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return const GoogleAuthResult.cancelled();
      }
      throw _mapGoogleException(e);
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  Future<GoogleAuthResult> _signInWithSupabaseOAuth() async {
    try {
      final redirectTo = kIsWeb
          ? '${Uri.base.origin}/'
          : SupabaseConfig.oauthRedirectUrl;
      final launched = await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: redirectTo,
        authScreenLaunchMode:
            kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      );
      if (!launched) {
        throw const AppAuthException(
          AppAuthErrorCode.unknown,
          'No se pudo abrir la ventana de inicio de sesión con Google.',
        );
      }
      return const GoogleAuthResult.oauthBrowserLaunched();
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<EmailSignUpResult> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    await initialize();
    final cleanEmail = email.trim();
    try {
      final response = await Supabase.instance.client.auth.signUp(
        email: cleanEmail,
        password: password,
        emailRedirectTo: SupabaseConfig.oauthRedirectUrl,
        data: <String, dynamic>{
          'auth_provider': 'email',
          'full_name': cleanEmail.split('@').first,
        },
      );

      final user = response.user;
      if (user == null) {
        throw const AppAuthException(
          AppAuthErrorCode.unknown,
          'No se pudo crear la cuenta en Supabase.',
        );
      }

      // Supabase devuelve identities vacío sin error cuando el correo ya está
      // registrado y confirmado (protección anti-enumeración).
      if (response.session == null &&
          (user.identities == null || user.identities!.isEmpty)) {
        throw const AppAuthException(
          AppAuthErrorCode.emailAlreadyRegistered,
          'Este correo electrónico ya está registrado. Inicia sesión o recupera tu contraseña.',
        );
      }

      if (response.session != null) {
        final profile =
            await fetchCurrentUserProfile() ?? _fallbackProfileFromAuthUser(user);
        return EmailSignUpResult(
          email: cleanEmail,
          requiresEmailVerification: user.emailConfirmedAt == null,
          profile: profile,
        );
      }

      return EmailSignUpResult(
        email: cleanEmail,
        requiresEmailVerification: true,
      );
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<AuthUserProfile> verifySignupEmailOtp({
    required String email,
    required String token,
  }) async {
    await initialize();
    final cleanEmail = email.trim();
    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        email: cleanEmail,
        token: token.trim(),
        type: OtpType.signup,
      );
      final user = response.user ?? Supabase.instance.client.auth.currentUser;
      if (user == null || response.session == null) {
        throw const AppAuthException(
          AppAuthErrorCode.invalidOtp,
          'El código de verificación es incorrecto o ha expirado.',
        );
      }
      final profile =
          await fetchCurrentUserProfile() ?? _fallbackProfileFromAuthUser(user);
      return profile.copyWith(isEmailVerified: true);
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<void> resendSignupConfirmation({required String email}) async {
    await initialize();
    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: email.trim(),
        emailRedirectTo: SupabaseConfig.oauthRedirectUrl,
      );
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<UsernameRegistrationResult> registerWithUsername({
    required String username,
    required String password,
  }) async {
    await initialize();
    final cleanUsername = username.trim();
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'auth-username-register',
        body: <String, dynamic>{
          'username': cleanUsername,
          'password': password,
        },
      );
      final data = _asStringMap(res.data);
      final recoveryCode = (data['recoveryCode'] ?? '').toString().trim();
      final sessionMap = _asStringMap(data['session']);
      final accessToken = (sessionMap['access_token'] ?? '').toString();
      final refreshToken = (sessionMap['refresh_token'] ?? '').toString();

      if (recoveryCode.isEmpty || refreshToken.isEmpty) {
        throw const AppAuthException(
          AppAuthErrorCode.unknown,
          'Respuesta incompleta del servidor al registrar el usuario.',
        );
      }

      await Supabase.instance.client.auth.setSession(
        refreshToken,
        accessToken: accessToken.isNotEmpty ? accessToken : null,
      );

      final authUser = Supabase.instance.client.auth.currentUser;
      final profile = await fetchCurrentUserProfile() ??
          (authUser != null
              ? _fallbackProfileFromAuthUser(authUser)
              : AuthUserProfile(
                  id: (data['userId'] ?? '').toString(),
                  authProvider: 'username',
                  username: cleanUsername,
                  fullName: cleanUsername,
                ));

      return UsernameRegistrationResult(
        profile: profile.copyWith(
          authProvider: 'username',
          username: cleanUsername,
          fullName: profile.fullName ?? cleanUsername,
          isEmailVerified: false,
        ),
        recoveryCode: recoveryCode,
      );
    } on FunctionException catch (e) {
      throw _mapFunctionException(e);
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    await initialize();
    try {
      final response = await Supabase.instance.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = response.user ?? Supabase.instance.client.auth.currentUser;
      if (user == null || response.session == null) {
        throw const AppAuthException(
          AppAuthErrorCode.invalidCredentials,
          'Correo electrónico o contraseña incorrectos.',
        );
      }
      return await fetchCurrentUserProfile() ??
          _fallbackProfileFromAuthUser(user);
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<AuthUserProfile> signInWithUsername({
    required String username,
    required String password,
  }) async {
    await initialize();
    final cleanUsername = username.trim();
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'auth-username-login',
        body: <String, dynamic>{
          'username': cleanUsername,
          'password': password,
        },
      );
      final data = _asStringMap(res.data);
      final sessionMap = _asStringMap(data['session']);
      final accessToken = (sessionMap['access_token'] ?? '').toString();
      final refreshToken = (sessionMap['refresh_token'] ?? '').toString();

      if (refreshToken.isEmpty) {
        throw const AppAuthException(
          AppAuthErrorCode.invalidCredentials,
          'Usuario o contraseña incorrectos.',
        );
      }

      await Supabase.instance.client.auth.setSession(
        refreshToken,
        accessToken: accessToken.isNotEmpty ? accessToken : null,
      );

      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        throw const AppAuthException(
          AppAuthErrorCode.unknown,
          'No se pudo inicializar la sesión del usuario.',
        );
      }

      return await fetchCurrentUserProfile() ??
          _fallbackProfileFromAuthUser(user);
    } on FunctionException catch (e) {
      throw _mapFunctionException(e);
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<void> sendPasswordRecoveryEmail({required String email}) async {
    await initialize();
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: SupabaseConfig.oauthRedirectUrl,
      );
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<void> verifyPasswordRecoveryOtp({
    required String email,
    required String token,
  }) async {
    await initialize();
    try {
      final response = await Supabase.instance.client.auth.verifyOTP(
        email: email.trim(),
        token: token.trim(),
        type: OtpType.recovery,
      );
      if (response.session == null) {
        throw const AppAuthException(
          AppAuthErrorCode.invalidOtp,
          'El código de recuperación es incorrecto o ha expirado.',
        );
      }
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<void> updateRecoveredPassword({required String newPassword}) async {
    await initialize();
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: newPassword),
      );
      await Supabase.instance.client.auth.signOut();
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<UsernameRecoveryResult> resetPasswordWithUsername({
    required String username,
    required String recoveryCode,
    required String newPassword,
  }) async {
    await initialize();
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'auth-username-recovery',
        body: <String, dynamic>{
          'username': username.trim(),
          'recoveryCode': recoveryCode.trim(),
          'newPassword': newPassword,
        },
      );
      final data = _asStringMap(res.data);
      final newRecoveryCode = (data['newRecoveryCode'] ?? '').toString().trim();
      return UsernameRecoveryResult(newRecoveryCode: newRecoveryCode);
    } on FunctionException catch (e) {
      throw _mapFunctionException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<AuthUserProfile?> fetchCurrentUserProfile({
    bool refreshAuthUser = false,
  }) async {
    if (!_isInitialized) return null;
    final client = Supabase.instance.client;
    if (refreshAuthUser && client.auth.currentSession != null) {
      try {
        await client.auth.getUser();
      } catch (_) {
        // Ignorar fallos de red al refrescar estado de verificación.
      }
    }
    final authUser = client.auth.currentUser;
    if (authUser == null) return null;

    try {
      final data = await client
          .from('users')
          .select(_profileSelectColumns)
          .eq('id', authUser.id)
          .maybeSingle();

      if (data != null) {
        return AuthUserProfile.fromJson(Map<String, dynamic>.from(data));
      }

      final fallback = _fallbackProfileFromAuthUser(authUser);
      await client.from('users').upsert({
        'id': fallback.id,
        'auth_provider': fallback.authProvider,
        'google_sub': fallback.googleSub,
        'full_name': fallback.fullName,
        'email': fallback.email,
        'username': fallback.username,
        'is_email_verified': fallback.isEmailVerified,
        'profile_picture_url': fallback.profilePictureUrl,
      });
      return fallback;
    } catch (_) {
      return _fallbackProfileFromAuthUser(authUser);
    }
  }

  @override
  Future<void> persistLegalConsent({required DateTime acceptedAt}) async {
    if (!_isInitialized) return;
    final client = Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null) return;

    final iso = acceptedAt.toUtc().toIso8601String();
    await client.from('users').update({
      'has_accepted_terms': true,
      'terms_accepted_at': iso,
      'privacy_accepted_at': iso,
    }).eq('id', authUser.id);
  }

  @override
  Future<DateTime?> fetchProfileUpdatedAt() async {
    if (!_isInitialized) return null;
    final client = Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null) return null;

    final row = await client
        .from('users')
        .select('updated_at')
        .eq('id', authUser.id)
        .maybeSingle();
    if (row == null || row['updated_at'] == null) return null;
    return DateTime.tryParse(row['updated_at'].toString());
  }

  @override
  Future<DateTime?> persistWelcomeSeen() async {
    if (!_isInitialized) return null;
    final client = Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null) return null;

    final row = await client
        .from('users')
        .update({'has_seen_welcome': true})
        .eq('id', authUser.id)
        .select('updated_at')
        .maybeSingle();
    return row?['updated_at'] != null
        ? DateTime.tryParse(row!['updated_at'].toString())
        : null;
  }

  @override
  Future<DateTime?> persistAgeVerification({
    required DateTime birthDate,
    required bool hasAdultConsent,
  }) async {
    if (!_isInitialized) return null;
    final client = Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null) return null;

    final isoDate =
        '${birthDate.year.toString().padLeft(4, '0')}-'
        '${birthDate.month.toString().padLeft(2, '0')}-'
        '${birthDate.day.toString().padLeft(2, '0')}';

    final row = await client
        .from('users')
        .update({
          'birth_date': isoDate,
          'has_adult_consent': hasAdultConsent,
          'has_seen_welcome': true,
        })
        .eq('id', authUser.id)
        .select('updated_at')
        .maybeSingle();
    return row?['updated_at'] != null
        ? DateTime.tryParse(row!['updated_at'].toString())
        : null;
  }

  @override
  Future<DateTime?> persistSelectedRole({required String role}) async {
    if (!_isInitialized) return null;
    final client = Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null) return null;

    final row = await client
        .from('users')
        .update({
          'role': role,
          'has_seen_welcome': true,
        })
        .eq('id', authUser.id)
        .select('updated_at')
        .maybeSingle();

    if (role == 'comprador') {
      await client.from('buyer_profiles').upsert({'user_id': authUser.id});
    } else if (role == 'proveedor') {
      await client.from('provider_profiles').upsert({'user_id': authUser.id});
    }

    return row?['updated_at'] != null
        ? DateTime.tryParse(row!['updated_at'].toString())
        : null;
  }

  @override
  Future<AuthUserProfile?> completeBuyerOnboarding({
    required String fullName,
    required String phone,
    required String country,
    required String stateProvince,
    String streetAddress = '',
    String? profilePictureUrl,
    DateTime? birthDate,
    bool? hasAdultConsent,
  }) async {
    if (!_isInitialized) return null;
    final client = Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null) return null;

    final isoDate = birthDate != null
        ? '${birthDate.year.toString().padLeft(4, '0')}-'
            '${birthDate.month.toString().padLeft(2, '0')}-'
            '${birthDate.day.toString().padLeft(2, '0')}'
        : null;

    final rpcResult = await client.rpc(
      'complete_buyer_onboarding',
      params: <String, dynamic>{
        'p_full_name': fullName.trim(),
        'p_phone': phone.trim(),
        'p_country': country.trim(),
        'p_state_province': stateProvince.trim(),
        'p_street_address': streetAddress.trim(),
        'p_profile_picture_url': profilePictureUrl?.trim(),
        'p_birth_date': isoDate,
        'p_has_adult_consent': hasAdultConsent,
      },
    );

    final row = rpcResult is List && rpcResult.isNotEmpty
        ? _asStringMap(rpcResult.first)
        : _asStringMap(rpcResult);

    final assignedCode = row['public_code']?.toString();
    final updatedAt = row['updated_at'] != null
        ? DateTime.tryParse(row['updated_at'].toString())
        : DateTime.now().toUtc();

    final existing = await fetchCurrentUserProfile();
    if (existing != null) {
      return existing.copyWith(
        publicCode: assignedCode ?? existing.publicCode,
        updatedAt: updatedAt,
      );
    }

    return AuthUserProfile(
      id: authUser.id,
      publicCode: assignedCode,
      role: 'comprador',
      fullName: fullName.trim(),
      phone: phone.trim(),
      country: country.trim(),
      stateProvince: stateProvince.trim(),
      streetAddress: streetAddress.trim(),
      birthDate: birthDate,
      hasAdultConsent: hasAdultConsent ?? false,
      hasAcceptedTerms: true,
      hasSeenWelcome: true,
      profilePictureUrl: profilePictureUrl?.trim(),
      isBuyerOnboarded: true,
      onboardingCompletedAt: updatedAt,
      updatedAt: updatedAt,
    );
  }

  @override
  Future<AuthUserProfile?> completeProviderOnboarding({
    required String commercialName,
    required String phone,
    required String specialty,
    required String salesType,
    required String businessDescription,
    required String country,
    required String stateProvince,
    required String streetAddress,
    List<UserScheduleSlot> weeklySchedule = const <UserScheduleSlot>[],
    String? profilePictureUrl,
    String? bannerPictureUrl,
    DateTime? birthDate,
    bool? hasAdultConsent,
  }) async {
    if (!_isInitialized) return null;
    final client = Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null) return null;

    final isoDate = birthDate != null
        ? '${birthDate.year.toString().padLeft(4, '0')}-'
            '${birthDate.month.toString().padLeft(2, '0')}-'
            '${birthDate.day.toString().padLeft(2, '0')}'
        : null;

    final rpcResult = await client.rpc(
      'complete_provider_onboarding',
      params: <String, dynamic>{
        'p_commercial_name': commercialName.trim(),
        'p_phone': phone.trim(),
        'p_specialty': specialty.trim(),
        'p_sales_type': salesType.trim(),
        'p_business_description': businessDescription.trim(),
        'p_country': country.trim(),
        'p_state_province': stateProvince.trim(),
        'p_street_address': streetAddress.trim(),
        'p_weekly_schedule':
            weeklySchedule.map((slot) => slot.toJson()).toList(),
        'p_profile_picture_url': profilePictureUrl?.trim(),
        'p_banner_picture_url': bannerPictureUrl?.trim(),
        'p_birth_date': isoDate,
        'p_has_adult_consent': hasAdultConsent,
      },
    );

    final row = rpcResult is List && rpcResult.isNotEmpty
        ? _asStringMap(rpcResult.first)
        : _asStringMap(rpcResult);

    final assignedCode = row['public_code']?.toString();
    final updatedAt = row['updated_at'] != null
        ? DateTime.tryParse(row['updated_at'].toString())
        : DateTime.now().toUtc();

    final existing = await fetchCurrentUserProfile();
    if (existing != null) {
      return existing.copyWith(
        publicCode: assignedCode ?? existing.publicCode,
        updatedAt: updatedAt,
      );
    }

    return AuthUserProfile(
      id: authUser.id,
      publicCode: assignedCode,
      role: 'proveedor',
      fullName: commercialName.trim(),
      commercialName: commercialName.trim(),
      phone: phone.trim(),
      specialty: specialty.trim(),
      salesType: salesType.trim(),
      businessDescription: businessDescription.trim(),
      country: country.trim(),
      stateProvince: stateProvince.trim(),
      streetAddress: streetAddress.trim(),
      birthDate: birthDate,
      hasAdultConsent: hasAdultConsent ?? false,
      hasAcceptedTerms: true,
      hasSeenWelcome: true,
      profilePictureUrl: profilePictureUrl?.trim(),
      bannerPictureUrl: bannerPictureUrl?.trim(),
      weeklySchedule: weeklySchedule,
      isProviderOnboarded: true,
      onboardingCompletedAt: updatedAt,
      updatedAt: updatedAt,
    );
  }

  @override
  Future<DateTime?> markTutorialsSeen(List<String> tutorialKeys) async {
    if (!_isInitialized || tutorialKeys.isEmpty) return null;
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return null;

    final result = await client.rpc(
      'mark_tutorials_seen_batch',
      params: <String, dynamic>{
        'p_tutorial_keys': tutorialKeys,
      },
    );
    if (result == null) return null;
    return DateTime.tryParse(result.toString());
  }

  @override
  Future<String?> uploadProfileImage({
    required String localFilePath,
    required String kind,
  }) async {
    if (!_isInitialized || kIsWeb) return null;
    final client = Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null) return null;

    final file = File(localFilePath);
    if (!await file.exists()) return null;

    var bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded != null) {
      final maxSide = kind == 'banner' ? 1280 : 720;
      final resized = (decoded.width > maxSide || decoded.height > maxSide)
          ? img.copyResize(
              decoded,
              width: decoded.width >= decoded.height ? maxSide : null,
              height: decoded.height > decoded.width ? maxSide : null,
            )
          : decoded;
      bytes = img.encodeJpg(resized, quality: 82);
    }

    final objectPath = '${authUser.id}/$kind.jpg';
    await client.storage.from('user-media').uploadBinary(
          objectPath,
          bytes,
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );

    final publicUrl = client.storage.from('user-media').getPublicUrl(objectPath);
    final ts = DateTime.now().millisecondsSinceEpoch;
    return '$publicUrl?v=$ts';
  }

  @override
  Future<void> persistAccountProfile({String? fullName, String? phone}) async {
    if (!_isInitialized) return;
    final client = Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null) return;

    final payload = <String, dynamic>{};
    if (fullName != null && fullName.trim().isNotEmpty) {
      payload['full_name'] = fullName.trim();
    }
    if (phone != null && phone.trim().isNotEmpty) {
      payload['phone'] = phone.trim();
    }
    if (payload.isEmpty) return;

    await client.from('users').update(payload).eq('id', authUser.id);
  }

  String get _emailRedirectUrl =>
      kIsWeb ? '${Uri.base.origin}/' : SupabaseConfig.oauthRedirectUrl;

  @override
  Future<void> requestEmailChange({required String newEmail}) async {
    await initialize();
    final cleanEmail = newEmail.trim().toLowerCase();
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null || client.auth.currentUser == null) {
      throw const AppAuthException(
        AppAuthErrorCode.invalidCredentials,
        'Debes iniciar sesión para cambiar tu correo electrónico.',
      );
    }

    try {
      await client.auth.updateUser(
        UserAttributes(email: cleanEmail),
        emailRedirectTo: _emailRedirectUrl,
      );
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<EmailChangeVerificationResult> verifyEmailChangeOtp({
    required String newEmail,
    required String token,
  }) async {
    await initialize();
    final cleanEmail = newEmail.trim().toLowerCase();
    final cleanToken = token.replaceAll(RegExp(r'\s+'), '');
    final client = Supabase.instance.client;

    if (client.auth.currentSession == null || client.auth.currentUser == null) {
      throw const AppAuthException(
        AppAuthErrorCode.invalidCredentials,
        'La sesión expiró. Inicia sesión nuevamente para verificar tu correo.',
      );
    }

    try {
      final response = await client.auth.verifyOTP(
        email: cleanEmail,
        token: cleanToken,
        type: OtpType.emailChange,
      );

      final user = response.user ?? (await client.auth.getUser()).user;
      if (user == null) {
        throw const AppAuthException(
          AppAuthErrorCode.invalidOtp,
          'No se pudo validar el código ingresado.',
        );
      }

      return _finalizeVerifiedEmailChangeIfReady(
        client: client,
        serverUser: user,
        targetEmailLower: cleanEmail,
        fromOtpVerification: true,
      );
    } on FunctionException catch (e) {
      throw _mapFunctionException(e);
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<void> resendEmailChange({required String newEmail}) async {
    await initialize();
    final cleanEmail = newEmail.trim().toLowerCase();
    final client = Supabase.instance.client;

    if (client.auth.currentSession == null || client.auth.currentUser == null) {
      throw const AppAuthException(
        AppAuthErrorCode.invalidCredentials,
        'Debes iniciar sesión para reenviar la verificación.',
      );
    }

    try {
      await client.auth.resend(
        email: cleanEmail,
        type: OtpType.emailChange,
        emailRedirectTo: _emailRedirectUrl,
      );
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  @override
  Future<EmailChangeVerificationResult> confirmEmailChangeFromLink({
    required String expectedNewEmail,
  }) async {
    await initialize();
    final targetLower = expectedNewEmail.trim().toLowerCase();
    final client = Supabase.instance.client;

    if (client.auth.currentSession == null) {
      throw const AppAuthException(
        AppAuthErrorCode.invalidCredentials,
        'La sesión expiró. Inicia sesión nuevamente para validar el cambio.',
      );
    }

    try {
      final userRes = await client.auth.getUser();
      final serverUser = userRes.user;
      if (serverUser == null) {
        return const EmailChangeVerificationResult(
          status: EmailChangeVerificationStatus.pendingVerification,
        );
      }

      return _finalizeVerifiedEmailChangeIfReady(
        client: client,
        serverUser: serverUser,
        targetEmailLower: targetLower,
        fromOtpVerification: false,
      );
    } on FunctionException catch (e) {
      throw _mapFunctionException(e);
    } on AuthException catch (e) {
      throw _mapSupabaseAuthException(e);
    } on AppAuthException {
      rethrow;
    } catch (e) {
      throw _mapGenericException(e);
    }
  }

  Future<EmailChangeVerificationResult> _finalizeVerifiedEmailChangeIfReady({
    required SupabaseClient client,
    required User serverUser,
    required String targetEmailLower,
    required bool fromOtpVerification,
  }) async {
    final currentEmailLower = (serverUser.email ?? '').trim().toLowerCase();
    final pendingNewEmailLower =
        (serverUser.newEmail ?? '').trim().toLowerCase();

    if (currentEmailLower == targetEmailLower) {
      try {
        await client.auth.refreshSession();
      } catch (_) {
        // Mantener sesión actual si el token ya está vigente.
      }
      final profile =
          await fetchCurrentUserProfile(refreshAuthUser: true) ??
              _fallbackProfileFromAuthUser(serverUser);
      return EmailChangeVerificationResult(
        status: EmailChangeVerificationStatus.confirmed,
        profile: profile,
      );
    }

    // Cuentas registradas con nombre de usuario mantienen un correo sintético
    // (.local) hasta verificar su primer correo real; en ese caso promovemos el
    // correo vía Edge Function una vez confirmada la verificación del nuevo correo.
    if (currentEmailLower.endsWith('@username.elmercadito.local') &&
        pendingNewEmailLower == targetEmailLower) {
      try {
        await client.functions.invoke(
          'auth-associate-email',
          body: <String, dynamic>{'newEmail': targetEmailLower},
        );
      } on FunctionException catch (e) {
        final details = _asStringMap(e.details);
        if ((details['error'] ?? '').toString() == 'pending_verification') {
          return const EmailChangeVerificationResult(
            status: EmailChangeVerificationStatus.pendingVerification,
          );
        }
        rethrow;
      }

      try {
        await client.auth.refreshSession();
      } catch (_) {
        // Continuar con lectura fresca del servidor.
      }
      final profile =
          await fetchCurrentUserProfile(refreshAuthUser: true) ??
              _fallbackProfileFromAuthUser(
                (await client.auth.getUser()).user ?? serverUser,
              );
      return EmailChangeVerificationResult(
        status: EmailChangeVerificationStatus.confirmed,
        profile: profile,
      );
    }

    if (fromOtpVerification && pendingNewEmailLower == targetEmailLower) {
      return EmailChangeVerificationResult(
        status: EmailChangeVerificationStatus.pendingPreviousEmailConfirmation,
        pendingPreviousEmail: serverUser.email,
      );
    }

    return const EmailChangeVerificationResult(
      status: EmailChangeVerificationStatus.pendingVerification,
    );
  }

  @override
  Future<void> deleteAccount() async {
    await initialize();
    final client = Supabase.instance.client;
    if (client.auth.currentSession != null) {
      try {
        await client.auth.getSession();
        await client.functions.invoke('auth-delete-account');
      } on FunctionException catch (e) {
        throw _mapFunctionException(e);
      } on AuthException catch (e) {
        throw _mapSupabaseAuthException(e);
      } on AppAuthException {
        rethrow;
      } catch (e) {
        throw _mapGenericException(e);
      }
    }
    await signOut();
  }

  @override
  Future<void> signOut() async {
    if (_googleSignInInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Ignorar errores al limpiar sesión local de Google Sign-In.
      }
    }
    if (_isInitialized) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {
        // Ignorar errores de red al cerrar sesión localmente.
      }
    }
  }

  AuthUserProfile _fallbackProfileFromAuthUser(User user) {
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final appMeta = user.appMetadata;
    final rawProvider = (appMeta['provider'] ?? 'email').toString().toLowerCase();
    final isSynthetic = meta['is_synthetic_email'] == true ||
        (user.email?.endsWith('@username.elmercadito.local') ?? false);
    final isGoogle = rawProvider == 'google';
    final isUsername = rawProvider == 'username' ||
        isSynthetic ||
        (meta['username'] != null && !isGoogle);

    return AuthUserProfile(
      id: user.id,
      authProvider: isGoogle
          ? 'google'
          : (isUsername ? 'username' : rawProvider),
      googleSub: isGoogle
          ? (meta['provider_id'] ?? meta['sub'])?.toString()
          : null,
      fullName: (meta['full_name'] ?? meta['name'] ?? meta['username'])?.toString(),
      email: isSynthetic ? null : user.email,
      username: meta['username']?.toString(),
      isEmailVerified: isSynthetic
          ? false
          : (user.emailConfirmedAt != null ||
              meta['email_verified'] == true ||
              isGoogle),
      profilePictureUrl: (meta['avatar_url'] ?? meta['picture'])?.toString(),
    );
  }

  AppAuthException _mapGoogleException(GoogleSignInException error) {
    final desc = error.description ?? '';
    switch (error.code) {
      case GoogleSignInExceptionCode.clientConfigurationError:
        return AppAuthException(
          AppAuthErrorCode.notConfigured,
          'Falta configurar el Web Client ID (GOOGLE_WEB_CLIENT_ID) o la huella SHA-1 en Google Cloud.',
          cause: error,
        );
      case GoogleSignInExceptionCode.providerConfigurationError:
        return AppAuthException(
          AppAuthErrorCode.providerDisabled,
          'Google Sign-In no está disponible o no está configurado correctamente en el dispositivo.',
          cause: error,
        );
      case GoogleSignInExceptionCode.canceled:
      case GoogleSignInExceptionCode.interrupted:
      case GoogleSignInExceptionCode.uiUnavailable:
      case GoogleSignInExceptionCode.userMismatch:
      case GoogleSignInExceptionCode.unknownError:
        if (desc.toLowerCase().contains('network')) {
          return AppAuthException(
            AppAuthErrorCode.networkError,
            'Sin conexión a internet para completar el acceso con Google.',
            cause: error,
          );
        }
        return AppAuthException(
          AppAuthErrorCode.unknown,
          desc.isNotEmpty
              ? 'No se pudo autenticar con Google: $desc'
              : 'No se pudo completar el inicio de sesión con Google.',
          cause: error,
        );
    }
  }

  Map<String, dynamic> _asStringMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return const <String, dynamic>{};
  }

  AppAuthException _mapFunctionException(FunctionException error) {
    if (error is FunctionsFetchException) {
      return AppAuthException(
        AppAuthErrorCode.networkError,
        'No se pudo conectar con Supabase. Verifica tu conexión a internet.',
        cause: error,
      );
    }

    final details = _asStringMap(error.details);
    final code = (details['error'] ?? '').toString();
    final message = (details['message'] ?? '').toString();

    switch (code) {
      case 'email_taken':
        return AppAuthException(
          AppAuthErrorCode.emailAlreadyRegistered,
          message.isNotEmpty
              ? message
              : 'Este correo electrónico ya está registrado en otra cuenta.',
          cause: error,
        );
      case 'username_taken':
        return AppAuthException(
          AppAuthErrorCode.usernameAlreadyRegistered,
          message.isNotEmpty
              ? message
              : 'Este nombre de usuario ya está registrado. Elige otro.',
          cause: error,
        );
      case 'invalid_credentials':
        return AppAuthException(
          AppAuthErrorCode.invalidCredentials,
          message.isNotEmpty ? message : 'Usuario o contraseña incorrectos.',
          cause: error,
        );
      case 'invalid_recovery_code':
        return AppAuthException(
          AppAuthErrorCode.invalidRecoveryCode,
          message.isNotEmpty
              ? message
              : 'El código de recuperación es incorrecto.',
          cause: error,
        );
      case 'locked':
        return AppAuthException(
          AppAuthErrorCode.recoveryLocked,
          message.isNotEmpty
              ? message
              : 'Demasiados intentos fallidos. Espera 15 minutos antes de reintentar.',
          cause: error,
        );
      case 'email_recovery_required':
        return AppAuthException(
          AppAuthErrorCode.emailRecoveryRequired,
          message.isNotEmpty
              ? message
              : 'Esta cuenta usa correo electrónico para recuperar la contraseña.',
          cause: error,
        );
      case 'invalid_password':
        return AppAuthException(
          AppAuthErrorCode.weakPassword,
          message.isNotEmpty
              ? message
              : 'La contraseña debe tener entre 8 y 72 caracteres.',
          cause: error,
        );
      default:
        return AppAuthException(
          AppAuthErrorCode.unknown,
          message.isNotEmpty
              ? message
              : 'Ocurrió un error al procesar la solicitud.',
          cause: error,
        );
    }
  }

  AppAuthException _mapSupabaseAuthException(AuthException error) {
    final msg = error.message.toLowerCase();
    final code = (error.code ?? '').toLowerCase();

    if (code == 'email_not_confirmed' || msg.contains('email not confirmed')) {
      return AppAuthException(
        AppAuthErrorCode.emailNotConfirmed,
        'Tu correo electrónico aún no está confirmado. Verifica tu bandeja o ingresa el código de 6 dígitos.',
        cause: error,
      );
    }
    if (code == 'invalid_credentials' ||
        msg.contains('invalid login credentials') ||
        msg.contains('invalid_credentials')) {
      return AppAuthException(
        AppAuthErrorCode.invalidCredentials,
        'Correo electrónico o contraseña incorrectos.',
        cause: error,
      );
    }
    if (code == 'user_already_exists' ||
        code == 'email_exists' ||
        msg.contains('user already registered') ||
        msg.contains('already been registered') ||
        msg.contains('already registered')) {
      return AppAuthException(
        AppAuthErrorCode.emailAlreadyRegistered,
        'Este correo electrónico ya está registrado en otra cuenta.',
        cause: error,
      );
    }
    if (code == 'same_email' || msg.contains('different from the current')) {
      return AppAuthException(
        AppAuthErrorCode.invalidCredentials,
        'Ingresa un correo electrónico distinto al actual.',
        cause: error,
      );
    }
    if (code == 'otp_expired' ||
        msg.contains('token has expired') ||
        msg.contains('otp') ||
        msg.contains('invalid token')) {
      return AppAuthException(
        AppAuthErrorCode.invalidOtp,
        'El código ingresado es incorrecto o ha expirado.',
        cause: error,
      );
    }
    if (code == 'over_email_send_rate_limit' ||
        code == 'over_request_rate_limit' ||
        error.statusCode == '429' ||
        msg.contains('rate limit') ||
        msg.contains('security purposes')) {
      return AppAuthException(
        AppAuthErrorCode.rateLimited,
        'Por seguridad debes esperar unos segundos antes de solicitar otro correo.',
        cause: error,
      );
    }
    if (code == 'weak_password' || msg.contains('password should be at least')) {
      return AppAuthException(
        AppAuthErrorCode.weakPassword,
        'La contraseña debe ser más segura (mínimo 8 caracteres).',
        cause: error,
      );
    }
    if (msg.contains('provider is not enabled') ||
        msg.contains('unsupported provider')) {
      return AppAuthException(
        AppAuthErrorCode.providerDisabled,
        'El proveedor de autenticación no está habilitado en Supabase Dashboard.',
        cause: error,
      );
    }
    if (msg.contains('network') ||
        msg.contains('socket') ||
        msg.contains('timeout') ||
        msg.contains('failed host lookup')) {
      return AppAuthException(
        AppAuthErrorCode.networkError,
        'No se pudo conectar con Supabase. Verifica tu conexión a internet.',
        cause: error,
      );
    }
    return AppAuthException(
      AppAuthErrorCode.unknown,
      error.message.isNotEmpty
          ? error.message
          : 'Error al autenticar con Supabase.',
      cause: error,
    );
  }

  AppAuthException _mapGenericException(Object error) {
    final msg = error.toString().toLowerCase();
    if (msg.contains('socketexception') ||
        msg.contains('clientexception') ||
        msg.contains('network')) {
      return AppAuthException(
        AppAuthErrorCode.networkError,
        'Error de red al conectar con Supabase.',
        cause: error,
      );
    }
    return AppAuthException(
      AppAuthErrorCode.unknown,
      'Ocurrió un error inesperado al autenticar.',
      cause: error,
    );
  }
}
