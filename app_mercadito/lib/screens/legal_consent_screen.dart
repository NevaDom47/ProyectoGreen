import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../data/legal_policies_data.dart';
import '../services/auth_service.dart';
import '../services/sound_service.dart';
import '../services/user_session.dart';
import '../theme/app_theme.dart';
import '../widgets/bouncing_button.dart';

class LegalConsentScreen extends StatefulWidget {
  const LegalConsentScreen({super.key});

  @override
  State<LegalConsentScreen> createState() => _LegalConsentScreenState();
}

class _LegalConsentScreenState extends State<LegalConsentScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _handleReject() async {
    SoundService.playButtonClick();
    if (!context.canPop() && UserSession.authUserId != null) {
      await AuthService.instance.signOut();
    }
    UserSession.rejectLegalPolicies();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop(false);
    } else {
      context.go('/login');
    }
  }

  Future<void> _handleAccept() async {
    SoundService.playButtonClick();
    UserSession.acceptLegalPolicies();
    if (context.canPop()) {
      context.pop(true);
      return;
    }
    if (UserSession.authUserId != null) {
      try {
        await AuthService.instance.persistLegalConsent();
      } catch (_) {
        // No bloquear la navegación si falla el guardado remoto transitoriamente.
      }
      if (!mounted) return;
    }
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

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final bgColor = AppTheme.getBackgroundColor(context);
    final cardColor = AppTheme.getCardColor(context);
    final elevatedColor = AppTheme.getElevatedCardColor(context);
    final primaryColor = AppTheme.getPrimaryColor(context);
    final ctaColor = AppTheme.getPrimaryCtaColor(context);
    final textColor = AppTheme.getTextColor(context);
    final subtextColor = AppTheme.getSecondaryTextColor(context);
    final borderColor = AppTheme.getBorderColor(context);

    final activeDoc = _tabController.index == 0
        ? LegalPoliciesData.terminosYCondiciones
        : LegalPoliciesData.politicaDePrivacidad;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          key: const Key('legal_consent_back_button'),
          icon: Icon(Icons.arrow_back_rounded, color: primaryColor),
          onPressed: _handleReject,
        ),
        title: Text(
          'Términos y Privacidad',
          style: GoogleFonts.plusJakartaSans(
            color: textColor,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppTheme.darkPrimaryLight
                          : AppTheme.lightPrimaryLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: primaryColor.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          color: primaryColor,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Para iniciar sesión por primera vez en El Mercadito, revisa y acepta nuestros Términos y Condiciones y nuestra Política de Privacidad.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              height: 1.4,
                              color: textColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppTheme.darkSurface2
                          : const Color(0xFFECEFEA),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      indicator: BoxDecoration(
                        color: primaryColor,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      labelColor:
                          isDark ? AppTheme.darkOnPrimary : Colors.white,
                      unselectedLabelColor: subtextColor,
                      labelStyle: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                      unselectedLabelStyle: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      tabs: const [
                        Tab(text: 'Términos y Condiciones'),
                        Tab(text: 'Política de Privacidad'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor),
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: activeDoc.clauses.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  activeDoc.icon,
                                  color: primaryColor,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    activeDoc.title,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: textColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${activeDoc.subtitle} • Actualizado: ${activeDoc.lastUpdated}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                color: subtextColor,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Divider(color: borderColor, height: 1),
                          ],
                        );
                      }

                      final clause = activeDoc.clauses[index - 1];
                      return _buildClauseBlock(
                        clause: clause,
                        primaryColor: primaryColor,
                        textColor: textColor,
                        subtextColor: subtextColor,
                      );
                    },
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: BoxDecoration(
                color: elevatedColor,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Al presionar Aceptar, aceptas los Términos y Condiciones y la Política de Privacidad de El Mercadito.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: subtextColor,
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final stackVertically = constraints.maxWidth < 300;
                      final rejectButton = OutlinedButton(
                        key: const Key('reject_legal_consent_button'),
                        onPressed: _handleReject,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          backgroundColor: isDark
                              ? AppTheme.darkSurface2
                              : Colors.white,
                          foregroundColor: AppTheme.functionalError,
                          side: BorderSide(
                            color: AppTheme.functionalError.withValues(alpha: 0.65),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          'Rechazar',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      );

                      final acceptButton = BouncingButton(
                        onTap: _handleAccept,
                        child: ElevatedButton(
                          key: const Key('accept_legal_consent_button'),
                          onPressed: _handleAccept,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            backgroundColor: ctaColor,
                            foregroundColor: isDark
                                ? AppTheme.darkOnPrimary
                                : Colors.white,
                            elevation: isDark ? 0 : 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            'Aceptar y continuar',
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      );

                      if (stackVertically) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            acceptButton,
                            const SizedBox(height: 10),
                            rejectButton,
                          ],
                        );
                      }

                      return Row(
                        children: [
                          Expanded(child: rejectButton),
                          const SizedBox(width: 12),
                          Expanded(flex: 2, child: acceptButton),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClauseBlock({
    required PolicyClause clause,
    required Color primaryColor,
    required Color textColor,
    required Color subtextColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          clause.title,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: primaryColor,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          clause.content,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13.5,
            height: 1.5,
            color: textColor,
          ),
        ),
        if (clause.points.isNotEmpty) ...[
          const SizedBox(height: 8),
          ...clause.points.map(
            (point) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• ',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: primaryColor,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      point,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        height: 1.45,
                        color: subtextColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
