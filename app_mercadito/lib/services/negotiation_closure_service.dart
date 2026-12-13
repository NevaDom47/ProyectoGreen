import 'package:flutter/foundation.dart';

import '../data/global_state.dart';
import 'reviews_service.dart';
import 'standard_product_catalog_service.dart';

/// Ítem individual incluido dentro de una negociación cerrada.
class NegotiationItemData {
  final String productId;
  final String name;
  final String category;
  final String sku;
  final String quality;
  final String unit;
  final int quantity;
  final double unitPrice;
  final double originalPrice;
  final String imageUrl;

  const NegotiationItemData({
    required this.productId,
    required this.name,
    required this.category,
    required this.sku,
    required this.quality,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
    required this.originalPrice,
    required this.imageUrl,
  });

  double get lineSubtotal => unitPrice * quantity;

  String get shortQualityCode {
    final upper = quality.toUpperCase();
    if (upper.contains('SEGUNDA') || upper.contains('2DA')) return '2DA';
    if (upper.contains('TERCERA') || upper.contains('3RA')) return '3RA';
    return '1RA';
  }

  Map<String, dynamic> toPdfItem() {
    final cleanCategory = category.trim().isNotEmpty ? category.trim() : 'Producto';
    return {
      'product': '$cleanCategory - ${name.toUpperCase()}',
      'quality': shortQualityCode,
      'volume': '$quantity ${unit.toUpperCase()}',
      'price': '\$${unitPrice.toStringAsFixed(2)}',
      'total': '\$${lineSubtotal.toStringAsFixed(2)}',
    };
  }
}

/// Registro inmutable de una negociación finalizada por el comprador.
class FinalizedNegotiationRecord {
  final String negotiationNumber;
  final String chatKey;
  final String productId;
  final String productName;
  final String category;
  final String sku;
  final String quality;
  final String unit;
  final int quantity;
  final double unitPrice;
  final double originalPrice;
  final double subtotal;
  final double discountAmount;
  final double finalTotal;
  final String? couponCode;
  final String? couponDescription;
  final List<NegotiationItemData> items;
  final String buyerId;
  final String buyerName;
  final String buyerProvince;
  final String providerId;
  final String providerName;
  final String providerPhone;
  final String providerProvince;
  final String providerAddress;
  final String paymentMethod;
  final String imageUrl;
  final DateTime finalizedAt;
  final bool hasBuyerReview;
  final DateTime? buyerReviewSubmittedAt;
  final bool isProviderReplyCompleted;
  final DateTime? completedAt;
  final List<Map<String, dynamic>> suggestedProducts;
  final Map<String, dynamic> pdfPayload;

  const FinalizedNegotiationRecord({
    required this.negotiationNumber,
    required this.chatKey,
    required this.productId,
    required this.productName,
    required this.category,
    required this.sku,
    required this.quality,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
    required this.originalPrice,
    required this.subtotal,
    required this.discountAmount,
    required this.finalTotal,
    this.couponCode,
    this.couponDescription,
    required this.items,
    required this.buyerId,
    required this.buyerName,
    required this.buyerProvince,
    required this.providerId,
    required this.providerName,
    required this.providerPhone,
    required this.providerProvince,
    required this.providerAddress,
    required this.paymentMethod,
    required this.imageUrl,
    required this.finalizedAt,
    this.hasBuyerReview = false,
    this.buyerReviewSubmittedAt,
    this.isProviderReplyCompleted = false,
    this.completedAt,
    required this.suggestedProducts,
    required this.pdfPayload,
  });

  /// Toda negociación finalizada cuenta inmediatamente como realizada para el proveedor.
  bool get isRealized => true;

  /// Cuenta como negociación completada para el proveedor cuando el comprador coloca la reseña.
  bool get isCompletedForProvider => hasBuyerReview;

  FinalizedNegotiationRecord copyWith({
    bool? hasBuyerReview,
    DateTime? buyerReviewSubmittedAt,
    bool? isProviderReplyCompleted,
    DateTime? completedAt,
  }) {
    return FinalizedNegotiationRecord(
      negotiationNumber: negotiationNumber,
      chatKey: chatKey,
      productId: productId,
      productName: productName,
      category: category,
      sku: sku,
      quality: quality,
      unit: unit,
      quantity: quantity,
      unitPrice: unitPrice,
      originalPrice: originalPrice,
      subtotal: subtotal,
      discountAmount: discountAmount,
      finalTotal: finalTotal,
      couponCode: couponCode,
      couponDescription: couponDescription,
      items: items,
      buyerId: buyerId,
      buyerName: buyerName,
      buyerProvince: buyerProvince,
      providerId: providerId,
      providerName: providerName,
      providerPhone: providerPhone,
      providerProvince: providerProvince,
      providerAddress: providerAddress,
      paymentMethod: paymentMethod,
      imageUrl: imageUrl,
      finalizedAt: finalizedAt,
      hasBuyerReview: hasBuyerReview ?? this.hasBuyerReview,
      buyerReviewSubmittedAt:
          buyerReviewSubmittedAt ?? this.buyerReviewSubmittedAt,
      isProviderReplyCompleted:
          isProviderReplyCompleted ?? this.isProviderReplyCompleted,
      completedAt: completedAt ?? this.completedAt,
      suggestedProducts: suggestedProducts,
      pdfPayload: pdfPayload,
    );
  }
}

/// Servicio centralizado en Dart puro para el cierre de negociaciones,
/// generación de número de negociación por producto, emisión de datos PDF,
/// sugerencias de productos y conteo realizado/completado del proveedor.
class NegotiationClosureService {
  NegotiationClosureService._();
  static final NegotiationClosureService instance = NegotiationClosureService._();

  final ValueNotifier<List<FinalizedNegotiationRecord>> recordsNotifier =
      ValueNotifier<List<FinalizedNegotiationRecord>>(<FinalizedNegotiationRecord>[]);

  int _sequenceCounter = 0;

  static const Set<String> _stopWords = {
    'de',
    'del',
    'la',
    'el',
    'los',
    'las',
    'con',
    'sin',
    'por',
    'para',
    'en',
    'y',
    'saco',
    'sacos',
    'caja',
    'cajas',
    'bolsa',
    'bolsas',
    'paquete',
    'paquetes',
    'cesta',
    'cestas',
    'fresco',
    'frescos',
    'fresca',
    'frescas',
    'organico',
    'organicos',
    'organica',
    'organicas',
    'primera',
    'segunda',
    'tercera',
    'calidad',
    'kg',
    'lb',
    'lbs',
    'gr',
    'ml',
    'lt',
    'unidad',
    'unidades',
  };

  static String _stripAccents(String input) {
    const replacements = {
      'á': 'a',
      'à': 'a',
      'ä': 'a',
      'â': 'a',
      'é': 'e',
      'è': 'e',
      'ë': 'e',
      'ê': 'e',
      'í': 'i',
      'ì': 'i',
      'ï': 'i',
      'î': 'i',
      'ó': 'o',
      'ò': 'o',
      'ö': 'o',
      'ô': 'o',
      'ú': 'u',
      'ù': 'u',
      'ü': 'u',
      'û': 'u',
      'ñ': 'n',
      'Á': 'A',
      'À': 'A',
      'Ä': 'A',
      'Â': 'A',
      'É': 'E',
      'È': 'E',
      'Ë': 'E',
      'Ê': 'E',
      'Í': 'I',
      'Ì': 'I',
      'Ï': 'I',
      'Î': 'I',
      'Ó': 'O',
      'Ò': 'O',
      'Ö': 'O',
      'Ô': 'O',
      'Ú': 'U',
      'Ù': 'U',
      'Ü': 'U',
      'Û': 'U',
      'Ñ': 'N',
    };
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      buffer.write(replacements[ch] ?? ch);
    }
    return buffer.toString();
  }

  /// Extrae un código legible a partir de un nombre de producto.
  static String extractProductToken(String productName, {String? sku}) {
    final clean = _stripAccents(productName).toLowerCase();
    final rawWords = clean
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.isNotEmpty)
        .toList();

    final meaningful = rawWords
        .where((w) => !_stopWords.contains(w) && !RegExp(r'^\d+$').hasMatch(w))
        .toList();

    final sourceWords = meaningful.isNotEmpty
        ? meaningful
        : rawWords.where((w) => !RegExp(r'^\d+$').hasMatch(w)).toList();

    if (sourceWords.isNotEmpty) {
      final first = sourceWords.first;
      return first.substring(0, first.length >= 3 ? 3 : first.length).toUpperCase();
    }

    final skuClean = _stripAccents(sku ?? '')
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        .toUpperCase();
    if (skuClean.isNotEmpty) {
      return skuClean.substring(0, skuClean.length >= 4 ? 4 : skuClean.length);
    }
    return 'PRD';
  }

  /// Construye el segmento de productos para el número de negociación.
  static String buildProductCodeSegment(List<NegotiationItemData> items) {
    if (items.isEmpty) return 'PRD';

    if (items.length == 1) {
      final item = items.first;
      final clean = _stripAccents(item.name).toLowerCase();
      final words = clean
          .replaceAll(RegExp(r'\([^)]*\)'), ' ')
          .split(RegExp(r'[^a-z0-9]+'))
          .where((w) =>
              w.isNotEmpty &&
              !_stopWords.contains(w) &&
              !RegExp(r'^\d+$').hasMatch(w))
          .toList();
      if (words.length >= 2) {
        final c1 = words[0].substring(0, words[0].length >= 3 ? 3 : words[0].length);
        final c2 = words[1].substring(0, words[1].length >= 3 ? 3 : words[1].length);
        return '$c1$c2'.toUpperCase();
      }
      return extractProductToken(item.name, sku: item.sku);
    }

    final codes = <String>[];
    for (final item in items) {
      final code = extractProductToken(item.name, sku: item.sku);
      if (!codes.contains(code)) {
        codes.add(code);
      }
      if (codes.length == 3) break;
    }
    return codes.isEmpty ? 'PRD' : codes.join('-');
  }

  /// Genera un número de negociación único basado en los productos negociados.
  String generateNegotiationNumber(List<NegotiationItemData> items) {
    _sequenceCounter += 1;
    final productCode = buildProductCodeSegment(items);
    final seq = _sequenceCounter.toString().padLeft(5, '0');
    return '#NEG-$productCode-$seq';
  }

  static String _normalizeKey(String raw) => raw.trim().toLowerCase();

  /// Sugiere hasta un máximo de 3 productos distintos al negociado para el comprador.
  List<Map<String, dynamic>> buildSuggestedProducts({
    required List<String> excludedProductNames,
    String? preferredCategory,
    int maxSuggestions = 3,
  }) {
    final limit = maxSuggestions.clamp(0, 3);
    if (limit == 0) return const [];

    final excludedKeys = excludedProductNames.map(_normalizeKey).toSet();
    final seenNames = <String>{};
    final sameCategory = <Map<String, dynamic>>[];
    final others = <Map<String, dynamic>>[];
    final prefCatLower = (preferredCategory ?? '').trim().toLowerCase();

    void collectCandidate(Map<String, dynamic> raw) {
      final name = (raw['name'] ?? raw['title'] ?? '').toString().trim();
      if (name.isEmpty) return;
      final key = _normalizeKey(name);
      if (excludedKeys.contains(key) || seenNames.contains(key)) return;
      seenNames.add(key);

      final category = (raw['category'] ?? 'General').toString().trim();
      final image = (raw['img'] ?? raw['image'] ?? raw['sampleImage'] ?? '')
          .toString()
          .trim();
      final price = (raw['price'] ?? '\$20.00').toString();
      final unit = (raw['unit'] ?? 'por KG').toString();
      final supplier =
          (raw['supplier'] ?? raw['provider'] ?? 'Finca La Esperanza')
              .toString();

      final normalized = <String, dynamic>{
        'id': (raw['id'] ?? raw['sku'] ?? 'sug_${seenNames.length}').toString(),
        'sku': (raw['sku'] ?? '').toString(),
        'name': name,
        'title': name,
        'category': category,
        'price': price,
        'originalPrice': raw['oldPrice'] ?? raw['originalPrice'] ?? price,
        'wholesalePrice': raw['wholesalePrice'] ?? price,
        'unit': unit,
        'quality': raw['badge'] ?? raw['quality'] ?? 'Primera Calidad',
        'supplier': supplier,
        'provider': supplier,
        'location': (raw['location'] ?? 'Santo Domingo, RD').toString(),
        'rating': (raw['rating'] ?? '4.8').toString(),
        'reviews': (raw['reviews'] ?? '120').toString(),
        'tags': raw['tags'] is List ? List<String>.from(raw['tags']) : [category],
        'salesMode': (raw['salesMode'] ?? 'both').toString(),
        'image': image,
        'img': image,
        'description': (raw['description'] ??
                'Producto fresco disponible para negociación directa en El Mercadito.')
            .toString(),
      };

      if (prefCatLower.isNotEmpty &&
          category.toLowerCase().contains(prefCatLower)) {
        sameCategory.add(normalized);
      } else {
        others.add(normalized);
      }
    }

    for (final offer in globalFlashOffers.value) {
      collectCandidate(offer);
    }
    for (final fav in globalFavorites.value) {
      collectCandidate(fav);
    }
    for (final catalogItem in StandardProductCatalogService.instance.allProducts) {
      collectCandidate({
        'id': catalogItem.id,
        'sku': '${catalogItem.skuPrefix}-01',
        'name': catalogItem.name,
        'category': catalogItem.category,
        'price': '\$${catalogItem.referenceRetailPrice.toStringAsFixed(2)}',
        'wholesalePrice':
            '\$${catalogItem.referenceWholesalePrice.toStringAsFixed(2)}',
        'unit': 'por ${catalogItem.defaultUnit}',
        'quality': 'Primera Calidad',
        'supplier': 'Productores Aliados RD',
        'image': catalogItem.sampleImage ?? 'assets/images/PapaGemini.png',
        'description': catalogItem.description,
      });
    }

    return [...sameCategory, ...others].take(limit).toList();
  }

  static String _formatDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    return '$day/$month/${dt.year}';
  }

  static String _formatLongDate(DateTime dt) {
    const months = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    return '${dt.day} de ${months[dt.month - 1]}, ${dt.year}';
  }

  static String _formatTime(DateTime dt) {
    int hour = dt.hour;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';
    if (hour > 12) hour -= 12;
    if (hour == 0) hour = 12;
    return '$hour:$minute $period';
  }

  /// Ejecuta el cierre de una negociación por parte del comprador:
  /// - Genera el número de negociación basado en los productos
  /// - Prepara los datos del comprobante PDF
  /// - Registra la negociación como realizada para el proveedor (y completada al recibir reseña)
  /// - La agrega al apartado de Mis Reseñas del comprador y al historial global
  /// - Construye hasta 3 sugerencias de productos para el comprador
  FinalizedNegotiationRecord finalizeNegotiationByBuyer({
    required String chatKey,
    required List<NegotiationItemData> items,
    required String buyerId,
    required String buyerName,
    String buyerProvince = 'Santo Domingo, RD',
    required String providerId,
    required String providerName,
    String providerPhone = '809-555-0199',
    String providerProvince = 'La Vega, RD',
    String providerAddress = 'Mercado Agrícola Central',
    String paymentMethod = 'Acordado en El Mercadito',
    double discountAmount = 0.0,
    String? couponCode,
    String? couponDescription,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final safeItems = items.isNotEmpty
        ? items
        : const [
            NegotiationItemData(
              productId: 'prod_default',
              name: 'Producto Agrícola',
              category: 'General',
              sku: 'PRD-001',
              quality: 'Primera Calidad',
              unit: 'unidad',
              quantity: 1,
              unitPrice: 0.0,
              originalPrice: 0.0,
              imageUrl: '',
            ),
          ];

    final primary = safeItems.first;
    final negotiationNumber = generateNegotiationNumber(safeItems);
    final cleanNumber = negotiationNumber.replaceFirst('#', '');

    final double subtotal = safeItems.fold<double>(
      0.0,
      (sum, item) => sum + item.lineSubtotal,
    );
    final double safeDiscount = discountAmount.clamp(0.0, subtotal);
    final double finalTotal = (subtotal - safeDiscount).clamp(0.0, double.infinity);

    final double originalSubtotal = safeItems.fold<double>(
      0.0,
      (sum, item) => sum + (item.originalPrice * item.quantity),
    );
    final double savings = (originalSubtotal - finalTotal).clamp(0.0, double.infinity);

    final dateStr = _formatDate(now);
    final longDateStr = _formatLongDate(now);
    final timeStr = _formatTime(now);

    final String notes = couponCode != null && couponCode.isNotEmpty
        ? 'Cupón aplicado: $couponCode (${couponDescription ?? "Descuento aplicado"}). Negociación cerrada directamente en El Mercadito.'
        : 'Negociación cerrada directamente entre comprador y proveedor en El Mercadito.';

    final pdfPayload = <String, dynamic>{
      'invoice_id': negotiationNumber,
      'negotiation_number': negotiationNumber,
      'date': dateStr,
      'time': timeStr,
      'datetime_label': '$longDateStr - $timeStr',
      'total': '\$${finalTotal.toStringAsFixed(2)}',
      'subtotal': '\$${subtotal.toStringAsFixed(2)}',
      'discount': '\$${safeDiscount.toStringAsFixed(2)}',
      'total_neto': '\$${finalTotal.toStringAsFixed(2)}',
      'final_total': '\$${finalTotal.toStringAsFixed(2)}',
      'provider_name': providerName,
      'provider_id': providerId.startsWith('#') ? providerId : '#$providerId',
      'provider_phone': providerPhone,
      'provider_province': providerProvince,
      'provider_address': providerAddress,
      'buyer_name': buyerName,
      'buyer': buyerName,
      'buyer_id': buyerId.startsWith('#') ? buyerId : '#$buyerId',
      'buyer_province': buyerProvince,
      'payment_method': paymentMethod,
      'notes': notes,
      'items': safeItems.map((e) => e.toPdfItem()).toList(),
      'product': primary.name,
      'quality': primary.shortQualityCode,
      'quantity': '${primary.quantity} ${primary.unit}',
      'price': '\$${primary.unitPrice.toStringAsFixed(2)} / ${primary.unit.toLowerCase()}',
    };

    final suggestions = buildSuggestedProducts(
      excludedProductNames: safeItems.map((e) => e.name).toList(),
      preferredCategory: primary.category,
      maxSuggestions: 3,
    );

    final productTitleSummary = safeItems.length == 1
        ? primary.name
        : '${primary.name} (+${safeItems.length - 1} más)';
    final totalUnits = safeItems.fold<int>(0, (s, item) => s + item.quantity);
    final quantityLabel = safeItems.length == 1
        ? '${primary.quantity} ${primary.unit.toLowerCase()}${primary.quantity == 1 ? '' : 's'}'
        : '$totalUnits uds (${safeItems.length} productos)';

    final record = FinalizedNegotiationRecord(
      negotiationNumber: negotiationNumber,
      chatKey: _normalizeKey(chatKey),
      productId: primary.productId,
      productName: productTitleSummary,
      category: primary.category,
      sku: primary.sku,
      quality: primary.quality,
      unit: primary.unit,
      quantity: primary.quantity,
      unitPrice: primary.unitPrice,
      originalPrice: primary.originalPrice,
      subtotal: subtotal,
      discountAmount: safeDiscount,
      finalTotal: finalTotal,
      couponCode: couponCode,
      couponDescription: couponDescription,
      items: safeItems,
      buyerId: buyerId,
      buyerName: buyerName,
      buyerProvince: buyerProvince,
      providerId: providerId,
      providerName: providerName,
      providerPhone: providerPhone,
      providerProvince: providerProvince,
      providerAddress: providerAddress,
      paymentMethod: paymentMethod,
      imageUrl: primary.imageUrl,
      finalizedAt: now,
      hasBuyerReview: false,
      isProviderReplyCompleted: false,
      suggestedProducts: suggestions,
      pdfPayload: pdfPayload,
    );

    recordsNotifier.value = [record, ...recordsNotifier.value];

    // Sincronizar con historial global de órdenes/negociaciones
    final currentOrders = List<Map<String, dynamic>>.from(globalOrders.value);
    currentOrders.insert(0, {
      'id': negotiationNumber,
      'invoice_no': negotiationNumber,
      'negotiation_id': cleanNumber,
      'title': productTitleSummary,
      'price': '\$${finalTotal.toStringAsFixed(2)}',
      'seller': providerName,
      'buyer': buyerName,
      'date': 'Hoy, $timeStr',
      'status': 'Completado',
      'negotiation_stage': 'realizada',
      'has_buyer_review': false,
      'imageUrl': primary.imageUrl,
      'payment_method': paymentMethod,
      'shipping_address': buyerProvince,
      'quantity_label': quantityLabel,
      'quantity': primary.quantity,
      'unit': primary.unit,
      'unit_price': '\$${primary.unitPrice.toStringAsFixed(2)} / ${primary.unit.toLowerCase()}',
      'total_price': '\$${finalTotal.toStringAsFixed(2)}',
      'is_available': true,
      'initial_price': '\$${primary.originalPrice.toStringAsFixed(2)} / ${primary.unit.toLowerCase()}',
      'final_price': '\$${primary.unitPrice.toStringAsFixed(2)} / ${primary.unit.toLowerCase()}',
      'items': safeItems
          .map(
            (e) => {
              'name': e.name,
              'quality': e.quality,
              'price': '\$${e.unitPrice.toStringAsFixed(2)}',
              'quantity': e.quantity,
              'unit': e.unit,
              'img': e.imageUrl,
            },
          )
          .toList(),
      'subtotal': '\$${subtotal.toStringAsFixed(2)}',
      'discount': '\$${safeDiscount.toStringAsFixed(2)}',
      'delivery_fee': '\$0.00',
      'total': '\$${finalTotal.toStringAsFixed(2)}',
      'pdf_payload': pdfPayload,
    });
    globalOrders.value = currentOrders;

    // Colocar en el apartado de Mis Reseñas para el comprador
    ReviewsService.instance.addPendingReviewFromFinalizedNegotiation(
      negotiationNumber: negotiationNumber,
      productName: productTitleSummary,
      vendorName: providerName,
      buyerName: buyerName,
      imageUrl: primary.imageUrl,
      completedDateLabel: longDateStr,
      finalPriceLabel:
          '\$${primary.unitPrice.toStringAsFixed(2)}/${primary.unit.toLowerCase()}',
      originalPriceLabel: primary.originalPrice > primary.unitPrice
          ? '\$${primary.originalPrice.toStringAsFixed(2)}/${primary.unit.toLowerCase()}'
          : null,
      quantityLabel: quantityLabel,
      totalAmountLabel: '\$${finalTotal.toStringAsFixed(2)}',
      savingsLabel: savings > 0 ? '\$${savings.toStringAsFixed(2)}' : null,
      allowImmediateReview: true,
    );

    return record;
  }

  /// Marca que el comprador colocó la reseña, haciendo que la negociación
  /// pase a contar como completada para el proveedor.
  bool markBuyerReviewSubmitted(String negotiationIdOrOrderId) {
    final target = negotiationIdOrOrderId.trim().replaceFirst('#', '');
    if (target.isEmpty) return false;

    bool updated = false;
    final now = DateTime.now();
    final nextList = recordsNotifier.value.map((rec) {
      final cleanRec = rec.negotiationNumber.replaceFirst('#', '');
      if (cleanRec == target) {
        updated = true;
        return rec.copyWith(
          hasBuyerReview: true,
          buyerReviewSubmittedAt: now,
          completedAt: now,
        );
      }
      return rec;
    }).toList();

    if (updated) {
      recordsNotifier.value = nextList;
      final updatedOrders = globalOrders.value.map((order) {
        final orderId = (order['id'] ?? '').toString().replaceFirst('#', '');
        if (orderId == target) {
          return {
            ...order,
            'has_buyer_review': true,
            'negotiation_stage': 'completada',
          };
        }
        return order;
      }).toList();
      globalOrders.value = updatedOrders;
    }

    return updated;
  }

  /// Marca que el proveedor respondió a la reseña del comprador.
  bool markProviderReplyCompleted(String negotiationIdOrOrderId) {
    final target = negotiationIdOrOrderId.trim().replaceFirst('#', '');
    if (target.isEmpty) return false;

    bool updated = false;
    final nextList = recordsNotifier.value.map((rec) {
      final cleanRec = rec.negotiationNumber.replaceFirst('#', '');
      if (cleanRec == target) {
        updated = true;
        return rec.copyWith(isProviderReplyCompleted: true);
      }
      return rec;
    }).toList();

    if (updated) {
      recordsNotifier.value = nextList;
    }
    return updated;
  }

  /// Busca la negociación finalizada asociada a una conversación o contraparte.
  FinalizedNegotiationRecord? findLatestForChat({
    String? chatId,
    String? counterpartName,
    String? productName,
  }) {
    final chatNorm = chatId != null ? _normalizeKey(chatId) : '';
    final nameNorm = counterpartName != null ? _normalizeKey(counterpartName) : '';
    final prodNorm = productName != null ? _normalizeKey(productName) : '';

    for (final rec in recordsNotifier.value) {
      if (chatNorm.isNotEmpty && rec.chatKey == chatNorm) {
        return rec;
      }
      if (nameNorm.isNotEmpty &&
          _normalizeKey(rec.providerName) == nameNorm &&
          (prodNorm.isEmpty || _normalizeKey(rec.productName) == prodNorm)) {
        return rec;
      }
    }
    return null;
  }

  /// Busca una negociación finalizada por número o ID.
  FinalizedNegotiationRecord? findByNegotiationNumber(String number) {
    final clean = number.trim().replaceFirst('#', '');
    for (final rec in recordsNotifier.value) {
      if (rec.negotiationNumber.replaceFirst('#', '') == clean) {
        return rec;
      }
    }
    return null;
  }

  /// Cantidad de negociaciones realizadas (finalizadas por el comprador) para el proveedor.
  int getProviderRealizedCount({String? providerName}) {
    final filter = providerName != null ? _normalizeKey(providerName) : '';
    return recordsNotifier.value.where((rec) {
      if (!rec.isRealized) return false;
      if (filter.isEmpty) return true;
      return _normalizeKey(rec.providerName) == filter;
    }).length;
  }

  /// Cantidad de negociaciones completadas (con reseña colocada por el comprador) para el proveedor.
  int getProviderCompletedCount({String? providerName}) {
    final filter = providerName != null ? _normalizeKey(providerName) : '';
    return recordsNotifier.value.where((rec) {
      if (!rec.isCompletedForProvider) return false;
      if (filter.isEmpty) return true;
      return _normalizeKey(rec.providerName) == filter;
    }).length;
  }

  /// Limpia registros en memoria (uso en pruebas).
  void reset() {
    recordsNotifier.value = <FinalizedNegotiationRecord>[];
    _sequenceCounter = 0;
  }
}
