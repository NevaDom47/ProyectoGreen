import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:app_mercadito/models/auth_user_profile.dart';
import 'package:app_mercadito/repositories/auth_repository.dart';
import 'package:app_mercadito/screens/register_screen.dart';
import 'package:app_mercadito/screens/register_email_verification_screen.dart';
import 'package:app_mercadito/screens/welcome_screen.dart';
import 'package:app_mercadito/screens/age_verification_screen.dart';
import 'package:app_mercadito/screens/select_role_screen.dart';
import 'package:app_mercadito/screens/login_screen.dart';
import 'package:app_mercadito/screens/legal_consent_screen.dart';
import 'package:app_mercadito/services/auth_service.dart';
import 'package:app_mercadito/services/user_session.dart';

class _FlowTestAuthRepository implements IAuthRepository {
  AuthUserProfile? serverProfile;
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
        recoveryCode: 'MERC-FLOW-1234',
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
      const UsernameRecoveryResult(newRecoveryCode: 'MERC-FLOW-5678');
  @override
  Future<AuthUserProfile?> fetchCurrentUserProfile({
    bool refreshAuthUser = false,
  }) async =>
      serverProfile;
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

Widget createTestRouterApp(Widget child) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => child),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/legal-consent', builder: (context, state) => const LegalConsentScreen()),
      GoRoute(path: '/register', builder: (context, state) => const RegisterScreen()),
      GoRoute(
        path: '/verify-registration-email',
        builder: (context, state) => RegisterEmailVerificationScreen(
          email: state.extra as String?,
        ),
      ),
      GoRoute(path: '/welcome', builder: (context, state) => const WelcomeScreen()),
      GoRoute(path: '/age-verification', builder: (context, state) => const AgeVerificationScreen()),
      GoRoute(path: '/select-role', builder: (context, state) => const SelectRoleScreen()),
      GoRoute(path: '/buyer-onboarding', builder: (context, state) => const Scaffold(body: Text('Buyer Onboarding Screen'))),
      GoRoute(path: '/provider-onboarding', builder: (context, state) => const Scaffold(body: Text('Provider Onboarding Screen'))),
      GoRoute(path: '/home', builder: (context, state) => const Scaffold(body: Text('Home Feed Screen'))),
    ],
  );
  return MaterialApp.router(
    routerConfig: router,
  );
}

void main() {
  setUp(() {
    UserSession.clear();
    AuthService.instance.setRepositoryForTesting(_FlowTestAuthRepository());
  });

  tearDown(() {
    AuthService.instance.resetForTesting();
  });

  group('RegisterScreen & Email Verification Flow Tests', () {
    testWidgets('RegisterScreen validates email and password fields with error feedback',
        (WidgetTester tester) async {
      await tester.pumpWidget(createTestRouterApp(const RegisterScreen()));

      // Verify header and form elements are present
      expect(find.text('Crear cuenta nueva'), findsOneWidget);
      expect(find.text('Nombre de Usuario (Opcional)'), findsNothing);
      expect(find.text('Correo Electrónico'), findsOneWidget);
      expect(find.text('Contraseña'), findsOneWidget);
      expect(find.text('Confirmar Contraseña'), findsOneWidget);

      // Tap submit with empty fields
      final submitBtn = find.text('Crear cuenta');
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      // Email error should show
      expect(find.text('Por favor ingresa tu correo electrónico.'), findsOneWidget);

      // Enter invalid email
      await tester.enterText(find.byType(TextField).at(0), 'correo-invalido');
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(find.text('Por favor ingresa un correo electrónico válido.'), findsOneWidget);

      // Enter valid email but short password
      await tester.enterText(find.byType(TextField).at(0), 'juan@ejemplo.com');
      await tester.enterText(find.byType(TextField).at(1), '1234');
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(find.text('La contraseña debe tener al menos 8 caracteres.'), findsOneWidget);

      // Password mismatch
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.enterText(find.byType(TextField).at(2), 'password456');
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
    });

    testWidgets('RegisterEmailVerificationScreen renders OTP inputs, timer, and error feedback',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        createTestRouterApp(
          const RegisterEmailVerificationScreen(email: 'test@mercadito.com'),
        ),
      );

      // Check header and content
      expect(find.text('Verifica tu correo'), findsOneWidget);
      expect(find.textContaining('test@mercadito.com'), findsOneWidget);
      expect(find.text('VERIFICAR Y CONTINUAR'), findsOneWidget);
      expect(find.textContaining('Reenviar código en'), findsOneWidget);

      // Tap verify button without entering full code
      final verifyBtn = find.text('VERIFICAR Y CONTINUAR');
      await tester.ensureVisible(verifyBtn);
      await tester.tap(verifyBtn);
      await tester.pumpAndSettle();

      // Expect validation error
      expect(find.text('Por favor ingresa los 6 dígitos del código.'), findsOneWidget);

      // Enter 6 digits
      final textFields = find.byType(TextField);
      expect(textFields, findsNWidgets(6));
      await tester.enterText(textFields.at(0), '1');
      await tester.enterText(textFields.at(1), '2');
      await tester.enterText(textFields.at(2), '3');
      await tester.enterText(textFields.at(3), '4');
      await tester.enterText(textFields.at(4), '5');
      await tester.enterText(textFields.at(5), '6');
      await tester.pump();

      // Verify code
      await tester.ensureVisible(verifyBtn);
      await tester.tap(verifyBtn);
      await tester.pump(const Duration(milliseconds: 400));

      // Session email verified flag should be updated
      expect(UserSession.isEmailVerified, isTrue);
      expect(UserSession.email, 'test@mercadito.com');
    });

    testWidgets(
        'RegisterEmailVerificationScreen returns to LoginScreen when user confirms via link without active session',
        (WidgetTester tester) async {
      final repo = _FlowTestAuthRepository()..serverProfile = null;
      AuthService.instance.setRepositoryForTesting(repo);

      await tester.pumpWidget(
        createTestRouterApp(
          const RegisterEmailVerificationScreen(email: 'enlace@mercadito.com'),
        ),
      );

      final linkBtn = find.byKey(const Key('check_email_link_verified_button'));
      await tester.ensureVisible(linkBtn);
      await tester.tap(linkBtn);
      await tester.pumpAndSettle();

      expect(repo.signOutCalls, 1);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.text(
          'Si ya confirmaste tu correo desde el enlace, inicia sesión con tu correo y contraseña.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
        'RegisterEmailVerificationScreen signs out and returns to LoginScreen when link is confirmed on server',
        (WidgetTester tester) async {
      final repo = _FlowTestAuthRepository()
        ..serverProfile = const AuthUserProfile(
          id: 'u1',
          authProvider: 'email',
          email: 'confirmado@mercadito.com',
          isEmailVerified: true,
        );
      AuthService.instance.setRepositoryForTesting(repo);

      await tester.pumpWidget(
        createTestRouterApp(
          const RegisterEmailVerificationScreen(
            email: 'confirmado@mercadito.com',
          ),
        ),
      );

      final linkBtn = find.byKey(const Key('check_email_link_verified_button'));
      await tester.ensureVisible(linkBtn);
      await tester.tap(linkBtn);
      await tester.pumpAndSettle();

      expect(repo.signOutCalls, 1);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        find.text(
          '¡Correo verificado con éxito! Inicia sesión con tu correo y contraseña.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('WelcomeScreen renders 3-slide carousel, progresses slides, and navigates to SelectRoleScreen',
        (WidgetTester tester) async {
      // User has no role defined yet
      expect(UserSession.hasRole, isFalse);
      expect(UserSession.isFirstTimeUser, isTrue);

      await tester.pumpWidget(createTestRouterApp(const WelcomeScreen()));
      await tester.pumpAndSettle();

      // Slide 1 should be visible
      expect(find.textContaining('Bienvenido a'), findsOneWidget);
      expect(find.text('Empezar'), findsOneWidget);
      expect(find.text('Saltar'), findsOneWidget);

      // Verify Empezar button and active indicator use #006042 in light mode
      final startBtnContainer = tester.widget<Container>(
        find.ancestor(of: find.text('Empezar'), matching: find.byType(Container)).first,
      );
      expect((startBtnContainer.decoration as BoxDecoration?)?.color, const Color(0xFF006042));

      final animatedContainers = tester.widgetList<AnimatedContainer>(find.byType(AnimatedContainer));
      final activeIndicator = animatedContainers.firstWhere(
        (c) => (c.decoration as BoxDecoration?)?.color == const Color(0xFF006042),
      );
      expect(activeIndicator, isNotNull);

      // Tap "Empezar" to go to slide 2
      final startBtn = find.text('Empezar');
      await tester.ensureVisible(startBtn);
      await tester.tap(startBtn);
      await tester.pumpAndSettle();

      // Slide 2 should be visible
      expect(find.textContaining('Descubre Cosechas'), findsOneWidget);
      expect(find.text('Continuar'), findsOneWidget);

      // Verify back arrow icon uses #006042
      final backButton = tester.widget<IconButton>(find.byType(IconButton));
      expect((backButton.icon as Icon).color, const Color(0xFF006042));

      // Tap "Continuar" to go to slide 3
      final continueBtn = find.text('Continuar');
      await tester.ensureVisible(continueBtn);
      await tester.tap(continueBtn);
      await tester.pumpAndSettle();

      // Slide 3 should be visible
      expect(find.textContaining('Conéctate como'), findsOneWidget);
      expect(find.text('Seleccionar mi Rol'), findsOneWidget);

      // Until role is actually selected, isFirstTimeUser remains true
      expect(UserSession.isFirstTimeUser, isTrue);

      // Tap "Seleccionar mi Rol"
      final selectRoleBtn = find.text('Seleccionar mi Rol');
      await tester.ensureVisible(selectRoleBtn);
      await tester.tap(selectRoleBtn);
      await tester.pumpAndSettle();

      // Should now be on AgeVerificationScreen
      expect(find.text('¿Cuál es tu fecha de nacimiento?'), findsOneWidget);
    });

    testWidgets('AgeVerificationScreen allows adult (>= 18) to proceed to SelectRoleScreen',
        (WidgetTester tester) async {
      await tester.pumpWidget(createTestRouterApp(const AgeVerificationScreen()));
      await tester.pumpAndSettle();

      expect(find.text('¿Cuál es tu fecha de nacimiento?'), findsOneWidget);
      expect(find.text('Toca para seleccionar tu fecha'), findsOneWidget);

      // Verify Cake icon, calendar icon, chevron down and back arrow use #006042
      final cakeIcon = tester.widget<Icon>(find.byIcon(Icons.cake_rounded));
      expect(cakeIcon.color, const Color(0xFF006042));

      final calendarIcon = tester.widget<Icon>(find.byIcon(Icons.calendar_month_rounded));
      expect(calendarIcon.color, const Color(0xFF006042));

      final chevronIcon = tester.widget<Icon>(find.byIcon(Icons.keyboard_arrow_down_rounded));
      expect(chevronIcon.color, const Color(0xFF006042));

      final ageBackBtn = tester.widget<IconButton>(find.byType(IconButton));
      expect((ageBackBtn.icon as Icon).color, const Color(0xFF006042));

      // Simulate adult birthDate
      UserSession.birthDate = DateTime(1998, 6, 15);
      await tester.pumpWidget(createTestRouterApp(const AgeVerificationScreen()));
      await tester.pumpAndSettle();

      final continueElevatedBtn = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(continueElevatedBtn.style?.backgroundColor?.resolve({}), const Color(0xFF006042));

      final continueBtn = find.text('CONTINUAR');
      await tester.ensureVisible(continueBtn);
      await tester.tap(continueBtn);
      await tester.pumpAndSettle();

      // Now should be on SelectRoleScreen
      expect(find.text('¿Cómo quieres participar?'), findsOneWidget);
    });

    testWidgets('AgeVerificationScreen blocks underage (< 18) without adult consent, and allows when confirmed',
        (WidgetTester tester) async {
      final now = DateTime.now();
      UserSession.birthDate = DateTime(now.year - 16, now.month, now.day);
      await tester.pumpWidget(createTestRouterApp(const AgeVerificationScreen()));
      await tester.pumpAndSettle();

      // Underage warning should be visible
      expect(find.textContaining('Menor de 18 años'), findsOneWidget);
      expect(find.textContaining('Confirmo que un adulto responsable'), findsOneWidget);

      // Button should not navigate without checking consent
      final continueBtn = find.text('CONTINUAR');
      await tester.ensureVisible(continueBtn);
      await tester.tap(continueBtn);
      await tester.pumpAndSettle();

      // Still on AgeVerificationScreen
      expect(find.text('¿Cómo quieres participar?'), findsNothing);

      // Tap consent checkbox
      final checkbox = find.byType(Checkbox);
      expect(checkbox, findsOneWidget);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();

      // Now tap CONTINUE
      await tester.tap(continueBtn);
      await tester.pumpAndSettle();

      // Proceeds to SelectRoleScreen
      expect(find.text('¿Cómo quieres participar?'), findsOneWidget);
      expect(UserSession.hasAdultConsent, isTrue);
    });

    testWidgets('SelectRoleScreen sets role and marks first-time user complete',
        (WidgetTester tester) async {
      UserSession.birthDate = DateTime(1995, 5, 20);
      await tester.pumpWidget(createTestRouterApp(const SelectRoleScreen()));
      await tester.pumpAndSettle();

      expect(find.text('¿Cómo quieres participar?'), findsOneWidget);
      expect(find.text('Comprador'), findsWidgets);
      expect(find.text('Proveedor / Negociante'), findsWidgets);
      expect(find.text('CONTINUAR'), findsOneWidget);

      // Select Comprador
      await tester.tap(find.text('Comprador').first);
      await tester.pumpAndSettle();

      // Continue should be enabled
      final continueBtn = find.text('CONTINUAR');
      await tester.ensureVisible(continueBtn);
      await tester.tap(continueBtn);
      await tester.pump();

      // Role is now registered
      expect(UserSession.selectedRole, 'comprador');
      expect(UserSession.hasRole, isTrue);
      expect(UserSession.isFirstTimeUser, isFalse);
    });

    testWidgets('LoginScreen shows Terms & Privacy on first login, returns to login if rejected, and routes to WelcomeScreen when accepted',
        (WidgetTester tester) async {
      expect(UserSession.hasRole, isFalse);
      expect(UserSession.hasAcceptedLegalPolicies, isFalse);

      await tester.pumpWidget(createTestRouterApp(const LoginScreen()));
      await tester.pumpAndSettle();

      // Enter credentials
      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'user@mercadito.com');
      await tester.enterText(textFields.at(1), 'password123');

      final loginBtn = find.text('Iniciar Sesión');
      await tester.ensureVisible(loginBtn);
      await tester.tap(loginBtn);
      await tester.pumpAndSettle();

      // First-time login must show Terms & Conditions and Privacy Policy consent
      expect(find.byType(LegalConsentScreen), findsOneWidget);
      expect(find.text('Términos y Condiciones'), findsWidgets);
      expect(find.text('Política de Privacidad'), findsOneWidget);

      // Rejecting terms sends user back to LoginScreen without advancing
      final rejectBtn = find.byKey(const Key('reject_legal_consent_button'));
      await tester.ensureVisible(rejectBtn);
      await tester.tap(rejectBtn);
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
      expect(UserSession.hasAcceptedLegalPolicies, isFalse);

      // Try logging in again and accept terms
      await tester.ensureVisible(loginBtn);
      await tester.tap(loginBtn);
      await tester.pumpAndSettle();
      expect(find.byType(LegalConsentScreen), findsOneWidget);

      final acceptBtn = find.byKey(const Key('accept_legal_consent_button'));
      await tester.ensureVisible(acceptBtn);
      await tester.tap(acceptBtn);
      await tester.pumpAndSettle();

      // Accepted terms allow proceeding to WelcomeScreen carousel
      expect(UserSession.hasAcceptedLegalPolicies, isTrue);
      expect(find.textContaining('Bienvenido a'), findsOneWidget);
      expect(find.text('Empezar'), findsOneWidget);
    });
  });
}
