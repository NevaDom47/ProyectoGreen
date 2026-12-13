import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'image_verification_service.dart';

/// Políticas y límites técnicos para optimización y subida de medios por producto.
class ProductMediaPolicy {
  ProductMediaPolicy._();

  static const int maxPhotosPerProduct = 8;
  static const int maxVideosPerProduct = 1;

  /// Duración máxima permitida para el video promocional (15 segundos).
  static const int maxVideoDurationSeconds = 15;

  /// Tolerancia mínima (ms) para cortes por keyframe en grabación nativa.
  static const int maxVideoDurationToleranceMs = 15300;

  /// Techo estricto de tasa de bits del video en Megabits por segundo (Mbps).
  static const double maxVideoBitrateMbps = 2.5;

  /// Tasa de bits objetivo recomendada para transcodificación H.264 equilibrada.
  static const double targetVideoBitrateMbps = 1.8;

  /// Tamaño máximo absoluto en bytes para un video de 15s (5.0 MB ≈ 2.67 Mbps máx.).
  static const int maxVideoSizeBytes = 5 * 1024 * 1024;

  /// Dimensión máxima (lado mayor) para compresión equilibrada de video (720p HD).
  static const int maxVideoDimension = 1280;

  /// Dimensión máxima recomendada (lado mayor) para fotos de catálogo.
  static const int maxPhotoDimension = 1280;

  /// Límites previos pasados al selector del SO para evitar decodificar 48MP en RAM.
  static const double pickerImageMaxDimension = 1600;
  static const int pickerImageQuality = 88;

  /// Parámetros iterativos de compresión JPEG para equilibrar nitidez y peso.
  static const int initialPhotoQuality = 82;
  static const List<int> photoQualitySteps = [82, 74, 66];
  static const int targetPhotoSizeBytes = 420 * 1024; // 420 KB
  static const int maxPhotoSizeBytes = 1200 * 1024; // 1.2 MB máx.
}

enum MediaValidationErrorCode {
  maxPhotosReached,
  maxVideosReached,
  videoTooLong,
  videoBitrateTooHigh,
  videoTooLarge,
  invalidMediaFile,
  optimizationFailed,
}

class MediaValidationException implements Exception {
  final MediaValidationErrorCode code;
  final String message;

  const MediaValidationException(this.code, this.message);

  @override
  String toString() => message;
}

/// Resultado inmutable de compresión y normalización de imagen en memoria o disco.
class OptimizedPhotoBytesResult {
  final Uint8List bytes;
  final int originalBytes;
  final int optimizedBytes;
  final int width;
  final int height;
  final int jpegQuality;

  const OptimizedPhotoBytesResult({
    required this.bytes,
    required this.originalBytes,
    required this.optimizedBytes,
    required this.width,
    required this.height,
    required this.jpegQuality,
  });

  double get savingsPercent {
    if (originalBytes <= 0 || optimizedBytes >= originalBytes) return 0.0;
    return (((originalBytes - optimizedBytes) / originalBytes) * 100.0)
        .clamp(0.0, 99.9);
  }
}

/// Resultado inmutable de una fotografía lista para previsualizar y subir.
class OptimizedPhotoResult {
  final String filePath;
  final int originalBytes;
  final int optimizedBytes;
  final int width;
  final int height;
  final int jpegQuality;
  final ImageSource source;
  final bool exifVerifiedLive;
  final int exifConfidenceScore;
  final String verificationLabel;

  const OptimizedPhotoResult({
    required this.filePath,
    required this.originalBytes,
    required this.optimizedBytes,
    required this.width,
    required this.height,
    required this.jpegQuality,
    required this.source,
    required this.exifVerifiedLive,
    required this.exifConfidenceScore,
    required this.verificationLabel,
  });

  double get originalKb => originalBytes / 1024.0;
  double get optimizedKb => optimizedBytes / 1024.0;

  double get savingsPercent {
    if (originalBytes <= 0 || optimizedBytes >= originalBytes) return 0.0;
    return (((originalBytes - optimizedBytes) / originalBytes) * 100.0)
        .clamp(0.0, 99.9);
  }

  String get formattedSize {
    if (optimizedKb >= 1024) {
      return '${(optimizedBytes / (1024.0 * 1024.0)).toStringAsFixed(2)} MB';
    }
    return '${optimizedKb.round()} KB';
  }

  String get formattedSummary {
    final savedText =
        savingsPercent >= 1.0 ? ' (-${savingsPercent.round()}%)' : '';
    return '${width}x$height • $formattedSize$savedText';
  }

  Map<String, dynamic> toMetadataMap() {
    return {
      'path': filePath,
      'originalBytes': originalBytes,
      'optimizedBytes': optimizedBytes,
      'width': width,
      'height': height,
      'jpegQuality': jpegQuality,
      'source': source == ImageSource.camera ? 'camera' : 'gallery',
      'exifVerifiedLive': exifVerifiedLive,
      'exifConfidenceScore': exifConfidenceScore,
      'verificationLabel': verificationLabel,
      'savingsPercent': double.parse(savingsPercent.toStringAsFixed(1)),
    };
  }
}

/// Metadatos extraídos de un archivo de video local antes o después de optimizar.
class VideoInspectionInfo {
  final String filePath;
  final int durationMs;
  final int width;
  final int height;
  final int bitrateBps;
  final int sizeBytes;
  final bool wasTranscoded;
  final int? originalBytes;
  final double? originalBitrateMbps;

  const VideoInspectionInfo({
    required this.filePath,
    required this.durationMs,
    required this.width,
    required this.height,
    required this.bitrateBps,
    required this.sizeBytes,
    this.wasTranscoded = false,
    this.originalBytes,
    this.originalBitrateMbps,
  });

  double get durationSeconds => durationMs / 1000.0;

  double get effectiveBitrateMbps {
    if (bitrateBps > 0) return bitrateBps / 1000000.0;
    if (durationMs > 0) {
      return (sizeBytes * 8.0) / (durationMs / 1000.0) / 1000000.0;
    }
    return 0.0;
  }

  double get sizeMb => sizeBytes / (1024.0 * 1024.0);
}

/// Resultado inmutable de un video validado y optimizado (<=15s, <=2.5 Mbps, máx. 1).
class OptimizedVideoResult {
  final String filePath;
  final int originalBytes;
  final int optimizedBytes;
  final int durationMs;
  final int width;
  final int height;
  final double originalBitrateMbps;
  final double optimizedBitrateMbps;
  final bool wasTranscoded;
  final ImageSource source;

  const OptimizedVideoResult({
    required this.filePath,
    required this.originalBytes,
    required this.optimizedBytes,
    required this.durationMs,
    required this.width,
    required this.height,
    required this.originalBitrateMbps,
    required this.optimizedBitrateMbps,
    required this.wasTranscoded,
    required this.source,
  });

  double get durationSeconds => durationMs / 1000.0;
  double get originalMb => originalBytes / (1024.0 * 1024.0);
  double get sizeMb => optimizedBytes / (1024.0 * 1024.0);

  double get savingsPercent {
    if (originalBytes <= 0 || optimizedBytes >= originalBytes) return 0.0;
    return (((originalBytes - optimizedBytes) / originalBytes) * 100.0)
        .clamp(0.0, 99.9);
  }

  String get formattedDuration {
    final totalSecs = (durationMs / 1000.0).round().clamp(1, 99);
    return '0:${totalSecs.toString().padLeft(2, '0')}';
  }

  String get formattedSummary {
    final savedText =
        savingsPercent >= 1.0 ? ' (-${savingsPercent.round()}%)' : '';
    final bitrateStr = optimizedBitrateMbps > 0
        ? ' • ${optimizedBitrateMbps.toStringAsFixed(1)} Mbps'
        : '';
    return '$formattedDuration • ${sizeMb.toStringAsFixed(1)} MB$bitrateStr$savedText';
  }

  Map<String, dynamic> toMetadataMap() {
    return {
      'path': filePath,
      'originalBytes': originalBytes,
      'optimizedBytes': optimizedBytes,
      'durationMs': durationMs,
      'width': width,
      'height': height,
      'originalBitrateMbps':
          double.parse(originalBitrateMbps.toStringAsFixed(2)),
      'optimizedBitrateMbps':
          double.parse(optimizedBitrateMbps.toStringAsFixed(2)),
      'wasTranscoded': wasTranscoded,
      'source': source == ImageSource.camera ? 'camera' : 'gallery',
      'savingsPercent': double.parse(savingsPercent.toStringAsFixed(1)),
    };
  }
}

typedef PickPhotoDelegate = Future<XFile?> Function(ImageSource source);
typedef PickVideoDelegate = Future<XFile?> Function(ImageSource source);
typedef OptimizeVideoDelegate = Future<VideoInspectionInfo> Function(String inputPath);
typedef OutputDirectoryDelegate = Future<Directory> Function();

/// Servicio encargado de seleccionar, validar y comprimir fotografías y videos
/// para mantener un equilibrio óptimo entre nitidez y peso antes de subirlos.
class MediaOptimizationService {
  static const MethodChannel _channel =
      MethodChannel('com.elmercaditoapp/media_optimizer');

  final ImagePicker _picker;
  final PickPhotoDelegate? _pickPhotoDelegate;
  final PickVideoDelegate? _pickVideoDelegate;
  final OptimizeVideoDelegate? _optimizeVideoDelegate;
  final OutputDirectoryDelegate? _outputDirectoryDelegate;
  final bool _useIsolate;

  MediaOptimizationService({
    ImagePicker? picker,
    PickPhotoDelegate? pickPhotoDelegate,
    PickVideoDelegate? pickVideoDelegate,
    OptimizeVideoDelegate? optimizeVideoDelegate,
    OutputDirectoryDelegate? outputDirectoryDelegate,
    bool useIsolate = true,
  })  : _picker = picker ?? ImagePicker(),
        _pickPhotoDelegate = pickPhotoDelegate,
        _pickVideoDelegate = pickVideoDelegate,
        _optimizeVideoDelegate = optimizeVideoDelegate,
        _outputDirectoryDelegate = outputDirectoryDelegate,
        _useIsolate = useIsolate;

  /// Selecciona o captura una foto desde cámara/galería, verifica su EXIF,
  /// corrige la orientación, redimensiona a <=1280px y comprime a JPEG equilibrado.
  Future<OptimizedPhotoResult?> pickAndOptimizePhoto({
    required ImageSource source,
    required int currentPhotoCount,
  }) async {
    if (currentPhotoCount >= ProductMediaPolicy.maxPhotosPerProduct) {
      throw const MediaValidationException(
        MediaValidationErrorCode.maxPhotosReached,
        'Has alcanzado el máximo de ${ProductMediaPolicy.maxPhotosPerProduct} fotos por producto.',
      );
    }

    final XFile? picked = _pickPhotoDelegate != null
        ? await _pickPhotoDelegate(source)
        : await _picker.pickImage(
            source: source,
            maxWidth: ProductMediaPolicy.pickerImageMaxDimension,
            maxHeight: ProductMediaPolicy.pickerImageMaxDimension,
            imageQuality: ProductMediaPolicy.pickerImageQuality,
            requestFullMetadata: true,
          );

    if (picked == null) return null;

    return optimizePickedPhoto(picked: picked, source: source);
  }

  /// Optimiza un `XFile` de fotografía existente sin volver a invocar el selector.
  Future<OptimizedPhotoResult> optimizePickedPhoto({
    required XFile picked,
    required ImageSource source,
  }) async {
    final verification = await ImageVerificationService.analyzeImage(picked, source);
    final rawBytes = await picked.readAsBytes();
    if (rawBytes.isEmpty) {
      throw const MediaValidationException(
        MediaValidationErrorCode.invalidMediaFile,
        'El archivo de imagen está vacío o no pudo leerse.',
      );
    }

    final OptimizedPhotoBytesResult compressed;
    try {
      compressed = await _compressPhotoInIsolate(rawBytes);
    } on MediaValidationException {
      rethrow;
    } catch (e) {
      throw MediaValidationException(
        MediaValidationErrorCode.optimizationFailed,
        'No se pudo optimizar la imagen seleccionada: $e',
      );
    }

    if (compressed.optimizedBytes > ProductMediaPolicy.maxPhotoSizeBytes) {
      throw const MediaValidationException(
        MediaValidationErrorCode.invalidMediaFile,
        'La fotografía sigue siendo demasiado pesada tras la optimización.',
      );
    }

    String resultPath;
    if (kIsWeb && _outputDirectoryDelegate == null) {
      resultPath = Uri.dataFromBytes(
        compressed.bytes,
        mimeType: 'image/jpeg',
      ).toString();
    } else {
      try {
        final outDir = await _resolveMediaCacheDir();
        final filename =
            'opt_photo_${DateTime.now().microsecondsSinceEpoch}.jpg';
        final outFile = File('${outDir.path}${Platform.pathSeparator}$filename');
        await outFile.writeAsBytes(compressed.bytes, flush: true);
        resultPath = outFile.path;
      } on MissingPluginException {
        resultPath = Uri.dataFromBytes(
          compressed.bytes,
          mimeType: 'image/jpeg',
        ).toString();
      }
    }

    return OptimizedPhotoResult(
      filePath: resultPath,
      originalBytes: compressed.originalBytes,
      optimizedBytes: compressed.optimizedBytes,
      width: compressed.width,
      height: compressed.height,
      jpegQuality: compressed.jpegQuality,
      source: source,
      exifVerifiedLive: verification.isLive,
      exifConfidenceScore: verification.confidenceScore,
      verificationLabel: verification.label,
    );
  }

  /// Selecciona o graba un video y valida estrictamente: máx. 1 por producto,
  /// máx. 15 segundos de duración y tasa <= 2.5 Mbps / <= 5.0 MB optimizado.
  Future<OptimizedVideoResult?> pickAndOptimizeVideo({
    required ImageSource source,
    required bool hasExistingVideo,
  }) async {
    if (hasExistingVideo) {
      throw const MediaValidationException(
        MediaValidationErrorCode.maxVideosReached,
        'Solo se permite subir 1 video por producto registrado. Elimina el video actual si deseas reemplazarlo.',
      );
    }

    final XFile? picked = _pickVideoDelegate != null
        ? await _pickVideoDelegate(source)
        : await _picker.pickVideo(
            source: source,
            maxDuration: const Duration(
              seconds: ProductMediaPolicy.maxVideoDurationSeconds,
            ),
            preferredCameraDevice: CameraDevice.rear,
          );

    if (picked == null) return null;

    return validateAndOptimizeVideoFile(
      inputPath: picked.path,
      source: source,
      hasExistingVideo: hasExistingVideo,
    );
  }

  /// Valida duración (<=15s), bitrate (<=2.5 Mbps) y peso (<=5 MB) de un video
  /// local, ejecutando transcodificación/optimización nativa cuando está disponible.
  Future<OptimizedVideoResult> validateAndOptimizeVideoFile({
    required String inputPath,
    required ImageSource source,
    bool hasExistingVideo = false,
  }) async {
    if (hasExistingVideo) {
      throw const MediaValidationException(
        MediaValidationErrorCode.maxVideosReached,
        'Solo se permite subir 1 video por producto registrado.',
      );
    }

    final inputFile = File(inputPath);
    if (!await inputFile.exists()) {
      throw const MediaValidationException(
        MediaValidationErrorCode.invalidMediaFile,
        'No se encontró el archivo de video seleccionado.',
      );
    }

    final int initialBytes = await inputFile.length();
    if (initialBytes <= 0) {
      throw const MediaValidationException(
        MediaValidationErrorCode.invalidMediaFile,
        'El archivo de video seleccionado está vacío.',
      );
    }

    final VideoInspectionInfo info = _optimizeVideoDelegate != null
        ? await _optimizeVideoDelegate(inputPath)
        : await _invokeNativeOrFallbackVideoOptimization(
            inputPath: inputPath,
            initialBytes: initialBytes,
          );

    // 1. Duración estricta <= 15s (+ pequeña tolerancia de corte hardware)
    if (info.durationMs > ProductMediaPolicy.maxVideoDurationToleranceMs) {
      await _safeDeleteIfTempOutput(info.filePath, inputPath);
      final secs = info.durationSeconds.toStringAsFixed(1);
      throw MediaValidationException(
        MediaValidationErrorCode.videoTooLong,
        'El video dura ${secs}s y supera el límite de ${ProductMediaPolicy.maxVideoDurationSeconds} segundos por producto.',
      );
    }

    // 2. Techo estricto de bitrate en Megabits por segundo (Mbps)
    final double finalBitrateMbps = info.effectiveBitrateMbps;
    if (finalBitrateMbps > ProductMediaPolicy.maxVideoBitrateMbps + 0.05) {
      await _safeDeleteIfTempOutput(info.filePath, inputPath);
      throw MediaValidationException(
        MediaValidationErrorCode.videoBitrateTooHigh,
        'La tasa de bits del video (${finalBitrateMbps.toStringAsFixed(2)} Mbps) supera el máximo permitido de ${ProductMediaPolicy.maxVideoBitrateMbps.toStringAsFixed(1)} Mbps.',
      );
    }

    // 3. Peso máximo garantizado (<= 5.0 MB)
    if (info.sizeBytes > ProductMediaPolicy.maxVideoSizeBytes) {
      await _safeDeleteIfTempOutput(info.filePath, inputPath);
      throw MediaValidationException(
        MediaValidationErrorCode.videoTooLarge,
        'El video pesa ${info.sizeMb.toStringAsFixed(1)} MB y excede el máximo de ${(ProductMediaPolicy.maxVideoSizeBytes / (1024 * 1024)).toStringAsFixed(0)} MB.',
      );
    }

    final int origBytes = info.originalBytes ?? initialBytes;
    final double origBitrateMbps = info.originalBitrateMbps ??
        (info.durationMs > 0
            ? (origBytes * 8.0) / (info.durationMs / 1000.0) / 1000000.0
            : finalBitrateMbps);

    return OptimizedVideoResult(
      filePath: info.filePath,
      originalBytes: origBytes,
      optimizedBytes: info.sizeBytes,
      durationMs: info.durationMs > 0 ? info.durationMs : 1000,
      width: info.width,
      height: info.height,
      originalBitrateMbps: origBitrateMbps,
      optimizedBitrateMbps: finalBitrateMbps,
      wasTranscoded: info.wasTranscoded,
      source: source,
    );
  }

  /// Comprime y redimensiona bytes de imagen de forma sincrónica (apto para `Isolate.run` y tests).
  static OptimizedPhotoBytesResult optimizePhotoBytes(
    Uint8List inputBytes, {
    int maxDimension = ProductMediaPolicy.maxPhotoDimension,
    int initialQuality = ProductMediaPolicy.initialPhotoQuality,
    int targetBytes = ProductMediaPolicy.targetPhotoSizeBytes,
  }) {
    if (inputBytes.isEmpty) {
      throw const MediaValidationException(
        MediaValidationErrorCode.invalidMediaFile,
        'La imagen no contiene datos válidos.',
      );
    }

    final img.Image? rawDecoded = img.decodeImage(inputBytes);
    if (rawDecoded == null) {
      throw const MediaValidationException(
        MediaValidationErrorCode.invalidMediaFile,
        'Formato de imagen no compatible o archivo corrupto.',
      );
    }

    // Normaliza la rotación EXIF en los píxeles antes de descartar metadatos pesados.
    img.Image processed = img.bakeOrientation(rawDecoded);

    final int longestSide =
        processed.width > processed.height ? processed.width : processed.height;
    final bool wasResized = longestSide > maxDimension;

    if (wasResized) {
      final double scale = maxDimension / longestSide;
      final int targetW = (processed.width * scale).round().clamp(1, maxDimension);
      final int targetH = (processed.height * scale).round().clamp(1, maxDimension);
      processed = img.copyResize(
        processed,
        width: targetW,
        height: targetH,
        interpolation: scale < 0.5
            ? img.Interpolation.average
            : img.Interpolation.cubic,
      );
    }

    final List<int> qualityLadder = {
      initialQuality,
      ...ProductMediaPolicy.photoQualitySteps,
    }.where((q) => q <= initialQuality).toList()
      ..sort((a, b) => b.compareTo(a));

    Uint8List bestEncoded = Uint8List(0);
    int chosenQuality = qualityLadder.first;

    for (final quality in qualityLadder) {
      final encoded = Uint8List.fromList(
        img.encodeJpg(processed, quality: quality),
      );
      bestEncoded = encoded;
      chosenQuality = quality;
      if (encoded.length <= targetBytes) {
        break;
      }
    }

    // Si la foto original ya cumplía dimensiones y era aún más ligera (ej. JPEG/PNG compacto),
    // evitamos inflar su peso innecesariamente.
    if (!wasResized &&
        inputBytes.length < bestEncoded.length &&
        inputBytes.length <= ProductMediaPolicy.maxPhotoSizeBytes &&
        (_looksLikeJpeg(inputBytes) || _looksLikePng(inputBytes))) {
      return OptimizedPhotoBytesResult(
        bytes: inputBytes,
        originalBytes: inputBytes.length,
        optimizedBytes: inputBytes.length,
        width: processed.width,
        height: processed.height,
        jpegQuality: initialQuality,
      );
    }

    return OptimizedPhotoBytesResult(
      bytes: bestEncoded,
      originalBytes: inputBytes.length,
      optimizedBytes: bestEncoded.length,
      width: processed.width,
      height: processed.height,
      jpegQuality: chosenQuality,
    );
  }

  /// Inspecciona encabezados MP4 (`mvhd` / `tkhd`) en Dart puro cuando no hay canal nativo.
  static VideoInspectionInfo? inspectMp4BytesFallback({
    required String filePath,
    required Uint8List bytes,
    required int totalSizeBytes,
  }) {
    if (bytes.length < 32) return null;

    final int mvhdIndex = _indexOfAsciiBox(bytes, 'mvhd');
    if (mvhdIndex < 0 || mvhdIndex + 28 > bytes.length) return null;

    final ByteData data = ByteData.sublistView(bytes);
    // ISO BMFF FullBox: [0..3]=size, [4..7]='mvhd', [8]=version, [9..11]=flags
    final int version = bytes[mvhdIndex + 8];
    int timescale = 0;
    int durationUnits = 0;

    if (version == 1) {
      if (mvhdIndex + 40 > bytes.length) return null;
      timescale = data.getUint32(mvhdIndex + 28, Endian.big);
      durationUnits = data.getUint64(mvhdIndex + 32, Endian.big);
    } else {
      timescale = data.getUint32(mvhdIndex + 20, Endian.big);
      durationUnits = data.getUint32(mvhdIndex + 24, Endian.big);
    }

    if (timescale <= 0) return null;
    final int durationMs = ((durationUnits / timescale) * 1000.0).round();

    // Intentar extraer resolución desde el primer `tkhd` disponible.
    int width = 1280;
    int height = 720;
    final int tkhdIndex = _indexOfAsciiBox(bytes, 'tkhd');
    if (tkhdIndex >= 0 && tkhdIndex + 12 < bytes.length) {
      final int tkhdVer = bytes[tkhdIndex + 8];
      final int widthOffset = tkhdVer == 1 ? tkhdIndex + 96 : tkhdIndex + 84;
      if (widthOffset + 8 <= bytes.length) {
        final int wFixed = data.getUint32(widthOffset, Endian.big);
        final int hFixed = data.getUint32(widthOffset + 4, Endian.big);
        final int parsedW = wFixed >> 16;
        final int parsedH = hFixed >> 16;
        if (parsedW > 0 && parsedH > 0) {
          width = parsedW;
          height = parsedH;
        }
      }
    }

    final int bitrateBps = durationMs > 0
        ? ((totalSizeBytes * 8.0) / (durationMs / 1000.0)).round()
        : 0;

    return VideoInspectionInfo(
      filePath: filePath,
      durationMs: durationMs,
      width: width,
      height: height,
      bitrateBps: bitrateBps,
      sizeBytes: totalSizeBytes,
      wasTranscoded: false,
      originalBytes: totalSizeBytes,
    );
  }

  Future<OptimizedPhotoBytesResult> _compressPhotoInIsolate(
    Uint8List rawBytes,
  ) async {
    if (kIsWeb || !_useIsolate) {
      return optimizePhotoBytes(rawBytes);
    }
    return Isolate.run(() => optimizePhotoBytes(rawBytes));
  }

  Future<VideoInspectionInfo> _invokeNativeOrFallbackVideoOptimization({
    required String inputPath,
    required int initialBytes,
  }) async {
    try {
      final outDir = await _resolveMediaCacheDir();
      final outPath =
          '${outDir.path}${Platform.pathSeparator}opt_video_${DateTime.now().microsecondsSinceEpoch}.mp4';

      final Map<dynamic, dynamic>? raw =
          await _channel.invokeMapMethod<dynamic, dynamic>(
        'inspectAndOptimizeVideo',
        {
          'inputPath': inputPath,
          'outputPath': outPath,
          'maxDurationMs': ProductMediaPolicy.maxVideoDurationToleranceMs,
          'targetBitrateBps':
              (ProductMediaPolicy.targetVideoBitrateMbps * 1000000).round(),
          'maxBitrateBps':
              (ProductMediaPolicy.maxVideoBitrateMbps * 1000000).round(),
          'maxDimension': ProductMediaPolicy.maxVideoDimension,
          'maxSizeBytes': ProductMediaPolicy.maxVideoSizeBytes,
        },
      );

      if (raw == null) {
        throw const MediaValidationException(
          MediaValidationErrorCode.optimizationFailed,
          'El optimizador de video no devolvió información válida.',
        );
      }

      final String resultPath = (raw['outputPath'] as String?) ?? inputPath;
      final int durationMs = (raw['durationMs'] as num?)?.toInt() ?? 0;
      final int width = (raw['width'] as num?)?.toInt() ?? 0;
      final int height = (raw['height'] as num?)?.toInt() ?? 0;
      final int bitrateBps = (raw['bitrateBps'] as num?)?.toInt() ?? 0;
      final int sizeBytes = (raw['sizeBytes'] as num?)?.toInt() ?? initialBytes;
      final bool wasTranscoded = (raw['wasTranscoded'] as bool?) ?? false;
      final int? originalBitrateBps =
          (raw['originalBitrateBps'] as num?)?.toInt();

      return VideoInspectionInfo(
        filePath: resultPath,
        durationMs: durationMs,
        width: width,
        height: height,
        bitrateBps: bitrateBps,
        sizeBytes: sizeBytes,
        wasTranscoded: wasTranscoded,
        originalBytes: initialBytes,
        originalBitrateMbps: originalBitrateBps != null
            ? originalBitrateBps / 1000000.0
            : null,
      );
    } on PlatformException catch (e) {
      throw MediaValidationException(
        _mapNativeErrorCode(e.code),
        e.message ?? 'Error al procesar y comprimir el video.',
      );
    } on MissingPluginException {
      return _fallbackInspectVideo(
        inputPath: inputPath,
        initialBytes: initialBytes,
      );
    }
  }

  Future<VideoInspectionInfo> _fallbackInspectVideo({
    required String inputPath,
    required int initialBytes,
  }) async {
    final file = File(inputPath);
    // Leer inicio y cola (el átomo `moov` puede estar al inicio o al final del MP4).
    final int maxRead = initialBytes < 262144 ? initialBytes : 131072;
    final raf = await file.open();
    Uint8List sampleBytes;
    try {
      final head = await raf.read(maxRead);
      if (initialBytes > maxRead) {
        final tailOffset = initialBytes - maxRead;
        await raf.setPosition(tailOffset);
        final tail = await raf.read(maxRead);
        final builder = BytesBuilder(copy: false)
          ..add(head)
          ..add(tail);
        sampleBytes = builder.takeBytes();
      } else {
        sampleBytes = head;
      }
    } finally {
      await raf.close();
    }

    final parsed = inspectMp4BytesFallback(
      filePath: inputPath,
      bytes: sampleBytes,
      totalSizeBytes: initialBytes,
    );
    if (parsed != null) return parsed;

    // Si no fue posible leer átomos MP4 en plataforma de respaldo, asumimos
    // validación conservadora por peso máximo.
    if (initialBytes > ProductMediaPolicy.maxVideoSizeBytes) {
      throw const MediaValidationException(
        MediaValidationErrorCode.videoTooLarge,
        'El video excede el tamaño máximo permitido de 5 MB para subida optimizada.',
      );
    }

    return VideoInspectionInfo(
      filePath: inputPath,
      durationMs: ProductMediaPolicy.maxVideoDurationSeconds * 1000,
      width: 1280,
      height: 720,
      bitrateBps: ((initialBytes * 8.0) /
              ProductMediaPolicy.maxVideoDurationSeconds)
          .round(),
      sizeBytes: initialBytes,
      wasTranscoded: false,
      originalBytes: initialBytes,
    );
  }

  Future<Directory> _resolveMediaCacheDir() async {
    final Directory baseDir = _outputDirectoryDelegate != null
        ? await _outputDirectoryDelegate()
        : await getTemporaryDirectory();
    final targetDir = Directory(
      '${baseDir.path}${Platform.pathSeparator}optimized_product_media',
    );
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }
    return targetDir;
  }

  Future<void> _safeDeleteIfTempOutput(
    String candidatePath,
    String inputPath,
  ) async {
    if (candidatePath == inputPath) return;
    try {
      final file = File(candidatePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Limpieza best-effort de temporales rechazados.
    }
  }

  static MediaValidationErrorCode _mapNativeErrorCode(String code) {
    switch (code) {
      case 'VIDEO_TOO_LONG':
        return MediaValidationErrorCode.videoTooLong;
      case 'VIDEO_BITRATE_TOO_HIGH':
        return MediaValidationErrorCode.videoBitrateTooHigh;
      case 'VIDEO_TOO_LARGE':
        return MediaValidationErrorCode.videoTooLarge;
      case 'INVALID_MEDIA':
        return MediaValidationErrorCode.invalidMediaFile;
      default:
        return MediaValidationErrorCode.optimizationFailed;
    }
  }

  static bool _looksLikeJpeg(Uint8List bytes) {
    return bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF;
  }

  static bool _looksLikePng(Uint8List bytes) {
    return bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
  }

  static int _indexOfAsciiBox(Uint8List bytes, String fourCc) {
    final codeUnits = fourCc.codeUnits;
    for (int i = 4; i <= bytes.length - 8; i++) {
      if (bytes[i] == codeUnits[0] &&
          bytes[i + 1] == codeUnits[1] &&
          bytes[i + 2] == codeUnits[2] &&
          bytes[i + 3] == codeUnits[3]) {
        return i - 4;
      }
    }
    return -1;
  }
}
