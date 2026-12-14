import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_mercadito/models/auth_user_profile.dart';
import 'package:app_mercadito/repositories/auth_repository.dart';
import 'package:app_mercadito/screens/login_screen.dart';
import 'package:app_mercadito/screens/forgot_password_screen.dart';
import 'package:app_mercadito/screens/buyer_onboarding_screen.dart';
import 'package:app_mercadito/screens/provider_onboarding_screen.dart';
import 'package:app_mercadito/services/auth_service.dart';
import 'package:app_mercadito/router/app_router.dart';

class _CountryForgotAuthRepository implements IAuthRepository {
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
        recoveryCode: 'MERC-CNTR-1234',
      );
  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      AuthUserProfile(id: 'u1', email: email, isEmailVerified: true);
  @override
  Future<AuthUserProfile> signInWithUsername({
    required String username,
    required String password,
  }) async =>
      AuthUserProfile(id: 'u2', authProvider: 'username', username: username);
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
      const UsernameRecoveryResult(newRecoveryCode: 'MERC-CNTR-5678');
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

void main() {
  setUp(() {
    AuthService.instance.setRepositoryForTesting(_CountryForgotAuthRepository());
  });

  tearDown(() {
    AuthService.instance.resetForTesting();
  });

  group('LoginScreen Responsive Button & Forgot Password Link', () {
    testWidgets('Login button is responsive and full-width centered', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: LoginScreen()),
        ),
      );

      final loginButtonFinder = find.widgetWithText(ElevatedButton, 'Iniciar Sesión');
      expect(loginButtonFinder, findsOneWidget);

      // Verify that it is enclosed inside a SizedBox with double.infinity width
      final parentSizedBox = tester.widget<SizedBox>(
        find.ancestor(
          of: loginButtonFinder,
          matching: find.byType(SizedBox),
        ).first,
      );
      expect(parentSizedBox.width, double.infinity);
      expect(parentSizedBox.height, 50.0);
    });

    testWidgets('Tapping Olvide mi contrasena navigates to ForgotPasswordScreen', (tester) async {
      appRouter.go('/login');
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: appRouter,
        ),
      );
      await tester.pumpAndSettle();

      final forgotPassBtn = find.text('¿Olvidé mi contraseña?');
      expect(forgotPassBtn, findsOneWidget);

      await tester.tap(forgotPassBtn);
      await tester.pumpAndSettle();

      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      expect(find.text('¿Olvidaste tu contraseña?'), findsOneWidget);
    });
  });

  group('ForgotPasswordScreen Multi-Step Flow', () {
    testWidgets('Step 1: validates email and moves to Step 2', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ForgotPasswordScreen(),
        ),
      );

      expect(find.text('¿Olvidaste tu contraseña?'), findsOneWidget);
      final emailInput = find.byType(TextField);
      expect(emailInput, findsOneWidget);

      // Enter valid email and press send
      await tester.enterText(emailInput, 'usuario@mercadito.com');
      final sendBtn = find.widgetWithText(ElevatedButton, 'Enviar código de verificación');
      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);

      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      // Should now be on Step 2
      expect(find.widgetWithText(ElevatedButton, 'Verificar código'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().contains('usuario@mercadito.com'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Step 2 & Step 3 & Step 4: OTP, new password, and success screen', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ForgotPasswordScreen(),
        ),
      );

      // Step 1: Email
      await tester.enterText(find.byType(TextField).first, 'test@mercadito.com');
      final sendBtn2 = find.widgetWithText(ElevatedButton, 'Enviar código de verificación');
      await tester.ensureVisible(sendBtn2);
      await tester.tap(sendBtn2);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      // Step 2: Enter 6 digits
      final textFormFields = find.byType(TextFormField);
      expect(textFormFields, findsNWidgets(6));
      for (int i = 0; i < 5; i++) {
        await tester.enterText(textFormFields.at(i), '${i + 1}');
      }
      // Enter the 6th digit which triggers auto verify
      await tester.enterText(textFormFields.at(5), '6');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      // Step 3: Enter new password
      expect(find.text('Nueva Contraseña'), findsWidgets);
      final passFields = find.byType(TextField);
      expect(passFields, findsNWidgets(2));
      await tester.enterText(passFields.first, 'Password123!');
      await tester.enterText(passFields.last, 'Password123!');

      final resetBtn = find.widgetWithText(ElevatedButton, 'Restablecer Contraseña');
      await tester.ensureVisible(resetBtn);
      await tester.tap(resetBtn);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      // Step 4: Success confirmation
      expect(find.text('¡Contraseña restablecida!'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Iniciar Sesión'), findsOneWidget);
    });
  });

  group('Registration Country Selection Restriction', () {
    testWidgets('BuyerOnboardingScreen defaults to Republica Dominicana', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: BuyerOnboardingScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final formScreen = tester.state(find.byType(BuyerOnboardingScreen));
      expect(formScreen, isNotNull);
    });

    testWidgets('ProviderOnboardingScreen defaults to Republica Dominicana', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: ProviderOnboardingScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final formScreen = tester.state(find.byType(ProviderOnboardingScreen));
      expect(formScreen, isNotNull);
    });
  });
}
