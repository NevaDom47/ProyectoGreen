import 'dart:async';
import 'dart:io';

import 'package:app_mercadito/data/global_state.dart';
import 'package:app_mercadito/screens/chat_detail_screen.dart';
import 'package:app_mercadito/screens/my_reviews_screen.dart';
import 'package:app_mercadito/screens/pdf_preview_screen.dart';
import 'package:app_mercadito/screens/product_detail_screen.dart';
import 'package:app_mercadito/services/chat_service.dart';
import 'package:app_mercadito/services/negotiation_closure_service.dart';
import 'package:app_mercadito/services/pdf_invoice_service.dart';
import 'package:app_mercadito/services/reviews_service.dart';
import 'package:app_mercadito/services/user_session.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';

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
  0x60, 0x82
];

void main() {
  late List<Map<String, dynamic>> originalOrders;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    HttpOverrides.global = _TestHttpOverrides();
    originalOrders = List<Map<String, dynamic>>.from(globalOrders.value);
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });

  setUp(() {
    UserSession.selectedRole = 'comprador';
    UserSession.fullName = 'Juan Pérez';
    UserSession.state = 'Santo Domingo';
    NegotiationClosureService.instance.reset();
    ReviewsService.instance.reset();
    ChatService.instance.resetToSeed();
    globalOrders.value = List<Map<String, dynamic>>.from(originalOrders);
  });

  tearDown(() {
    UserSession.selectedRole = 'comprador';
    NegotiationClosureService.instance.reset();
    ReviewsService.instance.reset();
    ChatService.instance.resetToSeed();
    globalOrders.value = List<Map<String, dynamic>>.from(originalOrders);
  });

  group('NegotiationClosureService (Dominio y PDF)', () {
    test('genera número de negociación basado en los productos negociados', () {
      final singleRecord =
          NegotiationClosureService.instance.finalizeNegotiationByBuyer(
        chatKey: 'chat_1',
        items: const [
          NegotiationItemData(
            productId: 'p1',
            name: 'Saco de Papas (50kg)',
            category: 'Tubérculos',
            sku: 'TUB-PAP-50',
            quality: 'Primera Calidad',
            unit: 'saco',
            quantity: 10,
            unitPrice: 1.80,
            originalPrice: 2.00,
            imageUrl: 'assets/images/PapaGemini.png',
          ),
        ],
        buyerId: 'BUY-00000001',
        buyerName: 'Juan Pérez',
        providerId: 'PROV-1',
        providerName: 'Don Pedro - Frutas frescas',
      );

      expect(singleRecord.negotiationNumber, startsWith('#NEG-PAP-'));

      final multiRecord =
          NegotiationClosureService.instance.finalizeNegotiationByBuyer(
        chatKey: 'chat_2',
        items: const [
          NegotiationItemData(
            productId: 'p1',
            name: 'Tomate Saladette',
            category: 'Hortalizas',
            sku: 'HOR-TOM-01',
            quality: 'Primera Calidad',
            unit: 'kg',
            quantity: 5,
            unitPrice: 28.0,
            originalPrice: 30.0,
            imageUrl: '',
          ),
          NegotiationItemData(
            productId: 'p2',
            name: 'Aguacate Hass',
            category: 'Frutas',
            sku: 'FRU-AGU-01',
            quality: 'Primera Calidad',
            unit: 'kg',
            quantity: 5,
            unitPrice: 60.0,
            originalPrice: 70.0,
            imageUrl: '',
          ),
        ],
        buyerId: 'BUY-00000001',
        buyerName: 'Juan Pérez',
        providerId: 'PROV-1',
        providerName: 'Don Pedro - Frutas frescas',
      );

      expect(multiRecord.negotiationNumber, startsWith('#NEG-TOM-AGU-'));
    });

    test('sugiere máximo 3 productos distintos al negociado y genera PDF válido', () async {
      final record =
          NegotiationClosureService.instance.finalizeNegotiationByBuyer(
        chatKey: 'chat_1',
        items: const [
          NegotiationItemData(
            productId: 'p1',
            name: 'Papa Blanca Alpha',
            category: 'Tubérculos',
            sku: 'TUB-PAP-01',
            quality: 'Primera Calidad',
            unit: 'kg',
            quantity: 10,
            unitPrice: 18.00,
            originalPrice: 22.50,
            imageUrl: 'assets/images/PapaGemini.png',
          ),
        ],
        buyerId: 'BUY-00000001',
        buyerName: 'Juan Pérez',
        providerId: 'PROV-1',
        providerName: 'Don Pedro H.',
      );

      expect(record.suggestedProducts.length, lessThanOrEqualTo(3));
      expect(record.suggestedProducts.isNotEmpty, isTrue);
      for (final sug in record.suggestedProducts) {
        expect(
          sug['name'].toString().toLowerCase(),
          isNot(equals('papa blanca alpha')),
        );
      }

      final pdfBytes = await PdfInvoiceService.generateInvoice(record.pdfPayload);
      expect(pdfBytes, isNotEmpty);
      expect(String.fromCharCodes(pdfBytes.sublist(0, 5)), equals('%PDF-'));
    });

    test('cuenta como realizada al finalizar y como completada al recibir reseña del comprador', () {
      const providerName = 'Don Pedro - Frutas frescas';
      final record =
          NegotiationClosureService.instance.finalizeNegotiationByBuyer(
        chatKey: 'chat_1',
        items: const [
          NegotiationItemData(
            productId: 'p1',
            name: 'Zanahoria Orgánica',
            category: 'Raíces',
            sku: 'RAI-ZAN-02',
            quality: 'Primera Calidad',
            unit: 'kg',
            quantity: 15,
            unitPrice: 12.50,
            originalPrice: 16.00,
            imageUrl: 'assets/images/ZanahoriaGemini.png',
          ),
        ],
        buyerId: 'BUY-00000001',
        buyerName: 'Juan Pérez',
        providerId: 'PROV-1',
        providerName: providerName,
      );

      // Recién finalizada: 1 realizada, 0 completadas para el proveedor
      expect(
        NegotiationClosureService.instance.getProviderRealizedCount(
          providerName: providerName,
        ),
        1,
      );
      expect(
        NegotiationClosureService.instance.getProviderCompletedCount(
          providerName: providerName,
        ),
        0,
      );

      // Agregada en Mis Reseñas del comprador
      final buyerPending = ReviewsService.instance.buyerPendingReviewItems.firstWhere(
        (e) => e['orderId'] == record.negotiationNumber,
      );
      expect(buyerPending['allowImmediateReview'], isTrue);

      // Comprador coloca reseña
      ReviewsService.instance.submitBuyerReviewEntry(
        item: buyerPending,
        rating: 5,
        comment: 'Producto excelente y entrega muy puntual.',
        tags: const ['Excelente calidad'],
        photoAttached: false,
        buyerName: 'Juan Pérez',
      );
      NegotiationClosureService.instance.markBuyerReviewSubmitted(
        record.negotiationNumber,
      );

      // Ahora cuenta como completada para el proveedor y está en Por Responder
      expect(
        NegotiationClosureService.instance.getProviderCompletedCount(
          providerName: providerName,
        ),
        1,
      );
      expect(
        ReviewsService.instance.providerPendingReviewItems.any(
          (e) => e['orderId'] == record.negotiationNumber,
        ),
        isTrue,
      );
    });
  });

  group('ChatDetailScreen Flujo de Finalización (Widgets)', () {
    Widget buildRouterApp({required Map<String, dynamic> chatExtra}) {
      final router = GoRouter(
        initialLocation: '/chat-detail',
        routes: [
          GoRoute(
            path: '/chat-detail',
            builder: (context, state) => ChatDetailScreen(provider: chatExtra),
          ),
          GoRoute(
            path: '/pdf_preview',
            builder: (context, state) => PdfPreviewScreen(
              negotiation: state.extra as Map<String, dynamic>,
            ),
          ),
          GoRoute(
            path: '/product_detail',
            builder: (context, state) => ProductDetailScreen(
              product: state.extra as Map<String, dynamic>,
            ),
          ),
          GoRoute(
            path: '/my-reviews',
            builder: (context, state) => const MyReviewsScreen(),
          ),
        ],
      );

      return MaterialApp.router(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        routerConfig: router,
      );
    }

    testWidgets(
      'Al finalizar comprador: desaparece popup, muestra Succes.json, genera PDF en chat y sugiere máx 3 productos',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0; // 360x800 dp
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          buildRouterApp(
            chatExtra: {
              'id': 'chat_test_1',
              'name': 'Don Pedro - Frutas frescas',
              'product': {
                'id': 'prod_papas_1',
                'name': 'Saco de Papas (50kg)',
                'category': 'Tubérculos',
                'sku': 'TUB-PAP-50',
                'quality': 'Primera Calidad',
                'price': 1.80,
                'originalPrice': 2.00,
                'quantity': 10,
                'unit': 'saco',
                'image': 'assets/images/PapaGemini.png',
              },
            },
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        // El popup del producto negociado es visible inicialmente con Finalizar
        expect(find.byKey(const ValueKey('chat_finalize_negotiation_button')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('chat_finalize_negotiation_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        // Muestra la animación Lottie Succes.json en pantalla
        expect(find.byKey(const ValueKey('chat_success_lottie_overlay')), findsOneWidget);
        expect(find.byType(Lottie), findsOneWidget);

        // El popup del producto negociado desapareció
        expect(find.byKey(const ValueKey('chat_finalize_negotiation_button')), findsNothing);
        expect(find.byIcon(Icons.touch_app), findsNothing);

        // Esperar a que el overlay cierre suavemente (2.2s)
        await tester.pump(const Duration(milliseconds: 2300));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('chat_success_lottie_overlay')), findsNothing);

        // Verificar tarjeta emitida en el chat
        expect(find.byKey(const ValueKey('chat_finalized_system_card')), findsOneWidget);
        expect(find.byKey(const ValueKey('chat_finalized_negotiation_number')), findsOneWidget);
        expect(find.textContaining('#NEG-PAP-'), findsWidgets);

        // Botones PDF presentes ahí mismo en el chat
        expect(find.byKey(const ValueKey('chat_finalized_view_pdf_btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('chat_finalized_download_pdf_btn')), findsOneWidget);

        // Máximo 3 sugerencias de productos mostradas para el comprador
        expect(find.text('Sugerencias para ti'), findsOneWidget);
        expect(find.byKey(const ValueKey('chat_suggested_product_0')), findsOneWidget);
        expect(find.byKey(const ValueKey('chat_suggested_product_1')), findsOneWidget);
        expect(find.byKey(const ValueKey('chat_suggested_product_2')), findsOneWidget);
        expect(find.byKey(const ValueKey('chat_suggested_product_3')), findsNothing);

        // Verificar navegación al PDF desde el chat
        await tester.drag(find.byType(ChatDetailScreen), const Offset(0, -120));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('chat_finalized_view_pdf_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(PdfPreviewScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Proveedor ve documento emitido, estado realizada -> completada tras reseña, y la reseña en Por Responder',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.resetPhysicalSize);

        // 1. Comprador finaliza la negociación
        final record =
            NegotiationClosureService.instance.finalizeNegotiationByBuyer(
          chatKey: 'chat_prov_view',
          items: const [
            NegotiationItemData(
              productId: 'prod_papas_1',
              name: 'Saco de Papas (50kg)',
              category: 'Tubérculos',
              sku: 'TUB-PAP-50',
              quality: 'Primera Calidad',
              unit: 'saco',
              quantity: 10,
              unitPrice: 1.80,
              originalPrice: 2.00,
              imageUrl: 'assets/images/PapaGemini.png',
            ),
          ],
          buyerId: 'BUY-00000001',
          buyerName: 'Juan Pérez',
          providerId: 'PROV-1',
          providerName: 'Don Pedro - Frutas frescas',
        );

        // 2. Cambiamos a rol Proveedor y abrimos el chat
        UserSession.selectedRole = 'proveedor';
        await tester.pumpWidget(
          buildRouterApp(
            chatExtra: {
              'id': 'chat_prov_view',
              'name': 'Juan Pérez',
              'counterpartRole': 'comprador',
              'product': {
                'id': 'prod_papas_1',
                'name': 'Saco de Papas (50kg)',
              },
            },
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('chat_finalized_system_card')), findsOneWidget);
        expect(find.byKey(const ValueKey('chat_provider_closure_status')), findsOneWidget);
        expect(find.text('Contada como negociación realizada'), findsOneWidget);
        expect(
          find.text('Contará como negociación completada cuando el comprador te coloque su reseña.'),
          findsOneWidget,
        );
        // No muestra sugerencias de compra al proveedor
        expect(find.text('Sugerencias para ti'), findsNothing);

        // 3. El comprador coloca su reseña desde Mis Reseñas
        UserSession.selectedRole = 'comprador';
        final buyerPending =
            ReviewsService.instance.buyerPendingReviewItems.firstWhere(
          (e) => e['orderId'] == record.negotiationNumber,
        );
        ReviewsService.instance.submitBuyerReviewEntry(
          item: buyerPending,
          rating: 5,
          comment: 'Excelente trato y producto fresco.',
          tags: const ['Excelente calidad'],
          photoAttached: false,
          buyerName: 'Juan Pérez',
        );
        NegotiationClosureService.instance.markBuyerReviewSubmitted(
          record.negotiationNumber,
        );

        // 4. El proveedor revisa el chat y la ventana de reseñas
        UserSession.selectedRole = 'proveedor';
        await tester.pumpAndSettle();
        expect(
          find.text('Negociación completada: el comprador ya publicó su reseña.'),
          findsOneWidget,
        );

        // Abrir MyReviewsScreen como proveedor: debe aparecer en Por Responder
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const MyReviewsScreen(),
          ),
        );
        await tester.runAsync(() => GoogleFonts.pendingFonts());
        await tester.pumpAndSettle();

        expect(find.text('Por Responder'), findsOneWidget);
        expect(find.text('Juan Pérez'), findsOneWidget);
        expect(find.textContaining('Excelente trato y producto fresco.'), findsOneWidget);
      },
    );

    testWidgets(
      'Flujo UI completo en MyReviewsScreen: comprador publica reseña inmediata -> proveedor la recibe en Por Responder y responde',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.resetPhysicalSize);

        const providerName = 'Don Pedro - Frutas frescas';
        final record =
            NegotiationClosureService.instance.finalizeNegotiationByBuyer(
          chatKey: 'chat_ui_review',
          items: const [
            NegotiationItemData(
              productId: 'prod_papas_1',
              name: 'Saco de Papas (50kg)',
              category: 'Tubérculos',
              sku: 'TUB-PAP-50',
              quality: 'Primera Calidad',
              unit: 'saco',
              quantity: 10,
              unitPrice: 1.80,
              originalPrice: 2.00,
              imageUrl: 'assets/images/PapaGemini.png',
            ),
          ],
          buyerId: 'BUY-00000001',
          buyerName: 'Juan Pérez',
          providerId: 'PROV-1',
          providerName: providerName,
        );

        expect(
          NegotiationClosureService.instance.getProviderRealizedCount(
            providerName: providerName,
          ),
          1,
        );
        expect(
          NegotiationClosureService.instance.getProviderCompletedCount(
            providerName: providerName,
          ),
          0,
        );

        // Comprador abre Mis Reseñas y publica reseña sobre la negociación recién finalizada
        UserSession.selectedRole = 'comprador';
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const MyReviewsScreen(),
          ),
        );
        await tester.runAsync(() => GoogleFonts.pendingFonts());
        await tester.pumpAndSettle();

        expect(find.text(record.negotiationNumber), findsOneWidget);
        expect(find.text('Saco de Papas (50kg)'), findsOneWidget);

        await tester.tap(find.text('Escribir Reseña').first);
        await tester.runAsync(() => GoogleFonts.pendingFonts());
        await tester.pumpAndSettle();

        expect(find.text('Calificar Producto'), findsOneWidget);

        // Seleccionar calificación y comentario
        await tester.enterText(
          find.byType(TextField).last,
          'Muy buena calidad de papas y excelente entrega en tiempo.',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Publicar Reseña'));
        await tester.pumpAndSettle();

        // Ahora cuenta como negociación completada para el proveedor
        expect(
          NegotiationClosureService.instance.getProviderCompletedCount(
            providerName: providerName,
          ),
          1,
        );

        // Cambiar a Proveedor y abrir Mis Reseñas -> debe estar en Por Responder
        UserSession.selectedRole = 'proveedor';
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const MyReviewsScreen(),
          ),
        );
        await tester.runAsync(() => GoogleFonts.pendingFonts());
        await tester.pumpAndSettle();

        expect(find.text('Por Responder'), findsOneWidget);
        expect(
          find.textContaining('Muy buena calidad de papas'),
          findsOneWidget,
        );

        // Proveedor responde
        await tester.tap(find.text('Responder').first);
        await tester.runAsync(() => GoogleFonts.pendingFonts());
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField).last,
          '¡Gracias Juan! Seguimos a tu orden para futuros pedidos.',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Publicar Respuesta'));
        await tester.pumpAndSettle();

        expect(
          ReviewsService.instance.providerCompletedReviewItems.any(
            (e) => e['orderId'] == record.negotiationNumber,
          ),
          isTrue,
        );
      },
    );
  });
}
