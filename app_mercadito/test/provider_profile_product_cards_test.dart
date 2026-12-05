import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_mercadito/screens/provider_profile_screen.dart';

class _TestHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _MockHttpClient();
  }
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
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(void Function(List<int> event)? onData, {Function? onError, void Function()? onDone, bool? cancelOnError}) {
    return Stream<List<int>>.value(_transparentImage).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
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
  setUpAll(() {
    HttpOverrides.global = _TestHttpOverrides();
  });

  tearDownAll(() {
    HttpOverrides.global = null;
  });

  final mockProvider = {
    'name': 'AgroFresas',
    'location': 'Tecomán, Colima',
    'banner': 'https://via.placeholder.com/600x240',
    'img': 'https://via.placeholder.com/100',
    'rating': 4.8,
    'traded': '1,240',
    'productsCount': 8,
  };

  testWidgets('ProviderProfileScreen displays favorites-style product cards without supplier or location rows', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: ProviderProfileScreen(provider: mockProvider),
      ),
    );

    // Complete loading state (1200ms in screen)
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pumpAndSettle();

    // Check that products tab is rendered
    expect(find.text('Calidad: Primera'), findsOneWidget);
    expect(find.text('Fresas Extra'), findsOneWidget);

    // Check SKU
    expect(find.textContaining('SKU:'), findsWidgets);

    // Check tags & reviews homologated with Home card
    expect(find.text('Frutas'), findsWidgets);
    expect(find.text('Oferta'), findsWidgets);
    expect(find.text('(128 reseñas)'), findsWidgets);

    // Check CALIDAD row is present
    expect(find.text('CALIDAD'), findsWidgets);
    expect(find.text('PRIMERA CALIDAD'), findsWidgets);

    // CRITICAL REQUIREMENT: Verify PROVEEDOR and UBICACIÓN are NOT present in product cards
    expect(find.text('PROVEEDOR'), findsNothing);
    expect(find.text('UBICACIÓN'), findsNothing);

    // Check sales mode switcher [ Detalle | Por Mayor ]
    expect(find.text('Detalle'), findsWidgets);
    expect(find.text('Por Mayor'), findsWidgets);

    // Check action button homologated with Home card
    expect(find.text('Negociar'), findsWidgets);
    expect(find.text('Agregar al carrito'), findsNothing);

    // Tap 'Por Mayor' on the first product card
    await tester.tap(find.text('Por Mayor').first);
    await tester.pumpAndSettle();

    // Verify wholesale price & unit update
    expect(find.text('POR MAYOR'), findsWidgets);

    // Check GridView has 2 columns
    final gridFinders = find.byType(GridView);
    expect(gridFinders, findsWidgets);
    final GridView gridView = tester.widget(gridFinders.first);
    final delegate = gridView.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 2);
  });

  testWidgets('ProviderProfileScreen product cards fit on mobile screens without overflow (375x812 and 360x800)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0; // 360 x 800 dp
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: ProviderProfileScreen(provider: mockProvider),
      ),
    );

    // Complete loading state
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pumpAndSettle();

    expect(find.text('Calidad: Primera'), findsOneWidget);
    expect(find.text('Negociar'), findsWidgets);
    expect(find.text('CALIDAD'), findsWidgets);
    expect(find.text('(128 reseñas)'), findsWidgets);
    expect(find.text('PROVEEDOR'), findsNothing);
    expect(find.text('UBICACIÓN'), findsNothing);

    // Scroll down to bring product cards comfortably below the pinned TabBar
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -350));
    await tester.pumpAndSettle();

    // Toggle wholesale on narrow viewport too
    final firstPorMayor = find.text('Por Mayor').first;
    await tester.tap(firstPorMayor);
    await tester.pumpAndSettle();
    expect(find.text('POR MAYOR'), findsWidgets);

    final exception360 = tester.takeException();
    expect(exception360, isNull);

    // Also test 375x812
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle();

    final exception375 = tester.takeException();
    expect(exception375, isNull);
  });

  testWidgets('ProviderProfileScreen displays sector and average distance to user, and action buttons', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final providerWithSector = {
      'name': 'Huerta Los Arcos',
      'sector': 'Sector San Pedro',
      'distance': 'A 5 km',
      'banner': 'https://via.placeholder.com/600x240',
      'img': 'https://via.placeholder.com/100',
      'rating': 4.8,
      'traded': '1,240 productos negociados',
      'sales': '1,240',
      'productsCount': 15,
      'tags': 'Frutas y Verduras Orgánicas',
    };

    await tester.pumpWidget(
      MaterialApp(
        home: ProviderProfileScreen(provider: providerWithSector),
      ),
    );

    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pumpAndSettle();

    // 1. Verify sector and average distance are shown together in location row
    expect(find.text('Sector San Pedro • A ~5 km prom. de ti'), findsOneWidget);

    // 2. Verify stats row
    expect(find.text('Valoración'), findsOneWidget);
    expect(find.text('Ventas'), findsOneWidget);
    expect(find.text('Productos'), findsNWidgets(2)); // Stat column label + Tab title
    expect(find.text('1,240'), findsOneWidget);

    // 3. Verify action buttons Seguir and Chat are rendered
    expect(find.text('Seguir'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);

    // 4. Verify prestige level badge (solo icono y nivel)
    expect(find.text('Nivel 3'), findsOneWidget);
    expect(find.byIcon(Icons.military_tech_rounded), findsOneWidget);

    final exception = tester.takeException();
    expect(exception, isNull);
  });

  testWidgets('ProviderProfileScreen displays code, member since, specialty badge, modality, and schedule chip', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final providerWithBadges = {
      'name': 'Andherson Diaz Reyes',
      'code': '#PRO-88291',
      'memberSince': 'Miembro desde Enero 2022',
      'sector': 'Sector Chuquisaca, Guanajuato',
      'distance': 'A 5 km',
      'banner': 'https://via.placeholder.com/600x240',
      'img': 'https://via.placeholder.com/100',
      'rating': 4.9,
      'level': 'Nivel 3',
      'specialty': 'Otros',
      'salesType': 'Al Detalle',
      'open': true,
      'closeTime': '18:00',
    };

    await tester.pumpWidget(
      MaterialApp(
        home: ProviderProfileScreen(provider: providerWithBadges),
      ),
    );

    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pumpAndSettle();

    // Verify Provider name
    expect(find.text('Andherson Diaz Reyes'), findsOneWidget);

    // Verify Code & Member since row
    expect(find.text('#PRO-88291'), findsOneWidget);
    expect(find.text('Miembro desde Enero 2022'), findsOneWidget);

    // Verify Category / Specialty badge
    expect(find.text('OTROS'), findsOneWidget);
    expect(find.byIcon(Icons.eco), findsOneWidget);

    // Verify Prestige Level badge
    expect(find.text('Nivel 3'), findsOneWidget);
    expect(find.byIcon(Icons.military_tech_rounded), findsOneWidget);

    // Verify Sales Modality badge
    expect(find.text('Al Detalle'), findsOneWidget);

    // Verify Live schedule chip with 12h format
    expect(find.text('ABIERTO AHORA'), findsOneWidget);
    expect(find.text('• Cierra a las 6:00 PM'), findsOneWidget);

    // Verify Reviews tab displays rating distribution counts
    await tester.tap(find.text('Reseñas'));
    await tester.pumpAndSettle();
    expect(find.text('128 RESEÑAS'), findsOneWidget);
    expect(find.text('108'), findsOneWidget); // 5-star count
    expect(find.text('12'), findsOneWidget);  // 4-star count
    expect(find.text('4'), findsNWidgets(2)); // Star 4 label and 3-star count
    expect(find.text('ESCRIBIR MI RESEÑA'), findsNothing);

    // Verify Información tab displays Políticas del Vendedor
    await tester.tap(find.text('Información'));
    await tester.pumpAndSettle();

    final policiesFinder = find.text('Políticas del Vendedor');
    await tester.scrollUntilVisible(
      policiesFinder,
      300,
      scrollable: find.descendant(
        of: find.byKey(const Key('info_tab_listview')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    expect(policiesFinder, findsOneWidget);
    expect(find.textContaining('Muestra disponible'), findsOneWidget);
    expect(find.text('Gestionar'), findsNothing);

    final exception = tester.takeException();
    expect(exception, isNull);
  });
}

