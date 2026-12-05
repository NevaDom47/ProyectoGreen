import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:app_mercadito/models/coupon_model.dart';
import 'package:app_mercadito/screens/chat_detail_screen.dart';
import 'package:app_mercadito/screens/product_detail_screen.dart';
import 'package:app_mercadito/screens/providers_screen.dart';
import 'package:app_mercadito/services/coupons_service.dart';
import 'package:app_mercadito/theme/app_theme.dart';
import 'package:app_mercadito/utils/negotiation_chat_helper.dart';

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

  setUp(() {
    CouponsService.instance.activeBuyerCouponsNotifier.value = [
      CouponsService.instance.coupons.firstWhere((c) => c.code == 'VERDE15'),
      CouponsService.instance.coupons.firstWhere((c) => c.code == 'ORGANICOS'),
      CouponsService.instance.coupons.firstWhere((c) => c.code == 'COSECHA10'),
    ];
  });

  group('negotiation_chat_helper unit tests', () {
    test('parseProductPrice and normalizeProductUnit handle RD\$, \$, and por prefixes', () {
      expect(parseProductPrice('RD\$ 1,250.50'), 1250.50);
      expect(parseProductPrice('\$22.50'), 22.50);
      expect(parseProductPrice(18), 18.0);
      expect(parseProductPrice(null, fallback: 5.0), 5.0);

      expect(normalizeProductUnit('por KG'), 'KG');
      expect(normalizeProductUnit('Por Libra'), 'Libra');
      expect(normalizeProductUnit('Saco'), 'Saco');
    });

    test('buildNegotiationChatPayload creates structured retail and wholesale payloads', () {
      final retailPayload = buildNegotiationChatPayload({
        'id': 'P-1',
        'sku': 'TUB-PAP-01',
        'name': 'Papa Blanca Alpha',
        'category': 'Tubérculos',
        'supplier': 'Don Pedro H.',
        'price': '\$22.50',
        'unit': 'por KG',
        'img': 'assets/images/PapaGemini.png',
        'tags': ['Tubérculos'],
      });

      expect(retailPayload['name'], 'Don Pedro H.');
      expect(retailPayload['isNewNegotiation'], isTrue);
      final retailProd = retailPayload['product'] as Map<String, dynamic>;
      expect(retailProd['name'], 'Papa Blanca Alpha');
      expect(retailProd['price'], 22.50);
      expect(retailProd['unit'], 'KG');
      expect(retailProd['quantity'], 1);
      expect(retailProd['isWholesale'], isFalse);

      final wholesalePayload = buildNegotiationChatPayload(
        {
          'name': 'Papa Blanca Alpha',
          'supplier': 'Don Pedro H.',
          'price': '\$22.50',
          'wholesalePrice': 'RD\$ 18.00',
          'wholesaleMin': 'MIN. 20 KG',
          'unit': 'KG',
        },
        isWholesale: true,
      );

      final wholesaleProd = wholesalePayload['product'] as Map<String, dynamic>;
      expect(wholesaleProd['price'], 18.00);
      expect(wholesaleProd['quantity'], 20);
      expect(wholesaleProd['isWholesale'], isTrue);
      expect(wholesaleProd['saleType'], 'Por Mayor');
    });
  });

  group('CouponsService applicability evaluation tests', () {
    test('evaluateCouponsForNegotiation separates applicable vs non-applicable and sorts by savings', () {
      final service = CouponsService.instance;

      // Subtotal = 100.0 for non-organic Tubérculos:
      // - VERDE15 (15% off, min 20, allProducts) -> applicable, discount 15.0
      // - COSECHA10 (10% off, min 0, allProducts) -> applicable, discount 10.0
      // - ORGANICOS (fixed 250, min 2000, specificCategories) -> non-applicable
      final results = service.evaluateCouponsForNegotiation(
        subtotal: 100.0,
        productName: 'Papa Blanca Alpha',
        category: 'Tubérculos',
        tags: const ['Tubérculos'],
      );

      final applicable = results.where((r) => r.isApplicable).toList();
      final nonApplicable = results.where((r) => !r.isApplicable).toList();

      expect(applicable.length, 2);
      expect(applicable[0].coupon.code, 'VERDE15');
      expect(applicable[0].estimatedDiscount, 15.0);
      expect(applicable[1].coupon.code, 'COSECHA10');
      expect(applicable[1].estimatedDiscount, 10.0);

      expect(nonApplicable.length, 1);
      expect(nonApplicable[0].coupon.code, 'ORGANICOS');
      expect(nonApplicable[0].reason, isNotEmpty);
    });

    test('calculateDiscount handles percentage, fixedAmount, and non-monetary coupons', () {
      final service = CouponsService.instance;
      final now = DateTime.now();

      final fixedCoupon = Coupon(
        id: 'T1',
        providerId: 'PROV-1',
        code: 'FIJO',
        title: 'Fijo',
        benefit: const CouponBenefit(
          type: CouponBenefitType.fixedAmount,
          value: 250,
        ),
        rule: CouponRule(startDate: now, endDate: now.add(const Duration(days: 5))),
        createdAt: now,
      );
      expect(service.calculateDiscount(fixedCoupon, 100.0), 100.0);
      expect(service.calculateDiscount(fixedCoupon, 500.0), 250.0);

      final twoForOne = fixedCoupon.copyWith(
        benefit: const CouponBenefit(type: CouponBenefitType.twoForOne),
      );
      expect(service.calculateDiscount(twoForOne, 500.0), 0.0);
    });
  });

  group('ChatDetailScreen coupons integration & dynamic product tests', () {
    testWidgets('Displays dynamic product, applies coupon from sheet, recalculates Total a Pagar, and removes coupon', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ChatDetailScreen(
            provider: {
              'name': 'Don Pedro H.',
              'isNewNegotiation': true,
              'product': {
                'id': 'TUB-PAP-01',
                'sku': 'TUB-PAP-01',
                'name': 'Papa Blanca Alpha',
                'category': 'Tubérculos',
                'price': 20.0,
                'originalPrice': 22.50,
                'quantity': 5,
                'unit': 'KG',
                'image': 'assets/images/PapaGemini.png',
                'tags': ['Tubérculos'],
              },
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Product card shows dynamic name and initial total ($100.00)
      expect(find.text('Papa Blanca Alpha'), findsOneWidget);
      expect(find.text('\$100.00'), findsOneWidget);

      // Coupon button in red-box area is visible with 2 applicable coupons
      final addCouponBtn = find.byKey(const ValueKey('chat_add_coupon_button'));
      expect(addCouponBtn, findsOneWidget);
      expect(find.text('Agregar cupón (2)'), findsOneWidget);

      // Open applicable coupons modal
      await tester.tap(addCouponBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Cupones Aplicables'), findsOneWidget);
      expect(find.text('DISPONIBLES PARA ESTA NEGOCIACIÓN'), findsOneWidget);
      expect(find.text('NO APLICAN A ESTA NEGOCIACIÓN'), findsOneWidget);

      // Apply COSECHA10 (10% OFF -> -$10.00 -> Total $90.00).
      // 'Aplicar'.first is the manual code submit button; .at(1) is VERDE15; .at(2) is COSECHA10.
      final applyButtons = find.text('Aplicar');
      expect(applyButtons, findsNWidgets(3));
      await tester.ensureVisible(applyButtons.at(2));
      await tester.tap(applyButtons.at(2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Verify applied coupon chip, discount summary, strikethrough subtotal, and net total
      expect(find.byKey(const ValueKey('chat_applied_coupon_chip')), findsOneWidget);
      expect(find.text('COSECHA10 (10% OFF)'), findsOneWidget);
      expect(find.text('Cupón COSECHA10: -\$10.00'), findsOneWidget);
      expect(find.text('\$100.00'), findsOneWidget);
      expect(find.text('\$90.00'), findsOneWidget);

      // Remove applied coupon and verify total restores
      await tester.tap(find.byKey(const ValueKey('chat_remove_coupon_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const ValueKey('chat_applied_coupon_chip')), findsNothing);
      expect(find.byKey(const ValueKey('chat_add_coupon_button')), findsOneWidget);
      expect(find.text('\$90.00'), findsNothing);
      expect(find.text('\$100.00'), findsOneWidget);
    });

    testWidgets('Allows redeeming and applying a valid manual coupon code in ChatDetailScreen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ChatDetailScreen(
            provider: {
              'name': 'Don Pedro H.',
              'product': {
                'name': 'Papa Blanca Alpha',
                'category': 'Tubérculos',
                'price': 50.0,
                'originalPrice': 50.0,
                'quantity': 4,
                'unit': 'KG',
              },
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(const ValueKey('chat_add_coupon_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final codeField = find.widgetWithText(TextField, 'Ingresar código de cupón...');
      await tester.enterText(codeField, 'MERCADITO10');
      await tester.pump();

      await tester.tap(find.text('Aplicar').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // MERCADITO10 has minPurchase 1000.0 so subtotal 200.0 cannot apply it;
      // verify inline validation reason (and non-applicable list entry) and then test subtotal 1200.0.
      expect(find.text('Compra mínima RD\$ 1000'), findsWidgets);

      await tester.tap(find.byIcon(Icons.close_rounded).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Now mount negotiation with subtotal $1,200.00 (use a fresh widget key so State re-initializes)
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ChatDetailScreen(
            key: ValueKey('chat_high_subtotal'),
            provider: {
              'name': 'Don Pedro H.',
              'product': {
                'name': 'Papa Blanca Alpha',
                'category': 'Tubérculos',
                'price': 300.0,
                'originalPrice': 300.0,
                'quantity': 4,
                'unit': 'KG',
              },
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(const ValueKey('chat_add_coupon_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final codeField2 = find.widgetWithText(TextField, 'Ingresar código de cupón...');
      await tester.enterText(codeField2, 'MERCADITO10');
      await tester.pump();

      await tester.tap(find.text('Aplicar').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // MERCADITO10 grants 15% off on $1200.00 -> -$180.00 -> $1020.00
      expect(find.text('MERCADITO10 (15% OFF)'), findsOneWidget);
      expect(find.text('Cupón MERCADITO10: -\$180.00'), findsOneWidget);
      expect(find.text('\$1020.00'), findsOneWidget);
    });
  });

  group('ProvidersScreen & ProductDetailScreen navigation changes', () {
    testWidgets('ProvidersScreen no longer displays Ver Mapa RD FAB or header map icon', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: ProvidersScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();

      expect(find.text('Proveedores'), findsOneWidget);
      expect(find.text('Ver Mapa RD'), findsNothing);
      expect(find.byIcon(Icons.map_outlined), findsNothing);
      expect(find.byIcon(Icons.map_rounded), findsNothing);
    });

    testWidgets('ProductDetailScreen replaces Agregar al carrito with Negociar ahora and opens ChatDetailScreen immediately', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final router = GoRouter(
        initialLocation: '/product_detail',
        routes: [
          GoRoute(
            path: '/product_detail',
            builder: (context, state) => const ProductDetailScreen(
              product: {
                'id': 'BEB-CAF-01',
                'sku': 'BEB-CAF-01',
                'name': 'Café de Altura',
                'category': 'General',
                'supplier': 'Coop. Veracruz',
                'price': '\$85.00',
                'unit': 'Unidad',
                'img': 'assets/images/PapaGemini.png',
                'photos': ['assets/images/PapaGemini.png'],
              },
            ),
          ),
          GoRoute(
            path: '/chat-detail',
            builder: (context, state) => ChatDetailScreen(
              provider: state.extra as Map<String, dynamic>?,
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
        ),
      );
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();

      expect(find.text('Agregar al carrito'), findsNothing);
      expect(find.text('Negociar ahora'), findsOneWidget);

      await tester.tap(find.text('Negociar ahora'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(ChatDetailScreen), findsOneWidget);
      expect(find.text('Coop. Veracruz'), findsOneWidget);
      expect(find.text('Café de Altura'), findsOneWidget);
      expect(find.text('\$425.00'), findsOneWidget); // Min 5 unidades * $85.00
    });
  });
}
