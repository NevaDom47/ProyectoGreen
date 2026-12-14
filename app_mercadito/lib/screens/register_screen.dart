import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../models/auth_user_profile.dart';
import '../services/auth_service.dart';
import '../services/sound_service.dart';
import '../services/user_session.dart';
import '../theme/app_theme.dart';
import '../utils/registration_validator.dart';
import '../widgets/animated_error_field.dart';
import '../widgets/bouncing_button.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _credentialController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  RegistrationMethod _selectedMethod = RegistrationMethod.email;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isSubmitting = false;

  String? _credentialError;
  String? _passwordError;
  String? _confirmPasswordError;

  @override
  void dispose() {
    _credentialController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _onMethodChanged(RegistrationMethod? method) {
    if (method == null || method == _selectedMethod) return;
    SoundService.playButtonClick();
    setState(() {
      _selectedMethod = method;
      _credentialController.clear();
      _credentialError = null;
    });
  }

  void _showErrorSnackBar(String message) {
    SoundService.playError();
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.functionalError,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Future<void> _showRecoveryCodeDialog(String recoveryCode) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = AppTheme.getPrimaryColor(context);
    final surfaceColor = AppTheme.getCardColor(context);
    final textColor = AppTheme.getTextColor(context);
    final subtextColor = AppTheme.getSecondaryTextColor(context);
    bool copied = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              key: const Key('username_recovery_code_dialog'),
              backgroundColor: surfaceColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: AppTheme.getBorderColor(context)),
              ),
              title: Row(
                children: [
                  Icon(Icons.shield_outlined, color: primaryColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Guarda tu código de recuperación',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Como te registraste sin correo electrónico, este código único es la única forma de recuperar tu contraseña si la olvidas:',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: subtextColor,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: primaryColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            recoveryCode,
                            key: const Key('username_recovery_code_value'),
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.4,
                              color: primaryColor,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('copy_recovery_code_button'),
                          tooltip: 'Copiar código',
                          icon: Icon(
                            copied ? Icons.check_rounded : Icons.copy_rounded,
                            color: primaryColor,
                          ),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: recoveryCode),
                            );
                            setDialogState(() => copied = true);
                          },
                        ),
                      ],
                    ),
                  ),
                  if (copied) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Código copiado al portapapeles.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: primaryColor,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    key: const Key('confirm_saved_recovery_code_button'),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: isDark
                          ? AppTheme.darkOnPrimary
                          : Colors.white,
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Ya guardé mi código, continuar',
                      'Ya guardé mi código, iniciar sesión',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _navigatePostRegistration() {
    if (UserSession.isFirstTimeUser) {
      context.go('/welcome');
    } else if (!UserSession.hasRole) {
      context.go('/select-role');
    } else {
      context.go('/home');
    }
  }

  Future<void> _handleRegister() async {
    if (_isSubmitting) return;
    final rawCredential = _credentialController.text;
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    final cError = _selectedMethod == RegistrationMethod.email
        ? RegistrationValidator.validateEmail(rawCredential)
        : RegistrationValidator.validateUsername(rawCredential);
    final pError = RegistrationValidator.validatePassword(password);
    final cpError = RegistrationValidator.validateConfirmPassword(
      password,
      confirmPassword,
    );

    if (cError != null || pError != null || cpError != null) {
      setState(() {
        _credentialError = cError;
        _passwordError = pError;
        _confirmPasswordError = cpError;
      });
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (_selectedMethod == RegistrationMethod.email) {
        final email = rawCredential.trim();
        final result = await AuthService.instance.signUpWithEmail(
          email: email,
          password: password,
        );
        if (!mounted) return;
        if (result.requiresEmailVerification) {
          context.push('/verify-registration-email', extra: result.email);
        } else {
          _navigatePostRegistration();
        }
      } else {
        final username = rawCredential.trim();
        final result = await AuthService.instance.registerWithUsername(
          username: username,
          password: password,
        );
        await AuthService.instance.signOut();
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        await _showRecoveryCodeDialog(result.recoveryCode);
        if (!mounted) return;
        _navigatePostRegistration();
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Cuenta creada. Inicia sesión con tu usuario y contraseña.',
            ),
            backgroundColor: AppTheme.getPrimaryColor(context),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
        context.go('/login');
      }
    } on AppAuthException catch (e) {
      if (!mounted) return;
      if (e.code == AppAuthErrorCode.emailAlreadyRegistered ||
          e.code == AppAuthErrorCode.usernameAlreadyRegistered) {
        SoundService.playError();
        setState(() => _credentialError = e.message);
      } else if (e.code == AppAuthErrorCode.weakPassword) {
        SoundService.playError();
        setState(() => _passwordError = e.message);
      } else {
        _showErrorSnackBar(e.message);
      }
    } catch (_) {
      if (!mounted) return;
      _showErrorSnackBar(
        'No se pudo completar el registro en este momento. Inténtalo de nuevo.',
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final primaryColor = const Color(0xFF016042);
    final emeraldAccent = const Color(0xFF10B981);
    final bgColor = isDark ? const Color(0xFF0B0E11) : const Color(0xFFF5F8F7);
    final surfaceColor = isDark ? const Color(0xFF14181F) : Colors.white;
    final topBarColor = isDark ? const Color(0xFF1C222B) : primaryColor;
    final textColor = isDark
        ? const Color(0xFFF3F4F6)
        : const Color(0xFF0F172A);
    final subtextColor = isDark
        ? const Color(0xFF9CA3AF)
        : Colors.grey.shade600;
    final hintColor = const Color(0xFF6B7280);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Navigation (Surface 2 #1C222B con borde inferior de 1px solid #262D38 en Noche)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 22,
                ),
                decoration: BoxDecoration(
                  color: topBarColor,
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(20),
                  ),
                  border: isDark
                      ? const Border(
                          bottom: BorderSide(
                            color: Color(0xFF262D38),
                            width: 1,
                          ),
                        )
                      : null,
                  boxShadow: [
                    if (!isDark)
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.arrow_back,
                        color: isDark ? const Color(0xFFF3F4F6) : Colors.white,
                        size: 24,
                      ),
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/login');
                        }
                      },
                    ),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Crear cuenta nueva',
                            style: TextStyle(
                              color: isDark
                                  ? const Color(0xFFF3F4F6)
                                  : Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Únete a El Mercadito',
                            style: TextStyle(
                              color: isDark
                                  ? const Color(0xFF9CA3AF)
                                  : Colors.white,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(
                      width: 48,
                    ), // Spacer to balance the row space taken by back button
                  ],
                ),
              ),

              // Form Content
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24.0,
                      vertical: 32.0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildMethodSelector(
                          surfaceColor: surfaceColor,
                          primaryColor: primaryColor,
                          accentColor: emeraldAccent,
                          textColor: textColor,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 20),
                        _buildInputField(
                          label: _selectedMethod == RegistrationMethod.email
                              ? 'Correo Electrónico'
                              : 'Nombre de usuario',
                          hint: _selectedMethod == RegistrationMethod.email
                              ? 'correo@ejemplo.com'
                              : 'ej. juan_perez',
                          icon: _selectedMethod == RegistrationMethod.email
                              ? Icons.mail
                              : Icons.alternate_email_rounded,
                          controller: _credentialController,
                          surfaceColor: surfaceColor,
                          primaryColor: primaryColor,
                          accentColor: emeraldAccent,
                          textColor: textColor,
                          hintColor: hintColor,
                          isDark: isDark,
                          errorText: _credentialError,
                          onChanged: (_) {
                            setState(() {
                              if (_credentialError != null) {
                                _credentialError = null;
                              }
                            });
                          },
                          keyboardType:
                              _selectedMethod == RegistrationMethod.email
                              ? TextInputType.emailAddress
                              : TextInputType.text,
                          inputFormatters:
                              _selectedMethod == RegistrationMethod.username
                              ? [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'[a-zA-Z0-9_]'),
                                  ),
                                  LengthLimitingTextInputFormatter(
                                    RegistrationValidator.usernameMaxLength,
                                  ),
                                ]
                              : null,
                        ),
                        if (_selectedMethod == RegistrationMethod.username) ...[
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Mín. 4 caracteres • Solo letras, números y _ (sin espacios)',
                                    style: TextStyle(
                                      color: subtextColor,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_credentialController.text.length}/${RegistrationValidator.usernameMaxLength}',
                                  key: const Key('username_char_counter'),
                                  style: TextStyle(
                                    color: isDark
                                        ? emeraldAccent
                                        : primaryColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        _buildInputField(
                          label: 'Contraseña',
                          hint: 'Crea una contraseña',
                          icon: Icons.lock,
                          controller: _passwordController,
                          surfaceColor: surfaceColor,
                          primaryColor: primaryColor,
                          accentColor: emeraldAccent,
                          textColor: textColor,
                          hintColor: hintColor,
                          isDark: isDark,
                          isPassword: true,
                          obscureText: _obscurePassword,
                          errorText: _passwordError,
                          onChanged: (_) {
                            if (_passwordError != null) {
                              setState(() => _passwordError = null);
                            }
                          },
                          onToggleVisibility: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(30),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _buildInputField(
                          label: 'Confirmar Contraseña',
                          hint: 'Repite tu contraseña',
                          icon: Icons.lock_reset,
                          controller: _confirmPasswordController,
                          surfaceColor: surfaceColor,
                          primaryColor: primaryColor,
                          accentColor: emeraldAccent,
                          textColor: textColor,
                          hintColor: hintColor,
                          isDark: isDark,
                          isPassword: true,
                          obscureText: _obscureConfirmPassword,
                          errorText: _confirmPasswordError,
                          onChanged: (_) {
                            if (_confirmPasswordError != null) {
                              setState(() => _confirmPasswordError = null);
                            }
                          },
                          onToggleVisibility: () {
                            setState(() {
                              _obscureConfirmPassword =
                                  !_obscureConfirmPassword;
                            });
                          },
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(30),
                          ],
                        ),

                        const SizedBox(height: 40),

                        // Submit Button with Bouncing micro-animation (#10B981 con texto #06281E SemiBold)
                        BouncingButton(
                          onTap: _isSubmitting ? null : _handleRegister,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            decoration: BoxDecoration(
                              color: isDark ? emeraldAccent : primaryColor,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                if (!isDark)
                                  BoxShadow(
                                    color: primaryColor.withValues(alpha: 0.3),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                              ],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: _isSubmitting
                                  ? [
                                      SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.4,
                                          color: isDark
                                              ? const Color(0xFF06281E)
                                              : Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        'Creando cuenta...',
                                        style: TextStyle(
                                          color: isDark
                                              ? const Color(0xFF06281E)
                                              : Colors.white,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ]
                                  : [
                                      Text(
                                        'Crear cuenta',
                                        style: TextStyle(
                                          color: isDark
                                              ? const Color(0xFF06281E)
                                              : Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Icon(
                                        Icons.arrow_forward,
                                        color: isDark
                                            ? const Color(0xFF06281E)
                                            : Colors.white,
                                        size: 22,
                                      ),
                                    ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // Already have an account text
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '¿Ya tienes una cuenta? ',
                              style: TextStyle(
                                color: subtextColor,
                                fontSize: 15,
                              ),
                            ),
                            GestureDetector(
                              onTap: () {
                                if (context.canPop()) {
                                  context.pop();
                                } else {
                                  context.go('/login');
                                }
                              },
                              child: Text(
                                'Inicia sesión aquí',
                                style: TextStyle(
                                  color: isDark ? emeraldAccent : primaryColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 40),

                        // Terms
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'AL REGISTRARTE, ACEPTAS NUESTROS ',
                                  style: TextStyle(
                                    fontSize: 11,
                                    letterSpacing: 1.1,
                                    color: isDark
                                        ? Colors.grey.shade400
                                        : Colors.grey.shade600,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () => context.push(
                                      '/legal-policies',
                                      extra: 0,
                                    ),
                                    child: Text(
                                      'TÉRMINOS DE SERVICIO',
                                      style: TextStyle(
                                        fontSize: 11,
                                        letterSpacing: 1.1,
                                        fontWeight: FontWeight.bold,
                                        decoration: TextDecoration.underline,
                                        color: isDark
                                            ? emeraldAccent
                                            : primaryColor,
                                      ),
                                    ),
                                  ),
                                ),
                                Text(
                                  ' Y ',
                                  style: TextStyle(
                                    fontSize: 11,
                                    letterSpacing: 1.1,
                                    color: subtextColor,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () => context.push(
                                      '/legal-policies',
                                      extra: 1,
                                    ),
                                    child: Text(
                                      'POLÍTICA DE PRIVACIDAD',
                                      style: TextStyle(
                                        fontSize: 11,
                                        letterSpacing: 1.1,
                                        fontWeight: FontWeight.bold,
                                        decoration: TextDecoration.underline,
                                        color: isDark
                                            ? emeraldAccent
                                            : primaryColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMethodSelector({
    required Color surfaceColor,
    required Color primaryColor,
    required Color accentColor,
    required Color textColor,
    required bool isDark,
  }) {
    final borderColor = isDark
        ? const Color(0xFF262D38)
        : primaryColor.withValues(alpha: 0.2);

    const options = [
      (
        method: RegistrationMethod.email,
        label: 'Correo electrónico',
        icon: Icons.mail_outline_rounded,
      ),
      (
        method: RegistrationMethod.username,
        label: 'Nombre de usuario',
        icon: Icons.alternate_email_rounded,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'Método de registro',
            style: TextStyle(
              color: isDark ? const Color(0xFFF3F4F6) : primaryColor,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Container(
          height: 58,
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: 1.0),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                alignment: Alignment.center,
                child: Icon(
                  Icons.switch_account_outlined,
                  color: isDark
                      ? const Color(0xFF6B7280)
                      : primaryColor.withValues(alpha: 0.6),
                  size: 24,
                ),
              ),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<RegistrationMethod>(
                    key: const Key('registration_method_dropdown'),
                    value: _selectedMethod,
                    isExpanded: true,
                    dropdownColor: surfaceColor,
                    borderRadius: BorderRadius.circular(12),
                    icon: Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: isDark ? accentColor : primaryColor,
                      ),
                    ),
                    selectedItemBuilder: (context) {
                      return options.map((opt) {
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            opt.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        );
                      }).toList();
                    },
                    items: options.map((opt) {
                      final isSelected = _selectedMethod == opt.method;
                      return DropdownMenuItem<RegistrationMethod>(
                        value: opt.method,
                        child: Row(
                          children: [
                            Icon(
                              opt.icon,
                              size: 20,
                              color: isSelected
                                  ? (isDark ? accentColor : primaryColor)
                                  : (isDark
                                        ? const Color(0xFF9CA3AF)
                                        : Colors.grey.shade600),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                opt.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isSelected
                                      ? (isDark ? accentColor : primaryColor)
                                      : textColor,
                                  fontSize: 15,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: _onMethodChanged,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInputField({
    required String label,
    required String hint,
    required IconData icon,
    required TextEditingController controller,
    required Color surfaceColor,
    required Color primaryColor,
    required Color accentColor,
    required Color textColor,
    required Color hintColor,
    required bool isDark,
    String? errorText,
    ValueChanged<String>? onChanged,
    TextInputType keyboardType = TextInputType.text,
    bool isPassword = false,
    bool obscureText = false,
    VoidCallback? onToggleVisibility,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Focus(
      child: Builder(
        builder: (context) {
          final hasFocus = Focus.of(context).hasFocus;
          final borderColor = errorText != null
              ? Colors.transparent
              : (isDark
                    ? (hasFocus
                          ? const Color(0xFF10B981)
                          : const Color(0xFF262D38))
                    : (hasFocus
                          ? primaryColor
                          : primaryColor.withValues(alpha: 0.2)));

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  label,
                  style: TextStyle(
                    color: isDark ? const Color(0xFFF3F4F6) : primaryColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              AnimatedErrorField(
                errorText: errorText,
                borderRadius: 12,
                child: Container(
                  height: 58,
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: borderColor,
                      width: hasFocus && isDark ? 1.5 : 1.0,
                    ),
                    boxShadow: [
                      if (!isDark)
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 54,
                        alignment: Alignment.center,
                        child: Icon(
                          icon,
                          color: isDark
                              ? (hasFocus
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF6B7280))
                              : primaryColor.withValues(alpha: 0.6),
                          size: 24,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: controller,
                          keyboardType: keyboardType,
                          obscureText: obscureText,
                          inputFormatters: inputFormatters,
                          onChanged: onChanged,
                          style: TextStyle(color: textColor, fontSize: 16),
                          decoration: InputDecoration(
                            hintText: hint,
                            hintStyle: TextStyle(
                              color: hintColor,
                              fontSize: 16,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 18,
                            ),
                          ),
                        ),
                      ),
                      if (isPassword)
                        GestureDetector(
                          onTap: onToggleVisibility,
                          child: Container(
                            width: 54,
                            alignment: Alignment.center,
                            child: Icon(
                              obscureText
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                              color: isDark
                                  ? const Color(0xFF6B7280)
                                  : primaryColor.withValues(alpha: 0.4),
                              size: 24,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
