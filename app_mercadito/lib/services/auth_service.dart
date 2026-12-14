import 'dart:async';
import 'package:flutter/foundation.dart';
import '../data/global_state.dart';
import '../models/auth_user_profile.dart';
import '../repositories/auth_repository.dart';
import 'chat_service.dart';
import 'user_profile_cache_service.dart';
import 'user_session.dart';

/// Servicio singleton de autenticación que coordina [IAuthRepository],
/// caché móvil [UserProfileCacheService] y [UserSession].
class AuthService {
  AuthService._internal();

  static final AuthService instance = AuthService._internal();

  IAuthRepository _repository = SupabaseAuthRepository();
  UserProfileCacheService _cache = UserProfileCacheService.instance;

  bool get isInitialized => _repository.isInitialized;

  Stream<AuthUserProfile?> get onSignedInProfile =>
      _repository.onSignedInProfile;

  Stream<bool> get onPasswordRecovery => _repository.onPasswordRecovery;

  @visibleForTesting
  void setRepositoryForTesting(IAuthRepository repository) {
    _repository = repository;
  }

  @visibleForTesting
  void setCacheServiceForTesting(UserProfileCacheService cacheService) {
    _cache = cacheService;
  }

  @visibleForTesting
  void resetForTesting() {
    _repository = SupabaseAuthRepository();
    _cache = UserProfileCacheService.instance;
    _cache.resetToDefaultStore();
  }

  /// Inicializa Supabase en modo Cache-First + TTL + validación condicional
  /// por `updated_at` para evitar descargas innecesarias en el móvil.
  Future<void> initializeSupabase() async {
    try {
      await _repository.initialize();
      final uid = _repository.currentAuthUserId;
      if (uid == null) return;

      final cached = await _cache.readCachedProfile(uid);
      if (cached != null) {
        applyProfileToSession(cached.profile);
      }

      final localTutorials = await _cache.readLocalTutorials(uid);
      if (localTutorials.isNotEmpty) {
        UserSession.applyCompletedTutorials(localTutorials);
      }

      await _flushPendingTutorials(uid);

      if (cached != null &&
          _cache.isCacheFresh(cached) &&
          cached.profile.isOnboardingComplete) {
        return;
      }

      if (cached != null) {
        final remoteUpdatedAt = await _repository.fetchProfileUpdatedAt();
        if (remoteUpdatedAt != null &&
            cached.serverUpdatedAt != null &&
            !remoteUpdatedAt.toUtc().isAfter(cached.serverUpdatedAt!.toUtc())) {
          await _cache.touchCachedAt(uid, serverUpdatedAt: remoteUpdatedAt);
          return;
        }
      }

      final profile = await _repository.fetchCurrentUserProfile();
      if (profile != null) {
        final merged = await _mergeWithLocalTutorials(profile);
        applyProfileToSession(merged);
        await _cache.writeProfile(merged, serverUpdatedAt: merged.updatedAt);
      }
    } catch (e) {
      debugPrint('Supabase init deferred/offline: $e');
    }
  }

  Future<GoogleAuthResult> signInWithGoogle() async {
    final result = await _repository.signInWithGoogle();
    if (result.status == GoogleAuthStatus.authenticated &&
        result.profile != null) {
      final hydrated = await _hydrateAndCacheProfile(result.profile!);
      return GoogleAuthResult.authenticated(hydrated);
    }
    return result;
  }

  Future<EmailSignUpResult> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    final result = await _repository.signUpWithEmail(
      email: email,
      password: password,
    );
    if (result.profile != null) {
      await _hydrateAndCacheProfile(result.profile!);
    } else {
      UserSession.email = result.email;
      UserSession.username = null;
      UserSession.authProvider = 'email';
      UserSession.fullName ??= result.email.split('@').first;
      UserSession.isEmailVerified = false;
    }
    return result;
  }

  Future<AuthUserProfile> verifySignupEmailOtp({
    required String email,
    required String token,
  }) async {
    final profile = await _repository.verifySignupEmailOtp(
      email: email,
      token: token,
    );
    return _hydrateAndCacheProfile(profile);
  }

  Future<void> resendSignupConfirmation({required String email}) {
    return _repository.resendSignupConfirmation(email: email);
  }

  Future<UsernameRegistrationResult> registerWithUsername({
    required String username,
    required String password,
  }) async {
    final result = await _repository.registerWithUsername(
      username: username,
      password: password,
    );
    final hydrated = await _hydrateAndCacheProfile(result.profile);
    return UsernameRegistrationResult(
      profile: hydrated,
      recoveryCode: result.recoveryCode,
    );
  }

  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final profile = await _repository.signInWithEmail(
      email: email,
      password: password,
    );
    return _hydrateAndCacheProfile(profile);
  }

  Future<AuthUserProfile> signInWithUsername({
    required String username,
    required String password,
  }) async {
    final profile = await _repository.signInWithUsername(
      username: username,
      password: password,
    );
    return _hydrateAndCacheProfile(profile);
  }

  Future<void> sendPasswordRecoveryEmail({required String email}) {
    return _repository.sendPasswordRecoveryEmail(email: email);
  }

  Future<void> verifyPasswordRecoveryOtp({
    required String email,
    required String token,
  }) {
    return _repository.verifyPasswordRecoveryOtp(email: email, token: token);
  }

  Future<void> updateRecoveredPassword({required String newPassword}) async {
    await _repository.updateRecoveredPassword(newPassword: newPassword);
    UserSession.clear();
  }

  Future<UsernameRecoveryResult> resetPasswordWithUsername({
    required String username,
    required String recoveryCode,
    required String newPassword,
  }) {
    return _repository.resetPasswordWithUsername(
      username: username,
      recoveryCode: recoveryCode,
      newPassword: newPassword,
    );
  }

  Future<AuthUserProfile?> refreshProfileFromServer() async {
    final profile =
        await _repository.fetchCurrentUserProfile(refreshAuthUser: true);
    if (profile != null) {
      return _hydrateAndCacheProfile(profile);
    }
    return null;
  }

  Future<void> requestEmailChange({required String newEmail}) {
    return _repository.requestEmailChange(newEmail: newEmail);
  }

  Future<EmailChangeVerificationResult> verifyEmailChangeOtp({
    required String newEmail,
    required String token,
  }) async {
    final result = await _repository.verifyEmailChangeOtp(
      newEmail: newEmail,
      token: token,
    );
    if (result.profile != null) {
      final hydrated = await _hydrateAndCacheProfile(result.profile!);
      return EmailChangeVerificationResult(
        status: result.status,
        profile: hydrated,
        pendingPreviousEmail: result.pendingPreviousEmail,
      );
    }
    return result;
  }

  Future<void> resendEmailChange({required String newEmail}) {
    return _repository.resendEmailChange(newEmail: newEmail);
  }

  Future<EmailChangeVerificationResult> confirmEmailChangeFromLink({
    required String expectedNewEmail,
  }) async {
    final result = await _repository.confirmEmailChangeFromLink(
      expectedNewEmail: expectedNewEmail,
    );
    if (result.profile != null) {
      final hydrated = await _hydrateAndCacheProfile(result.profile!);
      return EmailChangeVerificationResult(
        status: result.status,
        profile: hydrated,
        pendingPreviousEmail: result.pendingPreviousEmail,
      );
    }
    return result;
  }

  Future<void> persistLegalConsent() async {
    final acceptedAt = UserSession.legalPoliciesAcceptedAt ?? DateTime.now();
    await _repository.persistLegalConsent(acceptedAt: acceptedAt);
    final uid = UserSession.authUserId ?? _repository.currentAuthUserId;
    if (uid != null) {
      await _writeSessionSnapshotToCache(
        uid,
        patcher: (current) => current.copyWith(
          hasAcceptedTerms: true,
          termsAcceptedAt: acceptedAt,
          privacyAcceptedAt: acceptedAt,
        ),
      );
    }
  }

  Future<void> persistWelcomeSeen() async {
    UserSession.hasSeenWelcome = true;
    final uid = UserSession.authUserId ?? _repository.currentAuthUserId;
    if (uid == null) return;
    DateTime? updatedAt;
    try {
      updatedAt = await _repository.persistWelcomeSeen();
    } catch (_) {
      // No bloquear avance si está sin conexión.
    }
    await _writeSessionSnapshotToCache(
      uid,
      serverUpdatedAt: updatedAt,
      patcher: (current) => current.copyWith(
        hasSeenWelcome: true,
        updatedAt: updatedAt ?? current.updatedAt,
      ),
    );
  }

  Future<void> persistAgeVerification({
    required DateTime birthDate,
    required bool hasAdultConsent,
  }) async {
    UserSession.birthDate = birthDate;
    UserSession.hasAdultConsent = hasAdultConsent;
    UserSession.hasSeenWelcome = true;
    final uid = UserSession.authUserId ?? _repository.currentAuthUserId;
    if (uid == null) return;
    DateTime? updatedAt;
    try {
      updatedAt = await _repository.persistAgeVerification(
        birthDate: birthDate,
        hasAdultConsent: hasAdultConsent,
      );
    } catch (_) {
      // No bloquear avance si falla red transitoriamente.
    }
    await _writeSessionSnapshotToCache(
      uid,
      serverUpdatedAt: updatedAt,
      patcher: (current) => current.copyWith(
        birthDate: birthDate,
        hasAdultConsent: hasAdultConsent,
        hasSeenWelcome: true,
        updatedAt: updatedAt ?? current.updatedAt,
      ),
    );
  }

  Future<void> persistSelectedRole({required String role}) async {
    UserSession.selectedRole = role;
    UserSession.hasSeenWelcome = true;
    final uid = UserSession.authUserId ?? _repository.currentAuthUserId;
    if (uid == null) return;
    DateTime? updatedAt;
    try {
      updatedAt = await _repository.persistSelectedRole(role: role);
    } catch (_) {
      // Continuar con caché local si hay fallo transitorio.
    }
    await _writeSessionSnapshotToCache(
      uid,
      serverUpdatedAt: updatedAt,
      patcher: (current) => current.copyWith(
        role: role,
        hasSeenWelcome: true,
        updatedAt: updatedAt ?? current.updatedAt,
      ),
    );
  }

  Future<String?> uploadProfileImage({
    required String localFilePath,
    required String kind,
  }) async {
    try {
      return await _repository.uploadProfileImage(
        localFilePath: localFilePath,
        kind: kind,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> completeBuyerOnboarding({
    required String fullName,
    required String phone,
    required String country,
    required String stateProvince,
    String streetAddress = '',
    String? profilePictureUrl,
  }) async {
    UserSession.fullName = fullName.trim();
    UserSession.phone = phone.trim();
    UserSession.country = country.trim();
    UserSession.state = stateProvince.trim();
    UserSession.streetAddress = streetAddress.trim();
    if (profilePictureUrl != null && profilePictureUrl.trim().isNotEmpty) {
      UserSession.profilePictureUrl = profilePictureUrl.trim();
    }
    UserSession.selectedRole = 'comprador';
    UserSession.hasSeenWelcome = true;
    UserSession.isBuyerOnboarded = true;
    UserSession.onboardingCompletedAt ??= DateTime.now();

    final uid = UserSession.authUserId ?? _repository.currentAuthUserId;
    if (uid == null) return;

    AuthUserProfile? remoteProfile;
    try {
      remoteProfile = await _repository.completeBuyerOnboarding(
        fullName: fullName,
        phone: phone,
        country: country,
        stateProvince: stateProvince,
        streetAddress: streetAddress,
        profilePictureUrl: UserSession.profilePictureUrl,
        birthDate: UserSession.birthDate,
        hasAdultConsent: UserSession.hasAdultConsent,
      );
    } catch (_) {
      // Mantener sesión y caché aunque haya fallo transitorio de red.
    }

    if (remoteProfile != null) {
      await _hydrateAndCacheProfile(remoteProfile);
    } else {
      await _writeSessionSnapshotToCache(
        uid,
        patcher: (current) => current.copyWith(
          role: 'comprador',
          fullName: UserSession.fullName,
          phone: UserSession.phone,
          country: UserSession.country,
          stateProvince: UserSession.state,
          streetAddress: UserSession.streetAddress,
          profilePictureUrl: UserSession.profilePictureUrl,
          hasSeenWelcome: true,
          isBuyerOnboarded: true,
          onboardingCompletedAt: UserSession.onboardingCompletedAt,
        ),
      );
    }
  }

  Future<void> completeProviderOnboarding({
    required String commercialName,
    required String phone,
    required String specialty,
    required String salesType,
    required String businessDescription,
    required String country,
    required String stateProvince,
    required String streetAddress,
    String? profilePictureUrl,
    String? bannerPictureUrl,
  }) async {
    UserSession.fullName = commercialName.trim();
    UserSession.phone = phone.trim();
    UserSession.specialty = specialty.trim();
    UserSession.salesType = salesType.trim();
    UserSession.businessDescription = businessDescription.trim();
    UserSession.country = country.trim();
    UserSession.state = stateProvince.trim();
    UserSession.streetAddress = streetAddress.trim();
    if (profilePictureUrl != null && profilePictureUrl.trim().isNotEmpty) {
      UserSession.profilePictureUrl = profilePictureUrl.trim();
    }
    if (bannerPictureUrl != null && bannerPictureUrl.trim().isNotEmpty) {
      UserSession.bannerPictureUrl = bannerPictureUrl.trim();
    }
    UserSession.selectedRole = 'proveedor';
    UserSession.hasSeenWelcome = true;
    UserSession.isProviderOnboarded = true;
    UserSession.onboardingCompletedAt ??= DateTime.now();

    final uid = UserSession.authUserId ?? _repository.currentAuthUserId;
    if (uid == null) return;

    final scheduleSlots = UserSession.exportWeeklyScheduleSlots();
    AuthUserProfile? remoteProfile;
    try {
      remoteProfile = await _repository.completeProviderOnboarding(
        commercialName: commercialName,
        phone: phone,
        specialty: specialty,
        salesType: salesType,
        businessDescription: businessDescription,
        country: country,
        stateProvince: stateProvince,
        streetAddress: streetAddress,
        weeklySchedule: scheduleSlots,
        profilePictureUrl: UserSession.profilePictureUrl,
        bannerPictureUrl: UserSession.bannerPictureUrl,
        birthDate: UserSession.birthDate,
        hasAdultConsent: UserSession.hasAdultConsent,
      );
    } catch (_) {
      // Mantener sesión y caché aunque haya fallo transitorio de red.
    }

    if (remoteProfile != null) {
      await _hydrateAndCacheProfile(remoteProfile);
    } else {
      await _writeSessionSnapshotToCache(
        uid,
        patcher: (current) => current.copyWith(
          role: 'proveedor',
          fullName: UserSession.fullName,
          commercialName: commercialName.trim(),
          phone: UserSession.phone,
          specialty: UserSession.specialty,
          salesType: UserSession.salesType,
          businessDescription: UserSession.businessDescription,
          country: UserSession.country,
          stateProvince: UserSession.state,
          streetAddress: UserSession.streetAddress,
          profilePictureUrl: UserSession.profilePictureUrl,
          bannerPictureUrl: UserSession.bannerPictureUrl,
          weeklySchedule: scheduleSlots,
          hasSeenWelcome: true,
          isProviderOnboarded: true,
          onboardingCompletedAt: UserSession.onboardingCompletedAt,
        ),
      );
    }
  }

  /// Registra un tutorial como visto de forma idempotente en memoria, caché local y Supabase.
  Future<void> markTutorialSeen(String tutorialKey) async {
    final cleanKey = tutorialKey.trim();
    if (cleanKey.isEmpty) return;

    UserSession.markTutorialSeenLocal(cleanKey);

    final uid = UserSession.authUserId ?? _repository.currentAuthUserId;
    if (uid == null) return;

    final cachedTutorials = await _cache.readLocalTutorials(uid);
    final pendingTutorials = await _cache.readPendingTutorials(uid);
    if (cachedTutorials.contains(cleanKey) &&
        !pendingTutorials.contains(cleanKey)) {
      return;
    }

    var synced = false;
    DateTime? updatedAt;
    try {
      updatedAt = await _repository.markTutorialsSeen(<String>[cleanKey]);
      synced = true;
    } catch (_) {
      synced = false;
    }

    await _cache.recordTutorialSeenLocally(uid, cleanKey, synced: synced);
    if (updatedAt != null) {
      await _cache.touchCachedAt(uid, serverUpdatedAt: updatedAt);
    }
  }

  Future<void> persistAccountProfile({String? fullName, String? phone}) async {
    if (fullName != null && fullName.trim().isNotEmpty) {
      UserSession.fullName = fullName.trim();
    }
    if (phone != null && phone.trim().isNotEmpty) {
      UserSession.phone = phone.trim();
    }
    await _repository.persistAccountProfile(fullName: fullName, phone: phone);
    final uid = UserSession.authUserId ?? _repository.currentAuthUserId;
    if (uid != null) {
      await _writeSessionSnapshotToCache(
        uid,
        patcher: (current) => current.copyWith(
          fullName: UserSession.fullName,
          phone: UserSession.phone,
        ),
      );
    }
  }

  /// Resuelve la ruta siguiente tras autenticar o arrancar la app según datos recopilados.
  String resolvePostAuthRoute() {
    if (UserSession.authUserId == null) {
      return '/login';
    }
    if (!UserSession.hasAcceptedLegalPolicies) {
      return '/legal-consent';
    }
    if ((UserSession.selectedRole == 'comprador' &&
            UserSession.isBuyerOnboarded) ||
        (UserSession.selectedRole == 'proveedor' &&
            UserSession.isProviderOnboarded)) {
      return '/home';
    }
    if (!UserSession.hasSeenWelcome &&
        UserSession.birthDate == null &&
        !UserSession.hasRole) {
      return '/welcome';
    }
    if (UserSession.birthDate == null) {
      return '/age-verification';
    }
    if (!UserSession.hasRole) {
      return '/select-role';
    }
    if (UserSession.selectedRole == 'comprador') {
      return '/buyer-onboarding';
    }
    return '/provider-onboarding';
  }

  /// Hidrata [UserSession] con los datos del perfil autenticado en Supabase o caché móvil.
  void applyProfileToSession(AuthUserProfile profile) {
    final sameUser =
        UserSession.authUserId == null || UserSession.authUserId == profile.id;

    UserSession.authUserId = profile.id;
    UserSession.publicCode =
        profile.publicCode ?? (sameUser ? UserSession.publicCode : null);
    UserSession.authProvider = profile.authProvider;
    UserSession.selectedRole =
        profile.role ?? (sameUser ? UserSession.selectedRole : null);
    UserSession.fullName = profile.commercialName ??
        profile.fullName ??
        (sameUser ? UserSession.fullName : null);

    if (profile.authProvider == 'username') {
      UserSession.username =
          profile.username ?? (sameUser ? UserSession.username : null);
      UserSession.email = profile.email;
    } else {
      UserSession.username = null;
      UserSession.email =
          profile.email ?? (sameUser ? UserSession.email : null);
    }

    UserSession.phone =
        profile.phone ?? (sameUser ? UserSession.phone : null);
    UserSession.country =
        profile.country ?? (sameUser ? UserSession.country : null);
    UserSession.state =
        profile.stateProvince ?? (sameUser ? UserSession.state : null);
    UserSession.streetAddress =
        profile.streetAddress ?? (sameUser ? UserSession.streetAddress : null);
    UserSession.profilePictureUrl = profile.profilePictureUrl ??
        (sameUser ? UserSession.profilePictureUrl : null);
    UserSession.bannerPictureUrl = profile.bannerPictureUrl ??
        (sameUser ? UserSession.bannerPictureUrl : null);
    UserSession.specialty =
        profile.specialty ?? (sameUser ? UserSession.specialty : null);
    UserSession.salesType =
        profile.salesType ?? (sameUser ? UserSession.salesType : null);
    UserSession.businessDescription = profile.businessDescription ??
        (sameUser ? UserSession.businessDescription : null);

    if (profile.weeklySchedule.isNotEmpty) {
      UserSession.applyWeeklyScheduleSlots(profile.weeklySchedule);
    }

    UserSession.birthDate =
        profile.birthDate ?? (sameUser ? UserSession.birthDate : null);
    UserSession.hasAdultConsent =
        profile.hasAdultConsent || (sameUser && UserSession.hasAdultConsent);
    UserSession.hasSeenWelcome =
        profile.hasSeenWelcome || (sameUser && UserSession.hasSeenWelcome);
    UserSession.onboardingCompletedAt = profile.onboardingCompletedAt ??
        (sameUser ? UserSession.onboardingCompletedAt : null);
    UserSession.isEmailVerified = profile.email != null &&
        (profile.isEmailVerified || profile.authProvider == 'google');
    UserSession.isBuyerOnboarded =
        profile.isBuyerOnboarded || (sameUser && UserSession.isBuyerOnboarded);
    UserSession.isProviderOnboarded = profile.isProviderOnboarded ||
        (sameUser && UserSession.isProviderOnboarded);

    if (profile.hasAcceptedTerms) {
      UserSession.hasAcceptedLegalPolicies = true;
      UserSession.legalPoliciesAcceptedAt =
          profile.termsAcceptedAt ??
          (sameUser ? UserSession.legalPoliciesAcceptedAt : null) ??
          DateTime.now();
    } else if (!sameUser) {
      UserSession.hasAcceptedLegalPolicies = false;
      UserSession.legalPoliciesAcceptedAt = null;
    }

    if (profile.completedTutorials.isNotEmpty) {
      UserSession.applyCompletedTutorials(profile.completedTutorials);
    }
  }

  Future<AuthUserProfile> _hydrateAndCacheProfile(
    AuthUserProfile profile,
  ) async {
    final merged = await _mergeWithLocalTutorials(profile);
    applyProfileToSession(merged);
    await _cache.writeProfile(merged, serverUpdatedAt: merged.updatedAt);
    unawaited(_flushPendingTutorials(merged.id));
    return merged;
  }

  Future<AuthUserProfile> _mergeWithLocalTutorials(
    AuthUserProfile profile,
  ) async {
    final local = await _cache.readLocalTutorials(profile.id);
    if (local.isEmpty) return profile;
    final combined = <String>{...profile.completedTutorials, ...local}.toList()
      ..sort();
    return profile.copyWith(completedTutorials: combined);
  }

  Future<void> _flushPendingTutorials(String userId) async {
    final pending = await _cache.readPendingTutorials(userId);
    if (pending.isEmpty) return;
    try {
      final updatedAt = await _repository.markTutorialsSeen(pending);
      await _cache.clearPendingTutorials(userId, pending);
      if (updatedAt != null) {
        await _cache.touchCachedAt(userId, serverUpdatedAt: updatedAt);
      }
    } catch (_) {
      // Conservar en cola local para próximo reintento.
    }
  }

  Future<void> _writeSessionSnapshotToCache(
    String userId, {
    DateTime? serverUpdatedAt,
    required AuthUserProfile Function(AuthUserProfile current) patcher,
  }) async {
    final patched = await _cache.patchProfile(
      userId,
      patcher,
      serverUpdatedAt: serverUpdatedAt,
    );
    if (patched != null) return;

    final base = AuthUserProfile(
      id: userId,
      publicCode: UserSession.publicCode,
      role: UserSession.selectedRole,
      authProvider: UserSession.authProvider ?? 'email',
      fullName: UserSession.fullName,
      email: UserSession.email,
      username: UserSession.username,
      phone: UserSession.phone,
      country: UserSession.country,
      stateProvince: UserSession.state,
      streetAddress: UserSession.streetAddress,
      birthDate: UserSession.birthDate,
      isEmailVerified: UserSession.isEmailVerified,
      hasAdultConsent: UserSession.hasAdultConsent,
      hasAcceptedTerms: UserSession.hasAcceptedLegalPolicies,
      termsAcceptedAt: UserSession.legalPoliciesAcceptedAt,
      privacyAcceptedAt: UserSession.legalPoliciesAcceptedAt,
      hasSeenWelcome: UserSession.hasSeenWelcome,
      onboardingCompletedAt: UserSession.onboardingCompletedAt,
      completedTutorials: UserSession.completedTutorials,
      profilePictureUrl: UserSession.profilePictureUrl,
      isBuyerOnboarded: UserSession.isBuyerOnboarded,
      isProviderOnboarded: UserSession.isProviderOnboarded,
      commercialName:
          UserSession.selectedRole == 'proveedor' ? UserSession.fullName : null,
      specialty: UserSession.specialty,
      salesType: UserSession.salesType,
      businessDescription: UserSession.businessDescription,
      bannerPictureUrl: UserSession.bannerPictureUrl,
      weeklySchedule: UserSession.exportWeeklyScheduleSlots(),
      updatedAt: serverUpdatedAt,
    );
    await _cache.writeProfile(
      patcher(base),
      serverUpdatedAt: serverUpdatedAt,
    );
  }

  Future<void> deleteAccount() async {
    final uid = UserSession.authUserId ?? _repository.currentAuthUserId;
    await _repository.deleteAccount();
    await _cache.clearAllForUser(uid);
    UserSession.clear();
    globalFavorites.value = <Map<String, dynamic>>[];
    globalFavoriteProviders.value = <Map<String, dynamic>>[];
    globalFavoriteBuyers.value = <Map<String, dynamic>>[];
    globalFollowedSellers.value = <Map<String, dynamic>>[];
    globalOrders.value = <Map<String, dynamic>>[];
    ChatService.instance.clearAllForAccountDeletion();
  }

  Future<void> signOut() async {
    try {
      await _repository.signOut();
    } finally {
      await _cache.clearActiveProfileCache();
      UserSession.clear();
    }
  }
}
