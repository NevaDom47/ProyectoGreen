import 'package:app_mercadito/data/global_state.dart';
import 'package:app_mercadito/models/auth_user_profile.dart';
import 'package:app_mercadito/repositories/auth_repository.dart';
import 'package:app_mercadito/screens/account_config_screen.dart';
import 'package:app_mercadito/services/auth_service.dart';
import 'package:app_mercadito/services/chat_service.dart';
import 'package:app_mercadito/services/user_session.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

class _DeleteAccountFakeAuthRepo implements IAuthRepository {
  int deleteAccountCalls = 0;
  int requestEmailChangeCalls = 0;
  int verifyEmailChangeOtpCalls = 0;
  int resendEmailChangeCalls = 0;
  int confirmEmailChangeFromLinkCalls = 0;
  String? lastRequestedEmail;
  String validOtpToken = '654321';
  bool linkConfirmedOnServer = false;
  AuthUserProfile? activeProfile;

  @override
  bool get isInitialized => true;
  @override
  String? get currentAuthUserId => activeProfile?.id;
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
      EmailSignUpResult(email: email, requiresEmailVerification: true);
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
        profile: AuthUserProfile(id: 'u2', username: username),
        recoveryCode: 'MERC-DEL1-1234',
      );
  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async =>
      AuthUserProfile(id: 'u1', email: email);
  @override
  Future<AuthUserProfile> signInWithUsername({
    required String username,
    required String password,
  }) async =>
      AuthUserProfile(id: 'u2', username: username);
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
      const UsernameRecoveryResult(newRecoveryCode: 'MERC-DEL2-5678');
  @override
  Future<AuthUserProfile?> fetchCurrentUserProfile({
    bool refreshAuthUser = false,
  }) async =>
      activeProfile;
  @override
  Future<void> requestEmailChange({required String newEmail}) async {
    requestEmailChangeCalls++;
    lastRequestedEmail = newEmail;
  }
  @override
  Future<EmailChangeVerificationResult> verifyEmailChangeOtp({
    required String newEmail,
    required String token,
  }) async {
    verifyEmailChangeOtpCalls++;
    if (token != validOtpToken) {
      throw const AppAuthException(
        AppAuthErrorCode.invalidOtp,
        'El código ingresado es incorrecto o ha expirado.',
      );
    }
    final updated = AuthUserProfile(
      id: activeProfile?.id ?? 'u-verified',
      authProvider: activeProfile?.authProvider ?? 'email',
      username: activeProfile?.username,
      fullName: activeProfile?.fullName ?? UserSession.fullName,
      email: newEmail,
      isEmailVerified: true,
    );
    activeProfile = updated;
    return EmailChangeVerificationResult(
      status: EmailChangeVerificationStatus.confirmed,
      profile: updated,
    );
  }
  @override
  Future<void> resendEmailChange({required String newEmail}) async {
    resendEmailChangeCalls++;
  }
  @override
  Future<EmailChangeVerificationResult> confirmEmailChangeFromLink({
    required String expectedNewEmail,
  }) async {
    confirmEmailChangeFromLinkCalls++;
    if (!linkConfirmedOnServer) {
      return const EmailChangeVerificationResult(
        status: EmailChangeVerificationStatus.pendingVerification,
      );
    }
    final updated = AuthUserProfile(
      id: activeProfile?.id ?? 'u-verified',
      authProvider: activeProfile?.authProvider ?? 'email',
      username: activeProfile?.username,
      fullName: activeProfile?.fullName ?? UserSession.fullName,
      email: expectedNewEmail,
      isEmailVerified: true,
    );
    activeProfile = updated;
    return EmailChangeVerificationResult(
      status: EmailChangeVerificationStatus.confirmed,
      profile: updated,
    );
  }
  @override
  Future<DateTime?> fetchProfileUpdatedAt() async => activeProfile?.updatedAt;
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
  Future<void> persistLegalConsent({required DateTime acceptedAt}) async {}
  @override
  Future<void> persistAccountProfile({String? fullName, String? phone}) async {}
  @override
  Future<void> deleteAccount() async {
    deleteAccountCalls++;
  }
  @override
  Future<void> signOut() async {}
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    UserSession.clear();
    AuthService.instance.resetForTesting();
  });

  tearDown(() {
    AuthService.instance.resetForTesting();
    ChatService.instance.resetToSeed();
  });

  group('AccountConfigScreen Widget Tests', () {
    testWidgets(
      'removes profile photo view and renders NOMBRE DE USUARIO + INACTIVO without overflow on compact and large widths (Light & Dark)',
      (tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final size in const [
          Size(320, 640),
          Size(360, 800),
          Size(1080, 2400),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
            await tester.runAsync(() async {
              await tester.pumpWidget(
                MaterialApp(
                  theme: theme,
                  home: const AccountConfigScreen(),
                ),
              );
              await GoogleFonts.pendingFonts();
            });
            await tester.pumpAndSettle();

            expect(find.text('Configuración de cuenta'), findsOneWidget);
            expect(find.text('INFORMACIÓN PERSONAL'), findsOneWidget);
            expect(find.text('Mateo Estrada'), findsOneWidget);
            expect(find.text('NOMBRE DE USUARIO'), findsOneWidget);
            expect(find.text('No disponible'), findsOneWidget);
            expect(find.text('INACTIVO'), findsOneWidget);
            expect(find.byKey(const Key('delete_account_tile')), findsOneWidget);

            // Profile photo view must be completely removed
            expect(find.byType(CircleAvatar), findsNothing);
            expect(find.byIcon(Icons.edit), findsNothing);
            expect(find.byIcon(Icons.edit_outlined), findsNothing);
            expect(tester.takeException(), isNull);
          }
        }
      },
    );

    testWidgets(
      'Eliminar cuenta enforces Terms & Privacy confirmation, calls deleteAccount, clears local data, and routes to /login',
      (tester) async {
        final fakeRepo = _DeleteAccountFakeAuthRepo();
        AuthService.instance.setRepositoryForTesting(fakeRepo);

        UserSession.authUserId = 'uuid-to-delete';
        UserSession.fullName = 'Jose Miguel';
        UserSession.email = 'jose@mercadito.do';
        UserSession.selectedRole = 'comprador';

        final savedFavorites = List<Map<String, dynamic>>.from(globalFavorites.value);
        final savedProviders = List<Map<String, dynamic>>.from(globalFavoriteProviders.value);
        final savedBuyers = List<Map<String, dynamic>>.from(globalFavoriteBuyers.value);
        final savedSellers = List<Map<String, dynamic>>.from(globalFollowedSellers.value);
        final savedOrders = List<Map<String, dynamic>>.from(globalOrders.value);
        addTearDown(() {
          globalFavorites.value = savedFavorites;
          globalFavoriteProviders.value = savedProviders;
          globalFavoriteBuyers.value = savedBuyers;
          globalFollowedSellers.value = savedSellers;
          globalOrders.value = savedOrders;
        });

        final router = GoRouter(
          initialLocation: '/account-config',
          routes: [
            GoRoute(
              path: '/account-config',
              builder: (context, state) => const AccountConfigScreen(),
            ),
            GoRoute(
              path: '/login',
              builder: (context, state) =>
                  const Scaffold(body: Text('Login Route')),
            ),
            GoRoute(
              path: '/legal-policies',
              builder: (context, state) =>
                  const Scaffold(body: Text('Legal Policies Route')),
            ),
          ],
        );

        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          );
          await GoogleFonts.pendingFonts();
        });
        await tester.pumpAndSettle();

        final deleteTile = find.byKey(const Key('delete_account_tile'));
        await tester.ensureVisible(deleteTile);
        await tester.tap(deleteTile);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('delete_account_confirmation_sheet')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Qué se elimina permanentemente:', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('Qué podría conservarse:', findRichText: true),
          findsOneWidget,
        );

        // Must fail validation if checkbox is unchecked
        final confirmBtn = find.byKey(const Key('confirm_delete_account_button'));
        await tester.ensureVisible(confirmBtn);
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Debes confirmar que entiendes'),
          findsOneWidget,
        );
        expect(fakeRepo.deleteAccountCalls, 0);

        // Check box, but leave ELIMINAR empty -> shows field error
        final checkbox = find.byKey(const Key('delete_account_terms_checkbox'));
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pumpAndSettle();

        await tester.ensureVisible(confirmBtn);
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();
        expect(
          find.text('Escribe ELIMINAR exactamente para continuar.'),
          findsOneWidget,
        );
        expect(fakeRepo.deleteAccountCalls, 0);

        // Type ELIMINAR and confirm -> deletes remote account, wipes local state, navigates to /login
        await tester.enterText(
          find.byKey(const Key('delete_account_confirm_input')),
          'ELIMINAR',
        );
        await tester.ensureVisible(confirmBtn);
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();

        expect(fakeRepo.deleteAccountCalls, 1);
        expect(UserSession.authUserId, isNull);
        expect(UserSession.email, isNull);
        expect(globalFavorites.value, isEmpty);
        expect(globalOrders.value, isEmpty);
        expect(ChatService.instance.chatsNotifier.value, isEmpty);
        expect(find.text('Login Route'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'email and google profiles mark NOMBRE DE USUARIO as unavailable and non-interactive',
      (tester) async {
        for (final provider in const ['email', 'google']) {
          UserSession.clear();
          UserSession.authUserId = 'u-$provider';
          UserSession.authProvider = provider;
          UserSession.fullName = 'Ana Campo';
          UserSession.email = 'ana@mercadito.do';
          UserSession.isEmailVerified = true;

          await tester.runAsync(() async {
            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme,
                home: const AccountConfigScreen(),
              ),
            );
            await GoogleFonts.pendingFonts();
          });
          await tester.pumpAndSettle();

          expect(find.text('No disponible'), findsOneWidget);
          expect(find.text('INACTIVO'), findsOneWidget);
          await tester.tap(find.text('No disponible'));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('email_change_verification_modal')),
            findsNothing,
          );
          expect(find.textContaining('Editar '), findsNothing);
        }
      },
    );

    testWidgets(
      'changing email requires verification: cancelling or unverified check never mutates email, while valid OTP applies change',
      (tester) async {
        final fakeRepo = _DeleteAccountFakeAuthRepo()
          ..activeProfile = const AuthUserProfile(
            id: 'u-email-1',
            authProvider: 'email',
            fullName: 'Lucia Vega',
            email: 'viejo@agro-mail.com',
            isEmailVerified: true,
          );
        AuthService.instance.setRepositoryForTesting(fakeRepo);

        UserSession.authUserId = 'u-email-1';
        UserSession.authProvider = 'email';
        UserSession.fullName = 'Lucia Vega';
        UserSession.email = 'viejo@agro-mail.com';
        UserSession.isEmailVerified = true;

        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const AccountConfigScreen(),
            ),
          );
          await GoogleFonts.pendingFonts();
        });
        await tester.pumpAndSettle();

        // Open email verification sheet
        await tester.tap(find.text('viejo@agro-mail.com'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('email_change_verification_modal')),
          findsOneWidget,
        );

        // Request change to new email
        await tester.enterText(
          find.byKey(const Key('email_change_input')),
          'nuevo@agro-mail.com',
        );
        await tester.tap(
          find.byKey(const Key('send_email_change_verification_button')),
        );
        await tester.pumpAndSettle();
        expect(fakeRepo.requestEmailChangeCalls, 1);
        expect(fakeRepo.lastRequestedEmail, 'nuevo@agro-mail.com');

        // Checking link before server confirms must NOT apply change
        await tester.tap(
          find.byKey(const Key('confirm_email_change_link_button')),
        );
        await tester.pumpAndSettle();
        expect(fakeRepo.confirmEmailChangeFromLinkCalls, 1);
        expect(find.textContaining('aún no ha sido verificado'), findsOneWidget);
        expect(UserSession.email, 'viejo@agro-mail.com');

        // Cancelling before verification must preserve old email
        await tester.tap(find.byKey(const Key('cancel_email_change_button')));
        await tester.pumpAndSettle();
        expect(find.text('viejo@agro-mail.com'), findsOneWidget);
        expect(find.text('nuevo@agro-mail.com'), findsNothing);
        expect(UserSession.email, 'viejo@agro-mail.com');

        // Re-open, enter invalid OTP first (does not apply), then valid OTP (applies)
        await tester.tap(find.text('viejo@agro-mail.com'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('email_change_input')),
          'nuevo@agro-mail.com',
        );
        await tester.tap(
          find.byKey(const Key('send_email_change_verification_button')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('email_change_otp_input')),
          '111111',
        );
        await tester.tap(
          find.byKey(const Key('verify_email_change_otp_button')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('incorrecto'), findsOneWidget);
        expect(UserSession.email, 'viejo@agro-mail.com');

        await tester.enterText(
          find.byKey(const Key('email_change_otp_input')),
          '654321',
        );
        await tester.tap(
          find.byKey(const Key('verify_email_change_otp_button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('email_change_verification_modal')),
          findsNothing,
        );
        expect(find.text('nuevo@agro-mail.com'), findsOneWidget);
        expect(find.text('VERIFICADO'), findsOneWidget);
        expect(UserSession.email, 'nuevo@agro-mail.com');
        expect(UserSession.isEmailVerified, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'username profile keeps username active and allows associating + verifying an email for password recovery across widths',
      (tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final size in const [
          Size(320, 640),
          Size(360, 800),
          Size(1080, 2400),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final fakeRepo = _DeleteAccountFakeAuthRepo()
            ..activeProfile = const AuthUserProfile(
              id: 'u-user-1',
              authProvider: 'username',
              username: 'carlos_agro',
              fullName: 'Carlos Agro',
              email: null,
              isEmailVerified: false,
            );
          AuthService.instance.setRepositoryForTesting(fakeRepo);

          UserSession.clear();
          UserSession.authUserId = 'u-user-1';
          UserSession.authProvider = 'username';
          UserSession.username = 'carlos_agro';
          UserSession.fullName = 'Carlos Agro';
          UserSession.email = null;
          UserSession.isEmailVerified = false;

          await tester.runAsync(() async {
            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme,
                home: const AccountConfigScreen(),
              ),
            );
            await GoogleFonts.pendingFonts();
          });
          await tester.pumpAndSettle();

          expect(find.text('@carlos_agro'), findsOneWidget);
          expect(find.text('INACTIVO'), findsNothing);
          expect(find.text('Sin correo asociado'), findsOneWidget);
          expect(find.text('SIN ASOCIAR'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        // Complete email association on 360x800
        tester.view.physicalSize = const Size(360, 800);
        final fakeRepo = _DeleteAccountFakeAuthRepo()
          ..activeProfile = const AuthUserProfile(
            id: 'u-user-1',
            authProvider: 'username',
            username: 'carlos_agro',
            fullName: 'Carlos Agro',
            email: null,
            isEmailVerified: false,
          );
        AuthService.instance.setRepositoryForTesting(fakeRepo);

        UserSession.clear();
        UserSession.authUserId = 'u-user-1';
        UserSession.authProvider = 'username';
        UserSession.username = 'carlos_agro';
        UserSession.fullName = 'Carlos Agro';
        UserSession.email = null;
        UserSession.isEmailVerified = false;

        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.darkTheme,
              home: const AccountConfigScreen(),
            ),
          );
          await GoogleFonts.pendingFonts();
        });
        await tester.pumpAndSettle();

        await tester.tap(find.text('Sin correo asociado'));
        await tester.pumpAndSettle();
        expect(find.text('Asociar correo electrónico'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('email_change_input')),
          'carlos@mercadito.do',
        );
        await tester.tap(
          find.byKey(const Key('send_email_change_verification_button')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('email_change_otp_input')),
          '654321',
        );
        await tester.tap(
          find.byKey(const Key('verify_email_change_otp_button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('carlos@mercadito.do'), findsOneWidget);
        expect(find.text('@carlos_agro'), findsOneWidget);
        expect(find.text('VERIFICADO'), findsOneWidget);
        expect(find.text('SIN ASOCIAR'), findsNothing);
        expect(UserSession.authProvider, 'username');
        expect(UserSession.username, 'carlos_agro');
        expect(UserSession.email, 'carlos@mercadito.do');
        expect(UserSession.isEmailVerified, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
