import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:app_mercadito/models/auth_user_profile.dart';
import 'package:app_mercadito/repositories/auth_repository.dart';
import 'package:app_mercadito/screens/login_screen.dart';
import 'package:app_mercadito/screens/register_screen.dart';
import 'package:app_mercadito/screens/register_email_verification_screen.dart';
import 'package:app_mercadito/screens/welcome_screen.dart';
import 'package:app_mercadito/services/auth_service.dart';
import 'package:app_mercadito/services/user_session.dart';
import 'package:app_mercadito/utils/registration_validator.dart';

class _TestAuthRepository implements IAuthRepository {
  int signOutCalls = 0;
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
  }) async {
    return EmailSignUpResult(
      email: email.trim(),
      requiresEmailVerification: true,
    );
  }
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
  }) async {
    return UsernameRegistrationResult(
      profile: AuthUserProfile(
        id: 'u2',
        authProvider: 'username',
        username: username,
        fullName: username,
      ),
      recoveryCode: 'MERC-TEST-1234',
    );
  }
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
      const UsernameRecoveryResult(newRecoveryCode: 'MERC-NEXT-5678');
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
  Future<void> signOut() async {
    signOutCalls++;
  }
}

Widget _createRouterApp({ThemeMode themeMode = ThemeMode.light}) {
  final router = GoRouter(
    initialLocation: '/register',
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/verify-registration-email',
        builder: (context, state) => RegisterEmailVerificationScreen(
          email: state.extra as String?,
        ),
      ),
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const WelcomeScreen(),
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
  late _TestAuthRepository repo;

  setUp(() {
    UserSession.clear();
    repo = _TestAuthRepository();
    AuthService.instance.setRepositoryForTesting(repo);
  });

  tearDown(() {
    AuthService.instance.resetForTesting();
  });

  group('RegistrationValidator Unit Tests', () {
    test('validateUsername accepts valid DB-safe usernames between 4 and 15 characters', () {
      expect(RegistrationValidator.validateUsername('juan'), isNull);
      expect(RegistrationValidator.validateUsername('juan_perez_01'), isNull);
      expect(RegistrationValidator.validateUsername('Abc123456789012'), isNull); // 15 chars
    });

    test('validateUsername rejects empty, spaces, >15 chars, and DB-unsafe symbols', () {
      expect(
        RegistrationValidator.validateUsername(''),
        'Por favor ingresa un nombre de usuario.',
      );
      expect(
        RegistrationValidator.validateUsername('juan perez'),
        'El nombre de usuario no puede contener espacios.',
      );
      expect(
        RegistrationValidator.validateUsername('usuario_demasiado_largo'),
        'El nombre de usuario no puede superar los 15 caracteres.',
      );
      for (final unsafe in [
        "admin'--",
        'user;DROP',
        'juan@mail',
        'juan.perez',
        'juan-perez',
        'user"test',
        'user*1',
        'josé_1',
        'user!',
      ]) {
        expect(
          RegistrationValidator.validateUsername(unsafe),
          'Solo se permiten letras, números y guion bajo (_), sin símbolos.',
          reason: 'Expected $unsafe to be rejected',
        );
      }
      expect(
        RegistrationValidator.validateUsername('ana'),
        'El nombre de usuario debe tener al menos 4 caracteres.',
      );
      expect(
        RegistrationValidator.validateUsername('ab'),
        'El nombre de usuario debe tener al menos 4 caracteres.',
      );
    });
  });

  group('RegisterScreen Method Listbox Widget Tests', () {
    testWidgets('Switches between Correo electrónico and Nombre de usuario via listbox and enforces 15-char DB-safe input',
        (WidgetTester tester) async {
      await tester.pumpWidget(_createRouterApp());
      await tester.pumpAndSettle();

      // Default method is email
      expect(find.text('Método de registro'), findsOneWidget);
      expect(find.text('Correo Electrónico'), findsOneWidget);
      expect(find.byKey(const Key('username_char_counter')), findsNothing);

      // Open listbox and select Nombre de usuario
      final dropdown = find.byKey(const Key('registration_method_dropdown'));
      expect(dropdown, findsOneWidget);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Nombre de usuario').last);
      await tester.pumpAndSettle();

      // UI switches to username mode with counter
      expect(find.text('Nombre de usuario'), findsWidgets);
      expect(find.text('Correo Electrónico'), findsNothing);
      expect(find.text('0/15'), findsOneWidget);

      // Entering spaces, symbols, and >15 chars is sanitized and capped at 15
      await tester.enterText(
        find.byType(TextField).at(0),
        "juan perez!@'--;1234567",
      );
      await tester.pumpAndSettle();

      final usernameField = tester.widget<TextField>(find.byType(TextField).at(0));
      expect(usernameField.controller?.text, 'juanperez123456');
      expect(usernameField.controller?.text.length, 15);
      expect(find.text('15/15'), findsOneWidget);

      // Too short username (< 4 chars) shows error
      await tester.enterText(find.byType(TextField).at(0), 'abc');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.enterText(find.byType(TextField).at(2), 'password123');
      final submitBtn = find.text('Crear cuenta');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('El nombre de usuario debe tener al menos 4 caracteres.'),
        findsOneWidget,
      );

      // Valid username registers without email verification, displays recovery code dialog,
      // signs out the temporary session, and routes to LoginScreen when confirmed
      await tester.enterText(find.byType(TextField).at(0), 'agro_juan_01');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('username_recovery_code_dialog')), findsOneWidget);
      expect(find.text('MERC-TEST-1234'), findsOneWidget);
      expect(find.text('Ya guardé mi código, iniciar sesión'), findsOneWidget);
      expect(repo.signOutCalls, 1);

      await tester.tap(find.byKey(const Key('confirm_saved_recovery_code_button')));
      await tester.pumpAndSettle();

      expect(UserSession.authUserId, isNull);
      expect(UserSession.username, isNull);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
      expect(
        find.text('Cuenta creada. Inicia sesión con tu usuario y contraseña.'),
        findsOneWidget,
      );
    });

    testWidgets('Email registration still routes to RegisterEmailVerificationScreen',
        (WidgetTester tester) async {
      await tester.pumpWidget(_createRouterApp());
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'maria@campo.do');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.enterText(find.byType(TextField).at(2), 'password123');

      final submitBtn = find.text('Crear cuenta');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(UserSession.email, 'maria@campo.do');
      expect(UserSession.username, isNull);
      expect(find.byType(RegisterEmailVerificationScreen), findsOneWidget);
    });

    testWidgets('Renders cleanly without overflow on compact 320x640 screen in dark mode with username selected',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_createRouterApp(themeMode: ThemeMode.dark));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('registration_method_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nombre de usuario').last);
      await tester.pumpAndSettle();

      final submitBtn = find.text('Crear cuenta');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Por favor ingresa un nombre de usuario.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
