import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/auth_user_profile.dart';

/// Abstracción mínima de almacenamiento clave-valor para pruebas y móvil.
abstract class KeyValueCacheStore {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
  Future<List<String>?> getStringList(String key);
  Future<void> setStringList(String key, List<String> value);
  Future<void> remove(String key);
}

class InMemoryCacheStore implements KeyValueCacheStore {
  final Map<String, Object> _data = <String, Object>{};

  @override
  Future<String?> getString(String key) async {
    final val = _data[key];
    return val is String ? val : null;
  }

  @override
  Future<void> setString(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<List<String>?> getStringList(String key) async {
    final val = _data[key];
    return val is List<String> ? List<String>.from(val) : null;
  }

  @override
  Future<void> setStringList(String key, List<String> value) async {
    _data[key] = List<String>.from(value);
  }

  @override
  Future<void> remove(String key) async {
    _data.remove(key);
  }

  void clearAll() => _data.clear();
}

class SharedPreferencesCacheStore implements KeyValueCacheStore {
  final InMemoryCacheStore _fallbackMemory = InMemoryCacheStore();
  SharedPreferences? _prefs;
  bool _prefsUnavailable = false;

  Future<SharedPreferences?> _getPrefs() async {
    if (_prefsUnavailable) return null;
    if (_prefs != null) return _prefs;
    try {
      final bindingStr = WidgetsBinding.instance.runtimeType.toString();
      if (bindingStr.contains('TestWidgetsFlutterBinding') ||
          bindingStr.contains('AutomatedTestWidgetsFlutterBinding')) {
        _prefsUnavailable = true;
        return null;
      }
      _prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 2),
      );
      return _prefs;
    } catch (_) {
      _prefsUnavailable = true;
      return null;
    }
  }

  @override
  Future<String?> getString(String key) async {
    final prefs = await _getPrefs();
    if (prefs == null) return _fallbackMemory.getString(key);
    return prefs.getString(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    final prefs = await _getPrefs();
    if (prefs == null) {
      await _fallbackMemory.setString(key, value);
      return;
    }
    await prefs.setString(key, value);
  }

  @override
  Future<List<String>?> getStringList(String key) async {
    final prefs = await _getPrefs();
    if (prefs == null) return _fallbackMemory.getStringList(key);
    return prefs.getStringList(key);
  }

  @override
  Future<void> setStringList(String key, List<String> value) async {
    final prefs = await _getPrefs();
    if (prefs == null) {
      await _fallbackMemory.setStringList(key, value);
      return;
    }
    await prefs.setStringList(key, value);
  }

  @override
  Future<void> remove(String key) async {
    final prefs = await _getPrefs();
    if (prefs == null) {
      await _fallbackMemory.remove(key);
      return;
    }
    await prefs.remove(key);
  }
}

/// Envelope serializable en dispositivo para perfil autenticado + control de frescura.
class CachedUserProfileEnvelope {
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String userId;
  final DateTime cachedAt;
  final DateTime? serverUpdatedAt;
  final AuthUserProfile profile;

  const CachedUserProfileEnvelope({
    this.schemaVersion = currentSchemaVersion,
    required this.userId,
    required this.cachedAt,
    this.serverUpdatedAt,
    required this.profile,
  });

  Map<String, dynamic> toJson() => {
        'schema_version': schemaVersion,
        'user_id': userId,
        'cached_at': cachedAt.toUtc().toIso8601String(),
        'server_updated_at': serverUpdatedAt?.toUtc().toIso8601String(),
        'profile': profile.toJson(),
      };

  static CachedUserProfileEnvelope? tryParse(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      final version = map['schema_version'];
      if (version != currentSchemaVersion) return null;
      final userId = (map['user_id'] ?? '').toString().trim();
      final cachedAt = DateTime.tryParse((map['cached_at'] ?? '').toString());
      final profileRaw = map['profile'];
      if (userId.isEmpty || cachedAt == null || profileRaw is! Map) {
        return null;
      }
      final serverUpdatedAt = map['server_updated_at'] != null
          ? DateTime.tryParse(map['server_updated_at'].toString())
          : null;
      return CachedUserProfileEnvelope(
        schemaVersion: currentSchemaVersion,
        userId: userId,
        cachedAt: cachedAt,
        serverUpdatedAt: serverUpdatedAt,
        profile: AuthUserProfile.fromJson(Map<String, dynamic>.from(profileRaw)),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Caché local móvil (Cache-First + TTL + Write-Through + cola offline de tutoriales)
/// para evitar descargas redundantes desde Supabase al reabrir o reingresar.
class UserProfileCacheService {
  static const String _profileCacheKey = 'elmercadito_user_profile_cache_v1';
  static const String _tutorialsKeyPrefix = 'elmercadito_tutorials_v1_';
  static const String _pendingTutorialsKeyPrefix =
      'elmercadito_pending_tutorials_v1_';

  UserProfileCacheService({
    KeyValueCacheStore? store,
    Duration ttl = const Duration(minutes: 30),
    DateTime Function()? clock,
  })  : _store = store ?? SharedPreferencesCacheStore(),
        _ttl = ttl,
        _clock = clock ?? DateTime.now;

  static final UserProfileCacheService instance = UserProfileCacheService();

  KeyValueCacheStore _store;
  Duration _ttl;
  DateTime Function() _clock;

  @visibleForTesting
  void setStoreForTesting(
    KeyValueCacheStore store, {
    Duration? ttl,
    DateTime Function()? clock,
  }) {
    _store = store;
    if (ttl != null) _ttl = ttl;
    if (clock != null) _clock = clock;
  }

  void resetToDefaultStore() {
    _store = SharedPreferencesCacheStore();
    _ttl = const Duration(minutes: 30);
    _clock = DateTime.now;
  }

  bool isCacheFresh(CachedUserProfileEnvelope envelope) {
    final age = _clock().toUtc().difference(envelope.cachedAt.toUtc());
    return !age.isNegative && age < _ttl;
  }

  Future<CachedUserProfileEnvelope?> readCachedProfile(String userId) async {
    final cleanId = userId.trim();
    if (cleanId.isEmpty) return null;
    final raw = await _store.getString(_profileCacheKey);
    if (raw == null || raw.isEmpty) return null;
    final envelope = CachedUserProfileEnvelope.tryParse(raw);
    if (envelope == null || envelope.userId != cleanId) {
      return null;
    }
    return envelope;
  }

  Future<void> writeProfile(
    AuthUserProfile profile, {
    DateTime? serverUpdatedAt,
  }) async {
    final cleanId = profile.id.trim();
    if (cleanId.isEmpty) return;
    final envelope = CachedUserProfileEnvelope(
      userId: cleanId,
      cachedAt: _clock().toUtc(),
      serverUpdatedAt: (serverUpdatedAt ?? profile.updatedAt)?.toUtc(),
      profile: profile,
    );
    await _store.setString(_profileCacheKey, jsonEncode(envelope.toJson()));
    if (profile.completedTutorials.isNotEmpty) {
      await _mergeLocalTutorials(cleanId, profile.completedTutorials);
    }
  }

  Future<void> touchCachedAt(
    String userId, {
    DateTime? serverUpdatedAt,
  }) async {
    final current = await readCachedProfile(userId);
    if (current == null) return;
    await writeProfile(
      current.profile,
      serverUpdatedAt: serverUpdatedAt ?? current.serverUpdatedAt,
    );
  }

  Future<AuthUserProfile?> patchProfile(
    String userId,
    AuthUserProfile Function(AuthUserProfile current) updater, {
    DateTime? serverUpdatedAt,
  }) async {
    final current = await readCachedProfile(userId);
    if (current == null) return null;
    final updated = updater(current.profile);
    await writeProfile(
      updated,
      serverUpdatedAt: serverUpdatedAt ?? current.serverUpdatedAt,
    );
    return updated;
  }

  Future<void> recordTutorialSeenLocally(
    String userId,
    String tutorialKey, {
    required bool synced,
  }) async {
    final cleanId = userId.trim();
    final cleanKey = tutorialKey.trim();
    if (cleanId.isEmpty || cleanKey.isEmpty) return;

    await _mergeLocalTutorials(cleanId, <String>[cleanKey]);

    if (!synced) {
      final pending = await readPendingTutorials(cleanId);
      if (!pending.contains(cleanKey)) {
        await _store.setStringList(
          '$_pendingTutorialsKeyPrefix$cleanId',
          <String>[...pending, cleanKey]..sort(),
        );
      }
    }

    await patchProfile(cleanId, (current) {
      if (current.completedTutorials.contains(cleanKey)) return current;
      final merged = <String>{...current.completedTutorials, cleanKey}.toList()
        ..sort();
      return current.copyWith(completedTutorials: merged);
    });
  }

  Future<List<String>> readLocalTutorials(String userId) async {
    final cleanId = userId.trim();
    if (cleanId.isEmpty) return const <String>[];
    final stored = await _store.getStringList('$_tutorialsKeyPrefix$cleanId');
    if (stored == null || stored.isEmpty) return const <String>[];
    return stored.toSet().toList()..sort();
  }

  Future<List<String>> readPendingTutorials(String userId) async {
    final cleanId = userId.trim();
    if (cleanId.isEmpty) return const <String>[];
    final stored =
        await _store.getStringList('$_pendingTutorialsKeyPrefix$cleanId');
    if (stored == null || stored.isEmpty) return const <String>[];
    return stored.toSet().toList()..sort();
  }

  Future<void> clearPendingTutorials(
    String userId,
    Iterable<String> syncedKeys,
  ) async {
    final cleanId = userId.trim();
    if (cleanId.isEmpty) return;
    final existing = await readPendingTutorials(cleanId);
    if (existing.isEmpty) return;
    final removeSet = syncedKeys.toSet();
    final remaining = existing.where((k) => !removeSet.contains(k)).toList();
    if (remaining.isEmpty) {
      await _store.remove('$_pendingTutorialsKeyPrefix$cleanId');
    } else {
      await _store.setStringList(
        '$_pendingTutorialsKeyPrefix$cleanId',
        remaining,
      );
    }
  }

  Future<void> _mergeLocalTutorials(
    String userId,
    Iterable<String> keys,
  ) async {
    final existing = await readLocalTutorials(userId);
    final merged = <String>{...existing, ...keys}
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList()
      ..sort();
    if (merged.length != existing.length) {
      await _store.setStringList('$_tutorialsKeyPrefix$userId', merged);
    }
  }

  /// Limpia únicamente el envelope activo de sesión al cerrar sesión (evita exponer PII).
  Future<void> clearActiveProfileCache() async {
    await _store.remove(_profileCacheKey);
  }

  /// Elimina completamente todo rastro en caché móvil para un usuario eliminado.
  Future<void> clearAllForUser(String? userId) async {
    await clearActiveProfileCache();
    final cleanId = userId?.trim() ?? '';
    if (cleanId.isNotEmpty) {
      await _store.remove('$_tutorialsKeyPrefix$cleanId');
      await _store.remove('$_pendingTutorialsKeyPrefix$cleanId');
    }
  }
}
