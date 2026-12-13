import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/auth_user_profile.dart';
import '../services/auth_service.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';
import '../utils/registration_validator.dart';
import 'animated_error_field.dart';
import 'bouncing_button.dart';

enum _EmailChangeStep {
  enterEmail,
  verifyCode,
}

/// Bottom sheet modal de verificación obligatoria para cambiar o asociar correo electrónico.
/// Retorna el [AuthUserProfile] actualizado únicamente cuando el servidor confirma
/// la verificación; si se cancela o falla, devuelve `null` sin aplicar cambios.
Future<AuthUserProfile?> showEmailChangeVerificationSheet({
  required BuildContext context,
  String? currentEmail,
  required bool isAssociatingForUsername,
}) {
  return showModalBottomSheet<AuthUserProfile>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => EmailChangeVerificationSheet(
      currentEmail: currentEmail,
      isAssociatingForUsername: isAssociatingForUsername,
    ),
  );
}

class EmailChangeVerificationSheet extends StatefulWidget {
  final String? currentEmail;
  final bool isAssociatingForUsername;

  const EmailChangeVerificationSheet({
    super.key,
    required this.currentEmail,
    required this.isAssociatingForUsername,
  });

  @override
  State<EmailChangeVerificationSheet> createState() =>
      _EmailChangeVerificationSheetState();
}

class _EmailChangeVerificationSheetState
    extends State<EmailChangeVerificationSheet> {
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();

  _EmailChangeStep _step = _EmailChangeStep.enterEmail;
  String _pendingEmail = '';
  String? _emailError;
  String? _otpError;
  String? _pendingPreviousEmail;
  bool _isLoading = false;

  Timer? _resendTimer;
  int _resendSeconds = 0;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 55);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds > 1) {
        setState(() => _resendSeconds--);
      } else {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      }
    });
  }

  Future<void> _handleRequestChange() async {
    SoundService.playButtonClick();
    final raw = _emailController.text.trim();
    final validationError = RegistrationValidator.validateEmail(raw);
    if (validationError != null) {
      SoundService.playError();
      setState(() => _emailError = validationError);
      return;
    }

    final normalized = raw.toLowerCase();
    if (normalized.endsWith('@username.elmercadito.local')) {
      SoundService.playError();
      setState(
        () => _emailError = 'Ingresa una dirección de correo electrónico real.',
      );
      return;
    }

    if (widget.currentEmail != null &&
        normalized == widget.currentEmail!.trim().toLowerCase()) {
      SoundService.playError();
      setState(
        () => _emailError = 'Ingresa un correo electrónico distinto al actual.',
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _emailError = null;
      _otpError = null;
      _pendingPreviousEmail = null;
    });

    try {
      await AuthService.instance.requestEmailChange(newEmail: normalized);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _pendingEmail = normalized;
        _step = _EmailChangeStep.verifyCode;
      });
      _startResendCooldown();
    } on AppAuthException catch (e) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isLoading = false;
        _emailError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isLoading = false;
        _emailError = 'No se pudo enviar el código de verificación.';
      });
    }
  }

  Future<void> _handleVerifyOtp() async {
    SoundService.playButtonClick();
    final code = _otpController.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) {
      SoundService.playError();
      setState(
        () => _otpError = 'Ingresa el código de 6 dígitos enviado a tu correo.',
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _otpError = null;
    });

    try {
      final result = await AuthService.instance.verifyEmailChangeOtp(
        newEmail: _pendingEmail,
        token: code,
      );
      if (!mounted) return;
      _handleVerificationResult(result);
    } on AppAuthException catch (e) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isLoading = false;
        _otpError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isLoading = false;
        _otpError = 'No se pudo verificar el código ingresado.';
      });
    }
  }

  Future<void> _handleCheckLinkConfirmed() async {
    SoundService.playButtonClick();
    setState(() {
      _isLoading = true;
      _otpError = null;
    });

    try {
      final result = await AuthService.instance.confirmEmailChangeFromLink(
        expectedNewEmail: _pendingEmail,
      );
      if (!mounted) return;
      _handleVerificationResult(result);
    } on AppAuthException catch (e) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isLoading = false;
        _otpError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isLoading = false;
        _otpError = 'No se pudo confirmar la verificación del correo.';
      });
    }
  }

  void _handleVerificationResult(EmailChangeVerificationResult result) {
    if (result.isConfirmed) {
      SoundService.playTaskCompleted();
      setState(() => _isLoading = false);
      Navigator.of(context).pop(result.profile);
      return;
    }

    if (result.status ==
        EmailChangeVerificationStatus.pendingPreviousEmailConfirmation) {
      setState(() {
        _isLoading = false;
        _pendingPreviousEmail = result.pendingPreviousEmail ?? widget.currentEmail;
        _otpError =
            'El nuevo correo ya fue confirmado. Para aplicar el cambio, confirma también el enlace enviado a ${_pendingPreviousEmail ?? 'tu correo anterior'} y presiona "Ya confirmé desde el enlace del correo".';
      });
      return;
    }

    SoundService.playError();
    setState(() {
      _isLoading = false;
      _otpError =
          'El correo aún no ha sido verificado. Revisa tu bandeja en $_pendingEmail o ingresa el código de 6 dígitos.';
    });
  }

  Future<void> _handleResend() async {
    if (_resendSeconds > 0 || _isLoading) return;
    SoundService.playButtonClick();
    setState(() {
      _isLoading = true;
      _otpError = null;
    });

    try {
      await AuthService.instance.resendEmailChange(newEmail: _pendingEmail);
      if (!mounted) return;
      setState(() => _isLoading = false);
      _startResendCooldown();
    } on AppAuthException catch (e) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isLoading = false;
        _otpError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isLoading = false;
        _otpError = 'No se pudo reenviar el correo de verificación.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = AppTheme.getCardColor(context);
    final inputBg = AppTheme.getInputColor(context);
    final accentColor = AppTheme.getPrimaryColor(context);
    final textColor = AppTheme.getTextColor(context);
    final mutedColor = AppTheme.getSecondaryTextColor(context);
    final outlineColor = AppTheme.getBorderColor(context);

    final String titleText;
    final String subtitleText;
    if (_step == _EmailChangeStep.enterEmail) {
      titleText = widget.isAssociatingForUsername
          ? 'Asociar correo electrónico'
          : 'Cambiar correo electrónico';
      subtitleText = widget.isAssociatingForUsername
          ? 'Asocia y verifica un correo real para poder restablecer tu contraseña si la olvidas. No se aplicará hasta completarlo.'
          : 'Por seguridad debes verificar el nuevo correo antes de aplicar el cambio en tu perfil.';
    } else {
      titleText = 'Verificar correo electrónico';
      subtitleText =
          'Enviamos un código de 6 dígitos y un enlace de confirmación a $_pendingEmail. Si cancelas ahora, no se aplicará el cambio.';
    }

    return Padding(
      key: const Key('email_change_verification_modal'),
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _step == _EmailChangeStep.enterEmail
                          ? Icons.alternate_email
                          : Icons.mark_email_read_outlined,
                      color: accentColor,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      titleText,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('close_email_change_modal_button'),
                    onPressed: _isLoading
                        ? null
                        : () => Navigator.of(context).pop(null),
                    icon: Icon(Icons.close, color: mutedColor),
                    tooltip: 'Cerrar',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                subtitleText,
                style: GoogleFonts.manrope(
                  fontSize: 13.5,
                  height: 1.45,
                  color: mutedColor,
                ),
              ),
              if (widget.currentEmail != null &&
                  _step == _EmailChangeStep.enterEmail) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: outlineColor),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.verified_outlined, size: 16, color: mutedColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Correo actual: ${widget.currentEmail}',
                          style: GoogleFonts.manrope(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              if (_step == _EmailChangeStep.enterEmail) ...[
                AnimatedErrorField(
                  errorText: _emailError,
                  child: TextField(
                    key: const Key('email_change_input'),
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (_emailError != null) {
                        setState(() => _emailError = null);
                      }
                    },
                    onSubmitted: (_) => _handleRequestChange(),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                    decoration: InputDecoration(
                      labelText: widget.isAssociatingForUsername
                          ? 'Nuevo correo para asociar'
                          : 'Nuevo correo electrónico',
                      hintText: 'ejemplo@correo.com',
                      labelStyle: GoogleFonts.plusJakartaSans(color: mutedColor),
                      filled: true,
                      fillColor: inputBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: AppTheme.primary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                BouncingButton(
                  onTap: _isLoading ? () {} : _handleRequestChange,
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      key: const Key('send_email_change_verification_button'),
                      onPressed: _isLoading ? null : _handleRequestChange,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'ENVIAR VERIFICACIÓN',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                    ),
                  ),
                ),
              ] else ...[
                AnimatedErrorField(
                  errorText: _otpError,
                  child: TextField(
                    key: const Key('email_change_otp_input'),
                    controller: _otpController,
                    keyboardType: TextInputType.number,
                    autofocus: true,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    onChanged: (_) {
                      if (_otpError != null) {
                        setState(() => _otpError = null);
                      }
                    },
                    onSubmitted: (_) => _handleVerifyOtp(),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 8,
                      color: textColor,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Código de 6 dígitos',
                      hintText: '000000',
                      labelStyle: GoogleFonts.plusJakartaSans(color: mutedColor),
                      filled: true,
                      fillColor: inputBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: AppTheme.primary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                BouncingButton(
                  onTap: _isLoading ? () {} : _handleVerifyOtp,
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      key: const Key('verify_email_change_otp_button'),
                      onPressed: _isLoading ? null : _handleVerifyOtp,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'VERIFICAR Y GUARDAR CORREO',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    key: const Key('confirm_email_change_link_button'),
                    onPressed: _isLoading ? null : _handleCheckLinkConfirmed,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accentColor,
                      side: BorderSide(color: outlineColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Ya confirmé desde el enlace del correo',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      key: const Key('resend_email_change_button'),
                      onPressed:
                          (_resendSeconds > 0 || _isLoading) ? null : _handleResend,
                      child: Text(
                        _resendSeconds > 0
                            ? 'Reenviar en ${_resendSeconds}s'
                            : 'Reenviar código',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const Key('cancel_email_change_button'),
                      onPressed: _isLoading
                          ? null
                          : () => Navigator.of(context).pop(null),
                      child: Text(
                        'Cancelar',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: mutedColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
