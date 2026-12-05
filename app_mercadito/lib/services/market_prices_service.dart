import 'package:flutter/foundation.dart';
import '../models/market_price_model.dart';
import '../repositories/market_data_repository.dart';
import 'standard_product_catalog_service.dart';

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
