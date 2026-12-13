import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../models/auth_user_profile.dart';
import '../services/auth_service.dart';
import '../services/sound_service.dart';
import '../services/user_session.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_error_field.dart';
import '../widgets/bouncing_button.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

const String _googleLogoSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" xml:space="preserve" overflow="hidden" viewBox="0 0 268.152 273.883"><defs><linearGradient id="a"><stop offset="0" stop-color="#0fbc5c"/><stop offset="1" stop-color="#0cba65"/></linearGradient><linearGradient id="g"><stop offset=".231" stop-color="#0fbc5f"/><stop offset=".312" stop-color="#0fbc5f"/><stop offset=".366" stop-color="#0fbc5e"/><stop offset=".458" stop-color="#0fbc5d"/><stop offset=".54" stop-color="#12bc58"/><stop offset=".699" stop-color="#28bf3c"/><stop offset=".771" stop-color="#38c02b"/><stop offset=".861" stop-color="#52c218"/><stop offset=".915" stop-color="#67c30f"/><stop offset="1" stop-color="#86c504"/></linearGradient><linearGradient id="h"><stop offset=".142" stop-color="#1abd4d"/><stop offset=".248" stop-color="#6ec30d"/><stop offset=".312" stop-color="#8ac502"/><stop offset=".366" stop-color="#a2c600"/><stop offset=".446" stop-color="#c8c903"/><stop offset=".54" stop-color="#ebcb03"/><stop offset=".616" stop-color="#f7cd07"/><stop offset=".699" stop-color="#fdcd04"/><stop offset=".771" stop-color="#fdce05"/><stop offset=".861" stop-color="#ffce0a"/></linearGradient><linearGradient id="f"><stop offset=".316" stop-color="#ff4c3c"/><stop offset=".604" stop-color="#ff692c"/><stop offset=".727" stop-color="#ff7825"/><stop offset=".885" stop-color="#ff8d1b"/><stop offset="1" stop-color="#ff9f13"/></linearGradient><linearGradient id="b"><stop offset=".231" stop-color="#ff4541"/><stop offset=".312" stop-color="#ff4540"/><stop offset=".458" stop-color="#ff4640"/><stop offset=".54" stop-color="#ff473f"/><stop offset=".699" stop-color="#ff5138"/><stop offset=".771" stop-color="#ff5b33"/><stop offset=".861" stop-color="#ff6c29"/><stop offset="1" stop-color="#ff8c18"/></linearGradient><linearGradient id="d"><stop offset=".408" stop-color="#fb4e5a"/><stop offset="1" stop-color="#ff4540"/></linearGradient><linearGradient id="c"><stop offset=".132" stop-color="#0cba65"/><stop offset=".21" stop-color="#0bb86d"/><stop offset=".297" stop-color="#09b479"/><stop offset=".396" stop-color="#08ad93"/><stop offset=".477" stop-color="#0aa6a9"/><stop offset=".568" stop-color="#0d9cc6"/><stop offset=".667" stop-color="#1893dd"/><stop offset=".769" stop-color="#258bf1"/><stop offset=".859" stop-color="#3086ff"/></linearGradient><linearGradient id="e"><stop offset=".366" stop-color="#ff4e3a"/><stop offset=".458" stop-color="#ff8a1b"/><stop offset=".54" stop-color="#ffa312"/><stop offset=".616" stop-color="#ffb60c"/><stop offset=".771" stop-color="#ffcd0a"/><stop offset=".861" stop-color="#fecf0a"/><stop offset=".915" stop-color="#fecf08"/><stop offset="1" stop-color="#fdcd01"/></linearGradient><linearGradient xlink:href="#a" id="s" x1="219.7" x2="254.467" y1="329.535" y2="329.535" gradientUnits="userSpaceOnUse"/><radialGradient xlink:href="#b" id="m" cx="109.627" cy="135.862" r="71.46" fx="109.627" fy="135.862" gradientTransform="matrix(-1.93688 1.043 1.45573 2.55542 290.525 -400.634)" gradientUnits="userSpaceOnUse"/><radialGradient xlink:href="#c" id="n" cx="45.259" cy="279.274" r="71.46" fx="45.259" fy="279.274" gradientTransform="matrix(-3.5126 -4.45809 -1.69255 1.26062 870.8 191.554)" gradientUnits="userSpaceOnUse"/><radialGradient xlink:href="#d" id="l" cx="304.017" cy="118.009" r="47.854" fx="304.017" fy="118.009" gradientTransform="matrix(2.06435 0 0 2.59204 -297.679 -151.747)" gradientUnits="userSpaceOnUse"/><radialGradient xlink:href="#e" id="o" cx="181.001" cy="177.201" r="71.46" fx="181.001" fy="177.201" gradientTransform="matrix(-.24858 2.08314 2.96249 .33417 -255.146 -331.164)" gradientUnits="userSpaceOnUse"/><radialGradient xlink:href="#f" id="p" cx="207.673" cy="108.097" r="41.102" fx="207.673" fy="108.097" gradientTransform="matrix(-1.2492 1.34326 -3.89684 -3.4257 880.501 194.905)" gradientUnits="userSpaceOnUse"/><radialGradient xlink:href="#g" id="r" cx="109.627" cy="135.862" r="71.46" fx="109.627" fy="135.862" gradientTransform="matrix(-1.93688 -1.043 1.45573 -2.55542 290.525 838.683)" gradientUnits="userSpaceOnUse"/><radialGradient xlink:href="#h" id="j" cx="154.87" cy="145.969" r="71.46" fx="154.87" fy="145.969" gradientTransform="matrix(-.0814 -1.93722 2.92674 -.11625 -215.135 632.86)" gradientUnits="userSpaceOnUse"/><clipPath id="i" clipPathUnits="userSpaceOnUse"><path d="M371.378 193.24H237.083v53.438h77.167c-1.241 7.563-4.026 15.003-8.105 21.786-4.674 7.773-10.451 13.69-16.373 18.196-17.74 13.498-38.42 16.258-52.783 16.258-36.283 0-67.283-23.286-79.285-54.928-.484-1.149-.805-2.335-1.197-3.507a81.115 81.115 0 0 1-4.101-25.448c0-9.226 1.569-18.057 4.43-26.398 11.285-32.897 42.985-57.467 80.179-57.467 7.481 0 14.685.884 21.517 2.648a77.668 77.668 0 0 1 33.425 18.25l40.834-39.712c-24.839-22.616-57.219-36.32-95.844-36.32-30.878 0-59.386 9.553-82.748 25.7-18.945 13.093-34.483 30.625-44.97 50.985-9.753 18.879-15.094 39.8-15.094 62.294 0 22.495 5.35 43.633 15.103 62.337v.126c10.302 19.857 25.368 36.954 43.678 49.988 15.997 11.386 44.68 26.551 84.031 26.551 22.63 0 42.687-4.051 60.375-11.644 12.76-5.478 24.065-12.622 34.301-21.804 13.525-12.132 24.117-27.139 31.347-44.404 7.23-17.265 11.097-36.79 11.097-57.957 0-9.858-.998-19.87-2.689-28.968Z"/></clipPath></defs><g clip-path="url(#i)" transform="matrix(.95792 0 0 .98525 -90.174 -78.856)"><path fill="url(#j)" d="M92.076 219.958c.148 22.14 6.501 44.983 16.117 63.424v.127c6.949 13.392 16.445 23.97 27.26 34.452l65.327-23.67c-12.36-6.235-14.246-10.055-23.105-17.026-9.054-9.066-15.802-19.473-20.004-31.677h-.17l.17-.127c-2.765-8.058-3.037-16.613-3.14-25.503Z"/><path fill="url(#l)" d="M237.083 79.025c-6.456 22.526-3.988 44.421 0 57.161 7.457.006 14.64.888 21.45 2.647a77.662 77.662 0 0 1 33.424 18.25l41.88-40.726c-24.81-22.59-54.667-37.297-96.754-37.332Z"/><path fill="url(#m)" d="M236.943 78.847c-31.67 0-60.91 9.798-84.871 26.359a145.533 145.533 0 0 0-24.332 21.15c-1.904 17.744 14.257 39.551 46.262 39.37 15.528-17.936 38.495-29.542 64.056-29.542l.07.002-1.044-57.335c-.048 0-.093-.004-.14-.004Z"/><path fill="url(#n)" d="m341.475 226.379-28.268 19.285c-1.24 7.562-4.028 15.002-8.107 21.786-4.674 7.772-10.45 13.69-16.373 18.196-17.702 13.47-38.328 16.244-52.687 16.255-14.842 25.102-17.444 37.675 1.043 57.934 22.877-.016 43.157-4.117 61.046-11.796 12.931-5.551 24.388-12.792 34.761-22.097 13.706-12.295 24.442-27.503 31.769-45 7.327-17.497 11.245-37.282 11.245-58.734Z"/><path fill="#3086ff" d="M234.996 191.21v57.498h136.006c1.196-7.874 5.152-18.064 5.152-26.5 0-9.858-.996-21.899-2.687-30.998Z"/><path fill="url(#o)" d="M128.39 124.327c-8.394 9.119-15.564 19.326-21.249 30.364-9.753 18.879-15.094 41.83-15.094 64.324 0 .317.026.627.029.944 4.32 8.224 59.666 6.649 62.456 0-.004-.31-.039-.613-.039-.924 0-9.226 1.57-16.026 4.43-24.367 3.53-10.289 9.056-19.763 16.123-27.926 1.602-2.031 5.875-6.397 7.121-9.016.475-.997-.862-1.557-.937-1.908-.083-.393-1.876-.077-2.277-.37-1.275-.929-3.8-1.414-5.334-1.845-3.277-.921-8.708-2.953-11.725-5.06-9.536-6.658-24.417-14.612-33.505-24.216Z"/><path fill="url(#p)" d="M162.099 155.857c22.112 13.301 28.471-6.714 43.173-12.977l-25.574-52.664a144.74 144.74 0 0 0-26.543 14.504c-12.316 8.512-23.192 18.9-32.176 30.72Z"/><path fill="url(#r)" d="M171.099 290.222c-29.683 10.641-34.33 11.023-37.062 29.29a144.806 144.806 0 0 0 16.792 13.984c15.996 11.386 46.766 26.551 86.118 26.551.046 0 .09-.004.137-.004v-59.157l-.094.002c-14.736 0-26.512-3.843-38.585-10.527-2.977-1.648-8.378 2.777-11.123.799-3.786-2.729-12.9 2.35-16.183-.938Z"/><path fill="url(#s)" d="M219.7 299.023v59.996c5.506.64 11.236 1.028 17.247 1.028 6.026 0 11.855-.307 17.52-.872v-59.748a105.119 105.119 0 0 1-17.477 1.461c-5.932 0-11.7-.686-17.29-1.865Z" opacity=".5"/></g></svg>
''';

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isEmailLoginLoading = false;
  bool _isGoogleLoading = false;
  bool _isHandlingAuthCallback = false;
  StreamSubscription<AuthUserProfile?>? _authProfileSub;
  String? _emailError;
  String? _passwordError;

  @override
  void initState() {
    super.initState();
    _authProfileSub = AuthService.instance.onSignedInProfile.listen((profile) {
      if (profile != null) {
        _handleOAuthProfileCallback(profile);
      }
    });
  }

  @override
  void dispose() {
    _authProfileSub?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showErrorSnackBar(String message) {
    SoundService.playError();
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.functionalError,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }

  void _showInfoSnackBar(String message) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.getPrimaryColor(context),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }

  Future<bool> _ensureLegalConsentAndNavigate({
    required bool isGoogleLogin,
    AuthUserProfile? profile,
  }) async {
    if (!UserSession.hasAcceptedLegalPolicies &&
        profile?.hasAcceptedTerms != true) {
      ScaffoldMessenger.of(context).clearSnackBars();
      final accepted = await context.push<bool>('/legal-consent');
      if (!mounted) return false;
      if (accepted != true || !UserSession.hasAcceptedLegalPolicies) {
        await AuthService.instance.signOut();
        UserSession.rejectLegalPolicies();
        if (!mounted) return false;
        _showErrorSnackBar(
          'Debes aceptar los Términos y Condiciones y la Política de Privacidad para iniciar sesión.',
        );
        return false;
      }
      if (isGoogleLogin) {
        try {
          await AuthService.instance.persistLegalConsent();
        } catch (_) {
          // No bloquear la navegación si falla el guardado remoto transitoriamente.
        }
        if (!mounted) return false;
      } else if (profile != null) {
        try {
          await AuthService.instance.persistLegalConsent();
        } catch (_) {
          // No bloquear la navegación si falla el guardado remoto transitoriamente.
        }
        if (!mounted) return false;
      }
    }

    if (profile != null) {
      AuthService.instance.applyProfileToSession(profile);
    }

    _navigateAfterAuth();
    return true;
  }

  void _navigateAfterAuth() {
    if (!UserSession.hasRole) {
      context.go('/welcome');
    } else if (UserSession.selectedRole == 'comprador' &&
        !UserSession.isBuyerOnboarded) {
      context.go('/buyer-onboarding');
    } else if (UserSession.selectedRole == 'proveedor' &&
        !UserSession.isProviderOnboarded) {
      context.go('/provider-onboarding');
    } else {
      context.go('/home');
    }
  }

  Future<void> _handleOAuthProfileCallback(AuthUserProfile profile) async {
    if (!mounted || _isHandlingAuthCallback) return;
    _isHandlingAuthCallback = true;
    try {
      AuthService.instance.applyProfileToSession(profile);
      await _ensureLegalConsentAndNavigate(
        isGoogleLogin: true,
        profile: profile,
      );
    } finally {
      _isHandlingAuthCallback = false;
      if (mounted && _isGoogleLoading) {
        setState(() => _isGoogleLoading = false);
      }
    }
  }

  Future<void> _handleGoogleLogin() async {
    if (_isGoogleLoading || _isHandlingAuthCallback) return;
    setState(() => _isGoogleLoading = true);
    try {
      final result = await AuthService.instance.signInWithGoogle();
      if (!mounted) return;

      switch (result.status) {
        case GoogleAuthStatus.cancelled:
          return;
        case GoogleAuthStatus.oauthBrowserLaunched:
          _showInfoSnackBar(
            'Completa el inicio de sesión con Google en el navegador para continuar.',
          );
          return;
        case GoogleAuthStatus.authenticated:
          final profile = result.profile;
          if (profile == null) {
            _showErrorSnackBar(
              'No se pudo obtener la información de tu cuenta de Google.',
            );
            return;
          }
          _isHandlingAuthCallback = true;
          try {
            await _ensureLegalConsentAndNavigate(
              isGoogleLogin: true,
              profile: profile,
            );
          } finally {
            _isHandlingAuthCallback = false;
          }
      }
    } on AppAuthException catch (e) {
      if (!mounted) return;
      _showErrorSnackBar(e.message);
    } catch (_) {
      if (!mounted) return;
      _showErrorSnackBar(
        'No se pudo completar el inicio de sesión con Google. Inténtalo de nuevo.',
      );
    } finally {
      if (mounted) {
        setState(() => _isGoogleLoading = false);
      }
    }
  }

  Future<void> _handleLogin() async {
    if (_isEmailLoginLoading || _isGoogleLoading) return;
    final credential = _emailController.text.trim();
    final pass = _passwordController.text;

    String? newEmailError;
    String? newPassError;

    if (credential.isEmpty) {
      newEmailError = 'Por favor ingresa tu correo electrónico o usuario.';
    }

    if (pass.isEmpty) {
      newPassError = 'Por favor ingresa tu contraseña.';
    }

    if (newEmailError != null || newPassError != null) {
      setState(() {
        _emailError = newEmailError;
        _passwordError = newPassError;
      });
      return;
    }

    setState(() => _isEmailLoginLoading = true);
    try {
      final isEmail = credential.contains('@');
      final profile = isEmail
          ? await AuthService.instance.signInWithEmail(
              email: credential,
              password: pass,
            )
          : await AuthService.instance.signInWithUsername(
              username: credential,
              password: pass,
            );
      if (!mounted) return;

      await _ensureLegalConsentAndNavigate(
        isGoogleLogin: false,
        profile: profile,
      );
    } on AppAuthException catch (e) {
      if (!mounted) return;
      if (e.code == AppAuthErrorCode.emailNotConfirmed &&
          credential.contains('@')) {
        SoundService.playError();
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: AppTheme.functionalError,
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'Verificar',
              textColor: Colors.white,
              onPressed: () {
                context.push('/verify-registration-email', extra: credential);
              },
            ),
          ),
        );
      } else {
        _showErrorSnackBar(e.message);
      }
    } catch (_) {
      if (!mounted) return;
      _showErrorSnackBar(
        'No se pudo iniciar sesión en este momento. Inténtalo de nuevo.',
      );
    } finally {
      if (mounted) {
        setState(() => _isEmailLoginLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Accessing theme colors
    final theme = Theme.of(context);
    final isDarkMode = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDarkMode ? const Color(0xFF0B0E11) : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 448),
                decoration: BoxDecoration(
                  color: isDarkMode
                      ? const Color(0xFF14181F)
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: isDarkMode
                      ? Border.all(color: const Color(0xFF262D38), width: 1)
                      : null,
                  boxShadow: [
                    if (!isDarkMode)
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Back button area
                    Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: InkWell(
                          onTap: () {
                            // Back action if needed, though this is initial route
                          },
                          child: Icon(
                            Icons.arrow_back,
                            color: isDarkMode
                                ? const Color(0xFF10B981)
                                : theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                      child: Column(
                        children: [
                          // Logo Oficial de El Mercadito (Horizontal SVG)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: SvgPicture.asset(
                              isDarkMode
                                  ? 'assets/images/logos/logo_horizontal_blanco.svg'
                                  : 'assets/images/logos/logo_horizontal_color.svg',
                              width: 230,
                              fit: BoxFit.contain,
                            ),
                          ),

                          // Subtitle Text
                          Text(
                            'Accede a la Frescura del Campo',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: isDarkMode
                                  ? const Color(0xFF9CA3AF)
                                  : Colors.grey[600],
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 32),

                          // Form
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Correo electrónico o Usuario',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isDarkMode
                                      ? const Color(0xFFF3F4F6)
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 8),
                              AnimatedErrorField(
                                errorText: _emailError,
                                borderRadius: 12,
                                child: TextField(
                                  controller: _emailController,
                                  decoration: InputDecoration(
                                    hintText: 'tu@correo.com',
                                    prefixIcon: Icon(
                                      Icons.person_outline,
                                      color: isDarkMode
                                          ? const Color(0xFF6B7280)
                                          : theme.colorScheme.primary.withValues(alpha: 0.6),
                                    ),
                                  ),
                                  keyboardType: TextInputType.emailAddress,
                                  onChanged: (_) {
                                    if (_emailError != null) {
                                      setState(() => _emailError = null);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(height: 16),

                              Text(
                                'Contraseña',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isDarkMode
                                      ? const Color(0xFFF3F4F6)
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 8),
                              AnimatedErrorField(
                                errorText: _passwordError,
                                borderRadius: 12,
                                child: TextField(
                                  controller: _passwordController,
                                  obscureText: _obscurePassword,
                                  decoration: InputDecoration(
                                    hintText: '••••••••',
                                    prefixIcon: Icon(
                                      Icons.lock_outline,
                                      color: isDarkMode
                                          ? const Color(0xFF6B7280)
                                          : theme.colorScheme.primary.withValues(alpha: 0.6),
                                    ),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility
                                            : Icons.visibility_off,
                                        color: isDarkMode
                                            ? const Color(0xFF6B7280)
                                            : Colors.grey[400],
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                      },
                                      hoverColor: Colors.transparent,
                                    ),
                                  ),
                                  onChanged: (_) {
                                    if (_passwordError != null) {
                                      setState(() => _passwordError = null);
                                    }
                                  },
                                ),
                              ),

                              // Forgot Password
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () =>
                                      context.push('/forgot-password'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: isDarkMode
                                        ? const Color(0xFF10B981)
                                        : theme.colorScheme.primary,
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(
                                    '¿Olvidé mi contraseña?',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),

                              // Login Button (Responsive y Central con rebote táctil)
                              BouncingButton(
                                onTap:
                                    _isEmailLoginLoading ? null : _handleLogin,
                                child: SizedBox(
                                  width: double.infinity,
                                  height: 50,
                                  child: ElevatedButton(
                                    onPressed:
                                        _isEmailLoginLoading ? null : _handleLogin,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isDarkMode
                                          ? const Color(0xFF10B981)
                                          : theme.colorScheme.primary,
                                      foregroundColor: isDarkMode
                                          ? const Color(0xFF06281E)
                                          : Colors.white,
                                      elevation: isDarkMode ? 0 : 2,
                                      shadowColor: isDarkMode
                                          ? Colors.transparent
                                          : theme.colorScheme.primary
                                              .withValues(alpha: 0.3),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      textStyle: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                    child: _isEmailLoginLoading
                                        ? SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.3,
                                              color: isDarkMode
                                                  ? const Color(0xFF06281E)
                                                  : Colors.white,
                                            ),
                                          )
                                        : const Text('Iniciar Sesión'),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Divider
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Divider(
                                    color: theme.colorScheme.outline,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: Text(
                                    'O',
                                    style: TextStyle(
                                      color: isDarkMode
                                          ? Colors.grey[500]
                                          : Colors.grey[400],
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Divider(
                                    color: theme.colorScheme.outline,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Google Button
                          BouncingButton(
                            key: const Key('google_login_button'),
                            onTap: _isGoogleLoading ? null : _handleGoogleLogin,
                            child: Container(
                              width: double.infinity,
                              constraints: const BoxConstraints(minHeight: 48),
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 16,
                              ),
                              decoration: BoxDecoration(
                                color: isDarkMode
                                    ? const Color(0xFF1f2937)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: theme.colorScheme.primary,
                                  width: 1.5,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (_isGoogleLoading) ...[
                                    SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                              theme.colorScheme.primary,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Flexible(
                                      child: Text(
                                        'Conectando con Google...',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: isDarkMode
                                              ? Colors.white
                                              : Colors.black87,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ] else ...[
                                    SvgPicture.string(
                                      _googleLogoSvg,
                                      key: const Key('google_login_logo_svg'),
                                      height: 24,
                                      width: 24,
                                    ),
                                    const SizedBox(width: 12),
                                    Flexible(
                                      child: Text(
                                        'Iniciar con Google',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: isDarkMode
                                              ? Colors.white
                                              : Colors.black87,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 32),

                          // Register Link
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '¿No tienes cuenta? ',
                                style: TextStyle(
                                  color: isDarkMode
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                              MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap: () => context.push('/register'),
                                  child: Text(
                                    'Regístrate',
                                    style: TextStyle(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => context.push('/legal-policies', extra: 0),
                      child: Text(
                        'Términos y Condiciones',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  Text(
                    ' • ',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDarkMode ? Colors.grey[600] : Colors.grey[400],
                    ),
                  ),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => context.push('/legal-policies', extra: 1),
                      child: Text(
                        'Política de Privacidad',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '© 2024 El Mercadito • Diaz Tecnologies',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDarkMode ? Colors.grey[500] : Colors.grey[500],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
