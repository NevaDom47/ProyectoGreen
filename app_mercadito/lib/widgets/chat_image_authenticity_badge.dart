import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';

/// Renderiza de forma segura una imagen del chat desde red, asset local o archivo.
Widget buildChatImageWidget(
  String path, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
}) {
  final cleanPath = path.trim();
  Widget errorFallback() => Container(
        width: width,
        height: height ?? 160,
        color: Colors.grey.shade800.withValues(alpha: 0.25),
        alignment: Alignment.center,
        child: const Icon(
          Icons.broken_image_outlined,
          color: Colors.white70,
          size: 28,
        ),
      );

  if (cleanPath.startsWith('http://') || cleanPath.startsWith('https://')) {
    return Image.network(
      cleanPath,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, _, _) => errorFallback(),
    );
  }

  if (cleanPath.startsWith('assets/')) {
    return Image.asset(
      cleanPath,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, _, _) => errorFallback(),
    );
  }

  if (kIsWeb) {
    return Image.network(
      cleanPath,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, _, _) => errorFallback(),
    );
  }

  return Image.file(
    File(cleanPath),
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (_, _, _) => errorFallback(),
  );
}

/// Pastilla de alto contraste para distinguir si una foto del chat
/// fue capturada En Vivo o subida De Galería.
class ChatImageOriginPill extends StatelessWidget {
  final bool isLive;

  const ChatImageOriginPill({
    super.key,
    required this.isLive,
  });

  @override
  Widget build(BuildContext context) {
    final Color bgColor =
        isLive ? const Color(0xFF059669) : const Color(0xFFDC2626);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.92),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLive) ...[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Icon(
            isLive ? Icons.photo_camera_rounded : Icons.photo_library_rounded,
            size: 12,
            color: Colors.white,
          ),
          const SizedBox(width: 4),
          Text(
            isLive ? 'EN VIVO' : 'DE GALERÍA',
            style: GoogleFonts.manrope(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Cintillo informativo de alto contraste debajo de la foto dentro de la burbuja del chat.
class ChatImageAuthenticityStrip extends StatelessWidget {
  final bool isLive;
  final bool isMe;
  final bool isDark;
  final VoidCallback? onTap;

  const ChatImageAuthenticityStrip({
    super.key,
    required this.isLive,
    required this.isMe,
    required this.isDark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bool useLightSurface = isMe || !isDark;

    final Color bgColor = isLive
        ? (useLightSurface ? const Color(0xFFECFDF5) : const Color(0xFF0D2B22))
        : (useLightSurface ? const Color(0xFFFEF2F2) : const Color(0xFF2D1417));

    final Color borderColor = isLive
        ? (useLightSurface ? const Color(0xFF10B981) : const Color(0xFF34D399))
        : (useLightSurface ? const Color(0xFFEF4444) : const Color(0xFFF87171));

    final Color accentColor = isLive
        ? (useLightSurface ? const Color(0xFF059669) : const Color(0xFF34D399))
        : (useLightSurface ? const Color(0xFFDC2626) : const Color(0xFFFCA5A5));

    final Color titleColor = isLive
        ? (useLightSurface ? const Color(0xFF065F46) : const Color(0xFF6EE7B7))
        : (useLightSurface ? const Color(0xFF991B1B) : const Color(0xFFFECACA));

    final Color subtitleColor = isLive
        ? (useLightSurface ? const Color(0xFF047857) : const Color(0xFFA7F3D0))
        : (useLightSurface ? const Color(0xFFB91C1C) : const Color(0xFFFCA5A5));

    return SizedBox(
      width: 220,
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: borderColor, width: 1.2),
        ),
        child: InkWell(
          key: ValueKey(
            'chat_image_authenticity_strip_${isLive ? 'live' : 'gallery'}',
          ),
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            HapticFeedback.selectionClick();
            SoundService.playButtonClick();
            onTap?.call();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                Icon(
                  isLive
                      ? Icons.verified_rounded
                      : Icons.warning_amber_rounded,
                  size: 16,
                  color: accentColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isLive ? 'Foto tomada en vivo' : 'Subida de galería',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: titleColor,
                          height: 1.15,
                        ),
                      ),
                      Text(
                        isLive
                            ? 'Cámara verificada al momento'
                            : 'Foto previa • Verifica frescura',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: subtitleColor,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: accentColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bloque completo de imagen en el chat con marco semántico, pastilla superior
/// y cintillo informativo inferior.
class ChatImageMessageBubbleContent extends StatelessWidget {
  final String imagePath;
  final bool? isLive;
  final bool isMe;
  final bool isDark;
  final VoidCallback onTapImage;
  final VoidCallback? onTapBadge;

  const ChatImageMessageBubbleContent({
    super.key,
    required this.imagePath,
    required this.isLive,
    required this.isMe,
    required this.isDark,
    required this.onTapImage,
    this.onTapBadge,
  });

  @override
  Widget build(BuildContext context) {
    final bool? liveState = isLive;
    final Color frameBorderColor = liveState == null
        ? Colors.transparent
        : (liveState ? const Color(0xFF34D399) : const Color(0xFFF87171));

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: onTapImage,
            child: Container(
              width: 220,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: liveState == null
                    ? null
                    : Border.all(color: frameBorderColor, width: 2),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(liveState == null ? 10 : 10),
                child: Stack(
                  children: [
                    buildChatImageWidget(
                      imagePath,
                      width: 220,
                      fit: BoxFit.cover,
                    ),
                    if (liveState != null)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: ChatImageOriginPill(isLive: liveState),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (liveState != null) ...[
            const SizedBox(height: 6),
            ChatImageAuthenticityStrip(
              isLive: liveState,
              isMe: isMe,
              isDark: isDark,
              onTap: onTapBadge,
            ),
          ],
        ],
      ),
    );
  }
}

/// Hoja modal con detalle de verificación de origen y acción rápida para
/// solicitar una toma En Vivo cuando la fotografía fue cargada de galería.
class ChatImageAuthenticitySheet extends StatelessWidget {
  final bool isLive;
  final String? time;
  final int? verificationScore;
  final VoidCallback? onRequestLivePhoto;

  const ChatImageAuthenticitySheet({
    super.key,
    required this.isLive,
    this.time,
    this.verificationScore,
    this.onRequestLivePhoto,
  });

  static Future<void> show(
    BuildContext context, {
    required bool isLive,
    String? time,
    int? verificationScore,
    VoidCallback? onRequestLivePhoto,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ChatImageAuthenticitySheet(
        isLive: isLive,
        time: time,
        verificationScore: verificationScore,
        onRequestLivePhoto: onRequestLivePhoto,
      ),
    );
  }

  String _describeVerificationLevel() {
    final score = verificationScore;
    if (score == null) {
      return isLive
          ? 'Captura directa confirmada'
          : 'Archivo previo de galería';
    }
    if (score >= 70) return 'Alta confianza ($score pts)';
    if (score >= 40) return 'Captura en vivo validada ($score pts)';
    return 'Archivo externo / galería ($score pts)';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final cardColor = AppTheme.getElevatedCardColor(context);
    final secondaryCard = AppTheme.getSecondaryBackgroundColor(context);
    final textColor = AppTheme.getTextColor(context);
    final subtextColor = AppTheme.getSecondaryTextColor(context);
    final borderColor = AppTheme.getBorderColor(context);
    final primaryCtaColor = AppTheme.getPrimaryCtaColor(context);

    final Color statusBg = isLive
        ? (isDark ? const Color(0xFF0D2B22) : const Color(0xFFECFDF5))
        : (isDark ? const Color(0xFF2D1417) : const Color(0xFFFEF2F2));
    final Color statusBorder = isLive
        ? (isDark ? const Color(0xFF34D399) : const Color(0xFF10B981))
        : (isDark ? const Color(0xFFF87171) : const Color(0xFFEF4444));
    final Color statusText = isLive
        ? (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF065F46))
        : (isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B));

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: borderColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  ChatImageOriginPill(isLive: isLive),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: subtextColor),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                isLive
                    ? 'Imagen verificada en vivo'
                    : 'Imagen cargada desde galería',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isLive
                    ? 'Esta fotografía fue capturada directamente con la cámara al momento de enviarla, respaldando el estado real actual del producto.'
                    : 'Esta fotografía no se tomó en tiempo real al enviarla; puede corresponder a una cosecha o lote anterior guardado en el dispositivo.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: subtextColor,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: secondaryCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    _buildSummaryRow(
                      icon: isLive
                          ? Icons.photo_camera_outlined
                          : Icons.photo_library_outlined,
                      label: 'Origen',
                      value:
                          isLive ? 'Cámara directa' : 'Galería del dispositivo',
                      textColor: textColor,
                      subtextColor: subtextColor,
                    ),
                    const SizedBox(height: 8),
                    _buildSummaryRow(
                      icon: Icons.verified_user_outlined,
                      label: 'Validación',
                      value: _describeVerificationLevel(),
                      textColor: textColor,
                      subtextColor: subtextColor,
                    ),
                    if (time != null && time!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _buildSummaryRow(
                        icon: Icons.schedule_rounded,
                        label: 'Enviada',
                        value: time!.trim(),
                        textColor: textColor,
                        subtextColor: subtextColor,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusBorder.withValues(alpha: 0.7)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isLive ? Icons.tips_and_updates_outlined : Icons.shield_outlined,
                      size: 18,
                      color: statusText,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isLive
                            ? 'Consejo: Verifica siempre el empaque, calibre y cantidad acordada en la tarjeta de negociación.'
                            : 'Consejo: Te recomendamos solicitar una foto o muestra en vivo antes de cerrar el trato para confirmar el estado actual del producto.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: statusText,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!isLive && onRequestLivePhoto != null) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    key: const ValueKey('authenticity_sheet_request_live_btn'),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      SoundService.playButtonClick();
                      Navigator.pop(context);
                      onRequestLivePhoto?.call();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryCtaColor,
                      foregroundColor:
                          isDark ? const Color(0xFF06281E) : Colors.white,
                      elevation: isDark ? 0 : 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.videocam_rounded, size: 20),
                    label: Text(
                      'Solicitar Producto En Vivo',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow({
    required IconData icon,
    required String label,
    required String value,
    required Color textColor,
    required Color subtextColor,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: subtextColor),
        const SizedBox(width: 8),
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: subtextColor,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }
}
