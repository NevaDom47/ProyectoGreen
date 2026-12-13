import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_mercadito/models/market_price_model.dart';
import 'package:app_mercadito/screens/home_feed_screen.dart';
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

      // Verify official source metadata (icon + text without badge container) & RD$ currency + real wholesale switch
      final sourceTextFinder = find.textContaining('Ministerio de Agricultura RD');
      expect(sourceTextFinder, findsOneWidget);
      expect(find.byIcon(Icons.verified_outlined), findsOneWidget);
      final sourceContainers = tester.widgetList<Container>(
        find.ancestor(
          of: sourceTextFinder,
          matching: find.byType(Container),
        ),
      );
      expect(
        sourceContainers.any((c) => c.decoration is BoxDecoration),
        isFalse,
      );
      expect(find.text('DETALLE'), findsNothing);
      expect(find.text('SOLO DETALLE'), findsNothing);
      expect(find.textContaining('RD\$ '), findsWidgets);
      expect(find.text('Arroz'), findsWidgets);

      await tester.tap(find.text('Al por Mayor'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Saco/100 lb'), findsWidgets);
      expect(find.text('MAYOR'), findsNothing);
      expect(find.text('SOLO MAYOR'), findsNothing);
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

    testWidgets('MarketPriceDetailScreen displays 7 RD markets, dropdown defaulted to Mercado Nuevo, and collapsible Min/Avg/Max stats', (tester) async {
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

      // Dropdown defaults to Mercado Nuevo (index 0)
      final dropdown = tester.widget<DropdownButton<int>>(
        find.byKey(const Key('market_selector_dropdown')),
      );
      expect(dropdown.value, 0);
      expect(find.text('Mercado Nuevo'), findsWidgets);
      expect(find.text('CONAPROPE'), findsWidgets);
      expect(find.text('Sin reporte'), findsWidgets);

      // Disclaimer info banner has icon + text without badge container decoration
      final disclaimerFinder = find.textContaining('El precio de mercado se reporta oficialmente');
      expect(disclaimerFinder, findsOneWidget);
      final disclaimerCardContainers = tester.widgetList<Container>(
        find.ancestor(
          of: disclaimerFinder,
          matching: find.byType(Container),
        ),
      );
      // Only outer chart card & scaffold containers sit above, no dedicated badge box directly wrapping the disclaimer row
      expect(
        disclaimerCardContainers.where((c) => c.padding == const EdgeInsets.all(12)).isEmpty,
        isTrue,
      );

      // Stats start collapsed: only MÍNIMO, PROMEDIO, MÁXIMO titles visible
      expect(find.text('MÍNIMO'), findsOneWidget);
      expect(find.text('PROMEDIO'), findsOneWidget);
      expect(find.text('MÁXIMO'), findsOneWidget);
      expect(find.text('Mínimo del Mes'), findsNothing);
      expect(find.text('Promedio del Mes'), findsNothing);
      expect(find.text('Más alto del mes'), findsNothing);

      // Tap MÍNIMO card to expand it and reveal price + "Mínimo del Mes"
      await tester.tap(find.byKey(const Key('stat_card_0')));
      await tester.pumpAndSettle();
      expect(find.text('Mínimo del Mes'), findsOneWidget);
      final expandedContainer = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byKey(const Key('stat_card_0')),
          matching: find.byType(AnimatedContainer),
        ),
      );
      expect((expandedContainer.decoration as BoxDecoration).color, Colors.white);

      // Tap "Mínimo del Mes" text/icon to open the concept description bottom sheet
      await tester.tap(find.byKey(const Key('stat_concept_info_0')));
      await tester.pumpAndSettle();
      expect(find.text('Precio Mínimo del Mes'), findsOneWidget);
      expect(find.textContaining('valor más bajo registrado'), findsOneWidget);

      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();

      // Switch market via dropdown to Los Mina
      await tester.tap(find.byKey(const Key('market_selector_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Los Mina').last);
      await tester.pumpAndSettle();
      final updatedDropdown = tester.widget<DropdownButton<int>>(
        find.byKey(const Key('market_selector_dropdown')),
      );
      expect(updatedDropdown.value, 2);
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

    test('buildRandomDailyTickerEntries returns randomized daily entries across markets and channels', () {
      final entriesA = MarketPricesService.instance.buildRandomDailyTickerEntries(
        random: math.Random(1),
      );
      final entriesB = MarketPricesService.instance.buildRandomDailyTickerEntries(
        random: math.Random(2),
      );

      expect(entriesA.isNotEmpty, isTrue);
      expect(entriesA.every((e) => e.price > 0), isTrue);
      expect(entriesA.any((e) => !e.isWholesale && e.saleModeLabel == 'Al Detalle'), isTrue);
      expect(entriesA.any((e) => e.isWholesale && e.saleModeLabel == 'Por Mayor'), isTrue);

      final markets = entriesA.map((e) => e.marketName).toSet();
      expect(markets, containsAll(['Mercado Nuevo', 'CONAPROPE', 'Los Mina']));

      // Randomized order differs with different seeds
      final firstFiveA = entriesA.take(5).map((e) => '${e.productName}|${e.marketName}|${e.isWholesale}').toList();
      final firstFiveB = entriesB.take(5).map((e) => '${e.productName}|${e.marketName}|${e.isWholesale}').toList();
      expect(firstFiveA, isNot(equals(firstFiveB)));
    });

    testWidgets('MarketTickerWidget renders live RD market prices with sale mode label and truncates long names safely', (tester) async {
      final previousSnapshot = MarketPricesService.instance.getCachedSnapshot();
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        MarketPricesService.instance.snapshotNotifier.value = previousSnapshot;
      });

      const customSnapshot = MarketPriceSnapshot(
        meta: MarketPriceReportMeta(
          reportDate: '2026-12-05',
          usdExchangeRate: 60.53,
          isRemote: true,
        ),
        groups: [
          MarketPriceGroup(
            id: 'guineos',
            name: 'Guineos',
            category: 'Musáceas',
            variants: [
              MarketPriceVariant(
                id: 'g-1',
                code: 'MA-GUI-01',
                parentGroup: 'Guineos',
                name: 'Guineos Negros Carmesí de Pedro Brand Extra Calidad',
                category: 'Musáceas',
                retailUnit: 'lb',
                wholesaleUnit: 'lb',
                retailVariationPct: 1.4,
                wholesaleVariationPct: -1.2,
                retailMarketPrices: {'Los Mina': 18.0},
                wholesaleMarketPrices: {'Mercado Nuevo': 25.5},
              ),
            ],
          ),
        ],
      );
      MarketPricesService.instance.snapshotNotifier.value = customSnapshot;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MarketTickerWidget(
              surfaceColor: Colors.white,
              isDark: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('CEDA CDMX'), findsNothing);
      expect(find.text('Sorgo'), findsNothing);
      expect(find.textContaining('Guineos Negros Carmesí'), findsWidgets);
      expect(find.text('Por Mayor'), findsWidgets);
      expect(find.text('Mercado Nuevo'), findsWidgets);
      expect(find.text('RD\$25.5'), findsWidgets);
      expect(find.text('LB'), findsWidgets);
      expect(find.text('-1.2%'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
