import 'package:flutter/foundation.dart';

/// Metadatos del boletín oficial de precios del Ministerio de Agricultura RD.
@immutable
class MarketPriceReportMeta {
  final String reportDate; // YYYY-MM-DD
  final double usdExchangeRate;
  final String sourceName;
  final bool isRemote;

  const MarketPriceReportMeta({
    required this.reportDate,
    required this.usdExchangeRate,
    this.sourceName = 'Ministerio de Agricultura RD',
    this.isRemote = false,
  });

  MarketPriceReportMeta copyWith({
    String? reportDate,
    double? usdExchangeRate,
    String? sourceName,
    bool? isRemote,
  }) {
    return MarketPriceReportMeta(
      reportDate: reportDate ?? this.reportDate,
      usdExchangeRate: usdExchangeRate ?? this.usdExchangeRate,
      sourceName: sourceName ?? this.sourceName,
      isRemote: isRemote ?? this.isRemote,
    );
  }
}

/// Variante individual de un producto oficial con sus precios reales por plaza.
@immutable
class MarketPriceVariant {
  final String id;
  final String code;
  final String parentGroup;
  final String name;
  final String category;
  final String retailUnit;
  final String wholesaleUnit;
  final double? retailAvgPrice;
  final double? wholesaleAvgPrice;
  final double retailVariationPct;
  final double wholesaleVariationPct;
  final Map<String, double?> retailMarketPrices;
  final Map<String, double?> wholesaleMarketPrices;

  const MarketPriceVariant({
    required this.id,
    required this.code,
    required this.parentGroup,
    required this.name,
    required this.category,
    required this.retailUnit,
    required this.wholesaleUnit,
    this.retailAvgPrice,
    this.wholesaleAvgPrice,
    this.retailVariationPct = 0.0,
    this.wholesaleVariationPct = 0.0,
    this.retailMarketPrices = const {},
    this.wholesaleMarketPrices = const {},
  });

  /// Calcula el promedio real excluyendo valores nulos o cero (sin reporte).
  static double? averageExcludingZeros(Map<String, double?> prices) {
    final valid = prices.values.whereType<double>().where((v) => v > 0).toList();
    if (valid.isEmpty) return null;
    final sum = valid.fold<double>(0.0, (acc, v) => acc + v);
    return double.parse((sum / valid.length).toStringAsFixed(2));
  }

  double? get effectiveRetailAvg =>
      retailAvgPrice ?? averageExcludingZeros(retailMarketPrices);

  double? get effectiveWholesaleAvg =>
      wholesaleAvgPrice ?? averageExcludingZeros(wholesaleMarketPrices);

  bool get hasRetail => effectiveRetailAvg != null && effectiveRetailAvg! > 0;
  bool get hasWholesale =>
      effectiveWholesaleAvg != null && effectiveWholesaleAvg! > 0;

  String get salesMode {
    if (hasRetail && hasWholesale) return 'both';
    if (hasRetail) return 'retail_only';
    if (hasWholesale) return 'wholesale_only';
    return 'both';
  }

  double? displayAvgPrice({required bool isWholesale}) {
    if (isWholesale) {
      return hasWholesale ? effectiveWholesaleAvg : effectiveRetailAvg;
    }
    return hasRetail ? effectiveRetailAvg : effectiveWholesaleAvg;
  }

  String displayUnit({required bool isWholesale}) {
    if (isWholesale) {
      return hasWholesale ? wholesaleUnit : retailUnit;
    }
    return hasRetail ? retailUnit : wholesaleUnit;
  }

  double displayVariationPct({required bool isWholesale}) {
    return isWholesale ? wholesaleVariationPct : retailVariationPct;
  }

  Map<String, dynamic> toUiItemMap({required bool isWholesale}) {
    final price = displayAvgPrice(isWholesale: isWholesale) ?? 0.0;
    final unit = displayUnit(isWholesale: isWholesale);
    return {
      'id': id,
      'name': name,
      'sku': code,
      'code': code,
      'price': price.toStringAsFixed(2),
      'unit': unit,
      'retailUnit': retailUnit,
      'wholesaleUnit': wholesaleUnit,
      'trend': displayVariationPct(isWholesale: isWholesale),
      'salesMode': salesMode,
      'currency': 'RD\$',
      'retailMarketPrices': retailMarketPrices,
      'wholesaleMarketPrices': wholesaleMarketPrices,
      'retailAvgPrice': effectiveRetailAvg,
      'wholesaleAvgPrice': effectiveWholesaleAvg,
    };
  }

  MarketPriceVariant copyWith({
    String? id,
    String? code,
    String? parentGroup,
    String? name,
    String? category,
    String? retailUnit,
    String? wholesaleUnit,
    double? retailAvgPrice,
    double? wholesaleAvgPrice,
    double? retailVariationPct,
    double? wholesaleVariationPct,
    Map<String, double?>? retailMarketPrices,
    Map<String, double?>? wholesaleMarketPrices,
  }) {
    return MarketPriceVariant(
      id: id ?? this.id,
      code: code ?? this.code,
      parentGroup: parentGroup ?? this.parentGroup,
      name: name ?? this.name,
      category: category ?? this.category,
      retailUnit: retailUnit ?? this.retailUnit,
      wholesaleUnit: wholesaleUnit ?? this.wholesaleUnit,
      retailAvgPrice: retailAvgPrice ?? this.retailAvgPrice,
      wholesaleAvgPrice: wholesaleAvgPrice ?? this.wholesaleAvgPrice,
      retailVariationPct: retailVariationPct ?? this.retailVariationPct,
      wholesaleVariationPct:
          wholesaleVariationPct ?? this.wholesaleVariationPct,
      retailMarketPrices: retailMarketPrices ?? this.retailMarketPrices,
      wholesaleMarketPrices:
          wholesaleMarketPrices ?? this.wholesaleMarketPrices,
    );
  }
}

/// Grupo acordeón de Análisis de Mercado (ej. Arroz -> Súper Selecto, Selecto, Superior).
@immutable
class MarketPriceGroup {
  final String id;
  final String name;
  final String category;
  final String? imageUrl;
  final String iconKey;
  final List<MarketPriceVariant> variants;

  const MarketPriceGroup({
    required this.id,
    required this.name,
    required this.category,
    this.imageUrl,
    this.iconKey = 'eco',
    required this.variants,
  });

  double? averageForChannel({required bool isWholesale}) {
    final matching = variants
        .where((v) => isWholesale ? v.hasWholesale : v.hasRetail)
        .toList();
    final source = matching.isNotEmpty ? matching : variants;
    final prices = source
        .map((v) => v.displayAvgPrice(isWholesale: isWholesale))
        .whereType<double>()
        .where((p) => p > 0)
        .toList();
    if (prices.isEmpty) return null;
    final sum = prices.fold<double>(0.0, (a, b) => a + b);
    return double.parse((sum / prices.length).toStringAsFixed(2));
  }

  String primaryUnit({required bool isWholesale}) {
    for (final v in variants) {
      if (isWholesale && v.hasWholesale) return v.wholesaleUnit;
      if (!isWholesale && v.hasRetail) return v.retailUnit;
    }
    return variants.isNotEmpty
        ? variants.first.displayUnit(isWholesale: isWholesale)
        : 'lb';
  }

  Map<String, dynamic> toUiProductMap({required bool isWholesale}) {
    final avg = averageForChannel(isWholesale: isWholesale) ?? 0.0;
    return {
      'id': id,
      'name': name,
      'avgPrice': avg.toStringAsFixed(2),
      'unit': primaryUnit(isWholesale: isWholesale),
      'category': category,
      'imageUrl': imageUrl,
      'iconKey': iconKey,
      'currency': 'RD\$',
      'items': variants
          .map((v) => v.toUiItemMap(isWholesale: isWholesale))
          .toList(),
    };
  }
}

@immutable
class MarketPriceSnapshot {
  final MarketPriceReportMeta meta;
  final List<MarketPriceGroup> groups;

  const MarketPriceSnapshot({
    required this.meta,
    required this.groups,
  });
}

@immutable
class MarketPriceHistoryPoint {
  final String reportDate;
  final double avgPriceRd;
  final Map<String, double?> marketsPrices;

  const MarketPriceHistoryPoint({
    required this.reportDate,
    required this.avgPriceRd,
    this.marketsPrices = const {},
  });

  factory MarketPriceHistoryPoint.fromJson(Map<String, dynamic> json) {
    final rawMarkets = json['markets_json'] as Map<String, dynamic>? ?? {};
    final parsedMarkets = <String, double?>{};
    rawMarkets.forEach((key, val) {
      final numVal = (val as num?)?.toDouble();
      parsedMarkets[key] = (numVal != null && numVal > 0) ? numVal : null;
    });

    return MarketPriceHistoryPoint(
      reportDate: json['report_date']?.toString() ?? '',
      avgPriceRd: (json['avg_price_rd'] as num?)?.toDouble() ?? 0.0,
      marketsPrices: parsedMarkets,
    );
  }
}
