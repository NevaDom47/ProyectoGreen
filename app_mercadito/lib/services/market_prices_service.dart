import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../models/market_price_model.dart';
import '../repositories/market_data_repository.dart';
import 'standard_product_catalog_service.dart';

/// Entrada individual del carrusel de precios diarios del Home.
@immutable
class MarketTickerEntry {
  final String productName;
  final String marketName;
  final double price;
  final String unit;
  final double variationPct;
  final bool isWholesale;
  final Map<String, dynamic> itemMap;
  final Map<String, dynamic> productMap;

  const MarketTickerEntry({
    required this.productName,
    required this.marketName,
    required this.price,
    required this.unit,
    required this.variationPct,
    required this.isWholesale,
    required this.itemMap,
    required this.productMap,
  });

  /// Etiqueta compacta de modalidad de venta para mostrar junto al nombre.
  String get saleModeLabel => isWholesale ? 'Por Mayor' : 'Al Detalle';
}

/// Servicio de dominio para centralizar los precios oficiales del Ministerio de Agricultura RD.
class MarketPricesService {
  MarketPricesService._internal({IMarketDataRepository? repository})
      : _repository = repository ?? PostgrestMarketDataRepository() {
    snapshotNotifier.value = _repository.getSeedPrices();
  }

  static final MarketPricesService instance = MarketPricesService._internal();

  IMarketDataRepository _repository;
  final ValueNotifier<MarketPriceSnapshot> snapshotNotifier = ValueNotifier(
    const SeedMarketDataRepository().getSeedPrices(),
  );

  void configureRepository(IMarketDataRepository repository) {
    _repository = repository;
    snapshotNotifier.value = repository.getSeedPrices();
  }

  MarketPriceSnapshot getCachedSnapshot() => snapshotNotifier.value;

  /// Construye la lista mezclada aleatoriamente con los precios vigentes del día
  /// por cada mercado y canal (Al Detalle / Por Mayor) registrado en Análisis de Mercado.
  List<MarketTickerEntry> buildRandomDailyTickerEntries({
    MarketPriceSnapshot? snapshot,
    math.Random? random,
  }) {
    final source = snapshot ?? getCachedSnapshot();
    final entries = <MarketTickerEntry>[];

    void appendChannelEntries({
      required MarketPriceGroup group,
      required MarketPriceVariant variant,
      required bool isWholesale,
    }) {
      final marketPrices = isWholesale
          ? variant.wholesaleMarketPrices
          : variant.retailMarketPrices;
      if (marketPrices.isEmpty) return;

      final itemMap = variant.toUiItemMap(isWholesale: isWholesale);
      final productMap = group.toUiProductMap(isWholesale: isWholesale);
      final unit = isWholesale ? variant.wholesaleUnit : variant.retailUnit;
      final variationPct = isWholesale
          ? variant.wholesaleVariationPct
          : variant.retailVariationPct;

      marketPrices.forEach((market, price) {
        if (price != null && price > 0) {
          entries.add(
            MarketTickerEntry(
              productName: variant.name,
              marketName: market,
              price: price,
              unit: unit,
              variationPct: variationPct,
              isWholesale: isWholesale,
              itemMap: itemMap,
              productMap: productMap,
            ),
          );
        }
      });
    }

    for (final group in source.groups) {
      for (final variant in group.variants) {
        appendChannelEntries(
          group: group,
          variant: variant,
          isWholesale: false,
        );
        appendChannelEntries(
          group: group,
          variant: variant,
          isWholesale: true,
        );
      }
    }

    entries.shuffle(random ?? math.Random());
    return entries;
  }

  Future<MarketPriceSnapshot> refreshPrices({bool syncStandardCatalog = true}) async {
    final latest = await _repository.fetchLatestPrices();
    snapshotNotifier.value = latest;

    if (syncStandardCatalog && latest.groups.isNotEmpty) {
      final variants = latest.groups.expand((g) => g.variants).toList();
      StandardProductCatalogService.instance.applyOfficialMarketPrices(variants);
    }

    return latest;
  }

  Future<List<MarketPriceHistoryPoint>> fetchHistory({
    required String productCode,
    required bool isWholesale,
  }) {
    return _repository.fetchPriceHistory(
      productCode: productCode,
      isWholesale: isWholesale,
    );
  }
}
