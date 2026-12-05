import 'dart:async';
import 'dart:io';
import 'package:app_mercadito/screens/chat_detail_screen.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:app_mercadito/widgets/chat_image_authenticity_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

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
  int get contentLength => _transparentImage.length;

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
    return Stream<List<int>>.value(_transparentImage).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

final List<int> _transparentImage = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49,
  0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06,
  0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44,
  0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D,
  0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42,
  0x60, 0x82,
];

void main() {
  setUpAll(() {
    HttpOverrides.global = _TestHttpOverrides();
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });

  void configureMobileViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0; // 360 x 800 dp
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  List<Map<String, dynamic>> sampleImageMessages() => [
        {
          'id': 'img_live_msg',
          'isMe': true,
          'message': '',
          'imagePath': 'assets/images/PapaGemini.png',
          'isLive': true,
          'verificationScore': 80,
          'time': '12:44 AM',
          'avatarUrl': 'https://example.com/seller.png',
        },
        {
          'id': 'img_gallery_msg',
          'isMe': false,
          'message': '',
          'imagePath': 'assets/images/PapaGemini.png',
          'isLive': false,
          'verificationScore': -50,
          'time': '12:45 AM',
          'avatarUrl': 'https://example.com/buyer.png',
        },
      ];

  Map<String, dynamic> baseChatExtra() => {
        'id': 'chat_img_test',
        'name': 'Finca La Esperanza',
        'isNewNegotiation': true,
        'product': {
          'id': 'papas_andinas',
          'name': 'Saco de Papas (50kg)',
          'category': 'Tubérculos',
          'price': 2.00,
          'originalPrice': 2.00,
          'quantity': 10,
          'unit': 'saco',
          'image': 'assets/images/PapaGemini.png',
        },
      };

  group('Indicadores de Autenticidad de Imágenes en Chat', () {
    testWidgets(
      'Burbujas En Vivo y De Galería destacan visualmente sin overflow en 360x800 dp (Día y Noche)',
      (tester) async {
        configureMobileViewport(tester);

        for (final mode in [ThemeMode.light, ThemeMode.dark]) {
          await tester.pumpWidget(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: mode,
              home: ChatDetailScreen(
                key: ValueKey('chat_images_${mode.name}'),
                provider: baseChatExtra(),
                initialMessages: sampleImageMessages(),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));

          // Ocultar el card adhesivo para visualizar las burbujas con claridad o hacer scroll.
          final listFinder = find.byType(ScrollablePositionedList);
          await tester.drag(listFinder, const Offset(0, -350));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));

          expect(find.text('EN VIVO'), findsOneWidget);
          expect(find.text('Foto tomada en vivo'), findsOneWidget);
          expect(find.text('Cámara verificada al momento'), findsOneWidget);

          await tester.drag(listFinder, const Offset(0, -350));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));

          expect(find.text('DE GALERÍA'), findsOneWidget);
          expect(find.text('Subida de galería'), findsOneWidget);
          expect(find.text('Foto previa • Verifica frescura'), findsOneWidget);

          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );

    testWidgets(
      'Tocar el cintillo informativo abre ChatImageAuthenticitySheet y permite solicitar En Vivo para fotos de galería',
      (tester) async {
        configureMobileViewport(tester);

        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            home: ChatDetailScreen(
              provider: baseChatExtra(),
              initialMessages: sampleImageMessages(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        final listFinder = find.byType(ScrollablePositionedList);
        await tester.drag(listFinder, const Offset(0, -300));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // 1. Tocar cintillo EN VIVO -> muestra modal verificado sin botón Solicitar En Vivo.
        final liveStrip = find.byKey(
          const ValueKey('chat_image_authenticity_strip_live'),
        );
        await tester.ensureVisible(liveStrip);
        await tester.pump();
        await tester.tap(liveStrip);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(ChatImageAuthenticitySheet), findsOneWidget);
        expect(find.text('Imagen verificada en vivo'), findsOneWidget);
        expect(find.text('Alta confianza (80 pts)'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('authenticity_sheet_request_live_btn')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);

        // Cerrar modal.
        await tester.tap(
          find.descendant(
            of: find.byType(ChatImageAuthenticitySheet),
            matching: find.byIcon(Icons.close_rounded),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        // 2. Desplazar hacia el cintillo DE GALERÍA y abrir modal.
        await tester.drag(listFinder, const Offset(0, -350));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final galleryStrip = find.byKey(
          const ValueKey('chat_image_authenticity_strip_gallery'),
        );
        await tester.ensureVisible(galleryStrip);
        await tester.pump();
        await tester.tap(galleryStrip);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(ChatImageAuthenticitySheet), findsOneWidget);
        expect(find.text('Imagen cargada desde galería'), findsOneWidget);
        final requestBtn = find.byKey(
          const ValueKey('authenticity_sheet_request_live_btn'),
        );
        expect(requestBtn, findsOneWidget);
        expect(tester.takeException(), isNull);

        // Tocar Solicitar Producto En Vivo cierra el sheet y envía solicitud.
        await tester.tap(requestBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(ChatImageAuthenticitySheet), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Visor fullscreen muestra origen destacado y botón Pedir En Vivo para imágenes de galería',
      (tester) async {
        configureMobileViewport(tester);

        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            home: ChatDetailScreen(
              provider: baseChatExtra(),
              initialMessages: sampleImageMessages(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        final listFinder = find.byType(ScrollablePositionedList);
        await tester.drag(listFinder, const Offset(0, -650));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        // Tocar la pastilla DE GALERÍA (sobre la imagen) para abrir el visor fullscreen.
        final galleryPill = find.text('DE GALERÍA');
        await tester.ensureVisible(galleryPill);
        await tester.pump();
        await tester.tap(galleryPill);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(
          find.text('Subida desde la galería — no fue tomada en el momento'),
          findsOneWidget,
        );
        final fullscreenBtn = find.byKey(
          const ValueKey('fullscreen_request_live_btn'),
        );
        expect(fullscreenBtn, findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(fullscreenBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));

        expect(fullscreenBtn, findsNothing);
        expect(find.text('Solicitud de Cosecha envivo'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });
}
