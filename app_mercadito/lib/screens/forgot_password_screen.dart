import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../models/auth_user_profile.dart';
import '../services/auth_service.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';
import '../utils/registration_validator.dart';
import '../widgets/animated_error_field.dart';
import '../widgets/bouncing_button.dart';

enum ForgotPasswordStep {
  enterEmail,
  enterCode,
  newPassword,
  success,
}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  ForgotPasswordStep _currentStep = ForgotPasswordStep.enterEmail;
  RegistrationMethod _selectedMethod = RegistrationMethod.email;

  // Controllers Step 1: Email / Username + Recovery Code
  final _emailController = TextEditingController();
  final _recoveryCodeController = TextEditingController();
  final _formKeyEmail = GlobalKey<FormState>();
  String? _emailError;
  String? _recoveryCodeError;
  String? _rotatedRecoveryCode;
  StreamSubscription<bool>? _recoverySub;

  // Controllers Step 2: 6-Digit OTP
  final List<TextEditingController> _codeControllers =
      List.generate(6, (index) => TextEditingController());
  final List<FocusNode> _codeFocusNodes =
      List.generate(6, (index) => FocusNode());
  String? _codeError;

  Timer? _resendTimer;
  int _resendSeconds = 55;
  bool _canResend = false;

  // Controllers Step 3: New Password
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _formKeyPassword = GlobalKey<FormState>();
  String? _passwordError;
  String? _confirmPasswordError;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _recoverySub = AuthService.instance.onPasswordRecovery.listen((isRecovery) {
      if (!mounted || !isRecovery) return;
      if (_selectedMethod == RegistrationMethod.email &&
          _currentStep == ForgotPasswordStep.enterCode) {
        setState(() {
          _isLoading = false;
          _codeError = null;
          _currentStep = ForgotPasswordStep.newPassword;
        });
      }
    });
  }

  @override
  void dispose() {
    _recoverySub?.cancel();
    _emailController.dispose();
    _recoveryCodeController.dispose();
    for (var c in _codeControllers) {
      c.dispose();
    }
    for (var f in _codeFocusNodes) {
      f.dispose();
    }
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _resendTimer?.cancel();
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() {
      _resendSeconds = 55;
      _canResend = false;
    });
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds > 1) {
        setState(() {
          _resendSeconds--;
        });
      } else {
        timer.cancel();
        setState(() {
          _canResend = true;
          _resendSeconds = 0;
        });
      }
    });
  }

  // --- Actions ---

  void _onMethodChanged(RegistrationMethod? method) {
    if (method == null || method == _selectedMethod) return;
    SoundService.playButtonClick();
    setState(() {
      _selectedMethod = method;
      _emailController.clear();
      _recoveryCodeController.clear();
      _emailError = null;
      _recoveryCodeError = null;
      _passwordError = null;
      _confirmPasswordError = null;
      _rotatedRecoveryCode = null;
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

  Future<void> _handleSendEmail() async {
    final err = RegistrationValidator.validateEmail(_emailController.text);
    if (err != null) {
      setState(() => _emailError = err);
      return;
    }

    setState(() {
      _isLoading = true;
      _emailError = null;
    });
    try {
      await AuthService.instance.sendPasswordRecoveryEmail(
        email: _emailController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _currentStep = ForgotPasswordStep.enterCode;
      });
      _startResendTimer();
    } on AppAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showErrorSnackBar(e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showErrorSnackBar('No se pudo enviar el correo de recuperación.');
    }
  }

  Future<void> _handleResetPasswordByUsername() async {
    final uErr = RegistrationValidator.validateUsername(_emailController.text);
    final rawCode = _recoveryCodeController.text.trim();
    final cleanCode = rawCode.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final rErr = cleanCode.isEmpty
        ? 'Ingresa tu código de recuperación.'
        : (cleanCode.length < 8
            ? 'El código de recuperación debe tener al menos 8 caracteres.'
            : null);
    final pErr = RegistrationValidator.validatePassword(_passwordController.text);
    final cpErr = RegistrationValidator.validateConfirmPassword(
      _passwordController.text,
      _confirmPasswordController.text,
    );

    if (uErr != null || rErr != null || pErr != null || cpErr != null) {
      setState(() {
        _emailError = uErr;
        _recoveryCodeError = rErr;
        _passwordError = pErr;
        _confirmPasswordError = cpErr;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _emailError = null;
      _recoveryCodeError = null;
      _passwordError = null;
      _confirmPasswordError = null;
    });
    try {
      final result = await AuthService.instance.resetPasswordWithUsername(
        username: _emailController.text.trim(),
        recoveryCode: rawCode,
        newPassword: _passwordController.text,
      );
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _rotatedRecoveryCode = result.newRecoveryCode;
        _currentStep = ForgotPasswordStep.success;
      });
    } on AppAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (e.code == AppAuthErrorCode.invalidRecoveryCode ||
          e.code == AppAuthErrorCode.invalidCredentials) {
        SoundService.playError();
        setState(() => _recoveryCodeError = e.message);
      } else {
        _showErrorSnackBar(e.message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showErrorSnackBar('No se pudo restablecer la contraseña.');
    }
  }

  Future<void> _handleVerifyCode() async {
    final code = _codeControllers.map((c) => c.text.trim()).join();
    if (code.length < 6) {
      setState(() => _codeError = 'Ingresa los 6 dígitos del código de verificación.');
      return;
    }

    setState(() {
      _isLoading = true;
      _codeError = null;
    });
    try {
      await AuthService.instance.verifyPasswordRecoveryOtp(
        email: _emailController.text.trim(),
        token: code,
      );
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _currentStep = ForgotPasswordStep.newPassword;
      });
    } on AppAuthException catch (e) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isLoading = false;
        _codeError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _codeError = 'El código ingresado es incorrecto o ha expirado.';
      });
    }
  }

  Future<void> _handleResetPassword() async {
    final pass = _passwordController.text;
    final confirm = _confirmPasswordController.text;

    final pErr = RegistrationValidator.validatePassword(pass);
    final cpErr = RegistrationValidator.validateConfirmPassword(pass, confirm);

    if (pErr != null || cpErr != null) {
      setState(() {
        _passwordError = pErr;
        _confirmPasswordError = cpErr;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _passwordError = null;
      _confirmPasswordError = null;
    });
    try {
      await AuthService.instance.updateRecoveredPassword(newPassword: pass);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _rotatedRecoveryCode = null;
        _currentStep = ForgotPasswordStep.success;
      });
    } on AppAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (e.code == AppAuthErrorCode.weakPassword) {
        SoundService.playError();
        setState(() => _passwordError = e.message);
      } else {
        _showErrorSnackBar(e.message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showErrorSnackBar('No se pudo actualizar la contraseña.');
    }
  }

  Future<void> _handleResendCode() async {
    if (!_canResend) return;
    try {
      await AuthService.instance.sendPasswordRecoveryEmail(
        email: _emailController.text.trim(),
      );
      if (!mounted) return;
      _startResendTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Nuevo código enviado a ${_emailController.text.trim()}'),
          backgroundColor: const Color(0xFF016042),
        ),
      );
    } on AppAuthException catch (e) {
      if (!mounted) return;
      _showErrorSnackBar(e.message);
    } catch (_) {
      if (!mounted) return;
      _showErrorSnackBar('No se pudo reenviar el código de recuperación.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final theme = Theme.of(context);
    final primaryColor = AppTheme.getPrimaryColor(context);
    final textColor = AppTheme.getTextColor(context);
    final secondaryTextColor = AppTheme.getSecondaryTextColor(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: primaryColor),
          onPressed: () {
            if (_currentStep == ForgotPasswordStep.enterCode) {
              setState(() => _currentStep = ForgotPasswordStep.enterEmail);
            } else if (_currentStep == ForgotPasswordStep.newPassword) {
              setState(() => _currentStep = ForgotPasswordStep.enterCode);
            } else {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/login');
              }
            }
          },
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 448),
              padding: const EdgeInsets.all(28.0),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: _buildCurrentStep(
                  isDark: isDark,
                  primaryColor: primaryColor,
                  textColor: textColor,
                  secondaryTextColor: secondaryTextColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentStep({
    required bool isDark,
    required Color primaryColor,
    required Color textColor,
    required Color secondaryTextColor,
  }) {
    switch (_currentStep) {
      case ForgotPasswordStep.enterEmail:
        return _buildStepEmail(isDark, primaryColor, textColor, secondaryTextColor);
      case ForgotPasswordStep.enterCode:
        return _buildStepCode(isDark, primaryColor, textColor, secondaryTextColor);
      case ForgotPasswordStep.newPassword:
        return _buildStepNewPassword(isDark, primaryColor, textColor, secondaryTextColor);
      case ForgotPasswordStep.success:
        return _buildStepSuccess(isDark, primaryColor, textColor, secondaryTextColor);
    }
  }

  // --- STEP 1: SOLICITAR CÓDIGO POR CORREO O CAMBIO DIRECTO POR USUARIO ---
  Widget _buildStepEmail(
    bool isDark,
    Color primaryColor,
    Color textColor,
    Color secondaryTextColor,
  ) {
    final isUsername = _selectedMethod == RegistrationMethod.username;
    final ctaForeground = isDark ? AppTheme.darkOnPrimary : Colors.white;
    final borderColor = AppTheme.getBorderColor(context);

    return Column(
      key: const ValueKey('step_email'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Icono superior
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.lock_reset_rounded,
            size: 42,
            color: primaryColor,
          ),
        ),
        const SizedBox(height: 20),

        Text(
          '¿Olvidaste tu contraseña?',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),

        Text(
          isUsername
              ? 'Ingresa tu usuario y tu código único de recuperación para establecer una nueva contraseña segura.'
              : 'Ingresa tu correo electrónico registrado y te enviaremos un código de seguridad para restablecerla.',
          style: TextStyle(
            fontSize: 14,
            color: secondaryTextColor,
            height: 1.4,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),

        Form(
          key: _formKeyEmail,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Método de recuperación',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppTheme.getInputColor(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<RegistrationMethod>(
                    key: const Key('forgot_method_dropdown'),
                    value: _selectedMethod,
                    isExpanded: true,
                    dropdownColor: AppTheme.getCardColor(context),
                    borderRadius: BorderRadius.circular(12),
                    icon: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: primaryColor,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: RegistrationMethod.email,
                        child: Row(
                          children: [
                            Icon(
                              Icons.mail_outline_rounded,
                              size: 19,
                              color: primaryColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Correo electrónico',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: textColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      DropdownMenuItem(
                        value: RegistrationMethod.username,
                        child: Row(
                          children: [
                            Icon(
                              Icons.alternate_email_rounded,
                              size: 19,
                              color: primaryColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Nombre de usuario',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: textColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    onChanged: _onMethodChanged,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isUsername ? 'Nombre de usuario' : 'Correo electrónico',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 8),
              AnimatedErrorField(
                errorText: _emailError,
                borderRadius: 12,
                child: TextField(
                  key: const Key('forgot_credential_input'),
                  controller: _emailController,
                  keyboardType: isUsername
                      ? TextInputType.text
                      : TextInputType.emailAddress,
                  inputFormatters: isUsername
                      ? [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'[a-zA-Z0-9_]'),
                          ),
                          LengthLimitingTextInputFormatter(
                            RegistrationValidator.usernameMaxLength,
                          ),
                        ]
                      : null,
                  decoration: InputDecoration(
                    hintText: isUsername ? 'ej. juan_perez' : 'tu@correo.com',
                    prefixIcon: Icon(
                      isUsername
                          ? Icons.alternate_email_rounded
                          : Icons.mail_outline_rounded,
                    ),
                  ),
                  onChanged: (_) {
                    setState(() {
                      if (_emailError != null) _emailError = null;
                    });
                  },
                  onSubmitted: (_) {
                    if (!isUsername) {
                      _handleSendEmail();
                    }
                  },
                ),
              ),
              if (isUsername) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Mín. 4 caracteres • Solo letras, números y _',
                        style: TextStyle(
                          fontSize: 12,
                          color: secondaryTextColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_emailController.text.length}/${RegistrationValidator.usernameMaxLength}',
                      key: const Key('forgot_username_char_counter'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: primaryColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Código de recuperación',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 8),
                AnimatedErrorField(
                  errorText: _recoveryCodeError,
                  borderRadius: 12,
                  child: TextField(
                    key: const Key('forgot_recovery_code_input'),
                    controller: _recoveryCodeController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      hintText: 'MERC-XXXX-XXXX',
                      prefixIcon: Icon(Icons.key_rounded),
                    ),
                    onChanged: (_) {
                      if (_recoveryCodeError != null) {
                        setState(() => _recoveryCodeError = null);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Ingresa el código único de respaldo que recibiste al crear tu cuenta sin correo.',
                  style: TextStyle(
                    fontSize: 12,
                    color: secondaryTextColor,
                  ),
                ),
                const SizedBox(height: 16),
                _buildPasswordFields(
                  textColor: textColor,
                  onSubmitted: _handleResetPasswordByUsername,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Botón Responsive & Central
        BouncingButton(
          onTap: _isLoading
              ? null
              : (isUsername
                  ? _handleResetPasswordByUsername
                  : _handleSendEmail),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              key: const Key('forgot_submit_button'),
              onPressed: _isLoading
                  ? null
                  : (isUsername
                      ? _handleResetPasswordByUsername
                      : _handleSendEmail),
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: ctaForeground,
                elevation: isDark ? 0 : 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isLoading
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: ctaForeground,
                      ),
                    )
                  : Text(
                      isUsername
                          ? 'Restablecer Contraseña'
                          : 'Enviar código de verificación',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Volver a login
        TextButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/login');
            }
          },
          child: Text(
            'Volver a Iniciar Sesión',
            style: TextStyle(
              color: primaryColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  // --- STEP 2: VERIFICAR CÓDIGO (6 DÍGITOS) ---
  Widget _buildStepCode(
    bool isDark,
    Color primaryColor,
    Color textColor,
    Color secondaryTextColor,
  ) {
    final email = _emailController.text.trim();

    return Column(
      key: const ValueKey('step_code'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.mark_email_read_rounded,
            size: 40,
            color: primaryColor,
          ),
        ),
        const SizedBox(height: 20),

        Text(
          'Verificar código',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),

        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: TextStyle(fontSize: 14, color: secondaryTextColor, height: 1.4),
            children: [
              const TextSpan(text: 'Hemos enviado un código de 6 dígitos a:\n'),
              TextSpan(
                text: email,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          onTap: () {
            setState(() => _currentStep = ForgotPasswordStep.enterEmail);
          },
          child: Text(
            '¿Correo incorrecto? Cambiar',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: primaryColor,
            ),
          ),
        ),
        const SizedBox(height: 28),

        // 6 Inputs para OTP adaptables
        AnimatedErrorField(
          errorText: _codeError,
          borderRadius: 14,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(6, (index) {
              return Expanded(
                child: Container(
                  height: 54,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  child: TextFormField(
                    controller: _codeControllers[index],
                    focusNode: _codeFocusNodes[index],
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    maxLength: 1,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      contentPadding: EdgeInsets.zero,
                      filled: true,
                      fillColor: isDark ? const Color(0xFF17221E) : const Color(0xFFEEF5F1),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: primaryColor.withValues(alpha: 0.3),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: primaryColor,
                          width: 2,
                        ),
                      ),
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    onChanged: (value) {
                      if (_codeError != null) {
                        setState(() => _codeError = null);
                      }
                      if (value.isNotEmpty) {
                        if (index < 5) {
                          _codeFocusNodes[index + 1].requestFocus();
                        } else {
                          _codeFocusNodes[index].unfocus();
                          _handleVerifyCode();
                        }
                      } else {
                        if (index > 0) {
                          _codeFocusNodes[index - 1].requestFocus();
                        }
                      }
                    },
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 24),

        // Botón Responsive & Central
        BouncingButton(
          onTap: _isLoading ? null : _handleVerifyCode,
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleVerifyCode,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Verificar código',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Reenviar código (Wrap responsivo)
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '¿No recibiste el código? ',
              style: TextStyle(fontSize: 13, color: secondaryTextColor),
            ),
            if (_canResend)
              InkWell(
                onTap: _handleResendCode,
                child: Text(
                  'Reenviar',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
              )
            else
              Text(
                'Reenviar en ${_resendSeconds}s',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
          ],
        ),
      ],
    );
  }

  // --- STEP 3: CREAR NUEVA CONTRASEÑA ---
  Widget _buildStepNewPassword(
    bool isDark,
    Color primaryColor,
    Color textColor,
    Color secondaryTextColor,
  ) {
    return Column(
      key: const ValueKey('step_password'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.lock_outline_rounded,
            size: 40,
            color: primaryColor,
          ),
        ),
        const SizedBox(height: 20),

        Text(
          'Nueva Contraseña',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),

        Text(
          'Ingresa una nueva contraseña segura para tu cuenta.',
          style: TextStyle(
            fontSize: 14,
            color: secondaryTextColor,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 28),

        Form(
          key: _formKeyPassword,
          child: _buildPasswordFields(
            textColor: textColor,
            onSubmitted: _handleResetPassword,
          ),
        ),
        const SizedBox(height: 24),

        // Botón Responsive & Central
        BouncingButton(
          onTap: _isLoading ? null : _handleResetPassword,
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleResetPassword,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Restablecer Contraseña',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordFields({
    required Color textColor,
    required VoidCallback onSubmitted,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Nueva Contraseña',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: textColor,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedErrorField(
          errorText: _passwordError,
          borderRadius: 12,
          child: TextField(
            key: const Key('forgot_new_password_input'),
            controller: _passwordController,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              hintText: 'Mínimo 8 caracteres',
              prefixIcon: const Icon(Icons.lock_rounded),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility : Icons.visibility_off,
                ),
                onPressed: () {
                  setState(() => _obscurePassword = !_obscurePassword);
                },
              ),
            ),
            onChanged: (_) {
              if (_passwordError != null) {
                setState(() => _passwordError = null);
              }
            },
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Confirmar Contraseña',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: textColor,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedErrorField(
          errorText: _confirmPasswordError,
          borderRadius: 12,
          child: TextField(
            key: const Key('forgot_confirm_password_input'),
            controller: _confirmPasswordController,
            obscureText: _obscureConfirm,
            decoration: InputDecoration(
              hintText: 'Repite tu nueva contraseña',
              prefixIcon: const Icon(Icons.lock_rounded),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirm ? Icons.visibility : Icons.visibility_off,
                ),
                onPressed: () {
                  setState(() => _obscureConfirm = !_obscureConfirm);
                },
              ),
            ),
            onChanged: (_) {
              if (_confirmPasswordError != null) {
                setState(() => _confirmPasswordError = null);
              }
            },
            onSubmitted: (_) => onSubmitted(),
          ),
        ),
      ],
    );
  }

  // --- STEP 4: ÉXITO Y CONFIRMACIÓN ---
  Widget _buildStepSuccess(
    bool isDark,
    Color primaryColor,
    Color textColor,
    Color secondaryTextColor,
  ) {
    return Column(
      key: const ValueKey('step_success'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            color: const Color(0xFF67C83B).withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.check_circle_rounded,
            size: 54,
            color: Color(0xFF67C83B),
          ),
        ),
        const SizedBox(height: 24),

        Text(
          '¡Contraseña restablecida!',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),

        Text(
          'Tu contraseña ha sido actualizada exitosamente. Ahora puedes ingresar a El Mercadito con tus nuevas credenciales.',
          style: TextStyle(
            fontSize: 14,
            color: secondaryTextColor,
            height: 1.4,
          ),
          textAlign: TextAlign.center,
        ),
        if (_rotatedRecoveryCode != null &&
            _rotatedRecoveryCode!.isNotEmpty) ...[
          const SizedBox(height: 20),
          Container(
            key: const Key('forgot_rotated_recovery_code_box'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: primaryColor.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nuevo código de recuperación (un solo uso):',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: primaryColor,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        _rotatedRecoveryCode!,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: primaryColor,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copiar nuevo código',
                      icon: Icon(Icons.copy_rounded, color: primaryColor),
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: _rotatedRecoveryCode!),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 28),

        // Botón Responsive & Central para Iniciar Sesión
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: () => context.go('/login'),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Iniciar Sesión',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }
}
