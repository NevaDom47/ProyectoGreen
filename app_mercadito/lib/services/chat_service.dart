import 'package:flutter/foundation.dart';

import '../data/global_state.dart';
import '../utils/negotiation_chat_helper.dart';
import 'standard_product_catalog_service.dart';

/// Origen por el cual una conversación cerrada por cancelación vuelve a estar disponible.
enum ChatReopenTrigger {
  /// El comprador inició una nueva negociación con el proveedor.
  buyerNewNegotiation,

  /// El proveedor decidió abrir el chat enviando un producto para negociar.
  providerProductOffer,
}

/// Estado persistido en memoria de una conversación de negociación.
class ChatConversationState {
  final String canonicalKey;
  final bool isCancelled;
  final String? cancellationReason;
  final String? cancellationComments;
  final String? cancelledByRole;
  final DateTime? cancelledAt;
  final ChatReopenTrigger? lastReopenTrigger;
  final DateTime? reopenedAt;
  final Map<String, dynamic>? activeProduct;
  final List<Map<String, dynamic>> messages;

  const ChatConversationState({
    required this.canonicalKey,
    this.isCancelled = false,
    this.cancellationReason,
    this.cancellationComments,
    this.cancelledByRole,
    this.cancelledAt,
    this.lastReopenTrigger,
    this.reopenedAt,
    this.activeProduct,
    this.messages = const [],
  });

  ChatConversationState copyWith({
    String? canonicalKey,
    bool? isCancelled,
    String? cancellationReason,
    bool clearCancellationReason = false,
    String? cancellationComments,
    bool clearCancellationComments = false,
    String? cancelledByRole,
    bool clearCancelledByRole = false,
    DateTime? cancelledAt,
    bool clearCancelledAt = false,
    ChatReopenTrigger? lastReopenTrigger,
    DateTime? reopenedAt,
    Map<String, dynamic>? activeProduct,
    List<Map<String, dynamic>>? messages,
  }) {
    return ChatConversationState(
      canonicalKey: canonicalKey ?? this.canonicalKey,
      isCancelled: isCancelled ?? this.isCancelled,
      cancellationReason: clearCancellationReason
          ? null
          : (cancellationReason ?? this.cancellationReason),
      cancellationComments: clearCancellationComments
          ? null
          : (cancellationComments ?? this.cancellationComments),
      cancelledByRole: clearCancelledByRole
          ? null
          : (cancelledByRole ?? this.cancelledByRole),
      cancelledAt:
          clearCancelledAt ? null : (cancelledAt ?? this.cancelledAt),
      lastReopenTrigger: lastReopenTrigger ?? this.lastReopenTrigger,
      reopenedAt: reopenedAt ?? this.reopenedAt,
      activeProduct: activeProduct ?? this.activeProduct,
      messages: messages ?? this.messages,
    );
  }
}

/// Servicio singleton para gestionar la lista de conversaciones activas,
/// el estado de chats bloqueados y el ciclo cancelación -> reapertura en memoria.
class ChatService {
  ChatService._();

  static final ChatService instance = ChatService._();

  static const List<Map<String, dynamic>> _seedChats = [
    {
      'id': 'chat_1',
      'name': 'Don Pedro - Frutas frescas',
      'time': '10:24 AM',
      'message':
          '¿A qué hora pasas por los tomates, joven? Ya los tengo listos.',
      'unread': 2,
      'isOnline': true,
      'hasPendingNegotiation': true,
      'location': 'Tecomán, Colima',
      'photoUrl':
          'https://lh3.googleusercontent.com/aida-public/AB6AXuCGuFo9_dIrTJvjBz1GYvz2Wpxc521_2X88Rtn2m1l_qmdhc3Z9Sb-q4M3RNuqHnWe4IdWIHbivhrpD59rc4RD7sGh7tBebS9LdzzpdKCBNmhHraRQbYrOz52Clp8znVUxpgC4lVwLn9RbZLd1Uky7h633hiqMs8Oq_zMmfOXITUtR_M9vbkzLm01bUK1XUPeBvBn_LD-VeSNKn_kYh5KT56Cc9QOz89hTKtcnnldxupg7u_8ChyacxxldqlzZxbyElxJflDdR4WSQ',
    },
    {
      'id': 'chat_2',
      'name': 'María García',
      'time': '9:45 AM',
      'message': '¡Gracias! Los aguacates estaban deliciosos.',
      'unread': 0,
      'isOnline': false,
      'isRead': true,
      'location': 'Santo Domingo Norte, RD',
      'photoUrl':
          'https://lh3.googleusercontent.com/aida-public/AB6AXuCX5G1nhnoXAU7aQGOBig4iwQHlfeJWyRWRmY64OlcG2pIE16BQY1y8kBx6WCJ_zFhjv1bsf9a_oesznF20DowvOdFbCOsuGXXYw1mizU_s2G9Dtu4qaFBNzBfIysdPFDcgKJSYnazbAJjQ30K5ddsz5h-YCDpwShhKfulA2Tja_mfOSRN2vq8gA2Upjc4Gb4irlxNPiaHpF6947RvPvOmX2E4M7WOTMYc5da_-x8u4toHqmkSCWSYcxBBfTOr3uTvXDzC2dj1VoUc',
    },
    {
      'id': 'chat_3',
      'name': 'Cooperativa El Sol',
      'time': 'Ayer',
      'message': 'Nueva cosecha de fresas orgánicas disponible hoy.',
      'unread': 0,
      'isOnline': false,
      'isRead': false,
      'location': 'Constanza, La Vega',
      'photoUrl':
          'https://lh3.googleusercontent.com/aida-public/AB6AXuAgz5g6cO60H4oV7mpZ_kDdiq1sWud0kJlOTvurvjZUMPjaPfCU5PWeYS-jXQ3i31jCW_j5UAC70BeI-lcvS3B1npugnrVSt-_wjHtSPEhpNXKxcQ9JsiI9jZOjO6aHUYL0KEulc3_2i_ldERJz4pCIvwekdzWZl5Vl8_KvLmoE6yd4mSLD0qeWg1EMnJtAMzfPOHBWQMpSlU56GwkObZSWOptrUdPZsJwfePE5p6NmyATlHXslUl--tQyj0UG68ldIEKpBniIH0CQ',
    },
    {
      'id': 'chat_4',
      'name': 'Carlos Chef',
      'time': 'Ayer',
      'message': '¿Tienes disponibilidad de hierbabuena para el viernes?',
      'unread': 0,
      'isOnline': false,
      'isRead': false,
      'location': 'Distrito Nacional, RD',
      'photoUrl':
          'https://lh3.googleusercontent.com/aida-public/AB6AXuBrX6HakXsPO-387Kg_WLgXG1gen-45o4vNRSJpV3juD_RpOzCWX7bZjACszvHIkuNtOoUIIDPJVU93qzDksablZhBStoy1CuIMusKoQsZWKB0Z3GfPnSenvecIqLTR1HlRpeea_31VmdDVByM5HBPrc_h66Bm-ADLxxS_KZXRlqtn1ixhTFb3lq43mWEs67RS7ygForRYG4htdfsq7vAvumaMu8EUoZhh4I3OUMhGpcGlhK83OU2ukt1ydZzfykXOXcikqNgf7cR0',
    },
    {
      'id': 'chat_5',
      'name': 'Ricardo V.',
      'time': 'Lunes',
      'message': 'Entregado en la dirección acordada.',
      'unread': 0,
      'isOnline': false,
      'isRead': true,
      'location': 'Santiago, RD',
      'photoUrl':
          'https://lh3.googleusercontent.com/aida-public/AB6AXuBr6lsQBpyGkmrOmibFxdtreYR_N1QBny2eq8ARD28jriKMKKbKMmd6BSKnlwwnjBtfKPEdUTIpL0VPCykBnM3eZI-zUMLXQm2sbDy1_uvTkggBaXUm5xn44TDpXA8cvkGqlN6HueRmJxg4Bw9lCxGljwCYps74DgKWFJRL-Zx5xt5dIkrXned66b-FRlZ4MQLEqZBU1KlI4ZD59QMG1_VM9jC2S2IgpRCfSv4AA-KvgHoUEa8HbU_xOg2bx4-jJiEo76NK_9vXMaE',
    },
    {
      'id': 'chat_6',
      'name': 'Lucía M.',
      'time': 'Lunes',
      'message': 'Envié el comprobante de pago por correo.',
      'unread': 0,
      'isOnline': false,
      'isRead': false,
      'location': 'San Cristóbal, RD',
      'photoUrl':
          'https://lh3.googleusercontent.com/aida-public/AB6AXuBti6amJ4eJfxhCDQe77P0YaNXur4W2gruKKOSf4-SJJM2E-XqPQBbHR6BnqHk1J0HNz0EXDSE6mtAZTjnylh6TR7aMypdVu0imNbiwdL72pi0GBzS5CNGL6Hl_XJBDarIr4JIEnEopmC-6pDP2SI_xzfrm5VeOTdduZwwj4z9k3QSLEGkYIhtlsjc0j3gKoc_fSVVdPNX1Wh87qr6NeqfjtHt7gu17R2ZgRFSCV4jHUgAX5rwmk8ZcddZevRis9st7cL8jWQVYOBA',
    },
  ];

  static List<Map<String, dynamic>> _cloneSeedChats() {
    return _seedChats.map((chat) {
      return {
        ...chat,
        'img': chat['photoUrl'],
      };
    }).toList();
  }

  final ValueNotifier<List<Map<String, dynamic>>> chatsNotifier =
      ValueNotifier<List<Map<String, dynamic>>>(_cloneSeedChats());

  final ValueNotifier<Set<String>> blockedChatKeysNotifier =
      ValueNotifier<Set<String>>(<String>{});

  final ValueNotifier<int> conversationUpdatesNotifier = ValueNotifier<int>(0);

  final Map<String, ChatConversationState> _conversationStates = {};

  /// Normaliza identificadores y nombres de conversación para comparaciones consistentes.
  static String normalizeKey(String raw) => raw.trim().toLowerCase();

  List<String> _collectNormalizedKeys({
    String? chatId,
    String? counterpartName,
  }) {
    final keys = <String>[];
    if (chatId != null && chatId.trim().isNotEmpty) {
      keys.add(normalizeKey(chatId));
    }
    if (counterpartName != null && counterpartName.trim().isNotEmpty) {
      keys.add(normalizeKey(counterpartName));
    }
    return keys;
  }

  /// Recopila claves normalizadas incluyendo coincidencias cruzadas con `chatsNotifier`
  /// (por ejemplo `chat_1` <-> `Don Pedro - Frutas frescas`).
  List<String> _collectLinkedKeys({
    String? chatId,
    String? counterpartName,
  }) {
    final keys = <String>{
      ..._collectNormalizedKeys(
        chatId: chatId,
        counterpartName: counterpartName,
      ),
    };
    if (keys.isEmpty) return const [];

    for (final chat in chatsNotifier.value) {
      final entryIdRaw = (chat['id'] ?? '').toString().trim();
      final entryNameRaw = (chat['name'] ?? '').toString().trim();
      final entryId = entryIdRaw.isNotEmpty ? normalizeKey(entryIdRaw) : '';
      final entryName = entryNameRaw.isNotEmpty ? normalizeKey(entryNameRaw) : '';
      final matchesId = entryId.isNotEmpty && keys.contains(entryId);
      final matchesName = entryName.isNotEmpty && keys.contains(entryName);
      if (matchesId || matchesName) {
        if (entryId.isNotEmpty) keys.add(entryId);
        if (entryName.isNotEmpty) keys.add(entryName);
      }
    }
    return keys.toList();
  }

  static Map<String, dynamic> _cloneMap(Map<String, dynamic> raw) {
    return raw.map((key, value) {
      if (value is Map<String, dynamic>) {
        return MapEntry(key, _cloneMap(value));
      }
      if (value is Map) {
        return MapEntry(key, _cloneMap(Map<String, dynamic>.from(value)));
      }
      if (value is List) {
        return MapEntry(
          key,
          value.map((item) {
            if (item is Map<String, dynamic>) return _cloneMap(item);
            if (item is Map) return _cloneMap(Map<String, dynamic>.from(item));
            return item;
          }).toList(),
        );
      }
      return MapEntry(key, value);
    });
  }

  static List<Map<String, dynamic>> _cloneMessages(
    List<Map<String, dynamic>> messages,
  ) {
    return messages.map(_cloneMap).toList();
  }

  void _storeStateForKeys(
    List<String> keys,
    ChatConversationState state,
  ) {
    for (final key in keys) {
      _conversationStates[key] = state;
    }
  }

  void _updateMatchingChatRow({
    required List<String> linkedKeys,
    required bool isCancelled,
    String? cancellationReason,
    required bool hasPendingNegotiation,
    required String previewMessage,
    bool deferNotify = false,
  }) {
    if (linkedKeys.isEmpty) return;
    bool updated = false;
    final next = chatsNotifier.value.map((chat) {
      final entryId = normalizeKey((chat['id'] ?? '').toString());
      final entryName = normalizeKey((chat['name'] ?? '').toString());
      final matches = (entryId.isNotEmpty && linkedKeys.contains(entryId)) ||
          (entryName.isNotEmpty && linkedKeys.contains(entryName));
      if (!matches) return chat;
      updated = true;
      return {
        ...chat,
        'isCancelled': isCancelled,
        'cancellationReason': isCancelled ? cancellationReason : null,
        'hasPendingNegotiation': hasPendingNegotiation,
        'message': previewMessage,
        'time': 'Ahora',
      };
    }).toList();
    if (updated) {
      if (deferNotify) {
        Future<void>.microtask(() {
          chatsNotifier.value = next;
          conversationUpdatesNotifier.value += 1;
        });
      } else {
        chatsNotifier.value = next;
      }
    } else if (deferNotify) {
      Future<void>.microtask(() {
        conversationUpdatesNotifier.value += 1;
      });
    }
  }

  /// Retorna `true` si la conversación o interlocutor está bloqueado.
  bool isBlocked({String? chatId, String? counterpartName}) {
    final keys = _collectNormalizedKeys(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    if (keys.isEmpty) return false;
    final blocked = blockedChatKeysNotifier.value;
    return keys.any(blocked.contains);
  }

  /// Bloquea la conversación para impedir que el interlocutor envíe mensajes.
  void blockChat({String? chatId, String? counterpartName}) {
    final keys = _collectNormalizedKeys(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    if (keys.isEmpty) return;
    blockedChatKeysNotifier.value = {
      ...blockedChatKeysNotifier.value,
      ...keys,
    };
  }

  /// Desbloquea una conversación previamente bloqueada.
  void unblockChat({String? chatId, String? counterpartName}) {
    final keys = _collectNormalizedKeys(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    if (keys.isEmpty) return;
    final next = {...blockedChatKeysNotifier.value}..removeAll(keys);
    blockedChatKeysNotifier.value = next;
  }

  /// Obtiene el estado de conversación persistido en memoria, si existe.
  ChatConversationState? getConversationState({
    String? chatId,
    String? counterpartName,
  }) {
    final keys = _collectLinkedKeys(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    for (final key in keys) {
      final found = _conversationStates[key];
      if (found != null) return found;
    }
    return null;
  }

  /// Indica si la negociación de esta conversación se encuentra cancelada actualmente.
  bool isNegotiationCancelled({String? chatId, String? counterpartName}) {
    return getConversationState(
          chatId: chatId,
          counterpartName: counterpartName,
        )?.isCancelled ??
        false;
  }

  /// Guarda una instantánea de mensajes cuando la conversación ya está siendo rastreada.
  void saveConversationMessages({
    String? chatId,
    String? counterpartName,
    Map<String, dynamic>? activeProduct,
    required List<Map<String, dynamic>> messages,
  }) {
    final keys = _collectLinkedKeys(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    if (keys.isEmpty) return;
    final existing = getConversationState(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    if (existing == null) return;
    final nextState = existing.copyWith(
      activeProduct:
          activeProduct != null ? _cloneMap(activeProduct) : existing.activeProduct,
      messages: _cloneMessages(messages),
    );
    _storeStateForKeys(keys, nextState);
    conversationUpdatesNotifier.value += 1;
  }

  /// Marca la negociación de la conversación como cancelada y bloquea el chat hasta
  /// que se inicie una nueva negociación o el proveedor envíe un producto para negociar.
  ChatConversationState cancelNegotiation({
    String? chatId,
    String? counterpartName,
    required String reason,
    String comments = '',
    required String cancelledByRole,
    Map<String, dynamic>? activeProduct,
    List<Map<String, dynamic>> messages = const [],
  }) {
    final keys = _collectLinkedKeys(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    final existing = getConversationState(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    final canonical = existing?.canonicalKey ??
        (keys.isNotEmpty ? keys.first : 'chat_default');

    final nextState = (existing ?? ChatConversationState(canonicalKey: canonical))
        .copyWith(
      canonicalKey: canonical,
      isCancelled: true,
      cancellationReason: reason,
      cancellationComments: comments,
      cancelledByRole: cancelledByRole,
      cancelledAt: DateTime.now(),
      activeProduct:
          activeProduct != null ? _cloneMap(activeProduct) : existing?.activeProduct,
      messages: messages.isNotEmpty
          ? _cloneMessages(messages)
          : (existing?.messages ?? const []),
    );

    if (keys.isNotEmpty) {
      _storeStateForKeys(keys, nextState);
    } else {
      _conversationStates[canonical] = nextState;
    }

    _updateMatchingChatRow(
      linkedKeys: keys,
      isCancelled: true,
      cancellationReason: reason,
      hasPendingNegotiation: false,
      previewMessage: 'Negociación cancelada: $reason',
    );
    conversationUpdatesNotifier.value += 1;
    return nextState;
  }

  /// Reabre un chat cancelado cuando se inicia una nueva negociación con el proveedor.
  ChatConversationState reopenByNewNegotiation({
    String? chatId,
    String? counterpartName,
    required Map<String, dynamic> product,
    List<Map<String, dynamic>>? messages,
    bool deferNotify = false,
  }) {
    final keys = _collectLinkedKeys(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    final existing = getConversationState(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    final canonical = existing?.canonicalKey ??
        (keys.isNotEmpty ? keys.first : 'chat_default');

    final productCopy = _cloneMap(product);
    final productName =
        (productCopy['name'] ?? productCopy['title'] ?? 'Producto').toString();

    final nextState = (existing ?? ChatConversationState(canonicalKey: canonical))
        .copyWith(
      canonicalKey: canonical,
      isCancelled: false,
      clearCancellationReason: true,
      clearCancellationComments: true,
      clearCancelledByRole: true,
      clearCancelledAt: true,
      lastReopenTrigger: ChatReopenTrigger.buyerNewNegotiation,
      reopenedAt: DateTime.now(),
      activeProduct: productCopy,
      messages: messages != null
          ? _cloneMessages(messages)
          : (existing?.messages ?? const []),
    );

    if (keys.isNotEmpty) {
      _storeStateForKeys(keys, nextState);
    } else {
      _conversationStates[canonical] = nextState;
    }

    _updateMatchingChatRow(
      linkedKeys: keys,
      isCancelled: false,
      hasPendingNegotiation: true,
      previewMessage: 'Nueva negociación: $productName',
      deferNotify: deferNotify,
    );
    if (!deferNotify) {
      conversationUpdatesNotifier.value += 1;
    }
    return nextState;
  }

  /// Reabre un chat cancelado cuando el proveedor decide abrirlo enviando un producto para negociar.
  ChatConversationState reopenByProviderProduct({
    String? chatId,
    String? counterpartName,
    required Map<String, dynamic> product,
    List<Map<String, dynamic>>? messages,
  }) {
    final keys = _collectLinkedKeys(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    final existing = getConversationState(
      chatId: chatId,
      counterpartName: counterpartName,
    );
    final canonical = existing?.canonicalKey ??
        (keys.isNotEmpty ? keys.first : 'chat_default');

    final productCopy = _cloneMap(product);
    final productName =
        (productCopy['name'] ?? productCopy['title'] ?? 'Producto').toString();

    final nextState = (existing ?? ChatConversationState(canonicalKey: canonical))
        .copyWith(
      canonicalKey: canonical,
      isCancelled: false,
      clearCancellationReason: true,
      clearCancellationComments: true,
      clearCancelledByRole: true,
      clearCancelledAt: true,
      lastReopenTrigger: ChatReopenTrigger.providerProductOffer,
      reopenedAt: DateTime.now(),
      activeProduct: productCopy,
      messages: messages != null
          ? _cloneMessages(messages)
          : (existing?.messages ?? const []),
    );

    if (keys.isNotEmpty) {
      _storeStateForKeys(keys, nextState);
    } else {
      _conversationStates[canonical] = nextState;
    }

    _updateMatchingChatRow(
      linkedKeys: keys,
      isCancelled: false,
      hasPendingNegotiation: true,
      previewMessage: 'Producto enviado para negociar: $productName',
    );
    conversationUpdatesNotifier.value += 1;
    return nextState;
  }

  /// Construye un listado normalizado de productos seleccionables para iniciar una
  /// nueva negociación o para que el proveedor reabra un chat cancelado enviando un producto.
  List<Map<String, dynamic>> buildSelectableProductsForChat({
    String? providerName,
    String? deprioritizeProductName,
  }) {
    final seenNames = <String>{};
    final preferred = <Map<String, dynamic>>[];
    final regular = <Map<String, dynamic>>[];
    final deprioritized = <Map<String, dynamic>>[];

    final deprioritizeNorm = normalizeKey(deprioritizeProductName ?? '');
    final providerNorm = normalizeKey(providerName ?? '');

    void addCandidate(Map<String, dynamic> raw, {bool matchesProvider = false}) {
      final name = (raw['name'] ?? raw['title'] ?? '').toString().trim();
      if (name.isEmpty) return;
      final nameNorm = normalizeKey(name);
      if (seenNames.contains(nameNorm)) return;
      seenNames.add(nameNorm);

      final retailPrice = parseProductPrice(
        raw['rawPrice'] ?? raw['priceNum'] ?? raw['price'],
        fallback: 20.0,
      );
      final wholesalePrice = parseProductPrice(
        raw['wholesaleRawPrice'] ?? raw['wholesalePrice'] ?? retailPrice,
        fallback: retailPrice,
      );
      final unit = normalizeProductUnit(raw['unit'], fallback: 'KG');
      final availUnits = <String>{
        unit,
        'LB',
        'KG',
        'Saco',
        'Caja',
        'Unidad',
      }.toList();

      final normalized = <String, dynamic>{
        'id': (raw['id'] ?? raw['sku'] ?? 'prod_${seenNames.length}').toString(),
        'sku': (raw['sku'] ?? 'AGR-GEN-01').toString(),
        'name': name,
        'title': name,
        'category': (raw['category'] ?? 'General').toString(),
        'quality': (raw['quality'] ?? raw['badge'] ?? 'Primera Calidad').toString(),
        'price': retailPrice,
        'originalPrice': parseProductPrice(
          raw['oldPrice'] ?? raw['originalPrice'],
          fallback: retailPrice,
        ),
        'wholesalePrice': wholesalePrice,
        'wholesaleMin': (raw['wholesaleMin'] ?? '10 $unit').toString(),
        'unit': unit,
        'availableUnits': availUnits,
        'supplier': (raw['supplier'] ??
                raw['provider'] ??
                (providerName?.trim().isNotEmpty == true
                    ? providerName!.trim()
                    : 'Finca La Esperanza'))
            .toString(),
        'location': (raw['location'] ?? 'Santo Domingo, RD').toString(),
        'tags': raw['tags'] is List
            ? List<String>.from(raw['tags'])
            : [(raw['category'] ?? 'General').toString()],
        'image': (raw['image'] ?? raw['img'] ?? raw['sampleImage'] ?? '').toString(),
        'img': (raw['img'] ?? raw['image'] ?? raw['sampleImage'] ?? '').toString(),
        'salesMode': (raw['salesMode'] ?? 'both').toString(),
      };

      if (deprioritizeNorm.isNotEmpty && nameNorm == deprioritizeNorm) {
        deprioritized.add(normalized);
      } else if (matchesProvider) {
        preferred.add(normalized);
      } else {
        regular.add(normalized);
      }
    }

    for (final offer in globalFlashOffers.value) {
      final supplierNorm = normalizeKey((offer['supplier'] ?? '').toString());
      final matchesProvider = providerNorm.isNotEmpty &&
          (supplierNorm == providerNorm ||
              supplierNorm.contains(providerNorm) ||
              providerNorm.contains(supplierNorm));
      addCandidate(offer, matchesProvider: matchesProvider);
    }

    for (final catProd in StandardProductCatalogService.instance.allProducts) {
      addCandidate({
        'id': catProd.id,
        'sku': '${catProd.skuPrefix}-01',
        'name': catProd.name,
        'category': catProd.category,
        'quality': 'Primera Calidad',
        'price': catProd.referenceRetailPrice,
        'originalPrice': catProd.referenceRetailPrice,
        'wholesalePrice': catProd.referenceWholesalePrice,
        'wholesaleMin': '10 ${catProd.defaultUnit}',
        'unit': catProd.defaultUnit,
        'image': catProd.sampleImage ?? '',
        'tags': [catProd.category],
        'supplier': providerName ?? 'El Mercadito',
      });
    }

    return [...preferred, ...regular, ...deprioritized];
  }

  /// Elimina una conversación de la lista activa por ID o por nombre del interlocutor.
  bool deleteChat({String? chatId, String? counterpartName}) {
    final normalizedId =
        chatId != null && chatId.trim().isNotEmpty ? normalizeKey(chatId) : null;
    final normalizedName =
        counterpartName != null && counterpartName.trim().isNotEmpty
            ? normalizeKey(counterpartName)
            : null;
    if (normalizedId == null && normalizedName == null) return false;

    final current = chatsNotifier.value;
    final remaining = <Map<String, dynamic>>[];
    bool removed = false;

    for (final chat in current) {
      final entryId = normalizeKey((chat['id'] ?? '').toString());
      final entryName = normalizeKey((chat['name'] ?? '').toString());
      final matchesId = normalizedId != null && entryId == normalizedId;
      final matchesName = normalizedName != null && entryName == normalizedName;
      if (matchesId || matchesName) {
        removed = true;
      } else {
        remaining.add(chat);
      }
    }

    if (removed) {
      chatsNotifier.value = remaining;
    }

    unblockChat(chatId: chatId, counterpartName: counterpartName);
    for (final key in _collectNormalizedKeys(
      chatId: chatId,
      counterpartName: counterpartName,
    )) {
      _conversationStates.remove(key);
    }
    conversationUpdatesNotifier.value += 1;
    return removed;
  }

  /// Limpia conversaciones, bloqueos y estados locales tras la eliminación definitiva de la cuenta.
  void clearAllForAccountDeletion() {
    chatsNotifier.value = <Map<String, dynamic>>[];
    blockedChatKeysNotifier.value = <String>{};
    _conversationStates.clear();
    conversationUpdatesNotifier.value += 1;
  }

  /// Restaura las conversaciones iniciales y limpia bloqueos y estados cancelados (uso en pruebas).
  void resetToSeed() {
    chatsNotifier.value = _cloneSeedChats();
    blockedChatKeysNotifier.value = <String>{};
    _conversationStates.clear();
    conversationUpdatesNotifier.value = 0;
  }
}
