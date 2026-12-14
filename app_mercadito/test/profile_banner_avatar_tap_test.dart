import 'dart:async';
import 'dart:io';
import 'package:app_mercadito/screens/my_provider_profile_screen.dart';
import 'package:app_mercadito/screens/profile_screen.dart';
import 'package:app_mercadito/services/media_optimization_service.dart';
import 'package:app_mercadito/services/user_session.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:app_mercadito/widgets/profile_image_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

Uint8List _createTestPhotoBytes({int width = 1400, int height = 900}) {
  final image = img.Image(width: width, height: height);
  for (int y = 0; y < height; y += 4) {
    for (int x = 0; x < width; x += 4) {
      final r = (x * 255 ~/ width).clamp(0, 255);
      final g = (y * 255 ~/ height).clamp(0, 255);
      final b = ((x + y) * 100 ~/ (width + height)).clamp(0, 255);
      image.setPixelRgba(x, y, r, g, b, 255);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 92));
}

Future<void> _tapAndProcessPicker(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  for (int i = 0; i < 60; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 40));
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

class _TestHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _MockHttpClient();
}

class _MockHttpClient implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _MockHttpClientRequest();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientRequest implements HttpClientRequest {
  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpClientResponse implements HttpClientResponse {
  @override
  int get statusCode => 200;

  @override
  int get contentLength => _transparentPng.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(_transparentPng).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

final List<int> _transparentPng = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49,
  0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06,
  0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44,
  0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D,
  0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42,
  0x60, 0x82,
];

void main() {
  late Directory tempDir;
  late File samplePhotoFile;

  setUpAll(() {
    HttpOverrides.global = _TestHttpOverrides();
  });

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('mercadito_profile_media_');
    samplePhotoFile = File('${tempDir.path}${Platform.pathSeparator}sample.jpg');
    samplePhotoFile.writeAsBytesSync(_createTestPhotoBytes());
    UserSession.selectedRole = 'comprador';
    UserSession.fullName = 'Jose Manuel';
    UserSession.profilePictureUrl = null;
    UserSession.bannerPictureUrl = null;
  });

  tearDown(() {
    UserSession.profilePictureUrl = null;
    UserSession.bannerPictureUrl = null;
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('MediaOptimizationService falls back to data URI when path_provider is unavailable', () async {
    final service = MediaOptimizationService(
      useIsolate: false,
      outputDirectoryDelegate: () async =>
          throw MissingPluginException('getTemporaryDirectory unavailable on Web'),
      pickPhotoDelegate: (source) async => XFile(samplePhotoFile.path),
    );

    final result = await service.pickAndOptimizePhoto(
      source: ImageSource.gallery,
      currentPhotoCount: 0,
    );

    expect(result, isNotNull);
    expect(result!.filePath.startsWith('data:image/jpeg;base64,'), isTrue);

    final provider = resolveAdaptiveImageProvider(
      result.filePath,
      'assets/images/Backgorund default.png',
    );
    expect(provider, isA<MemoryImage>());
  });

  testWidgets('MyProviderProfileScreen allows changing banner and profile photo by tapping directly on them', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final fakeMediaService = MediaOptimizationService(
      useIsolate: false,
      outputDirectoryDelegate: () async => tempDir,
      pickPhotoDelegate: (source) async => XFile(samplePhotoFile.path),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MyProviderProfileScreen(mediaService: fakeMediaService),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Tap directly on the Banner image -> opens Cambiar Banner sheet
    await tester.tap(find.byKey(const Key('provider_banner_image_tap')));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar Banner'), findsOneWidget);

    await _tapAndProcessPicker(tester, find.byKey(const Key('btn_banner_gallery')));
    expect(UserSession.bannerPictureUrl, isNotNull);
    expect(File(UserSession.bannerPictureUrl!).existsSync(), isTrue);

    // Re-tap banner and reset back to default
    await tester.tap(find.byKey(const Key('provider_banner_image_tap')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn_banner_reset')));
    await tester.pumpAndSettle();
    expect(UserSession.bannerPictureUrl, isNull);

    // 2. Tap directly on the overlapping Profile Avatar -> opens Cambiar Foto de Perfil sheet
    await tester.tap(find.byKey(const Key('provider_profile_avatar_tap')));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar Foto de Perfil'), findsOneWidget);

    await _tapAndProcessPicker(tester, find.byKey(const Key('btn_profile_camera')));
    expect(UserSession.profilePictureUrl, isNotNull);
    expect(File(UserSession.profilePictureUrl!).existsSync(), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ProfileScreen allows buyer to change profile photo by tapping avatar directly', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final fakeMediaService = MediaOptimizationService(
      useIsolate: false,
      outputDirectoryDelegate: () async => tempDir,
      pickPhotoDelegate: (source) async => XFile(samplePhotoFile.path),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: ProfileScreen(mediaService: fakeMediaService),
      ),
    );
    // Advance past ProfileScreen 550ms skeleton loader
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();

    final buyerHeaderColumn = find
        .ancestor(
          of: find.byKey(const Key('buyer_profile_avatar_tap')),
          matching: find.byType(Column),
        )
        .first;
    expect(
      find.descendant(
        of: buyerHeaderColumn,
        matching: find.byIcon(Icons.verified),
      ),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('buyer_profile_avatar_tap')));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar Foto de Perfil'), findsOneWidget);

    await _tapAndProcessPicker(tester, find.byKey(const Key('btn_profile_gallery')));
    expect(UserSession.profilePictureUrl, isNotNull);
    expect(File(UserSession.profilePictureUrl!).existsSync(), isTrue);
    expect(tester.takeException(), isNull);
  });
}
