import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:app_mercadito/config/supabase_config.dart';
import 'package:app_mercadito/models/auth_user_profile.dart';
import 'package:app_mercadito/repositories/auth_repository.dart';
import 'package:app_mercadito/screens/legal_consent_screen.dart';
import 'package:app_mercadito/screens/login_screen.dart';
import 'package:app_mercadito/screens/splash_screen.dart';
import 'package:app_mercadito/screens/welcome_screen.dart';
import 'package:app_mercadito/services/auth_service.dart';
import 'package:app_mercadito/services/user_session.dart';
import 'package:app_mercadito/theme/app_theme.dart';

class FakeAuthRepository implements IAuthRepository {
  FakeAuthRepository({
    this.signInHandler,
    this.currentProfile,
  });

  final Future<GoogleAuthResult> Function()? signInHandler;
  AuthUserProfile? currentProfile;

  final StreamController<AuthUserProfile?> _controller =
      StreamController<AuthUserProfile?>.broadcast();
  final StreamController<bool> _recoveryController =
      StreamController<bool>.broadcast();

  bool initialized = false;
  int persistConsentCalls = 0;
  int persistAccountProfileCalls = 0;
  int deleteAccountCalls = 0;
  int signOutCalls = 0;
  int emailSignUpCalls = 0;
  int verifySignupOtpCalls = 0;
  int resendSignupCalls = 0;
  int usernameRegisterCalls = 0;
  int emailSignInCalls = 0;
  int usernameSignInCalls = 0;
  int sendRecoveryEmailCalls = 0;
  int verifyRecoveryOtpCalls = 0;
  int updateRecoveredPasswordCalls = 0;
  int usernameRecoveryCalls = 0;
  DateTime? lastAcceptedAt;

  @override
  bool get isInitialized => initialized;
  @override
  String? get currentAuthUserId => currentProfile?.id;

  @override
  Stream<AuthUserProfile?> get onSignedInProfile => _controller.stream;

  @override
  Stream<bool> get onPasswordRecovery => _recoveryController.stream;

  void emitPasswordRecovery() => _recoveryController.add(true);

  @override
  Future<void> initialize() async {
    initialized = true;
  }

  @override
  Future<GoogleAuthResult> signInWithGoogle() async {
    if (signInHandler != null) {
      return signInHandler!();
    }
    if (currentProfile != null) {
      return GoogleAuthResult.authenticated(currentProfile!);
    }
    return const GoogleAuthResult.cancelled();
  }

  @override
  Future<EmailSignUpResult> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    emailSignUpCalls++;
    return EmailSignUpResult(
      email: email.trim(),
      requiresEmailVerification: true,
    );
  }

  @override
  Future<AuthUserProfile> verifySignupEmailOtp({
    required String email,
    required String token,
  }) async {
    verifySignupOtpCalls++;
    if (token != '123456') {
      throw const AppAuthException(
        AppAuthErrorCode.invalidOtp,
        'El código ingresado es incorrecto o ha expirado.',
      );
    }
    currentProfile = AuthUserProfile(
      id: 'uid-email-verified',
      authProvider: 'email',
      email: email,
      fullName: email.split('@').first,
      isEmailVerified: true,
    );
    return currentProfile!;
  }

  @override
  Future<void> resendSignupConfirmation({required String email}) async {
    resendSignupCalls++;
  }

  @override
  Future<UsernameRegistrationResult> registerWithUsername({
    required String username,
    required String password,
  }) async {
    usernameRegisterCalls++;
    currentProfile = AuthUserProfile(
      id: 'uid-username',
      authProvider: 'username',
      username: username,
      fullName: username,
      isEmailVerified: false,
    );
    return UsernameRegistrationResult(
      profile: currentProfile!,
      recoveryCode: 'MERC-ABCD-2345',
    );
  }

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    emailSignInCalls++;
    currentProfile = AuthUserProfile(
      id: 'uid-email-login',
      authProvider: 'email',
      email: email,
      fullName: email.split('@').first,
      isEmailVerified: true,
      hasAcceptedTerms: currentProfile?.hasAcceptedTerms ?? false,
      role: currentProfile?.role,
      isBuyerOnboarded: currentProfile?.isBuyerOnboarded ?? false,
    );
    return currentProfile!;
  }

  @override
  Future<AuthUserProfile> signInWithUsername({
    required String username,
    required String password,
  }) async {
    usernameSignInCalls++;
    currentProfile = AuthUserProfile(
      id: 'uid-username-login',
      authProvider: 'username',
      username: username,
      fullName: username,
      isEmailVerified: false,
      hasAcceptedTerms: currentProfile?.hasAcceptedTerms ?? false,
      role: currentProfile?.role,
      isBuyerOnboarded: currentProfile?.isBuyerOnboarded ?? false,
    );
    return currentProfile!;
  }

  @override
  Future<void> sendPasswordRecoveryEmail({required String email}) async {
    sendRecoveryEmailCalls++;
  }

  @override
  Future<void> verifyPasswordRecoveryOtp({
    required String email,
    required String token,
  }) async {
    verifyRecoveryOtpCalls++;
  }

  @override
  Future<void> updateRecoveredPassword({required String newPassword}) async {
    updateRecoveredPasswordCalls++;
  }

  @override
  Future<UsernameRecoveryResult> resetPasswordWithUsername({
    required String username,
    required String recoveryCode,
    required String newPassword,
  }) async {
    usernameRecoveryCalls++;
    return const UsernameRecoveryResult(newRecoveryCode: 'MERC-WXYZ-6789');
  }

  @override
  Future<AuthUserProfile?> fetchCurrentUserProfile({
    bool refreshAuthUser = false,
  }) async =>
      currentProfile;

  @override
  Future<void> requestEmailChange({required String newEmail}) async {}

  @override
  Future<EmailChangeVerificationResult> verifyEmailChangeOtp({
    required String newEmail,
    required String token,
  }) async =>
      const EmailChangeVerificationResult(
        status: EmailChangeVerificationStatus.pendingVerification,
      );

  @override
  Future<void> resendEmailChange({required String newEmail}) async {}

  @override
  Future<EmailChangeVerificationResult> confirmEmailChangeFromLink({
    required String expectedNewEmail,
  }) async =>
      const EmailChangeVerificationResult(
        status: EmailChangeVerificationStatus.pendingVerification,
      );

  @override
  Future<void> persistLegalConsent({required DateTime acceptedAt}) async {
    persistConsentCalls++;
    lastAcceptedAt = acceptedAt;
    if (currentProfile != null) {
      currentProfile = currentProfile!.copyWith(
        hasAcceptedTerms: true,
        termsAcceptedAt: acceptedAt,
        privacyAcceptedAt: acceptedAt,
      );
    }
  }

  @override
  Future<DateTime?> fetchProfileUpdatedAt() async => currentProfile?.updatedAt;

  @override
  Future<DateTime?> persistWelcomeSeen() async => null;

  @override
  Future<DateTime?> persistAgeVerification({
    required DateTime birthDate,
    required bool hasAdultConsent,
  }) async =>
      null;

  @override
  Future<DateTime?> persistSelectedRole({required String role}) async => null;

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
  }) async =>
      null;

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
  }) async =>
      null;

  @override
  Future<DateTime?> markTutorialsSeen(List<String> tutorialKeys) async => null;

  @override
  Future<String?> uploadProfileImage({
    required String localFilePath,
    required String kind,
  }) async =>
      null;

  @override
  Future<void> persistAccountProfile({String? fullName, String? phone}) async {
    persistAccountProfileCalls++;
  }

  @override
  Future<void> deleteAccount() async {
    deleteAccountCalls++;
    currentProfile = null;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    currentProfile = null;
  }

  Future<void> dispose() async {
    await _controller.close();
    await _recoveryController.close();
  }
}

Widget _buildAuthRouterApp({
  ThemeMode themeMode = ThemeMode.light,
  String initialLocation = '/login',
}) {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/',
        redirect: (context, state) => '/splash',
      ),
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/legal-consent',
        builder: (context, state) => const LegalConsentScreen(),
      ),
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/buyer-onboarding',
        builder: (context, state) =>
            const Scaffold(body: Text('Buyer Onboarding')),
      ),
      GoRoute(
        path: '/provider-onboarding',
        builder: (context, state) =>
            const Scaffold(body: Text('Provider Onboarding')),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const Scaffold(body: Text('Home Screen')),
      ),
    ],
  );

  return MaterialApp.router(
    themeMode: themeMode,
    theme: AppTheme.lightTheme,
    darkTheme: AppTheme.darkTheme,
    routerConfig: router,
  );
}

void main() {
  setUp(() {
    UserSession.clear();
    AuthService.instance.resetForTesting();
  });

  tearDown(() {
    UserSession.clear();
    AuthService.instance.resetForTesting();
  });

  group('AuthUserProfile & AuthService Unit Tests', () {
    test('SupabaseConfig exposes public URL, publishable key, and distinct Google Web/Android/iOS Client IDs', () {
      expect(SupabaseConfig.isConfigured, isTrue);
      expect(SupabaseConfig.hasGoogleWebClientId, isTrue);
      expect(
        SupabaseConfig.googleWebClientId,
        isNot(equals(SupabaseConfig.googleAndroidClientId)),
      );
      expect(
        SupabaseConfig.googleIosClientId,
        endsWith('.apps.googleusercontent.com'),
      );
    });

    test('AuthUserProfile.fromJson parses Map, List, and null embedded profiles', () {
      final fromMap = AuthUserProfile.fromJson({
        'id': 'user-1',
        'public_code': 'BUY-00000001',
        'role': 'comprador',
        'auth_provider': 'google',
        'google_sub': 'sub-123',
        'full_name': 'Ana Campos',
        'email': 'ana@elmercadito.do',
        'is_email_verified': true,
        'has_accepted_terms': true,
        'terms_accepted_at': '2026-12-13T18:00:00Z',
        'profile_picture_url': 'https://example.com/ana.jpg',
        'buyer_profiles': {'is_onboarded': true},
        'provider_profiles': null,
      });

      expect(fromMap.id, 'user-1');
      expect(fromMap.authProvider, 'google');
      expect(fromMap.googleSub, 'sub-123');
      expect(fromMap.isBuyerOnboarded, isTrue);
      expect(fromMap.isProviderOnboarded, isFalse);

      final fromList = AuthUserProfile.fromJson({
        'id': 'user-2',
        'role': 'proveedor',
        'auth_provider': 'google',
        'buyer_profiles': const [],
        'provider_profiles': [
          {'is_onboarded': true},
        ],
      });
      expect(fromList.isBuyerOnboarded, isFalse);
      expect(fromList.isProviderOnboarded, isTrue);

      final roundTrip = AuthUserProfile.fromJson(fromMap.toJson());
      expect(roundTrip.email, 'ana@elmercadito.do');
      expect(roundTrip.hasAcceptedTerms, isTrue);
      expect(roundTrip.isBuyerOnboarded, isTrue);

      final copied = roundTrip.copyWith(fullName: 'Ana M.');
      expect(copied.fullName, 'Ana M.');
      expect(copied.id, 'user-1');
    });

    test('AuthService hydrates UserSession and clears it on signOut', () async {
      final repo = FakeAuthRepository();
      addTearDown(repo.dispose);
      AuthService.instance.setRepositoryForTesting(repo);

      const profile = AuthUserProfile(
        id: 'uuid-google-1',
        role: 'comprador',
        authProvider: 'google',
        fullName: 'Luis Mejía',
        email: 'luis@gmail.com',
        isEmailVerified: true,
        hasAcceptedTerms: true,
        profilePictureUrl: 'https://example.com/luis.png',
        isBuyerOnboarded: true,
      );

      AuthService.instance.applyProfileToSession(profile);

      expect(UserSession.authUserId, 'uuid-google-1');
      expect(UserSession.authProvider, 'google');
      expect(UserSession.selectedRole, 'comprador');
      expect(UserSession.fullName, 'Luis Mejía');
      expect(UserSession.email, 'luis@gmail.com');
      expect(UserSession.isEmailVerified, isTrue);
      expect(UserSession.hasAcceptedLegalPolicies, isTrue);
      expect(UserSession.isBuyerOnboarded, isTrue);

      await AuthService.instance.signOut();

      expect(repo.signOutCalls, 1);
      expect(UserSession.authUserId, isNull);
      expect(UserSession.authProvider, isNull);
      expect(UserSession.selectedRole, isNull);
      expect(UserSession.email, isNull);
      expect(UserSession.hasAcceptedLegalPolicies, isFalse);
    });
  });

  group('LoginScreen Google + Supabase Auth Widget Tests', () {
    testWidgets(
      'First-time Google login opens LegalConsentScreen, persists consent on accept, and navigates to WelcomeScreen',
      (tester) async {
        const firstTimeProfile = AuthUserProfile(
          id: 'uid-new-google',
          authProvider: 'google',
          googleSub: 'google-sub-999',
          fullName: 'Carlos Agro',
          email: 'carlos.agro@gmail.com',
          isEmailVerified: true,
          hasAcceptedTerms: false,
          profilePictureUrl: 'https://example.com/carlos.jpg',
        );

        final repo = FakeAuthRepository(
          signInHandler: () async =>
              const GoogleAuthResult.authenticated(firstTimeProfile),
        );
        addTearDown(repo.dispose);
        AuthService.instance.setRepositoryForTesting(repo);

        await tester.pumpWidget(_buildAuthRouterApp());
        await tester.pumpAndSettle();

        final googleBtn = find.byKey(const Key('google_login_button'));
        await tester.ensureVisible(googleBtn);
        await tester.tap(googleBtn);
        await tester.pumpAndSettle();

        expect(find.byType(LegalConsentScreen), findsOneWidget);

        await tester.tap(find.byKey(const Key('accept_legal_consent_button')));
        await tester.pumpAndSettle();

        expect(repo.persistConsentCalls, 1);
        expect(UserSession.authUserId, 'uid-new-google');
        expect(UserSession.authProvider, 'google');
        expect(UserSession.email, 'carlos.agro@gmail.com');
        expect(UserSession.isEmailVerified, isTrue);
        expect(UserSession.hasAcceptedLegalPolicies, isTrue);
        expect(find.byType(WelcomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Rejecting LegalConsentScreen after Google login calls signOut, clears session, and stays on LoginScreen',
      (tester) async {
        const firstTimeProfile = AuthUserProfile(
          id: 'uid-reject-google',
          authProvider: 'google',
          fullName: 'María Vega',
          email: 'maria@gmail.com',
          isEmailVerified: true,
          hasAcceptedTerms: false,
        );

        final repo = FakeAuthRepository(
          signInHandler: () async =>
              const GoogleAuthResult.authenticated(firstTimeProfile),
        );
        addTearDown(repo.dispose);
        AuthService.instance.setRepositoryForTesting(repo);

        await tester.pumpWidget(_buildAuthRouterApp());
        await tester.pumpAndSettle();

        final googleBtn = find.byKey(const Key('google_login_button'));
        await tester.ensureVisible(googleBtn);
        await tester.tap(googleBtn);
        await tester.pumpAndSettle();

        expect(find.byType(LegalConsentScreen), findsOneWidget);

        await tester.tap(find.byKey(const Key('reject_legal_consent_button')));
        await tester.pumpAndSettle();

        expect(repo.signOutCalls, 1);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(UserSession.authUserId, isNull);
        expect(UserSession.authProvider, isNull);
        expect(UserSession.hasAcceptedLegalPolicies, isFalse);
        expect(
          find.textContaining('Debes aceptar los Términos y Condiciones'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Returning Google user with accepted terms and onboarded buyer skips LegalConsentScreen and goes to Home',
      (tester) async {
        const returningProfile = AuthUserProfile(
          id: 'uid-returning',
          role: 'comprador',
          authProvider: 'google',
          fullName: 'Pedro Díaz',
          email: 'pedro@gmail.com',
          isEmailVerified: true,
          hasAcceptedTerms: true,
          isBuyerOnboarded: true,
        );

        final repo = FakeAuthRepository(
          signInHandler: () async =>
              const GoogleAuthResult.authenticated(returningProfile),
        );
        addTearDown(repo.dispose);
        AuthService.instance.setRepositoryForTesting(repo);

        await tester.pumpWidget(_buildAuthRouterApp());
        await tester.pumpAndSettle();

        final googleBtn = find.byKey(const Key('google_login_button'));
        await tester.ensureVisible(googleBtn);
        await tester.tap(googleBtn);
        await tester.pumpAndSettle();

        expect(find.byType(LegalConsentScreen), findsNothing);
        expect(find.text('Home Screen'), findsOneWidget);
        expect(UserSession.authProvider, 'google');
        expect(UserSession.selectedRole, 'comprador');
      },
    );

    testWidgets(
      'Cancelled Google Sign-In restores button state without showing an error SnackBar',
      (tester) async {
        final repo = FakeAuthRepository(
          signInHandler: () async => const GoogleAuthResult.cancelled(),
        );
        addTearDown(repo.dispose);
        AuthService.instance.setRepositoryForTesting(repo);

        await tester.pumpWidget(_buildAuthRouterApp());
        await tester.pumpAndSettle();

        final googleBtn = find.byKey(const Key('google_login_button'));
        await tester.ensureVisible(googleBtn);
        await tester.tap(googleBtn);
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('Iniciar con Google'), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
      },
    );

    testWidgets(
      'ProviderDisabled error shows friendly SnackBar without overflow on 360x800 Light and Dark modes',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final mode in [ThemeMode.light, ThemeMode.dark]) {
          final repo = FakeAuthRepository(
            signInHandler: () async => throw const AppAuthException(
              AppAuthErrorCode.providerDisabled,
              'El proveedor de Google aún no está activado en Supabase Dashboard.',
            ),
          );
          AuthService.instance.setRepositoryForTesting(repo);

          await tester.pumpWidget(_buildAuthRouterApp(themeMode: mode));
          await tester.pumpAndSettle();

          final googleBtn = find.byKey(const Key('google_login_button'));
          await tester.ensureVisible(googleBtn);
          await tester.tap(googleBtn);
          await tester.pumpAndSettle();

          expect(
            find.textContaining('El proveedor de Google aún no está activado'),
            findsOneWidget,
          );
          expect(find.text('Iniciar con Google'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await repo.dispose();
        }
      },
    );

    testWidgets(
      'Web OAuth callback restore on SplashScreen routes authenticated Google user through LegalConsentScreen to WelcomeScreen',
      (tester) async {
        final repo = FakeAuthRepository();
        addTearDown(repo.dispose);
        AuthService.instance.setRepositoryForTesting(repo);

        AuthService.instance.applyProfileToSession(
          const AuthUserProfile(
            id: 'uid-web-oauth',
            authProvider: 'google',
            fullName: 'Lucía Web',
            email: 'lucia@gmail.com',
            isEmailVerified: true,
            hasAcceptedTerms: false,
          ),
        );

        await tester.pumpWidget(_buildAuthRouterApp(initialLocation: '/'));
        await tester.pump();
        expect(find.byType(SplashScreen), findsOneWidget);

        await tester.tap(find.text('Saltar'));
        await tester.pumpAndSettle();

        expect(find.byType(LegalConsentScreen), findsOneWidget);

        await tester.tap(find.byKey(const Key('accept_legal_consent_button')));
        await tester.pumpAndSettle();

        expect(repo.persistConsentCalls, 1);
        expect(find.byType(WelcomeScreen), findsOneWidget);
      },
    );

    test(
      'AuthService coordinates email signup, OTP verification, username signup, login and password recovery',
      () async {
        final repo = FakeAuthRepository();
        addTearDown(repo.dispose);
        AuthService.instance.setRepositoryForTesting(repo);

        final signUpRes = await AuthService.instance.signUpWithEmail(
          email: 'ana@campo.do',
          password: 'password123',
        );
        expect(signUpRes.requiresEmailVerification, isTrue);
        expect(repo.emailSignUpCalls, 1);
        expect(UserSession.email, 'ana@campo.do');
        expect(UserSession.isEmailVerified, isFalse);

        final verifiedProfile = await AuthService.instance.verifySignupEmailOtp(
          email: 'ana@campo.do',
          token: '123456',
        );
        expect(verifiedProfile.isEmailVerified, isTrue);
        expect(UserSession.isEmailVerified, isTrue);
        expect(repo.verifySignupOtpCalls, 1);

        final userReg = await AuthService.instance.registerWithUsername(
          username: 'agro_ana',
          password: 'password123',
        );
        expect(userReg.recoveryCode, 'MERC-ABCD-2345');
        expect(UserSession.username, 'agro_ana');
        expect(UserSession.authProvider, 'username');
        expect(repo.usernameRegisterCalls, 1);

        await AuthService.instance.sendPasswordRecoveryEmail(
          email: 'ana@campo.do',
        );
        await AuthService.instance.verifyPasswordRecoveryOtp(
          email: 'ana@campo.do',
          token: '123456',
        );
        await AuthService.instance.updateRecoveredPassword(
          newPassword: 'new_password123',
        );
        expect(repo.sendRecoveryEmailCalls, 1);
        expect(repo.verifyRecoveryOtpCalls, 1);
        expect(repo.updateRecoveredPasswordCalls, 1);
        expect(UserSession.authUserId, isNull);

        final recRes = await AuthService.instance.resetPasswordWithUsername(
          username: 'agro_ana',
          recoveryCode: 'MERC-ABCD-2345',
          newPassword: 'new_password123',
        );
        expect(recRes.newRecoveryCode, 'MERC-WXYZ-6789');
        expect(repo.usernameRecoveryCalls, 1);
      },
    );
  });
}
