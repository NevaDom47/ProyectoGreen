/// Helpers puros de dominio para construir payloads de negociación directa
/// hacia `ChatDetailScreen` sin dependencias de UI.
double parseProductPrice(dynamic rawPrice, {double fallback = 0.0}) {
  if (rawPrice == null) return fallback;
  if (rawPrice is num) return rawPrice.toDouble();
  final cleaned = rawPrice
      .toString()
      .replaceAll('RD\$', '')
      .replaceAll('RD', '')
      .replaceAll('\$', '')
      .replaceAll(',', '')
      .trim();
  return double.tryParse(cleaned) ?? fallback;
}

String normalizeProductUnit(dynamic rawUnit, {String fallback = 'unidad'}) {
  if (rawUnit == null) return fallback;
  var unit = rawUnit.toString().trim();
  if (unit.isEmpty) return fallback;
  unit = unit.replaceFirst(RegExp(r'^por\s+', caseSensitive: false), '').trim();
  if (unit.isEmpty) return fallback;
  return unit;
}

List<String> _extractTags(dynamic rawTags) {
  if (rawTags is List) {
    return rawTags
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  if (rawTags is String && rawTags.trim().isNotEmpty) {
    return rawTags
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  return const [];
}

List<String> _extractAvailableUnits(
  Map<String, dynamic> product,
  String normalizedUnit,
) {
  final raw = product['availableUnits'] ?? product['available_units'];
  if (raw is List && raw.isNotEmpty) {
    final parsed = raw
        .map((e) => normalizeProductUnit(e))
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    if (parsed.isNotEmpty) {
      if (!parsed.any((u) => u.toLowerCase() == normalizedUnit.toLowerCase())) {
        parsed.insert(0, normalizedUnit);
      }
      return parsed;
    }
  }
  return [normalizedUnit];
}

int _extractWholesaleMinQty(dynamic wholesaleMin) {
  if (wholesaleMin == null) return 10;
  final match = RegExp(r'\d+').firstMatch(wholesaleMin.toString());
  if (match != null) {
    return int.tryParse(match.group(0)!) ?? 10;
  }
  return 10;
}

Map<String, dynamic> buildNegotiationChatPayload(
  Map<String, dynamic> product, {
  int? quantity,
  String? unit,
  double? unitPrice,
  String? saleType,
  bool? isWholesale,
}) {
  final String supplierName =
      (product['supplier'] ??
              product['provider'] ??
              product['providerName'] ??
              'Proveedor Local')
          .toString()
          .trim();

  final bool resolvedWholesale = isWholesale ??
      (product['isWholesale'] == true) ||
      (saleType?.toLowerCase().contains('mayor') ?? false) ||
      (product['saleType']?.toString().toLowerCase().contains('mayor') ??
          false) ||
      (product['selectedMode']?.toString().toLowerCase() == 'wholesale');

  final String resolvedSaleType =
      resolvedWholesale ? 'Por Mayor' : 'Al Detalle';

  final double fallbackRetailPrice = parseProductPrice(
    product['rawPrice'] ?? product['priceNum'] ?? product['price'],
    fallback: 0.0,
  );
  final double resolvedPrice = unitPrice ??
      (resolvedWholesale
          ? parseProductPrice(
              product['wholesaleRawPrice'] ??
                  product['wholesalePriceNum'] ??
                  product['wholesalePrice'],
              fallback: fallbackRetailPrice,
            )
          : fallbackRetailPrice);

  final double originalPrice = parseProductPrice(
    product['oldPrice'] ?? product['originalPrice'],
    fallback: resolvedPrice,
  );

  final String resolvedUnit = normalizeProductUnit(
    unit ?? product['unit'] ?? product['overlayText'],
    fallback: 'unidad',
  );

  final int resolvedQty = quantity ??
      (resolvedWholesale
          ? _extractWholesaleMinQty(product['wholesaleMin'])
          : (product['quantity'] is num
              ? (product['quantity'] as num).toInt().clamp(1, 9999)
              : 1));

  final String productImage =
      (product['image'] ?? product['img'] ?? '').toString();
  final String providerAvatar =
      (product['providerAvatar'] ??
              product['supplierAvatar'] ??
              product['avatar'] ??
              productImage)
          .toString();

  final String productName =
      (product['name'] ?? product['title'] ?? 'Producto').toString();
  final String category = (product['category'] ?? 'General').toString();
  final String sku = (product['sku'] ?? '').toString();
  final String quality =
      (product['quality'] ?? product['badge'] ?? 'Primera Calidad').toString();
  final List<String> tags = _extractTags(product['tags']);
  final List<String> availableUnits =
      _extractAvailableUnits(product, resolvedUnit);

  return {
    'id': (product['providerId'] ?? product['provider_id'] ?? supplierName)
        .toString(),
    'name': supplierName.isEmpty ? 'Proveedor Local' : supplierName,
    'img': providerAvatar,
    'image': providerAvatar,
    'isNewNegotiation': true,
    'product': {
      'id': (product['id'] ?? product['code'] ?? sku).toString(),
      'sku': sku,
      'name': productName,
      'category': category,
      'quality': quality,
      'price': resolvedPrice,
      'originalPrice': originalPrice > 0 ? originalPrice : resolvedPrice,
      'quantity': resolvedQty > 0 ? resolvedQty : 1,
      'unit': resolvedUnit,
      'availableUnits': availableUnits,
      'image': productImage,
      'isWholesale': resolvedWholesale,
      'saleType': resolvedSaleType,
      'tags': tags,
      'supplier': supplierName.isEmpty ? 'Proveedor Local' : supplierName,
    },
  };
}
