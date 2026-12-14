import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:app_mercadito/models/auth_user_profile.dart';
import 'package:app_mercadito/repositories/auth_repository.dart';
import 'package:app_mercadito/screens/legal_consent_screen.dart';
import 'package:app_mercadito/screens/login_screen.dart';
import 'package:app_mercadito/screens/welcome_screen.dart';
import 'package:app_mercadito/services/auth_service.dart';
import 'package:app_mercadito/services/user_session.dart';

class _LegalTestAuthRepository implements IAuthRepository {
  @override
  bool get isInitialized => true;
  @override
  String? get currentAuthUserId => null;
  @override
  Stream<AuthUserProfile?> get onSignedInProfile => const Stream.empty();
  @override
  Stream<bool> get onPasswordRecovery => const Stream.empty();
  @override
  Future<void> initialize() async {}
  @override
  Future<GoogleAuthResult> signInWithGoogle() async =>
      const GoogleAuthResult.cancelled();
  @override
  Future<EmailSignUpResult> signUpWithEmail({
    required String email,
    required String password,
  }) async =>
      EmailSignUpResult(email: email.trim(), requiresEmailVerification: true);
  @override
  Future<AuthUserProfile> verifySignupEmailOtp({
    required String email,
    required String token,
  }) async =>
      AuthUserProfile(id: 'u1', email: email, isEmailVerified: true);
  @override
  Future<void> resendSignupConfirmation({required String email}) async {}
  @override
  Future<UsernameRegistrationResult> registerWithUsername({
    required String username,
    required String password,
  }) async =>
      UsernameRegistrationResult(
        profile: AuthUserProfile(
          id: 'u2',
          authProvider: 'username',
          username: username,
        ),
        recoveryCode: 'MERC-LEGL-1234',
      );
  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      AuthUserProfile(
        id: 'u1',
        authProvider: 'email',
        email: email,
        fullName: email.split('@').first,
        isEmailVerified: true,
        hasAcceptedTerms: UserSession.hasAcceptedLegalPolicies,
        role: UserSession.selectedRole,
        isBuyerOnboarded: UserSession.isBuyerOnboarded,
      );
  @override
  Future<AuthUserProfile> signInWithUsername({
    required String username,
    required String password,
  }) async =>
      AuthUserProfile(
        id: 'u2',
        authProvider: 'username',
        username: username,
        fullName: username,
        hasAcceptedTerms: UserSession.hasAcceptedLegalPolicies,
        role: UserSession.selectedRole,
        isBuyerOnboarded: UserSession.isBuyerOnboarded,
      );
  @override
  Future<void> sendPasswordRecoveryEmail({required String email}) async {}
  @override
  Future<void> verifyPasswordRecoveryOtp({
    required String email,
    required String token,
  }) async {}
  @override
  Future<void> updateRecoveredPassword({required String newPassword}) async {}
  @override
  Future<UsernameRecoveryResult> resetPasswordWithUsername({
    required String username,
    required String recoveryCode,
    required String newPassword,
  }) async =>
      const UsernameRecoveryResult(newRecoveryCode: 'MERC-LEGL-5678');
  @override
  Future<AuthUserProfile?> fetchCurrentUserProfile({
    bool refreshAuthUser = false,
  }) async =>
      null;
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
  Future<void> persistLegalConsent({required DateTime acceptedAt}) async {}
  @override
  Future<DateTime?> fetchProfileUpdatedAt() async => null;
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
  Future<void> persistAccountProfile({String? fullName, String? phone}) async {}
  @override
  Future<void> deleteAccount() async {}
  @override
  Future<void> signOut() async {}
}

Widget _buildRouterApp({ThemeMode themeMode = ThemeMode.light}) {
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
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
        path: '/home',
        builder: (context, state) => const Scaffold(body: Text('Home Screen')),
      ),
    ],
  );
  return MaterialApp.router(
    themeMode: themeMode,
    theme: ThemeData.light(),
    darkTheme: ThemeData.dark(),
    routerConfig: router,
  );
}

void main() {
  setUp(() {
    UserSession.clear();
    AuthService.instance.setRepositoryForTesting(_LegalTestAuthRepository());
  });

  tearDown(() {
    AuthService.instance.resetForTesting();
  });

  group('LegalConsentScreen & First-Time Login Gate Tests', () {
    testWidgets('Pressing back arrow on LegalConsentScreen returns to LoginScreen without advancing',
        (WidgetTester tester) async {
      await tester.pumpWidget(_buildRouterApp());
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'carlos_agro');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.ensureVisible(find.text('Iniciar Sesión'));
      await tester.tap(find.text('Iniciar Sesión'));
      await tester.pumpAndSettle();

      expect(find.byType(LegalConsentScreen), findsOneWidget);

      // Switch to Privacy Policy tab to verify content loads
      await tester.tap(find.text('Política de Privacidad'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1. Categorías de datos'), findsOneWidget);

      // Press back arrow -> must go back to LoginScreen and keep session unauthenticated
      await tester.tap(find.byKey(const Key('legal_consent_back_button')));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(UserSession.hasAcceptedLegalPolicies, isFalse);
      expect(UserSession.username, isNull);
    });

    testWidgets('Subsequent login skips LegalConsentScreen once accepted',
        (WidgetTester tester) async {
      UserSession.acceptLegalPolicies();
      UserSession.selectedRole = 'comprador';
      UserSession.isBuyerOnboarded = true;

      await tester.pumpWidget(_buildRouterApp());
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'carlos_agro');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.ensureVisible(find.text('Iniciar Sesión'));
      await tester.tap(find.text('Iniciar Sesión'));
      await tester.pumpAndSettle();

      expect(find.byType(LegalConsentScreen), findsNothing);
      expect(find.text('Home Screen'), findsOneWidget);
      expect(UserSession.username, 'carlos_agro');
    });

    testWidgets('LegalConsentScreen renders without overflow on 320x640 compact viewport in dark mode',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_buildRouterApp(themeMode: ThemeMode.dark));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'test@mercadito.do');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.ensureVisible(find.text('Iniciar Sesión'));
      await tester.tap(find.text('Iniciar Sesión'));
      await tester.pumpAndSettle();

      expect(find.byType(LegalConsentScreen), findsOneWidget);
      expect(find.byKey(const Key('reject_legal_consent_button')), findsOneWidget);
      expect(find.byKey(const Key('accept_legal_consent_button')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
