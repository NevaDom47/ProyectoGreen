import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/auth_user_profile.dart';
import '../services/auth_service.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';
import 'animated_error_field.dart';
import 'bouncing_button.dart';

/// Muestra la hoja de confirmación para eliminación definitiva de cuenta
/// conforme a la Cláusula 15 de Términos de Uso y la Política de Privacidad.
Future<void> showDeleteAccountConfirmationSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _DeleteAccountConfirmationSheet(),
  );
}

class _DeleteAccountConfirmationSheet extends StatefulWidget {
  const _DeleteAccountConfirmationSheet();

  @override
  State<_DeleteAccountConfirmationSheet> createState() =>
      _DeleteAccountConfirmationSheetState();
}

class _DeleteAccountConfirmationSheetState
    extends State<_DeleteAccountConfirmationSheet> {
  final TextEditingController _confirmController = TextEditingController();
  bool _acceptedConsequences = false;
  bool _isDeleting = false;
  String? _inputError;
  String? _generalError;

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _handleConfirmDelete() async {
    if (_isDeleting) return;

    final typed = _confirmController.text.trim().toUpperCase();
    if (!_acceptedConsequences) {
      SoundService.playError();
      setState(() {
        _generalError =
            'Debes confirmar que entiendes que la eliminación es permanente.';
      });
      return;
    }
    if (typed != 'ELIMINAR') {
      SoundService.playError();
      setState(() {
        _generalError = null;
        _inputError = 'Escribe ELIMINAR exactamente para continuar.';
      });
      return;
    }

    setState(() {
      _isDeleting = true;
      _inputError = null;
      _generalError = null;
    });

    final rootNavigator = Navigator.of(context, rootNavigator: true);
    final router = GoRouter.maybeOf(context);
    final messenger = ScaffoldMessenger.maybeOf(context);

    try {
      await AuthService.instance.deleteAccount();
      if (!mounted) return;
      rootNavigator.pop();
      messenger?.clearSnackBars();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            'Tu cuenta y datos personales han sido eliminados conforme a los Términos y Política de Privacidad.',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
          ),
          backgroundColor: const Color(0xFF016042),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      router?.go('/login');
    } on AppAuthException catch (e) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isDeleting = false;
        _generalError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      SoundService.playError();
      setState(() {
        _isDeleting = false;
        _generalError =
            'No se pudo eliminar la cuenta en este momento. Inténtalo de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final surfaceColor = AppTheme.getElevatedCardColor(context);
    final cardColor = AppTheme.getCardColor(context);
    final textColor = AppTheme.getTextColor(context);
    final subtextColor = AppTheme.getSecondaryTextColor(context);
    final borderColor = AppTheme.getBorderColor(context);
    final primaryColor = AppTheme.getPrimaryColor(context);
    final dangerColor =
        isDark ? AppTheme.functionalError : const Color(0xFFDC2626);

    return PopScope(
      canPop: !_isDeleting,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          key: const Key('delete_account_confirmation_sheet'),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: borderColor, width: 1)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: subtextColor.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: dangerColor.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.delete_forever_rounded,
                          color: dangerColor,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Eliminar cuenta definitivamente',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: textColor,
                              ),
                            ),
                            Text(
                              'Según Términos de Uso (Cláusula 15) y Privacidad',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: subtextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: dangerColor.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildLegalBullet(
                          icon: Icons.check_circle_outline_rounded,
                          iconColor: dangerColor,
                          textColor: textColor,
                          title: 'Qué se elimina permanentemente:',
                          body:
                              'Tu cuenta, perfil de comprador o proveedor, datos de contacto (nombre, usuario, correo y teléfono), códigos de recuperación, publicaciones, fotos, tokens de sesión y preferencias.',
                        ),
                        const SizedBox(height: 10),
                        _buildLegalBullet(
                          icon: Icons.gavel_rounded,
                          iconColor: subtextColor,
                          textColor: textColor,
                          title: 'Qué podría conservarse:',
                          body:
                              'Únicamente la información mínima necesaria para obligaciones fiscales, prevención de fraude o requerimientos judiciales durante el plazo legal aplicable.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _isDeleting
                          ? null
                          : () {
                              final router = GoRouter.maybeOf(context);
                              router?.push('/legal-policies');
                            },
                      icon: Icon(
                        Icons.description_outlined,
                        size: 16,
                        color: primaryColor,
                      ),
                      label: Text(
                        'Leer Términos y Política de Privacidad',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: primaryColor,
                        ),
                      ),
                    ),
                  ),
                  CheckboxListTile(
                    key: const Key('delete_account_terms_checkbox'),
                    value: _acceptedConsequences,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: dangerColor,
                    onChanged: _isDeleting
                        ? null
                        : (val) {
                            setState(() {
                              _acceptedConsequences = val ?? false;
                              if (_acceptedConsequences) _generalError = null;
                            });
                          },
                    title: Text(
                      'Entiendo que esta acción es definitiva y eliminará mi cuenta y datos personales.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Para confirmar, escribe ELIMINAR:',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  AnimatedErrorField(
                    errorText: _inputError,
                    borderRadius: 12,
                    child: TextField(
                      key: const Key('delete_account_confirm_input'),
                      controller: _confirmController,
                      enabled: !_isDeleting,
                      textCapitalization: TextCapitalization.characters,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                      decoration: InputDecoration(
                        hintText: 'ELIMINAR',
                        hintStyle: GoogleFonts.plusJakartaSans(
                          color: AppTheme.getTertiaryTextColor(context),
                        ),
                      ),
                      onChanged: (_) {
                        if (_inputError != null) {
                          setState(() => _inputError = null);
                        }
                      },
                    ),
                  ),
                  if (_generalError != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 16,
                          color: dangerColor,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _generalError!,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: dangerColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                  BouncingButton(
                    onTap: _isDeleting ? null : _handleConfirmDelete,
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        key: const Key('confirm_delete_account_button'),
                        onPressed: _isDeleting ? null : _handleConfirmDelete,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: dangerColor,
                          foregroundColor: Colors.white,
                          elevation: isDark ? 0 : 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _isDeleting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.3,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'Eliminar mi cuenta definitivamente',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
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
                      onPressed: _isDeleting
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Cancelar',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLegalBullet({
    required IconData icon,
    required Color iconColor,
    required Color textColor,
    required String title,
    required String body,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 16, color: iconColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                height: 1.4,
                color: textColor,
              ),
              children: [
                TextSpan(
                  text: '$title ',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                TextSpan(
                  text: body,
                  style: TextStyle(
                    fontWeight: FontWeight.w400,
                    color: textColor.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
