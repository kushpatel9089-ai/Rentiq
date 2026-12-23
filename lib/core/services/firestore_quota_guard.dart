import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User-facing exception thrown when Firestore's Spark free-tier quota (429) is exhausted
/// and no cached copy is available locally.
class FirestoreQuotaException implements Exception {
  const FirestoreQuotaException([
    this.message =
        'Firestore daily free-tier quota reached (429). Please try again after the quota resets (1:30 PM IST).',
    this.retryAfterSeconds = 120,
  ]);

  final String message;
  final int retryAfterSeconds;

  @override
  String toString() => message;
}

/// Default freshness windows for semi-static catalog/config collections.
/// Keeping these cached locally avoids burning Spark free-tier reads (50k/day).
abstract final class FirestoreCacheTtl {
  static const Duration categories = Duration(hours: 6);
  static const Duration faqs = Duration(hours: 6);
  static const Duration legal = Duration(hours: 6);
  static const Duration indiaLocations = Duration(hours: 24);
  static const Duration appConfig = Duration(hours: 1);
  static const Duration banners = Duration(hours: 1);
  static const Duration sales = Duration(hours: 1);
  static const Duration products = Duration(minutes: 30);
  static const Duration productDetail = Duration(minutes: 15);
  static const Duration reviews = Duration(minutes: 15);
}

class _MemEntry {
  _MemEntry(this.value, this.storedAt);
  final dynamic value;
  final DateTime storedAt;
}

/// Centralized Firestore free-tier optimizer:
/// 1. In-memory + SharedPreferences timestamped cache (`Source.cache` when fresh).
/// 2. Global `resource-exhausted` (429) circuit breaker with exponential backoff.
/// 3. Graceful stale-cache fallback during temporary/daily quota exhaustion.
abstract final class FirestoreQuotaGuard {
  static const String _tsPrefix = 'rentiq_fs_ts_';
  static const String _blockedUntilKey = 'rentiq_fs_quota_blocked_until';
  static const List<int> _backoffSeconds = [120, 300, 600, 900];

  static final Map<String, _MemEntry> _memCache = {};
  static DateTime? _blockedUntil;
  static int _consecutiveQuotaErrors = 0;

  static bool isQuotaError(Object error) {
    if (error is FirestoreQuotaException) return true;
    if (error is FirebaseException) {
      if (error.code == 'resource-exhausted') return true;
      final msg = (error.message ?? '').toLowerCase();
      if (msg.contains('quota exceeded') || msg.contains('429')) return true;
    }
    final text = error.toString().toLowerCase();
    return text.contains('resource-exhausted') ||
        text.contains('resourceexhausted') ||
        text.contains('quota exceeded') ||
        text.contains('429');
  }

  static bool get isQuotaBlocked {
    final until = _blockedUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  static int get retryAfterSeconds {
    final until = _blockedUntil;
    if (until == null) return 0;
    final diff = until.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  /// Trips the global quota circuit breaker with exponential backoff (2m -> 5m -> 10m -> 15m).
  static void recordQuotaError() {
    final idx = _consecutiveQuotaErrors.clamp(0, _backoffSeconds.length - 1);
    final waitSecs = _backoffSeconds[idx];
    _consecutiveQuotaErrors =
        (_consecutiveQuotaErrors + 1).clamp(0, _backoffSeconds.length);
    _blockedUntil = DateTime.now().add(Duration(seconds: waitSecs));
    unawaited(_persistBlockedUntil(_blockedUntil!));
    debugPrint(
      'FirestoreQuotaGuard: quota exhausted (429); pausing server reads for ${waitSecs}s.',
    );
  }

  static void recordSuccess() {
    if (_blockedUntil != null || _consecutiveQuotaErrors != 0) {
      _blockedUntil = null;
      _consecutiveQuotaErrors = 0;
      unawaited(_clearBlockedUntil());
    }
  }

  static Future<void> _hydrateBlockedUntil() async {
    if (_blockedUntil != null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final ms = prefs.getInt(_blockedUntilKey);
      if (ms != null) {
        final until = DateTime.fromMillisecondsSinceEpoch(ms);
        if (DateTime.now().isBefore(until)) {
          _blockedUntil = until;
        } else {
          await prefs.remove(_blockedUntilKey);
        }
      }
    } catch (_) {
      // Headless tests may lack SharedPreferences channel.
    }
  }

  static Future<void> _persistBlockedUntil(DateTime until) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_blockedUntilKey, until.millisecondsSinceEpoch);
    } catch (_) {}
  }

  static Future<void> _clearBlockedUntil() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_blockedUntilKey);
    } catch (_) {}
  }

  static Future<bool> _isFreshOnDisk(String key, Duration ttl) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ms = prefs.getInt('$_tsPrefix$key');
      if (ms == null) return false;
      final fetchedAt = DateTime.fromMillisecondsSinceEpoch(ms);
      return DateTime.now().difference(fetchedAt) < ttl;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _markFetched(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('$_tsPrefix$key', DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  /// Invalidates one cache key (e.g. during manual pull-to-refresh).
  static Future<void> invalidate(String key) async {
    _memCache.remove(key);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_tsPrefix$key');
    } catch (_) {}
  }

  /// Invalidates cache keys matching [prefix] (e.g. user-scoped keys on logout)
  /// without wiping public catalog cache.
  static Future<void> invalidatePrefix(String prefix) async {
    _memCache.removeWhere((k, _) => k.startsWith(prefix));
    try {
      final prefs = await SharedPreferences.getInstance();
      final fullPrefix = '$_tsPrefix$prefix';
      for (final key in prefs.getKeys().where((k) => k.startsWith(fullPrefix)).toList()) {
        await prefs.remove(key);
      }
    } catch (_) {}
  }

  /// Reads a cached value synchronously if still fresh in memory.
  static T? peekMemory<T>(String key, Duration ttl) {
    final entry = _memCache[key];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.storedAt) >= ttl) return null;
    return entry.value is T ? entry.value as T : null;
  }

  @visibleForTesting
  static void resetForTesting() {
    _memCache.clear();
    _blockedUntil = null;
    _consecutiveQuotaErrors = 0;
  }

  static Future<QuerySnapshot<Map<String, dynamic>>> _getQueryWithSource(
    Query<Map<String, dynamic>> query,
    Source source,
  ) async {
    try {
      return await query.get(GetOptions(source: source));
    } on UnimplementedError {
      return query.get();
    } on UnsupportedError {
      return query.get();
    }
  }

  static Future<DocumentSnapshot<Map<String, dynamic>>> _getDocWithSource(
    DocumentReference<Map<String, dynamic>> ref,
    Source source,
  ) async {
    try {
      return await ref.get(GetOptions(source: source));
    } on UnimplementedError {
      return ref.get();
    } on UnsupportedError {
      return ref.get();
    }
  }

  /// Cache-first query helper:
  /// 1. Returns fresh in-memory data (0 reads).
  /// 2. If fetched within [ttl], reads from Firestore local persistence (`Source.cache`, 0 server reads).
  /// 3. If quota circuit breaker is open, serves stale `Source.cache` (if available) or throws [FirestoreQuotaException].
  /// 4. Otherwise queries server once, records timestamp, and falls back to `Source.cache` on 429.
  static Future<List<T>> getCollectionCached<T>({
    required String cacheKey,
    required Duration ttl,
    required Query<Map<String, dynamic>> query,
    required List<T> Function(QuerySnapshot<Map<String, dynamic>> snap) mapSnapshot,
    bool forceRefresh = false,
  }) async {
    await _hydrateBlockedUntil();

    if (!forceRefresh) {
      final mem = _memCache[cacheKey];
      if (mem != null && DateTime.now().difference(mem.storedAt) < ttl) {
        return List<T>.from(mem.value as List<T>);
      }
      if (await _isFreshOnDisk(cacheKey, ttl)) {
        try {
          final cachedSnap = await _getQueryWithSource(query, Source.cache);
          if (cachedSnap.docs.isNotEmpty) {
            final items = mapSnapshot(cachedSnap);
            _memCache[cacheKey] = _MemEntry(items, DateTime.now());
            return items;
          }
        } catch (_) {
          // Cache miss or unsupported web tab persistence; fall through to server.
        }
      }
    }

    if (isQuotaBlocked) {
      final stale = await _readStaleCollection(cacheKey, query, mapSnapshot);
      if (stale != null) return stale;
      throw FirestoreQuotaException(
        'Firestore daily free-tier quota exceeded (429). Please retry in ${retryAfterSeconds}s or after reset (1:30 PM IST).',
        retryAfterSeconds,
      );
    }

    try {
      final snap = await _getQueryWithSource(query, Source.server);
      recordSuccess();
      final items = mapSnapshot(snap);
      _memCache[cacheKey] = _MemEntry(items, DateTime.now());
      await _markFetched(cacheKey);
      return items;
    } catch (err) {
      if (isQuotaError(err)) {
        recordQuotaError();
        final stale = await _readStaleCollection(cacheKey, query, mapSnapshot);
        if (stale != null) return stale;
        throw FirestoreQuotaException(
          'Firestore daily free-tier quota exceeded (429). Please try again after the quota resets (1:30 PM IST).',
          retryAfterSeconds,
        );
      }
      // On transient offline errors, prefer cached copy if available.
      if (err is FirebaseException &&
          (err.code == 'unavailable' || err.code == 'deadline-exceeded')) {
        final stale = await _readStaleCollection(cacheKey, query, mapSnapshot);
        if (stale != null) return stale;
      }
      rethrow;
    }
  }

  static Future<List<T>?> _readStaleCollection<T>(
    String cacheKey,
    Query<Map<String, dynamic>> query,
    List<T> Function(QuerySnapshot<Map<String, dynamic>> snap) mapSnapshot,
  ) async {
    final mem = _memCache[cacheKey];
    if (mem != null) return List<T>.from(mem.value as List<T>);
    try {
      final cachedSnap = await _getQueryWithSource(query, Source.cache);
      if (cachedSnap.docs.isNotEmpty) {
        final items = mapSnapshot(cachedSnap);
        _memCache[cacheKey] = _MemEntry(items, DateTime.now());
        return items;
      }
    } catch (_) {}
    return null;
  }

  /// Cache-first document helper mirroring [getCollectionCached] semantics.
  static Future<T?> getDocCached<T>({
    required String cacheKey,
    required Duration ttl,
    required DocumentReference<Map<String, dynamic>> docRef,
    required T? Function(DocumentSnapshot<Map<String, dynamic>> snap) mapSnapshot,
    bool forceRefresh = false,
  }) async {
    await _hydrateBlockedUntil();

    if (!forceRefresh) {
      final mem = _memCache[cacheKey];
      if (mem != null && DateTime.now().difference(mem.storedAt) < ttl) {
        return mem.value as T?;
      }
      if (await _isFreshOnDisk(cacheKey, ttl)) {
        try {
          final cachedSnap = await _getDocWithSource(docRef, Source.cache);
          if (cachedSnap.exists) {
            final value = mapSnapshot(cachedSnap);
            _memCache[cacheKey] = _MemEntry(value, DateTime.now());
            return value;
          }
        } catch (_) {}
      }
    }

    if (isQuotaBlocked) {
      final stale = await _readStaleDoc(cacheKey, docRef, mapSnapshot);
      if (stale.$1) return stale.$2;
      throw FirestoreQuotaException(
        'Firestore daily free-tier quota exceeded (429). Please retry in ${retryAfterSeconds}s or after reset (1:30 PM IST).',
        retryAfterSeconds,
      );
    }

    try {
      final snap = await _getDocWithSource(docRef, Source.server);
      recordSuccess();
      final value = mapSnapshot(snap);
      _memCache[cacheKey] = _MemEntry(value, DateTime.now());
      await _markFetched(cacheKey);
      return value;
    } catch (err) {
      if (isQuotaError(err)) {
        recordQuotaError();
        final stale = await _readStaleDoc(cacheKey, docRef, mapSnapshot);
        if (stale.$1) return stale.$2;
        throw FirestoreQuotaException(
          'Firestore daily free-tier quota exceeded (429). Please try again after the quota resets (1:30 PM IST).',
          retryAfterSeconds,
        );
      }
      if (err is FirebaseException &&
          (err.code == 'unavailable' || err.code == 'deadline-exceeded')) {
        final stale = await _readStaleDoc(cacheKey, docRef, mapSnapshot);
        if (stale.$1) return stale.$2;
      }
      rethrow;
    }
  }

  static Future<(bool, T?)> _readStaleDoc<T>(
    String cacheKey,
    DocumentReference<Map<String, dynamic>> docRef,
    T? Function(DocumentSnapshot<Map<String, dynamic>> snap) mapSnapshot,
  ) async {
    if (_memCache.containsKey(cacheKey)) {
      return (true, _memCache[cacheKey]!.value as T?);
    }
    try {
      final cachedSnap = await _getDocWithSource(docRef, Source.cache);
      if (cachedSnap.exists) {
        final value = mapSnapshot(cachedSnap);
        _memCache[cacheKey] = _MemEntry(value, DateTime.now());
        return (true, value);
      }
    } catch (_) {}
    return (false, null);
  }
}
