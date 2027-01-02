import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Titik koordinat GPS sementara yang direkam di lapangan (offline-safe)
/// untuk dilanjutkan menjadi usulan destinasi saat pengguna punya waktu/sinyal.
class SavedProposalPoint {
  final String id;
  final double latitude;
  final double longitude;
  final DateTime savedAt;
  final String note;

  const SavedProposalPoint({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.savedAt,
    this.note = '',
  });

  String get formattedCoordinates =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';

  String get formattedSavedAt {
    final local = savedAt.toLocal();
    String pad(int v) => v.toString().padLeft(2, '0');
    return '${pad(local.day)}/${pad(local.month)}/${local.year} ${pad(local.hour)}:${pad(local.minute)}';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'latitude': latitude,
        'longitude': longitude,
        'saved_at': savedAt.toUtc().toIso8601String(),
        'note': note,
      };

  static SavedProposalPoint? fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final lat = (json['latitude'] as num?)?.toDouble();
    final lng = (json['longitude'] as num?)?.toDouble();
    final savedAtRaw = (json['saved_at'] ?? '').toString().trim();
    final parsedDate = DateTime.tryParse(savedAtRaw);
    if (id.isEmpty ||
        lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        parsedDate == null) {
      return null;
    }
    final note = (json['note'] ?? '').toString().trim();
    return SavedProposalPoint(
      id: id,
      latitude: lat,
      longitude: lng,
      savedAt: parsedDate,
      note: note,
    );
  }
}

/// Penyimpanan cache lokal (per-perangkat) berbasis SharedPreferences untuk
/// titik lokasi sementara usulan destinasi. Tidak menyentuh backend / database.
class SavedProposalPointsStore {
  static const String storageKey = 'wisgo_saved_proposal_points_v1';
  // shortcut: capped at 20 local points in SharedPreferences; migrate to local SQLite if offline queues grow larger.
  static const int maxPoints = 20;
  static const int maxNoteLength = 80;

  static Future<List<SavedProposalPoint>> loadPoints() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.trim().isEmpty) return const <SavedProposalPoint>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <SavedProposalPoint>[];
      final items = <SavedProposalPoint>[];
      for (final entry in decoded) {
        if (entry is Map) {
          final parsed = SavedProposalPoint.fromJson(
            Map<String, dynamic>.from(entry),
          );
          if (parsed != null) items.add(parsed);
        }
      }
      return items;
    } catch (_) {
      return const <SavedProposalPoint>[];
    }
  }

  static Future<SavedProposalPoint> savePoint({
    required double latitude,
    required double longitude,
    String note = '',
    DateTime? savedAt,
  }) async {
    final now = savedAt ?? DateTime.now();
    final cleanNote = note.trim().length > maxNoteLength
        ? note.trim().substring(0, maxNoteLength)
        : note.trim();
    final point = SavedProposalPoint(
      id: 'pt-${now.microsecondsSinceEpoch}',
      latitude: latitude,
      longitude: longitude,
      savedAt: now,
      note: cleanNote,
    );

    final current = List<SavedProposalPoint>.from(await loadPoints());
    current.insert(0, point);
    if (current.length > maxPoints) {
      current.removeRange(maxPoints, current.length);
    }
    await _writePoints(current);
    return point;
  }

  static Future<void> deletePoint(String id) async {
    final target = id.trim();
    if (target.isEmpty) return;
    final current = List<SavedProposalPoint>.from(await loadPoints());
    current.removeWhere((p) => p.id == target);
    await _writePoints(current);
  }

  static Future<void> _writePoints(List<SavedProposalPoint> points) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(points.map((p) => p.toJson()).toList());
      await prefs.setString(storageKey, encoded);
    } catch (_) {
      // Aman saat widget test tanpa plugin SharedPreferences
    }
  }
}
