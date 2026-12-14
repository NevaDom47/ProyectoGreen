import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:app_mercadito/models/auth_user_profile.dart';
import 'package:app_mercadito/repositories/auth_repository.dart';
import 'package:app_mercadito/screens/forgot_password_screen.dart';
import 'package:app_mercadito/screens/login_screen.dart';
import 'package:app_mercadito/services/auth_service.dart';

class _ForgotTestAuthRepository implements IAuthRepository {
  int sendEmailCalls = 0;
  int usernameResetCalls = 0;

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
        recoveryCode: 'MERC-ABCD-2345',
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
  Future<void> sendPasswordRecoveryEmail({required String email}) async {
    sendEmailCalls++;
  }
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
  }) async {
    usernameResetCalls++;
    return const UsernameRecoveryResult(newRecoveryCode: 'MERC-NEW1-9999');
  }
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
    initialLocation: '/forgot-password',
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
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
  late _ForgotTestAuthRepository repo;

  setUp(() {
    repo = _ForgotTestAuthRepository();
    AuthService.instance.setRepositoryForTesting(repo);
  });

  tearDown(() {
    AuthService.instance.resetForTesting();
  });

  group('ForgotPasswordScreen Username & Email Recovery Tests', () {
    testWidgets('Email method validates email and advances to OTP code verification step',
        (WidgetTester tester) async {
      await tester.pumpWidget(_buildRouterApp());
      await tester.pumpAndSettle();

      expect(find.text('Método de recuperación'), findsOneWidget);
      expect(find.text('Enviar código de verificación'), findsOneWidget);
      expect(find.byKey(const Key('forgot_new_password_input')), findsNothing);

      // Invalid email shows error
      await tester.enterText(
        find.byKey(const Key('forgot_credential_input')),
        'no-es-correo',
      );
      await tester.ensureVisible(find.byKey(const Key('forgot_submit_button')));
      await tester.tap(find.byKey(const Key('forgot_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Por favor ingresa un correo electrónico válido.'),
        findsOneWidget,
      );

      // Valid email advances to OTP code step
      await tester.enterText(
        find.byKey(const Key('forgot_credential_input')),
        'maria@campo.do',
      );
      await tester.tap(find.byKey(const Key('forgot_submit_button')));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.text('Verificar código'), findsWidgets);
      expect(
        find.textContaining('maria@campo.do', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('Username method requires recovery code and rotates recovery code on reset',
        (WidgetTester tester) async {
      await tester.pumpWidget(_buildRouterApp());
      await tester.pumpAndSettle();

      // Switch listbox to Nombre de usuario
      await tester.tap(find.byKey(const Key('forgot_method_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nombre de usuario').last);
      await tester.pumpAndSettle();

      // Recovery code, password fields, and Restablecer Contraseña button appear
      expect(find.byKey(const Key('forgot_recovery_code_input')), findsOneWidget);
      expect(find.byKey(const Key('forgot_new_password_input')), findsOneWidget);
      expect(
        find.byKey(const Key('forgot_confirm_password_input')),
        findsOneWidget,
      );
      expect(find.text('Restablecer Contraseña'), findsOneWidget);
      expect(find.text('0/15'), findsOneWidget);

      // Sanitizes spaces/symbols and caps at 15 chars
      await tester.enterText(
        find.byKey(const Key('forgot_credential_input')),
        'juan perez!@#12345',
      );
      await tester.pumpAndSettle();
      final credField = tester.widget<TextField>(
        find.byKey(const Key('forgot_credential_input')),
      );
      expect(credField.controller?.text, 'juanperez12345');
      expect(find.text('14/15'), findsOneWidget);

      // Validates min 4 chars + missing recovery code + password mismatch
      await tester.enterText(
        find.byKey(const Key('forgot_credential_input')),
        'abc',
      );
      await tester.enterText(
        find.byKey(const Key('forgot_new_password_input')),
        'password123',
      );
      await tester.enterText(
        find.byKey(const Key('forgot_confirm_password_input')),
        'otra_clave',
      );
      await tester.ensureVisible(find.byKey(const Key('forgot_submit_button')));
      await tester.tap(find.byKey(const Key('forgot_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('El nombre de usuario debe tener al menos 4 caracteres.'),
        findsOneWidget,
      );
      expect(
        find.text('Ingresa tu código de recuperación.'),
        findsOneWidget,
      );
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);

      // Valid username, recovery code, and matching passwords reset and display rotated recovery code
      await tester.enterText(
        find.byKey(const Key('forgot_credential_input')),
        'agro_juan_01',
      );
      await tester.enterText(
        find.byKey(const Key('forgot_recovery_code_input')),
        'MERC-ABCD-2345',
      );
      await tester.enterText(
        find.byKey(const Key('forgot_confirm_password_input')),
        'password123',
      );
      await tester.ensureVisible(find.byKey(const Key('forgot_submit_button')));
      await tester.tap(find.byKey(const Key('forgot_submit_button')));
      await tester.pumpAndSettle();

      expect(repo.usernameResetCalls, 1);
      expect(find.text('¡Contraseña restablecida!'), findsOneWidget);
      expect(find.byKey(const Key('forgot_rotated_recovery_code_box')), findsOneWidget);
      expect(find.text('MERC-NEW1-9999'), findsOneWidget);
      expect(find.text('Verificar código'), findsNothing);
    });

    testWidgets('Username reset layout renders without overflow on 320x640 dark mode',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_buildRouterApp(themeMode: ThemeMode.dark));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('forgot_method_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nombre de usuario').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('forgot_new_password_input')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
