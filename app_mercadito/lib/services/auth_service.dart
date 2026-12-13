import 'package:flutter/foundation.dart';
import '../data/global_state.dart';
import '../models/auth_user_profile.dart';
import '../repositories/auth_repository.dart';
import 'chat_service.dart';
import 'user_session.dart';

/// Servicio singleton de autenticación que coordina [IAuthRepository] con
/// [UserSession] y permite sustituir la implementación en pruebas.
class AuthService {
  AuthService._internal();

  static final AuthService instance = AuthService._internal();

  IAuthRepository _repository = SupabaseAuthRepository();

  bool get isInitialized => _repository.isInitialized;

  Stream<AuthUserProfile?> get onSignedInProfile =>
      _repository.onSignedInProfile;

  Stream<bool> get onPasswordRecovery => _repository.onPasswordRecovery;

  @visibleForTesting
  void setRepositoryForTesting(IAuthRepository repository) {
    _repository = repository;
  }

  @visibleForTesting
  void resetForTesting() {
    _repository = SupabaseAuthRepository();
  }

  /// Inicializa Supabase en el arranque sin bloquear la app si está sin red.
  Future<void> initializeSupabase() async {
    try {
      await _repository.initialize();
      final profile = await _repository.fetchCurrentUserProfile();
      if (profile != null) {
        applyProfileToSession(profile);
      }
    } catch (e) {
      debugPrint('Supabase init deferred/offline: $e');
    }
  }

  Future<GoogleAuthResult> signInWithGoogle() async {
    final result = await _repository.signInWithGoogle();
    if (result.status == GoogleAuthStatus.authenticated &&
        result.profile != null) {
      applyProfileToSession(result.profile!);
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
      applyProfileToSession(result.profile!);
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
    applyProfileToSession(profile);
    return profile;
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
    applyProfileToSession(result.profile);
    return result;
  }

  Future<AuthUserProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final profile = await _repository.signInWithEmail(
      email: email,
      password: password,
    );
    applyProfileToSession(profile);
    return profile;
  }

  Future<AuthUserProfile> signInWithUsername({
    required String username,
    required String password,
  }) async {
    final profile = await _repository.signInWithUsername(
      username: username,
      password: password,
    );
    applyProfileToSession(profile);
    return profile;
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
      applyProfileToSession(profile);
    }
    return profile;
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
      applyProfileToSession(result.profile!);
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
      applyProfileToSession(result.profile!);
    }
    return result;
  }

  Future<void> persistLegalConsent() async {
    final acceptedAt = UserSession.legalPoliciesAcceptedAt ?? DateTime.now();
    await _repository.persistLegalConsent(acceptedAt: acceptedAt);
  }

  Future<void> persistAccountProfile({String? fullName, String? phone}) async {
    if (fullName != null && fullName.trim().isNotEmpty) {
      UserSession.fullName = fullName.trim();
    }
    if (phone != null && phone.trim().isNotEmpty) {
      UserSession.phone = phone.trim();
    }
    await _repository.persistAccountProfile(fullName: fullName, phone: phone);
  }

  /// Hidrata [UserSession] con los datos del perfil autenticado en Supabase.
  void applyProfileToSession(AuthUserProfile profile) {
    UserSession.authUserId = profile.id;
    UserSession.authProvider = profile.authProvider;
    UserSession.selectedRole = profile.role;
    UserSession.fullName = profile.fullName ?? UserSession.fullName;
    if (profile.authProvider == 'username') {
      UserSession.username = profile.username ?? UserSession.username;
      UserSession.email = profile.email;
    } else {
      UserSession.username = null;
      UserSession.email = profile.email ?? UserSession.email;
    }
    UserSession.profilePictureUrl =
        profile.profilePictureUrl ?? UserSession.profilePictureUrl;
    UserSession.birthDate = profile.birthDate ?? UserSession.birthDate;
    UserSession.hasAdultConsent =
        profile.hasAdultConsent || UserSession.hasAdultConsent;
    UserSession.isEmailVerified = profile.email != null &&
        (profile.isEmailVerified || profile.authProvider == 'google');
    UserSession.isBuyerOnboarded =
        profile.isBuyerOnboarded || UserSession.isBuyerOnboarded;
    UserSession.isProviderOnboarded =
        profile.isProviderOnboarded || UserSession.isProviderOnboarded;

    if (profile.hasAcceptedTerms) {
      UserSession.hasAcceptedLegalPolicies = true;
      UserSession.legalPoliciesAcceptedAt =
          profile.termsAcceptedAt ??
          UserSession.legalPoliciesAcceptedAt ??
          DateTime.now();
    }
  }

  Future<void> deleteAccount() async {
    await _repository.deleteAccount();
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
      UserSession.clear();
    }
  }
}
