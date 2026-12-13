import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/auth_service.dart';
import '../services/user_session.dart';
import '../theme/app_theme.dart';
import '../widgets/bouncing_button.dart';
import '../widgets/delete_account_sheet.dart';
import '../widgets/email_change_verification_sheet.dart';

class AccountConfigScreen extends StatefulWidget {
  const AccountConfigScreen({super.key});

  @override
  State<AccountConfigScreen> createState() => _AccountConfigScreenState();
}

class _AccountConfigScreenState extends State<AccountConfigScreen> {
  bool get _isUsernameAccount =>
      UserSession.authProvider == 'username' ||
      (UserSession.authProvider == null &&
          (UserSession.username?.trim().isNotEmpty ?? false) &&
          (UserSession.email?.trim().isEmpty ?? true));

  // Local State hydrated from UserSession with fallback defaults
  late String _fullName =
      (UserSession.fullName?.trim().isNotEmpty ?? false)
          ? UserSession.fullName!.trim()
          : 'Mateo Estrada';
  late String _userName = _isUsernameAccount &&
          (UserSession.username?.trim().isNotEmpty ?? false)
      ? '@${UserSession.username!.trim()}'
      : 'No disponible';
  late String? _email =
      (UserSession.email?.trim().isNotEmpty ?? false)
          ? UserSession.email!.trim()
          : (_isUsernameAccount ? null : 'm.estrada@agro-mail.com');
  late String _phone =
      (UserSession.phone?.trim().isNotEmpty ?? false)
          ? UserSession.phone!.trim()
          : '+52 55 1234 5678';
  late bool _isEmailVerified = _email != null
      ? (UserSession.email != null ? UserSession.isEmailVerified : true)
      : false;

  Future<void> _openEmailVerificationModal() async {
    final updatedProfile = await showEmailChangeVerificationSheet(
      context: context,
      currentEmail: _email,
      isAssociatingForUsername: _isUsernameAccount && _email == null,
    );
    if (!mounted || updatedProfile == null || updatedProfile.email == null) {
      return;
    }

    setState(() {
      _email = updatedProfile.email;
      _isEmailVerified = updatedProfile.isEmailVerified;
      if (updatedProfile.authProvider == 'username' &&
          (updatedProfile.username?.trim().isNotEmpty ?? false)) {
        _userName = '@${updatedProfile.username!.trim()}';
      }
    });

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isUsernameAccount
              ? 'Correo verificado y asociado. Ya puedes usarlo para restablecer tu clave.'
              : 'Correo electrónico verificado y actualizado correctamente.',
        ),
        backgroundColor: const Color(0xFF00462f),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _showEditModal({
    required String label,
    required String initialValue,
    required Function(String) onSave,
    TextInputType keyboardType = TextInputType.text,
  }) {
    // If editing a phone number, clean up non-digits from the initial value so it conforms to the digits-only rule
    final cleanValue = keyboardType == TextInputType.phone
        ? initialValue.replaceAll(RegExp(r'\D'), '')
        : initialValue;

    final TextEditingController controller = TextEditingController(text: cleanValue);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1c2c26) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.all(24),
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
              const SizedBox(height: 24),
              Text(
                'Editar $label',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? const Color(0xFFeef2ed) : const Color(0xFF00462f),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Asegúrate de ingresar información válida para mantener tu cuenta actualizada.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: controller,
                keyboardType: keyboardType,
                autofocus: true,
                inputFormatters: keyboardType == TextInputType.phone
                    ? [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(15),
                      ]
                    : null,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isDark ? const Color(0xFFeef2ed) : const Color(0xFF181d1a),
                ),
                decoration: InputDecoration(
                  labelText: label,
                  labelStyle: GoogleFonts.plusJakartaSans(color: const Color(0xFF486456)),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF0f231d) : const Color(0xFFf7faf5),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF00462f), width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    onSave(controller.text);
                    context.pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('$label actualizado correctamente'),
                        backgroundColor: const Color(0xFF00462f),
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00462f),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: Text(
                    'GUARDAR CAMBIOS',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Design Colors from Emerald Harvest
    const primaryGreen = Color(0xFF00462f);
    final bgColor = isDark ? const Color(0xFF0f231d) : const Color(0xFFf7faf5);
    final surfaceColor = isDark ? const Color(0xFF1c2c26) : Colors.white;
    final onSurfaceColor = isDark ? const Color(0xFFeef2ed) : const Color(0xFF181d1a);
    final secondaryTextColor = isDark ? const Color(0xFF67C83B) : const Color(0xFF486456);
    final outlineColor = isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFF6f7a73).withValues(alpha: 0.1);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: isDark ? const Color(0xFF67C83B) : primaryGreen),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Configuración de cuenta',
          style: GoogleFonts.plusJakartaSans(
            color: isDark ? const Color(0xFF67C83B) : primaryGreen,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 16),
              _buildSectionHeader('INFORMACIÓN PERSONAL', secondaryTextColor),
              const SizedBox(height: 16),
              _buildPersonalInformationGrid(isDark, surfaceColor, onSurfaceColor, outlineColor),
              const SizedBox(height: 32),
              _buildSectionHeader('SEGURIDAD', secondaryTextColor),
              const SizedBox(height: 16),
              _buildSecuritySection(isDark, surfaceColor, onSurfaceColor, outlineColor, secondaryTextColor),
              const SizedBox(height: 20),
              _buildDeleteAccountSection(isDark, surfaceColor),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color color) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        title,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
          letterSpacing: 2.0,
        ),
      ),
    );
  }

  Widget _buildPersonalInformationGrid(bool isDark, Color surfaceColor, Color onSurfaceColor, Color outlineColor) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildInfoTile(
                'Nombre completo', 
                _fullName, 
                isDark, 
                surfaceColor, 
                onSurfaceColor, 
                outlineColor,
                onTap: () => _showEditModal(
                  label: 'Nombre completo',
                  initialValue: _fullName,
                  onSave: (val) {
                  setState(() => _fullName = val);
                  AuthService.instance.persistAccountProfile(fullName: val);
                },
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildInfoTile(
                'Nombre de usuario',
                _userName,
                isDark,
                surfaceColor,
                onSurfaceColor,
                outlineColor,
                isEnabled: _isUsernameAccount,
                onTap: null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildInfoTile(
          'Correo electrónico',
          _email ?? 'Sin correo asociado',
          isDark,
          surfaceColor,
          onSurfaceColor,
          outlineColor,
          isVerified: _isEmailVerified,
          statusBadgeLabel: _email == null ? 'SIN ASOCIAR' : null,
          onTap: _openEmailVerificationModal,
        ),
        const SizedBox(height: 12),
        _buildInfoTile(
          'Número de teléfono', 
          _phone, 
          isDark, 
          surfaceColor, 
          onSurfaceColor, 
          outlineColor,
          onTap: () => _showEditModal(
            label: 'Número de teléfono',
            initialValue: _phone,
            keyboardType: TextInputType.phone,
            onSave: (val) {
              setState(() => _phone = val);
              AuthService.instance.persistAccountProfile(phone: val);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildInfoTile(
    String label, 
    String value, 
    bool isDark, 
    Color surfaceColor, 
    Color onSurfaceColor, 
    Color outlineColor, {
    bool isVerified = false, 
    String? statusBadgeLabel,
    bool isEnabled = true,
    VoidCallback? onTap,
  }) {
    final effectiveTileBg = !isEnabled
        ? (isDark ? surfaceColor.withValues(alpha: 0.5) : const Color(0xFFF1F4F0))
        : surfaceColor;
    final effectiveLabelColor = !isEnabled
        ? (isDark ? Colors.white30 : Colors.grey[400]!)
        : Colors.grey;
    final effectiveValueColor = !isEnabled
        ? (isDark ? Colors.white38 : const Color(0xFF8A928D))
        : onSurfaceColor;
    final effectiveChevronColor = !isEnabled
        ? (isDark ? Colors.white12 : Colors.grey[300]!)
        : Colors.grey;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isEnabled ? onTap : null,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: effectiveTileBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: outlineColor),
            boxShadow: isEnabled
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    )
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      label.toUpperCase(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                        color: effectiveLabelColor,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  if (!isEnabled) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'INACTIVO',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 7.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: isDark ? Colors.white38 : Colors.grey[600],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            value,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: effectiveValueColor,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isVerified) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00462f).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'VERIFICADO',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 7,
                                fontWeight: FontWeight.w900,
                                color: isDark
                                    ? const Color(0xFF67C83B)
                                    : const Color(0xFF00462f),
                              ),
                            ),
                          ),
                        ] else if (statusBadgeLabel != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.orange.withValues(alpha: 0.16)
                                  : Colors.orange.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              statusBadgeLabel,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 7,
                                fontWeight: FontWeight.w900,
                                color: isDark
                                    ? Colors.orange[300]
                                    : Colors.orange[800],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (onTap != null)
                    Icon(Icons.chevron_right, color: effectiveChevronColor, size: 18),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSecuritySection(bool isDark, Color surfaceColor, Color onSurfaceColor, Color outlineColor, Color secondaryTextColor) {
    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: outlineColor),
      ),
      child: Column(
        children: [
          _buildSecurityTile(
            'Autenticación en dos pasos (2FA)',
            'Mayor seguridad para tus transacciones',
            Icons.verified_user,
            isDark,
            onSurfaceColor,
            secondaryTextColor,
            trailing: const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
            onTap: () => context.push('/2fa-config'),
          ),
          Divider(height: 1, color: outlineColor),
          _buildSecurityTile(
            'Cerrar sesión en otros dispositivos',
            '3 dispositivos activos actualmente',
            Icons.phonelink_erase,
            isDark,
            onSurfaceColor,
            secondaryTextColor,
            trailing: const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
            onTap: () => context.push('/active-devices'),
          ),
        ],
      ),
    );
  }

  Widget _buildDeleteAccountSection(bool isDark, Color surfaceColor) {
    final dangerColor =
        isDark ? AppTheme.functionalError : const Color(0xFFDC2626);

    return BouncingButton(
      onTap: () => showDeleteAccountConfirmationSheet(context),
      child: Container(
        key: const Key('delete_account_tile'),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: dangerColor.withValues(alpha: isDark ? 0.35 : 0.25),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: dangerColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.delete_forever_outlined,
                  color: dangerColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Eliminar cuenta',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: dangerColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Elimina tus datos conforme a los Términos y Privacidad',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: dangerColor, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSecurityTile(String title, String subtitle, IconData icon, bool isDark, Color titleColor, Color subtitleColor, {required Widget trailing, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0f231d) : const Color(0xFFf5f8f7),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: titleColor, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: titleColor,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}
