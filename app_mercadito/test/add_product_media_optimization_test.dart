import 'dart:io';
import 'dart:typed_data';
import 'package:app_mercadito/screens/add_product_screen.dart';
import 'package:app_mercadito/services/media_optimization_service.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Crea un JPEG de cámara realista de alta resolución con textura orgánica
/// para probar redimensionado (<=1280px) y compresión real sin dependencia de red.
Uint8List _createSampleHighResImageBytes({int width = 2000, int height = 1500}) {
  final image = img.Image(width: width, height: height);
  for (int y = 0; y < height; y += 2) {
    for (int x = 0; x < width; x += 2) {
      final hash = ((x * 73856093) ^ (y * 19349663)) & 0xFF;
      final r = ((x * 255 ~/ width) + (hash & 0x3F)).clamp(0, 255);
      final g = ((y * 255 ~/ height) + ((hash >> 2) & 0x3F)).clamp(0, 255);
      final b = (((x + y) * 127 ~/ (width + height)) + ((hash >> 4) & 0x3F)).clamp(0, 255);
      image.setPixelRgba(x, y, r, g, b, 255);
      if (x + 1 < width) image.setPixelRgba(x + 1, y, r, g, b, 255);
      if (y + 1 < height) image.setPixelRgba(x, y + 1, r, g, b, 255);
      if (x + 1 < width && y + 1 < height) image.setPixelRgba(x + 1, y + 1, r, g, b, 255);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 98));
}

/// Construye un archivo MP4 sintético con átomos `ftyp`, `moov`, `mvhd` y `tkhd`
/// para verificar el lector de respaldo MP4 en Dart puro.
Uint8List _createSyntheticMp4WithMvhd({
  required int timescale,
  required int durationUnits,
  required int width,
  required int height,
}) {
  final builder = BytesBuilder();

  void writeUint32(BytesBuilder b, int value) {
    final data = ByteData(4)..setUint32(0, value, Endian.big);
    b.add(data.buffer.asUint8List());
  }

  void writeFixed1616(BytesBuilder b, int value) {
    writeUint32(b, value << 16);
  }

  // mvhd box (version 0: 108 bytes total)
  final mvhd = BytesBuilder();
  writeUint32(mvhd, 108);
  mvhd.add('mvhd'.codeUnits);
  mvhd.add([0, 0, 0, 0]); // version 0 + flags
  writeUint32(mvhd, 0); // creation time
  writeUint32(mvhd, 0); // modification time
  writeUint32(mvhd, timescale);
  writeUint32(mvhd, durationUnits);
  mvhd.add(Uint8List(80)); // rate, volume, matrix, nextTrackId

  // tkhd box (version 0: 92 bytes total; width en +84, height en +88)
  final tkhd = BytesBuilder();
  writeUint32(tkhd, 92);
  tkhd.add('tkhd'.codeUnits);
  tkhd.add([0, 0, 0, 1]); // version 0 + flags (bytes 8..11)
  tkhd.add(Uint8List(72)); // campos 12..83 hasta width/height
  writeFixed1616(tkhd, width);
  writeFixed1616(tkhd, height);

  final mvhdBytes = mvhd.takeBytes();
  final tkhdBytes = tkhd.takeBytes();

  // ftyp minimal box
  writeUint32(builder, 16);
  builder.add('ftyp'.codeUnits);
  builder.add('isom'.codeUnits);
  writeUint32(builder, 512);

  // moov container
  writeUint32(builder, 8 + mvhdBytes.length + tkhdBytes.length);
  builder.add('moov'.codeUnits);
  builder.add(mvhdBytes);
  builder.add(tkhdBytes);

  return builder.takeBytes();
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('mercadito_media_test_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('MediaOptimizationService Unit Tests', () {
    test('optimizePhotoBytes resizes high-res image <=1280px and significantly reduces bytes', () {
      final rawBytes = _createSampleHighResImageBytes(width: 2000, height: 1500);

      final result = MediaOptimizationService.optimizePhotoBytes(rawBytes);

      expect(result.width, lessThanOrEqualTo(ProductMediaPolicy.maxPhotoDimension));
      expect(result.height, lessThanOrEqualTo(ProductMediaPolicy.maxPhotoDimension));
      expect(result.width, 1280);
      expect(result.height, 960);
      expect(result.optimizedBytes, lessThan(result.originalBytes));
      expect(result.savingsPercent, greaterThan(20.0));
      expect(result.optimizedBytes, lessThanOrEqualTo(ProductMediaPolicy.maxPhotoSizeBytes));
    });

    test('pickAndOptimizePhoto persists optimized JPEG to disk and rejects 9th photo', () async {
      final rawPhotoFile = File('${tempDir.path}${Platform.pathSeparator}raw_camera.jpg');
      await rawPhotoFile.writeAsBytes(_createSampleHighResImageBytes(width: 1920, height: 1080));

      final service = MediaOptimizationService(
        outputDirectoryDelegate: () async => tempDir,
        pickPhotoDelegate: (source) async => XFile(rawPhotoFile.path),
      );

      final optimized = await service.pickAndOptimizePhoto(
        source: ImageSource.camera,
        currentPhotoCount: 1,
      );

      expect(optimized, isNotNull);
      expect(File(optimized!.filePath).existsSync(), isTrue);
      expect(optimized.width, 1280);
      expect(optimized.height, 720);
      expect(optimized.optimizedBytes, lessThan(optimized.originalBytes));
      expect(optimized.formattedSummary, contains('1280x720'));

      // 8 photos limit strictly enforced
      await expectLater(
        () => service.pickAndOptimizePhoto(
          source: ImageSource.gallery,
          currentPhotoCount: ProductMediaPolicy.maxPhotosPerProduct,
        ),
        throwsA(
          isA<MediaValidationException>().having(
            (e) => e.code,
            'code',
            MediaValidationErrorCode.maxPhotosReached,
          ),
        ),
      );
    });

    test('pickAndOptimizeVideo enforces 1-video limit, <=15s duration, <=2.5 Mbps, and <=5 MB', () async {
      final dummyVideo = File('${tempDir.path}${Platform.pathSeparator}sample.mp4');
      await dummyVideo.writeAsBytes(Uint8List.fromList(List.filled(1024, 1)));

      // 1. Block 2nd video when one already exists
      final blockSecondService = MediaOptimizationService(
        outputDirectoryDelegate: () async => tempDir,
        pickVideoDelegate: (source) async => XFile(dummyVideo.path),
      );

      await expectLater(
        () => blockSecondService.pickAndOptimizeVideo(
          source: ImageSource.gallery,
          hasExistingVideo: true,
        ),
        throwsA(
          isA<MediaValidationException>().having(
            (e) => e.code,
            'code',
            MediaValidationErrorCode.maxVideosReached,
          ),
        ),
      );

      // 2. Reject video longer than 15 seconds (e.g. 19s)
      final tooLongService = MediaOptimizationService(
        outputDirectoryDelegate: () async => tempDir,
        pickVideoDelegate: (source) async => XFile(dummyVideo.path),
        optimizeVideoDelegate: (path) async => VideoInspectionInfo(
          filePath: path,
          durationMs: 19000,
          width: 1280,
          height: 720,
          bitrateBps: 1500000,
          sizeBytes: 3562500,
        ),
      );

      await expectLater(
        () => tooLongService.pickAndOptimizeVideo(
          source: ImageSource.gallery,
          hasExistingVideo: false,
        ),
        throwsA(
          isA<MediaValidationException>().having(
            (e) => e.code,
            'code',
            MediaValidationErrorCode.videoTooLong,
          ),
        ),
      );

      // 3. Reject video exceeding 2.5 Mbps bitrate ceiling
      final highBitrateService = MediaOptimizationService(
        outputDirectoryDelegate: () async => tempDir,
        pickVideoDelegate: (source) async => XFile(dummyVideo.path),
        optimizeVideoDelegate: (path) async => VideoInspectionInfo(
          filePath: path,
          durationMs: 10000,
          width: 1280,
          height: 720,
          bitrateBps: 4200000, // 4.2 Mbps > 2.5 Mbps
          sizeBytes: 3200000,
        ),
      );

      await expectLater(
        () => highBitrateService.pickAndOptimizeVideo(
          source: ImageSource.camera,
          hasExistingVideo: false,
        ),
        throwsA(
          isA<MediaValidationException>().having(
            (e) => e.code,
            'code',
            MediaValidationErrorCode.videoBitrateTooHigh,
          ),
        ),
      );

      // 4. Accept properly compressed video (12s, 1.8 Mbps, 2.4 MB from 4.8 MB)
      final validService = MediaOptimizationService(
        outputDirectoryDelegate: () async => tempDir,
        pickVideoDelegate: (source) async => XFile(dummyVideo.path),
        optimizeVideoDelegate: (path) async => VideoInspectionInfo(
          filePath: path,
          durationMs: 12000,
          width: 1280,
          height: 720,
          bitrateBps: 1800000,
          sizeBytes: 2516582, // 2.4 MB
          wasTranscoded: true,
          originalBytes: 4800000,
          originalBitrateMbps: 3.2,
        ),
      );

      final videoRes = await validService.pickAndOptimizeVideo(
        source: ImageSource.gallery,
        hasExistingVideo: false,
      );

      expect(videoRes, isNotNull);
      expect(videoRes!.durationSeconds, 12.0);
      expect(videoRes.optimizedBitrateMbps, closeTo(1.8, 0.01));
      expect(videoRes.wasTranscoded, isTrue);
      expect(videoRes.savingsPercent, greaterThan(45.0));
      expect(videoRes.formattedDuration, '0:12');
    });

    test('inspectMp4BytesFallback accurately parses mvhd duration and tkhd dimensions', () {
      final mp4Bytes = _createSyntheticMp4WithMvhd(
        timescale: 1000,
        durationUnits: 14000, // 14s
        width: 1280,
        height: 720,
      );

      final info = MediaOptimizationService.inspectMp4BytesFallback(
        filePath: 'synthetic.mp4',
        bytes: mp4Bytes,
        totalSizeBytes: 2800000, // 2.8 MB over 14s = 1.6 Mbps
      );

      expect(info, isNotNull);
      expect(info!.durationMs, 14000);
      expect(info.width, 1280);
      expect(info.height, 720);
      expect(info.effectiveBitrateMbps, closeTo(1.6, 0.05));
    });
  });

  group('AddProductScreen Media Upload & Compression Widget Tests', () {
    Future<void> pumpUntilMediaProcessed(WidgetTester tester) async {
      for (int i = 0; i < 80; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
    }

    Future<void> tapWithMediaIo(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pump();
      await pumpUntilMediaProcessed(tester);
    }

    Future<void> openMediaModal(WidgetTester tester) async {
      final addBtn = find.text('AÑADIR');
      await tester.ensureVisible(addBtn);
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();
      expect(find.text('Añadir Medios al Producto'), findsOneWidget);
    }

    testWidgets('attaches and compresses photos from camera & gallery on Dark Theme', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final camRaw = File('${tempDir.path}${Platform.pathSeparator}cam.jpg');
      final galRaw = File('${tempDir.path}${Platform.pathSeparator}gal.jpg');
      camRaw.writeAsBytesSync(_createSampleHighResImageBytes(width: 1400, height: 1050));
      galRaw.writeAsBytesSync(_createSampleHighResImageBytes(width: 1400, height: 1400));

      final fakeMediaService = MediaOptimizationService(
        useIsolate: false,
        outputDirectoryDelegate: () async => tempDir,
        pickPhotoDelegate: (source) async => XFile(
          source == ImageSource.camera ? camRaw.path : galRaw.path,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: AddProductScreen(mediaService: fakeMediaService),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1/8 Fotos'), findsOneWidget);

      // Attach compressed photo from Camera
      await openMediaModal(tester);
      await tapWithMediaIo(tester, find.byKey(const Key('btn_pick_photo_camera')));
      expect(find.text('2/8 Fotos'), findsOneWidget);

      // Attach compressed photo from Mobile Gallery
      await openMediaModal(tester);
      await tapWithMediaIo(tester, find.byKey(const Key('btn_pick_photo_gallery')));
      expect(find.text('3/8 Fotos'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('validates <=15s, <=2.5 Mbps video limits and enforces strictly 1 video per product', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final videoFile = File('${tempDir.path}${Platform.pathSeparator}harvest_clip.mp4');
      videoFile.writeAsBytesSync(
        _createSyntheticMp4WithMvhd(
          timescale: 1000,
          durationUnits: 12000,
          width: 1280,
          height: 720,
        ),
      );

      // Scenario counter toggles outcomes for gallery vs camera vs retries
      int attempt = 0;
      final fakeMediaService = MediaOptimizationService(
        outputDirectoryDelegate: () async => tempDir,
        pickVideoDelegate: (source) async => XFile(videoFile.path),
        optimizeVideoDelegate: (path) async {
          attempt++;
          if (attempt == 1) {
            // 18s clip -> must fail >15s rule
            return VideoInspectionInfo(
              filePath: path,
              durationMs: 18000,
              width: 1280,
              height: 720,
              bitrateBps: 1500000,
              sizeBytes: 2200000,
            );
          }
          if (attempt == 2) {
            // 3.8 Mbps clip -> must fail >2.5 Mbps rule
            return VideoInspectionInfo(
              filePath: path,
              durationMs: 10000,
              width: 1280,
              height: 720,
              bitrateBps: 3800000,
              sizeBytes: 2200000,
            );
          }
          // Valid compressed clip (12s, 1.8 Mbps, 2.4 MB)
          return VideoInspectionInfo(
            filePath: path,
            durationMs: 12000,
            width: 1280,
            height: 720,
            bitrateBps: 1800000,
            sizeBytes: 2516582,
            wasTranscoded: true,
            originalBytes: 5100000,
            originalBitrateMbps: 3.4,
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AddProductScreen(mediaService: fakeMediaService),
        ),
      );
      await tester.pumpAndSettle();

      await openMediaModal(tester);

      // Switch to Video tab
      await tester.tap(find.text('Video (0/1)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('15 segundos'), findsOneWidget);

      // Attempt 1: >15s video rejected cleanly with inline banner
      await tapWithMediaIo(tester, find.byKey(const Key('btn_pick_video_gallery')));
      expect(find.byKey(const Key('media_modal_error_banner')), findsOneWidget);
      expect(find.textContaining('15 segundos'), findsWidgets);

      // Attempt 2: >2.5 Mbps video rejected cleanly
      await tapWithMediaIo(tester, find.byKey(const Key('btn_pick_video_camera')));
      expect(find.byKey(const Key('media_modal_error_banner')), findsOneWidget);
      expect(find.textContaining('2.5 Mbps'), findsWidgets);

      // Attempt 3: Valid compressed video succeeds and locks slot 1/1
      await tapWithMediaIo(tester, find.byKey(const Key('btn_pick_video_gallery')));

      expect(find.text('1/1 Video'), findsOneWidget);
      expect(find.text('0:12 • 2.4 MB'), findsOneWidget);
      expect(find.text('1.8 Mbps'), findsOneWidget);

      // Reopen modal and confirm 2nd upload is blocked until existing video is deleted
      await openMediaModal(tester);
      await tester.tap(find.text('Video (1/1)'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('configured_video_summary_card')), findsOneWidget);
      expect(find.byKey(const Key('btn_pick_video_gallery')), findsNothing);
      expect(find.text('ELIMINAR VIDEO PARA CAMBIARLO'), findsOneWidget);

      // Delete configured video -> upload buttons become available again
      await tester.ensureVisible(find.text('ELIMINAR VIDEO PARA CAMBIARLO'));
      await tester.tap(find.text('ELIMINAR VIDEO PARA CAMBIARLO'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('btn_pick_video_gallery')), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });
}
