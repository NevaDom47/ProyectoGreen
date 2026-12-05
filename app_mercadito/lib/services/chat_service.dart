import 'package:flutter/foundation.dart';

/// Servicio singleton para gestionar la lista de conversaciones activas
/// y el estado de chats bloqueados en memoria.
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
    return removed;
  }

  /// Restaura las conversaciones iniciales y limpia bloqueos (uso en pruebas).
  void resetToSeed() {
    chatsNotifier.value = _cloneSeedChats();
    blockedChatKeysNotifier.value = <String>{};
  }
}
