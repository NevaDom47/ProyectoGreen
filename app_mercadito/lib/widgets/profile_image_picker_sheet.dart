import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/media_optimization_service.dart';
import '../services/sound_service.dart';
import '../theme/app_theme.dart';
import '../widgets/bouncing_button.dart';

enum ProfileImageTarget {
  profileAvatar,
  businessBanner,
}

/// Resuelve un `ImageProvider` compatible con assets, URLs HTTP/blob, URIs `data:image`
/// y archivos locales en dispositivo.
ImageProvider resolveAdaptiveImageProvider(String path, String defaultAsset) {
  if (path.isEmpty) {
    return AssetImage(defaultAsset);
  }
  if (path.startsWith('data:image')) {
    try {
      return MemoryImage(UriData.parse(path).contentAsBytes());
    } catch (_) {
      return AssetImage(defaultAsset);
    }
  }
  if (path.startsWith('http://') ||
      path.startsWith('https://') ||
      path.startsWith('blob:')) {
    return NetworkImage(path);
  }
  if (path.startsWith('assets/')) {
    return AssetImage(path);
  }
  if (kIsWeb) {
    return NetworkImage(path);
  }
  return FileImage(File(path));
}

/// Muestra la hoja modal para cambiar el banner o la foto de perfil tocando directamente la imagen.
Future<void> showProfileImagePickerSheet({
  required BuildContext context,
  required ProfileImageTarget target,
  required MediaOptimizationService mediaService,
  required bool hasCustomImage,
  required ValueChanged<String?> onImageChanged,
}) {
  final isProfile = target == ProfileImageTarget.profileAvatar;
  final title = isProfile ? 'Cambiar Foto de Perfil' : 'Cambiar Banner';

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.getCardColor(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      bool isProcessing = false;
      String? errorMessage;

      return StatefulBuilder(
        builder: (modalCtx, setModalState) {
          final isDark = Theme.of(modalCtx).brightness == Brightness.dark;
          final modalPrimary = AppTheme.getPrimaryColor(modalCtx);
          final modalSurface = AppTheme.getInputColor(modalCtx);
          final modalText = AppTheme.getTextColor(modalCtx);
          final modalSubtext = AppTheme.getSecondaryTextColor(modalCtx);
          final modalBorder = AppTheme.getBorderColor(modalCtx);

          Future<void> pickFromSource(ImageSource source) async {
            if (isProcessing) return;
            setModalState(() {
              isProcessing = true;
              errorMessage = null;
            });

            try {
              final result = await mediaService.pickAndOptimizePhoto(
                source: source,
                currentPhotoCount: 0,
              );
              if (!modalCtx.mounted) return;
              if (result == null) {
                setModalState(() => isProcessing = false);
                return;
              }
              onImageChanged(result.filePath);
              SoundService.playInAppNotification();
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (context.mounted) {
                ScaffoldMessenger.of(context).clearSnackBars();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '${isProfile ? 'Foto de perfil' : 'Banner'} actualizado (${result.formattedSummary}).',
                      style: const TextStyle(fontFamily: 'Plus Jakarta Sans'),
                    ),
                    backgroundColor: const Color(0xFF016042),
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                );
              }
            } on MediaValidationException catch (e) {
              SoundService.playError();
              if (!modalCtx.mounted) return;
              setModalState(() {
                isProcessing = false;
                errorMessage = e.message;
              });
            } catch (e) {
              SoundService.playError();
              if (!modalCtx.mounted) return;
              setModalState(() {
                isProcessing = false;
                errorMessage = 'No se pudo cargar ni optimizar la imagen: $e';
              });
            }
          }

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              isProfile
                                  ? Icons.account_circle_outlined
                                  : Icons.panorama_outlined,
                              color: modalPrimary,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: modalPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close, color: modalSubtext),
                        onPressed:
                            isProcessing ? null : () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Selecciona una imagen desde cámara o galería (optimizada automáticamente).',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 12,
                      color: modalSubtext,
                    ),
                  ),
                  if (isProcessing) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: modalPrimary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Optimizando imagen...',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: modalText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      key: const Key('profile_media_error_banner'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.functionalError.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              AppTheme.functionalError.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        errorMessage!,
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFFFCA5A5)
                              : const Color(0xFF991B1B),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: BouncingButton(
                          onTap: isProcessing
                              ? null
                              : () => pickFromSource(ImageSource.camera),
                          child: Container(
                            key: Key(
                              'btn_${isProfile ? 'profile' : 'banner'}_camera',
                            ),
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: modalPrimary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.photo_camera_rounded,
                                  size: 18,
                                  color: isDark
                                      ? AppTheme.darkOnPrimary
                                      : Colors.white,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Cámara',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? AppTheme.darkOnPrimary
                                          : Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: BouncingButton(
                          onTap: isProcessing
                              ? null
                              : () => pickFromSource(ImageSource.gallery),
                          child: Container(
                            key: Key(
                              'btn_${isProfile ? 'profile' : 'banner'}_gallery',
                            ),
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: modalSurface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: modalPrimary.withValues(alpha: 0.45),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.photo_library_rounded,
                                  size: 18,
                                  color: modalPrimary,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Galería',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: modalPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (hasCustomImage) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        key: Key(
                          'btn_${isProfile ? 'profile' : 'banner'}_reset',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: modalSubtext,
                          side: BorderSide(color: modalBorder),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: isProcessing
                            ? null
                            : () {
                                onImageChanged(null);
                                Navigator.of(ctx).pop();
                              },
                        icon: const Icon(Icons.restore_rounded, size: 18),
                        label: const Text(
                          'Restablecer predeterminada',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
