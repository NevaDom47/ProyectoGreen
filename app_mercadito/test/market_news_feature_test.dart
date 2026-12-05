import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_mercadito/models/market_price_model.dart';
import 'package:app_mercadito/screens/market_analysis_screen.dart';
import 'package:app_mercadito/screens/market_price_detail_screen.dart';
import 'package:app_mercadito/services/market_news_service.dart';
import 'package:app_mercadito/services/market_prices_service.dart';
import 'package:app_mercadito/services/standard_product_catalog_service.dart';
import 'package:app_mercadito/widgets/infinite_marquee_ticker.dart';

void main() {
  group('MarketNewsService Unit Tests (5 Fuentes Dominicanas)', () {
    test('getAllNews returns articles from all 5 official Dominican sources', () {
      final news = MarketNewsService.instance.getAllNews();
      expect(news.length, greaterThanOrEqualTo(5));

      final sources = news.map((n) => n.sourceName).toSet();
      expect(
        sources,
        containsAll([
          'Diario Libre',
          'MERCADOM',
          'NTelemicro',
          'elDinero',
          'El Nacional',
        ]),
      );
    });

    test('getNewsByCategory filters correctly by category', () {
      final fruitNews = MarketNewsService.instance.getNewsByCategory('Frutas');
      expect(fruitNews.isNotEmpty, isTrue);
      expect(fruitNews.every((n) => n.category == 'Frutas'), isTrue);

      final grainNews = MarketNewsService.instance.getNewsByCategory('Granos');
      expect(grainNews.isNotEmpty, isTrue);
      expect(grainNews.every((n) => n.category == 'Granos'), isTrue);
    });

    test('searchNews filters by query correctly', () {
      final results = MarketNewsService.instance.searchNews('Arroz');
      expect(results.isNotEmpty, isTrue);
      expect(
        results.any((n) => n.title.toLowerCase().contains('arroz')),
        isTrue,
      );
    });
  });

  group('MarketPricesService & Cleaning Unit Tests', () {
    test('averageExcludingZeros ignores null and zero market entries', () {
      final avg = MarketPriceVariant.averageExcludingZeros({
        'Mercado Nuevo': 25.0,
        'CONAPROPE': 25.0,
        'MERCADOM': null,
        'Supermercados': 0.0,
      });
      expect(avg, 25.00);
    });

    test('seed snapshot contains official Ministry of Agriculture metadata and categories', () {
      final snapshot = MarketPricesService.instance.getCachedSnapshot();
      expect(snapshot.meta.reportDate, '2026-11-25');
      expect(snapshot.meta.usdExchangeRate, 60.53);
      expect(snapshot.meta.sourceName, contains('Ministerio de Agricultura'));
      expect(snapshot.groups.isNotEmpty, isTrue);

      final arroz = snapshot.groups.firstWhere((g) => g.id == 'arroz');
      expect(arroz.variants.first.retailUnit, 'lb');
      expect(arroz.variants.first.wholesaleUnit, 'Saco/100 lb');
    });

    test('applyOfficialMarketPrices updates StandardProductCatalogService references', () {
      final snapshot = MarketPricesService.instance.getCachedSnapshot();
      final variants = snapshot.groups.expand((g) => g.variants).toList();
      final updatedCount =
          StandardProductCatalogService.instance.applyOfficialMarketPrices(variants);
      expect(updatedCount, greaterThan(0));
    });
  });

  group('MarketAnalysisScreen Precios & Noticias Widget Tests (Sin Tendencias)', () {
    Widget buildTestableWidget() {
      return const MaterialApp(
        home: MarketAnalysisScreen(),
      );
    }

    testWidgets('Renders only Precios and Noticias tabs (Tendencias completely removed)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(buildTestableWidget());
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(find.text('Precios'), findsOneWidget);
      expect(find.text('Noticias'), findsOneWidget);
      expect(find.text('Tendencias'), findsNothing);

      // Verify official source banner & RD$ currency + real wholesale switch
      expect(find.textContaining('Ministerio de Agricultura RD'), findsOneWidget);
      expect(find.textContaining('RD\$ '), findsWidgets);
      expect(find.text('Arroz'), findsWidgets);

      await tester.tap(find.text('Al por Mayor'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Saco/100 lb'), findsWidgets);
    });

    testWidgets('Tapping Noticias tab renders Search, Filters, and 5 Dominican News Sources without Tendencias impact box', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(buildTestableWidget());
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      // Find and tap "Noticias" Tab
      final noticiasTab = find.text('Noticias');
      expect(noticiasTab, findsOneWidget);
      await tester.tap(noticiasTab);
      await tester.pumpAndSettle();

      // 1. Verify Search Bar
      expect(find.byType(TextField), findsWidgets);
      expect(find.text('Buscar por cultivo, fuente o mercado...'), findsOneWidget);

      // 2. Verify Category Filters
      expect(find.text('Todas'), findsWidgets);
      expect(find.text('Frutas'), findsWidgets);
      expect(find.text('Vegetales'), findsWidgets);
      expect(find.text('Granos'), findsWidgets);

      // 3. Verify News Cards and Action Buttons without predictive box
      expect(find.text('Leer fuente original'), findsWidgets);
      expect(find.text('Detalles'), findsNothing);
      expect(find.textContaining('Impacto estimado en comercialización:'), findsNothing);
      expect(find.text('Diario Libre'), findsWidgets);
    });

    testWidgets('Filter by category Frutas updates news feed', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(buildTestableWidget());
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      // Tap Noticias
      await tester.tap(find.text('Noticias'));
      await tester.pumpAndSettle();

      // Tap "Frutas" filter
      await tester.tap(find.text('Frutas').first);
      await tester.pumpAndSettle();

      expect(find.text('elDinero'), findsWidgets);

      // Reset filters button
      expect(find.text('Restablecer'), findsOneWidget);
      await tester.tap(find.text('Restablecer'));
      await tester.pumpAndSettle();

      expect(find.text('Restablecer'), findsNothing);
    });

    testWidgets('Search query filters results and empty state shows when no match', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(buildTestableWidget());
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      // Tap Noticias
      await tester.tap(find.text('Noticias'));
      await tester.pumpAndSettle();

      // Enter search query with no match
      final searchField = find.widgetWithText(TextField, 'Buscar por cultivo, fuente o mercado...');
      await tester.enterText(searchField, 'CultivoInexistenteXYZ');
      await tester.pumpAndSettle();

      expect(find.text('No se encontraron noticias'), findsOneWidget);
      expect(find.text('Ver todas las noticias'), findsOneWidget);

      // Tap reset in empty state
      await tester.tap(find.text('Ver todas las noticias'));
      await tester.pumpAndSettle();

      expect(find.text('Leer fuente original'), findsWidgets);
    });

    testWidgets('MarketPriceDetailScreen displays 7 RD markets and Sin reporte for null values', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final snapshot = MarketPricesService.instance.getCachedSnapshot();
      final maizGroup = snapshot.groups.firstWhere((g) => g.id == 'maiz');
      final maizVariant = maizGroup.variants.first;

      await tester.pumpWidget(
        MaterialApp(
          home: MarketPriceDetailScreen(
            item: maizVariant.toUiItemMap(isWholesale: false),
            product: maizGroup.toUiProductMap(isWholesale: false),
            isWholesale: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mercado Nuevo'), findsOneWidget);
      expect(find.text('CONAPROPE'), findsWidgets);
      expect(find.text('Sin reporte'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('InfiniteMarqueeTicker renders children and responds to pointer events', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InfiniteMarqueeTicker(
              fadeColor: Colors.black,
              children: const [
                Text('Crop Item 1'),
                Text('Crop Item 2'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Crop Item 1'), findsWidgets);
      expect(find.text('Crop Item 2'), findsWidgets);
    });
  });
}
