import 'package:app_mercadito/models/auth_user_profile.dart';
import 'package:app_mercadito/repositories/auth_repository.dart';
import 'package:app_mercadito/screens/age_verification_screen.dart';
import 'package:app_mercadito/screens/buyer_onboarding_screen.dart';
import 'package:app_mercadito/screens/legal_consent_screen.dart';
import 'package:app_mercadito/screens/login_screen.dart';
import 'package:app_mercadito/screens/select_role_screen.dart';
import 'package:app_mercadito/screens/splash_screen.dart';
import 'package:app_mercadito/screens/welcome_screen.dart';
import 'package:app_mercadito/services/auth_service.dart';
import 'package:app_mercadito/services/tutorial_service.dart';
import 'package:app_mercadito/services/user_profile_cache_service.dart';
import 'package:app_mercadito/services/user_session.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

class _OnboardingCacheFakeRepo implements IAuthRepository {
  AuthUserProfile? serverProfile;
  DateTime? serverUpdatedAt;
  String? signedInUid;

  int fetchProfileCalls = 0;
  int fetchUpdatedAtCalls = 0;
  int persistConsentCalls = 0;
  int persistWelcomeCalls = 0;
  int persistAgeCalls = 0;
  int persistRoleCalls = 0;
  int completeBuyerCalls = 0;
  int completeProviderCalls = 0;
  int markTutorialsCalls = 0;
  final List<List<String>> tutorialBatchesSent = <List<String>>[];
  bool failNextTutorialSync = false;

  @override
  bool get isInitialized => true;

  @override
  String? get currentAuthUserId => signedInUid;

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
      serverProfile!;

  @override
  Future<void> resendSignupConfirmation({required String email}) async {}

  @override
  Future<UsernameRegistrationResult> registerWithUsername({
    required String username,
    required String password,
  }) async =>
      UsernameRegistrationResult(
        profile: serverProfile!,
        recoveryCode: 'MERC-1111-2222',
      );

  @override
  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    fetchProfileCalls++;
    signedInUid = serverProfile?.id ?? 'uid-1';
    return serverProfile!;
  }

  @override
  Future<AuthUserProfile> signInWithUsername({
    required String username,
    required String password,
  }) async {
    fetchProfileCalls++;
    signedInUid = serverProfile?.id ?? 'uid-user-1';
    return serverProfile!;
  }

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
      const UsernameRecoveryResult(newRecoveryCode: 'MERC-3333-4444');

  @override
  Future<AuthUserProfile?> fetchCurrentUserProfile({
    bool refreshAuthUser = false,
  }) async {
    fetchProfileCalls++;
    return serverProfile;
  }

  @override
  Future<DateTime?> fetchProfileUpdatedAt() async {
    fetchUpdatedAtCalls++;
    return serverUpdatedAt ?? serverProfile?.updatedAt;
  }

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
    if (serverProfile != null) {
      serverProfile = serverProfile!.copyWith(
        hasAcceptedTerms: true,
        termsAcceptedAt: acceptedAt,
        privacyAcceptedAt: acceptedAt,
      );
    }
  }

  @override
  Future<DateTime?> persistWelcomeSeen() async {
    persistWelcomeCalls++;
    final ts = DateTime.utc(2026, 12, 13, 18, 0);
    if (serverProfile != null) {
      serverProfile = serverProfile!.copyWith(
        hasSeenWelcome: true,
        updatedAt: ts,
      );
    }
    return ts;
  }

  @override
  Future<DateTime?> persistAgeVerification({
    required DateTime birthDate,
    required bool hasAdultConsent,
  }) async {
    persistAgeCalls++;
    final ts = DateTime.utc(2026, 12, 13, 18, 1);
    if (serverProfile != null) {
      serverProfile = serverProfile!.copyWith(
        birthDate: birthDate,
        hasAdultConsent: hasAdultConsent,
        hasSeenWelcome: true,
        updatedAt: ts,
      );
    }
    return ts;
  }

  @override
  Future<DateTime?> persistSelectedRole({required String role}) async {
    persistRoleCalls++;
    final ts = DateTime.utc(2026, 12, 13, 18, 2);
    if (serverProfile != null) {
      serverProfile = serverProfile!.copyWith(
        role: role,
        hasSeenWelcome: true,
        updatedAt: ts,
      );
    }
    return ts;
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
    completeBuyerCalls++;
    final ts = DateTime.utc(2026, 12, 13, 18, 3);
    serverProfile = (serverProfile ?? const AuthUserProfile(id: 'uid-buyer-1'))
        .copyWith(
      publicCode: 'BUY-00000042',
      role: 'comprador',
      fullName: fullName,
      phone: phone,
      country: country,
      stateProvince: stateProvince,
      streetAddress: streetAddress,
      profilePictureUrl: profilePictureUrl,
      birthDate: birthDate ?? serverProfile?.birthDate,
      hasAdultConsent: hasAdultConsent ?? serverProfile?.hasAdultConsent ?? true,
      hasAcceptedTerms: true,
      hasSeenWelcome: true,
      isBuyerOnboarded: true,
      onboardingCompletedAt: ts,
      updatedAt: ts,
    );
    return serverProfile;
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
    completeProviderCalls++;
    final ts = DateTime.utc(2026, 12, 13, 18, 4);
    serverProfile = (serverProfile ?? const AuthUserProfile(id: 'uid-prov-1'))
        .copyWith(
      publicCode: 'PROV-00000017',
      role: 'proveedor',
      fullName: commercialName,
      commercialName: commercialName,
      phone: phone,
      specialty: specialty,
      salesType: salesType,
      businessDescription: businessDescription,
      country: country,
      stateProvince: stateProvince,
      streetAddress: streetAddress,
      profilePictureUrl: profilePictureUrl,
      bannerPictureUrl: bannerPictureUrl,
      weeklySchedule: weeklySchedule,
      birthDate: birthDate ?? serverProfile?.birthDate,
      hasAdultConsent: hasAdultConsent ?? serverProfile?.hasAdultConsent ?? true,
      hasAcceptedTerms: true,
      hasSeenWelcome: true,
      isProviderOnboarded: true,
      onboardingCompletedAt: ts,
      updatedAt: ts,
    );
    return serverProfile;
  }

  @override
  Future<DateTime?> markTutorialsSeen(List<String> tutorialKeys) async {
    if (failNextTutorialSync) {
      failNextTutorialSync = false;
      throw Exception('offline');
    }
    markTutorialsCalls++;
    tutorialBatchesSent.add(List<String>.from(tutorialKeys));
    final ts = DateTime.utc(2026, 12, 13, 18, 5);
    if (serverProfile != null) {
      final merged = <String>{
        ...serverProfile!.completedTutorials,
        ...tutorialKeys,
      }.toList()
        ..sort();
      serverProfile = serverProfile!.copyWith(
        completedTutorials: merged,
        updatedAt: ts,
      );
    }
    return ts;
  }

  @override
  Future<String?> uploadProfileImage({
    required String localFilePath,
    required String kind,
  }) async =>
      'https://wtloprillcxigkoyniuw.supabase.co/storage/v1/object/public/user-media/$kind.jpg';

  @override
  Future<void> persistAccountProfile({String? fullName, String? phone}) async {}

  @override
  Future<void> deleteAccount() async {
    signedInUid = null;
    serverProfile = null;
  }

  @override
  Future<void> signOut() async {
    signedInUid = null;
  }
}

GoRouter _buildFlowRouter({String initialLocation = '/splash'}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: '/legal-consent',
        builder: (_, _) => const LegalConsentScreen(),
      ),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(
        path: '/age-verification',
        builder: (_, _) => const AgeVerificationScreen(),
      ),
      GoRoute(
        path: '/select-role',
        builder: (_, _) => const SelectRoleScreen(),
      ),
      GoRoute(
        path: '/buyer-onboarding',
        builder: (_, _) => const BuyerOnboardingScreen(),
      ),
      GoRoute(
        path: '/provider-onboarding',
        builder: (_, _) => const Scaffold(body: Text('Provider Onboarding Route')),
      ),
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('Home Feed Route')),
      ),
    ],
  );
}

void main() {
  late InMemoryCacheStore memoryStore;
  late DateTime now;
  late UserProfileCacheService cacheService;
  late _OnboardingCacheFakeRepo fakeRepo;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    UserSession.clear();
    memoryStore = InMemoryCacheStore();
    now = DateTime.utc(2026, 12, 13, 18, 0);
    cacheService = UserProfileCacheService(
      store: memoryStore,
      ttl: const Duration(minutes: 30),
      clock: () => now,
    );
    fakeRepo = _OnboardingCacheFakeRepo();
    AuthService.instance.setRepositoryForTesting(fakeRepo);
    AuthService.instance.setCacheServiceForTesting(cacheService);
  });

  tearDown(() {
    AuthService.instance.resetForTesting();
    UserSession.clear();
  });

  group('Mobile Cache, First-Time Onboarding & Tutorials Persistence Tests', () {
    test(
      'Cache-First initializeSupabase skips server when cache is fresh and onboarding complete',
      () async {
        final completeProfile = AuthUserProfile(
          id: 'uid-cached-1',
          publicCode: 'BUY-00000010',
          role: 'comprador',
          fullName: 'Lucia Torres',
          email: 'lucia@campo.do',
          phone: '+1 8095550101',
          country: 'República Dominicana',
          stateProvince: 'La Vega',
          birthDate: DateTime(1994, 4, 12),
          hasAdultConsent: true,
          hasAcceptedTerms: true,
          termsAcceptedAt: DateTime.utc(2026, 12, 10),
          hasSeenWelcome: true,
          isBuyerOnboarded: true,
          completedTutorials: const ['nav', 'tasks'],
          updatedAt: DateTime.utc(2026, 12, 13, 17, 50),
        );

        await cacheService.writeProfile(
          completeProfile,
          serverUpdatedAt: completeProfile.updatedAt,
        );
        fakeRepo.signedInUid = 'uid-cached-1';
        fakeRepo.serverProfile = completeProfile;

        await AuthService.instance.initializeSupabase();

        // 0 unnecessary server requests while cache is fresh!
        expect(fakeRepo.fetchProfileCalls, 0);
        expect(fakeRepo.fetchUpdatedAtCalls, 0);
        expect(UserSession.publicCode, 'BUY-00000010');
        expect(UserSession.currentUserId, 'BUY-00000010');
        expect(UserSession.fullName, 'Lucia Torres');
        expect(UserSession.phone, '+1 8095550101');
        expect(UserSession.state, 'La Vega');
        expect(UserSession.hasAcceptedLegalPolicies, isTrue);
        expect(UserSession.hasSeenNavTutorial, isTrue);
        expect(UserSession.hasSeenTasksTutorial, isTrue);
        expect(AuthService.instance.resolvePostAuthRoute(), '/home');
      },
    );

    test(
      'Expired cache checks updated_at only and avoids full download when unchanged; fetches when server is newer',
      () async {
        final serverTs = DateTime.utc(2026, 12, 13, 17, 50);
        final completeProfile = AuthUserProfile(
          id: 'uid-ttl-1',
          publicCode: 'PROV-00000005',
          role: 'proveedor',
          fullName: 'Finca Verde',
          commercialName: 'Finca Verde',
          specialty: 'Frutas y verduras',
          salesType: 'Ambos',
          hasAcceptedTerms: true,
          hasSeenWelcome: true,
          isProviderOnboarded: true,
          completedTutorials: const ['nav', 'add_product'],
          weeklySchedule: const [
            UserScheduleSlot(
              dayOfWeek: 1,
              dayName: 'Lunes',
              isActive: true,
              openHour: 7,
              openMinute: 30,
              closeHour: 17,
              closeMinute: 0,
            ),
          ],
          updatedAt: serverTs,
        );

        await cacheService.writeProfile(
          completeProfile,
          serverUpdatedAt: serverTs,
        );
        fakeRepo.signedInUid = 'uid-ttl-1';
        fakeRepo.serverProfile = completeProfile;
        fakeRepo.serverUpdatedAt = serverTs;

        // Advance clock past 30-min TTL
        now = now.add(const Duration(minutes: 45));
        await AuthService.instance.initializeSupabase();

        expect(fakeRepo.fetchUpdatedAtCalls, 1);
        expect(fakeRepo.fetchProfileCalls, 0);
        expect(UserSession.specialty, 'Frutas y verduras');
        expect(UserSession.hasSeenAddProductTutorial, isTrue);

        // Cache should be fresh again after conditional validation
        await AuthService.instance.initializeSupabase();
        expect(fakeRepo.fetchUpdatedAtCalls, 1);
        expect(fakeRepo.fetchProfileCalls, 0);

        // Server receives an update later and TTL expires -> full fetch runs
        final newerTs = DateTime.utc(2026, 12, 13, 20, 0);
        fakeRepo.serverUpdatedAt = newerTs;
        fakeRepo.serverProfile = completeProfile.copyWith(
          fullName: 'Finca Verde Renovada',
          commercialName: 'Finca Verde Renovada',
          updatedAt: newerTs,
        );
        now = now.add(const Duration(minutes: 45));
        await AuthService.instance.initializeSupabase();

        expect(fakeRepo.fetchUpdatedAtCalls, 2);
        expect(fakeRepo.fetchProfileCalls, 1);
        expect(UserSession.fullName, 'Finca Verde Renovada');
      },
    );

    test(
      'resolvePostAuthRoute resumes at the exact pending step and routes returning users straight to /home',
      () {
        UserSession.authUserId = 'u1';
        expect(AuthService.instance.resolvePostAuthRoute(), '/legal-consent');

        UserSession.acceptLegalPolicies();
        expect(AuthService.instance.resolvePostAuthRoute(), '/welcome');

        UserSession.hasSeenWelcome = true;
        expect(
          AuthService.instance.resolvePostAuthRoute(),
          '/age-verification',
        );

        UserSession.birthDate = DateTime(1995, 5, 10);
        expect(AuthService.instance.resolvePostAuthRoute(), '/select-role');

        UserSession.selectedRole = 'comprador';
        expect(
          AuthService.instance.resolvePostAuthRoute(),
          '/buyer-onboarding',
        );

        UserSession.isBuyerOnboarded = true;
        expect(AuthService.instance.resolvePostAuthRoute(), '/home');
      },
    );

    test(
      'Tutorials deduplicate calls, queue when offline, flush on reconnect, and stay hidden on 2nd login',
      () async {
        final profile = AuthUserProfile(
          id: 'uid-tut-1',
          publicCode: 'BUY-00000099',
          role: 'comprador',
          hasAcceptedTerms: true,
          hasSeenWelcome: true,
          isBuyerOnboarded: true,
          updatedAt: DateTime.utc(2026, 12, 13, 18, 0),
        );
        fakeRepo.signedInUid = 'uid-tut-1';
        fakeRepo.serverProfile = profile;
        await AuthService.instance.signInWithEmail(
          email: 't@campo.do',
          password: 'password123',
        );

        // First view succeeds & calls server once
        await AuthService.instance.markTutorialSeen('nav');
        await AuthService.instance.markTutorialSeen('nav');
        expect(fakeRepo.markTutorialsCalls, 1);
        expect(UserSession.hasSeenNavTutorial, isTrue);

        // Second tutorial occurs while offline -> queued locally
        fakeRepo.failNextTutorialSync = true;
        await AuthService.instance.markTutorialSeen('tasks');
        expect(UserSession.hasSeenTasksTutorial, isTrue);
        expect(await cacheService.readPendingTutorials('uid-tut-1'), ['tasks']);

        // Simulate signOut (PII profile cleared) and 2nd login -> local tutorials + server flush
        await AuthService.instance.signOut();
        expect(await cacheService.readCachedProfile('uid-tut-1'), isNull);
        expect(UserSession.hasSeenNavTutorial, isFalse);

        fakeRepo.signedInUid = 'uid-tut-1';
        await AuthService.instance.signInWithEmail(
          email: 't@campo.do',
          password: 'password123',
        );
        await Future<void>.delayed(Duration.zero);

        expect(UserSession.hasSeenNavTutorial, isTrue);
        expect(UserSession.hasSeenTasksTutorial, isTrue);
        expect(await cacheService.readPendingTutorials('uid-tut-1'), isEmpty);
        expect(
          fakeRepo.tutorialBatchesSent.any((b) => b.contains('tasks')),
          isTrue,
        );

        // deleteAccount clears both active cache and local tutorials
        await AuthService.instance.deleteAccount();
        expect(await cacheService.readLocalTutorials('uid-tut-1'), isEmpty);
        expect(await cacheService.readPendingTutorials('uid-tut-1'), isEmpty);
      },
    );

    testWidgets(
      '1st-time buyer flow collects all onboarding data, persists to Supabase + cache, and 2nd launch skips directly to /home',
      (tester) async {
        final newUser = AuthUserProfile(
          id: 'uid-flow-1',
          authProvider: 'email',
          email: 'nuevo@campo.do',
          fullName: 'nuevo',
          isEmailVerified: true,
          hasAcceptedTerms: false,
          hasSeenWelcome: false,
          updatedAt: DateTime.utc(2026, 12, 13, 18, 0),
        );
        fakeRepo.serverProfile = newUser;

        final router = _buildFlowRouter(initialLocation: '/login');
        tester.view.physicalSize = const Size(412, 915);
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

        // 1. Login with first-time account
        await tester.enterText(find.byType(TextField).at(0), 'nuevo@campo.do');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.tap(find.text('Iniciar Sesión'));
        await tester.pumpAndSettle();

        // 2. Terms & Privacy gate
        expect(find.byType(LegalConsentScreen), findsOneWidget);
        final acceptBtn = find.byKey(const Key('accept_legal_consent_button'));
        await tester.ensureVisible(acceptBtn);
        await tester.tap(acceptBtn);
        await tester.pumpAndSettle();
        expect(fakeRepo.persistConsentCalls, 1);

        // 3. Welcome screen -> Skip
        expect(find.byType(WelcomeScreen), findsOneWidget);
        await tester.tap(find.text('Saltar'));
        await tester.pumpAndSettle();
        expect(fakeRepo.persistWelcomeCalls, 1);

        // 4. Age Verification -> open DatePicker (defaults to age 20) & confirm
        expect(find.byType(AgeVerificationScreen), findsOneWidget);
        await tester.tap(find.text('Toca para seleccionar tu fecha'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('CONFIRMAR'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('CONTINUAR'));
        await tester.pumpAndSettle();
        expect(fakeRepo.persistAgeCalls, 1);

        // 5. Select Role -> Comprador
        expect(find.byType(SelectRoleScreen), findsOneWidget);
        await tester.tap(find.text('Comprador').first);
        await tester.pumpAndSettle();
        final continueRoleBtn = find.text('CONTINUAR');
        await tester.ensureVisible(continueRoleBtn);
        await tester.tap(continueRoleBtn);
        await tester.pumpAndSettle();
        expect(fakeRepo.persistRoleCalls, 1);

        // 6. Buyer Onboarding (Steps 1 -> 2 -> 3 -> Home)
        expect(find.byType(BuyerOnboardingScreen), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(0), 'Ana Maria Perez');
        await tester.enterText(find.byType(TextField).at(1), '8095551234');
        await tester.tap(find.text('CONTINUAR'));
        await tester.pumpAndSettle();

        // Step 2: select province (Tap PROVINCIA O ESTADO field -> pick Azua)
        expect(find.text('Ubicación'), findsOneWidget);
        await tester.tap(find.byType(TextFormField).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Azua').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('CONTINUAR'));
        await tester.pumpAndSettle();

        // Step 3: Complete Profile -> Home
        await tester.tap(find.text('COMPLETAR PERFIL'));
        await tester.pumpAndSettle();

        expect(find.text('Home Feed Route'), findsOneWidget);
        expect(fakeRepo.completeBuyerCalls, 1);
        expect(UserSession.publicCode, 'BUY-00000042');
        expect(UserSession.fullName, 'Ana Maria Perez');
        expect(UserSession.state, 'Azua');
        expect(UserSession.isBuyerOnboarded, isTrue);

        // Simulate marking nav tutorial seen on Home
        TutorialService().showNavTutorial(
          tester.element(find.text('Home Feed Route')),
          homeKey: GlobalKey(),
          mapKey: GlobalKey(),
          marketKey: GlobalKey(),
          providersKey: GlobalKey(),
          chatsKey: GlobalKey(),
        );
        await tester.pump();

        // 7. Reopen app (2nd launch from SplashScreen) with cleared memory ->
        // initializeSupabase hydrates from mobile cache with 0 server fetches and lands directly in /home!
        UserSession.clear();
        fakeRepo.fetchProfileCalls = 0;
        await AuthService.instance.initializeSupabase();

        expect(fakeRepo.fetchProfileCalls, 0);
        expect(UserSession.fullName, 'Ana Maria Perez');
        expect(UserSession.hasSeenNavTutorial, isTrue);

        final router2 = _buildFlowRouter(initialLocation: '/splash');
        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router2,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 3000));
        await tester.pumpAndSettle();

        expect(find.text('Home Feed Route'), findsOneWidget);
        expect(find.byType(WelcomeScreen), findsNothing);
        expect(find.byType(LegalConsentScreen), findsNothing);
      },
    );

    test(
      'completeProviderOnboarding persists provider details + weekly schedule in cache and routes 2nd login to /home',
      () async {
        final newProvider = AuthUserProfile(
          id: 'uid-prov-1',
          authProvider: 'username',
          username: 'finca_sur',
          hasAcceptedTerms: true,
          hasSeenWelcome: true,
          birthDate: DateTime(1988, 3, 21),
          hasAdultConsent: true,
          updatedAt: DateTime.utc(2026, 12, 13, 18, 0),
        );
        fakeRepo.signedInUid = 'uid-prov-1';
        fakeRepo.serverProfile = newProvider;
        await AuthService.instance.signInWithUsername(
          username: 'finca_sur',
          password: 'password123',
        );

        await AuthService.instance.completeProviderOnboarding(
          commercialName: 'Finca del Sur SRL',
          phone: '+1 8095559876',
          specialty: 'Frutas y verduras',
          salesType: 'Mayorista',
          businessDescription: 'Producción fresca de Constanza.',
          country: 'República Dominicana',
          stateProvince: 'La Vega',
          streetAddress: 'Carretera Tireo Km 4',
          profilePictureUrl: 'https://example.com/avatar.jpg',
          bannerPictureUrl: 'https://example.com/banner.jpg',
        );

        expect(fakeRepo.completeProviderCalls, 1);
        expect(UserSession.publicCode, 'PROV-00000017');
        expect(UserSession.currentUserId, 'PROV-00000017');
        expect(UserSession.isProviderOnboarded, isTrue);
        expect(UserSession.specialty, 'Frutas y verduras');
        expect(UserSession.salesType, 'Mayorista');
        expect(AuthService.instance.resolvePostAuthRoute(), '/home');

        // Reinitialize from mobile cache with 0 server fetches -> preserves schedule & business fields
        UserSession.clear();
        fakeRepo.fetchProfileCalls = 0;
        await AuthService.instance.initializeSupabase();

        expect(fakeRepo.fetchProfileCalls, 0);
        expect(UserSession.publicCode, 'PROV-00000017');
        expect(UserSession.fullName, 'Finca del Sur SRL');
        expect(UserSession.specialty, 'Frutas y verduras');
        expect(UserSession.streetAddress, 'Carretera Tireo Km 4');
        expect(UserSession.currentWeeklySchedule.length, 7);
        expect(AuthService.instance.resolvePostAuthRoute(), '/home');
      },
    );
  });
}
