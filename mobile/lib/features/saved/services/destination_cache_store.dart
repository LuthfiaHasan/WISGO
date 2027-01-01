import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../fair_price/data/models/fair_price_tariff_model.dart';

class DestinationCacheSnapshot {
  final List<SavedDestinationModel> destinations;
  final DateTime? syncedAt;

  const DestinationCacheSnapshot({
    required this.destinations,
    required this.syncedAt,
  });

  bool get hasData => destinations.isNotEmpty;

  String get formattedSyncedAt {
    final dt = syncedAt?.toLocal();
    if (dt == null) return '';
    String pad(int v) => v.toString().padLeft(2, '0');
    return '${pad(dt.day)}/${pad(dt.month)}/${dt.year} ${pad(dt.hour)}:${pad(dt.minute)}';
  }
}

/// Cache lokal (SharedPreferences) berisi respons JSON asli dari
/// `GET /api/v1/destinations` agar mode offline menampilkan data resmi database
/// hasil sinkronisasi terakhir, bukan data hardcoded/dummy.
class DestinationCacheStore {
  static const String storageKey = 'wisgo_cached_destinations_v1';

  static Future<DestinationCacheSnapshot> loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.trim().isEmpty) {
        return const DestinationCacheSnapshot(
          destinations: <SavedDestinationModel>[],
          syncedAt: null,
        );
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const DestinationCacheSnapshot(
          destinations: <SavedDestinationModel>[],
          syncedAt: null,
        );
      }
      final rawList = decoded['destinations'];
      final syncedAt = DateTime.tryParse(
        (decoded['synced_at'] ?? '').toString().trim(),
      );
      if (rawList is! List || rawList.isEmpty) {
        return DestinationCacheSnapshot(
          destinations: const <SavedDestinationModel>[],
          syncedAt: syncedAt,
        );
      }
      final parsed = SavedDestinationModel.fromBackendList(rawList);
      return DestinationCacheSnapshot(
        destinations: parsed,
        syncedAt: syncedAt,
      );
    } catch (_) {
      return const DestinationCacheSnapshot(
        destinations: <SavedDestinationModel>[],
        syncedAt: null,
      );
    }
  }

  static Future<DateTime?> saveCache(
    List<dynamic> rawJsonList, {
    DateTime? syncedAt,
  }) async {
    final now = (syncedAt ?? DateTime.now()).toUtc();
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode(<String, dynamic>{
        'synced_at': now.toIso8601String(),
        'destinations': rawJsonList,
      });
      final ok = await prefs.setString(storageKey, payload);
      return ok ? now : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (_) {}
  }
}
