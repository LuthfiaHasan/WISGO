import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/config/mapbox_config.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../map_explore_shunlu/services/osrm_route_service.dart';
import '../../models/destination_model.dart';
import 'offline_tile_store.dart';

/// Satu langkah panduan arah belokan (Turn-by-Turn) yang disimpan permanen untuk Mode Offline.
class CachedOfflineRouteStep {
  final String instructionId;
  final String instructionEn;
  final String roadName;
  final double distanceMeters;

  const CachedOfflineRouteStep({
    required this.instructionId,
    required this.instructionEn,
    required this.roadName,
    required this.distanceMeters,
  });

  String get instruction => AppLocale.isEn ? instructionEn : instructionId;

  String get formattedDistance {
    if (distanceMeters >= 1000) {
      return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
    }
    return '${distanceMeters.round()} m';
  }

  Map<String, dynamic> toJson() => {
        'instruction_id': instructionId,
        'instruction_en': instructionEn,
        'road_name': roadName,
        'distance_meters': distanceMeters,
      };

  factory CachedOfflineRouteStep.fromJson(Map<String, dynamic> json) {
    return CachedOfflineRouteStep(
      instructionId: json['instruction_id'] as String? ?? 'Lanjutkan perjalanan',
      instructionEn: json['instruction_en'] as String? ?? 'Continue',
      roadName: json['road_name'] as String? ?? '',
      distanceMeters: (json['distance_meters'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Rute jalan raya OSRM yang diunduh saat online dan disimpan permanen agar tetap terlihat saat offline.
class CachedOfflineRoute {
  final LatLng origin;
  final LatLng destination;
  final List<LatLng> points;
  final double distanceKm;
  final int durationMinutes;
  final List<CachedOfflineRouteStep> steps;
  final DateTime cachedAt;

  const CachedOfflineRoute({
    required this.origin,
    required this.destination,
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
    required this.steps,
    required this.cachedAt,
  });

  String get formattedDistance => '${distanceKm.toStringAsFixed(1)} km';

  String get formattedDuration {
    if (durationMinutes >= 60) {
      final h = durationMinutes ~/ 60;
      final m = durationMinutes % 60;
      return m > 0 ? '$h jam $m mnt' : '$h jam';
    }
    return '$durationMinutes mnt';
  }

  static List<LatLng> _downsamplePoints(List<LatLng> raw, {int maxPoints = 220}) {
    if (raw.length <= maxPoints) return raw;
    final out = <LatLng>[raw.first];
    final step = (raw.length - 1) / (maxPoints - 1);
    for (int i = 1; i < maxPoints - 1; i++) {
      final idx = (i * step).round().clamp(1, raw.length - 2);
      out.add(raw[idx]);
    }
    out.add(raw.last);
    return out;
  }

  static double _round5(double v) => (v * 100000).round() / 100000.0;

  factory CachedOfflineRoute.fromRoadRouteOption({
    required LatLng origin,
    required LatLng destination,
    required RoadRouteOption option,
  }) {
    final compactPoints = _downsamplePoints(option.points);
    return CachedOfflineRoute(
      origin: origin,
      destination: destination,
      points: compactPoints,
      distanceKm: option.distanceKm,
      durationMinutes: option.durationMinutes,
      steps: option.steps
          .take(25)
          .map(
            (s) => CachedOfflineRouteStep(
              instructionId: s.instructionId,
              instructionEn: s.instructionEn,
              roadName: s.roadName,
              distanceMeters: s.distanceMeters,
            ),
          )
          .toList(),
      cachedAt: DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'origin': [_round5(origin.latitude), _round5(origin.longitude)],
        'destination': [
          _round5(destination.latitude),
          _round5(destination.longitude),
        ],
        'points': points
            .map((p) => [_round5(p.latitude), _round5(p.longitude)])
            .toList(),
        'distance_km': distanceKm,
        'duration_minutes': durationMinutes,
        'steps': steps.map((s) => s.toJson()).toList(),
        'cached_at': cachedAt.toIso8601String(),
      };

  factory CachedOfflineRoute.fromJson(Map<String, dynamic> json) {
    LatLng parsePair(dynamic raw, LatLng fallback) {
      if (raw is List && raw.length >= 2) {
        return LatLng(
          (raw[0] as num).toDouble(),
          (raw[1] as num).toDouble(),
        );
      }
      return fallback;
    }

    final rawPoints = (json['points'] as List<dynamic>? ?? const []);
    final parsedPoints = <LatLng>[];
    for (final p in rawPoints) {
      if (p is List && p.length >= 2) {
        parsedPoints.add(
          LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
        );
      }
    }
    final rawSteps = (json['steps'] as List<dynamic>? ?? const []);
    return CachedOfflineRoute(
      origin: parsePair(
        json['origin'],
        NetworkGpsMonitorService.kDefaultPadangPosition,
      ),
      destination: parsePair(
        json['destination'],
        NetworkGpsMonitorService.kDefaultPadangPosition,
      ),
      points: parsedPoints,
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0.0,
      durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 0,
      steps: rawSteps
          .whereType<Map<String, dynamic>>()
          .map(CachedOfflineRouteStep.fromJson)
          .toList(),
      cachedAt: DateTime.tryParse(json['cached_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// Satu Pos / Checkpoint penting di sepanjang jalur jalan kaki / trekking wisata terpencil.
class OfflineTrailCheckpoint {
  final String name;
  final String type; // trailhead | checkpoint | water | danger | destination
  final LatLng point;
  final double kmFromStart;
  final String note;

  const OfflineTrailCheckpoint({
    required this.name,
    required this.type,
    required this.point,
    required this.kmFromStart,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'type': type,
        'lat': point.latitude,
        'lng': point.longitude,
        'km_from_start': kmFromStart,
        'note': note,
      };

  factory OfflineTrailCheckpoint.fromJson(Map<String, dynamic> json) {
    return OfflineTrailCheckpoint(
      name: json['name'] as String? ?? 'Pos Trekking',
      type: json['type'] as String? ?? 'checkpoint',
      point: LatLng(
        (json['lat'] as num?)?.toDouble() ?? -0.55,
        (json['lng'] as num?)?.toDouble() ?? 100.45,
      ),
      kmFromStart: (json['km_from_start'] as num?)?.toDouble() ?? 0.0,
      note: json['note'] as String? ?? '',
    );
  }
}

/// Jalur Trekking Kurasi (Tahap 2: Jalan Kaki dari Posko / Parkiran Terakhir menuju Destinasi).
/// Tersimpan 100% permanen di HP untuk navigasi hutan/lembah tanpa sinyal + Off-Trail Alert.
class CachedTrekkingTrail {
  final String id;
  final String destinationId;
  final String trailName;
  final String trailheadName;
  final LatLng trailhead;
  final double distanceKm;
  final int estimatedWalkMinutes;
  final int elevationGainM;
  final String difficulty;
  final bool guideRequired;
  final String waterSourcesNote;
  final String safetyNotes;
  final List<LatLng> waypoints;
  final List<OfflineTrailCheckpoint> checkpoints;

  const CachedTrekkingTrail({
    required this.id,
    required this.destinationId,
    required this.trailName,
    required this.trailheadName,
    required this.trailhead,
    required this.distanceKm,
    required this.estimatedWalkMinutes,
    this.elevationGainM = 0,
    this.difficulty = 'Sedang',
    this.guideRequired = false,
    this.waterSourcesNote = '',
    this.safetyNotes = '',
    required this.waypoints,
    required this.checkpoints,
  });

  String get formattedDuration {
    if (estimatedWalkMinutes >= 60) {
      final h = estimatedWalkMinutes ~/ 60;
      final m = estimatedWalkMinutes % 60;
      return m > 0 ? '$h jam $m mnt jalan kaki' : '$h jam jalan kaki';
    }
    return '$estimatedWalkMinutes mnt jalan kaki';
  }

  /// Menghitung titik terdekat di sepanjang segmen jalur setapak & jarak deviasi (meter)
  /// untuk memicu **Off-Trail Alert** bila wisatawan melenceng > 60 meter dari jalur.
  ({LatLng nearestPoint, double distanceMeters}) nearestPointAndDistanceMeters(
    LatLng pos,
  ) {
    if (waypoints.isEmpty) {
      return (
        nearestPoint: trailhead,
        distanceMeters:
            NetworkGpsMonitorService.distanceKmBetween(pos, trailhead) * 1000.0,
      );
    }
    if (waypoints.length == 1) {
      return (
        nearestPoint: waypoints.first,
        distanceMeters:
            NetworkGpsMonitorService.distanceKmBetween(pos, waypoints.first) *
                1000.0,
      );
    }

    LatLng bestPoint = waypoints.first;
    double bestDistM = double.infinity;
    final cosLat = math.cos(pos.latitude * math.pi / 180.0).abs().clamp(0.2, 1.0);

    for (int i = 0; i < waypoints.length - 1; i++) {
      final a = waypoints[i];
      final b = waypoints[i + 1];

      // Proyeksi lokal Euclidean berbobot cos(lat) (akurat hingga <1m di skala <50km)
      final ax = a.longitude * cosLat;
      final ay = a.latitude;
      final bx = b.longitude * cosLat;
      final by = b.latitude;
      final px = pos.longitude * cosLat;
      final py = pos.latitude;

      final dx = bx - ax;
      final dy = by - ay;
      final lenSq = dx * dx + dy * dy;
      final t = lenSq == 0
          ? 0.0
          : (((px - ax) * dx + (py - ay) * dy) / lenSq).clamp(0.0, 1.0);

      final proj = LatLng(
        a.latitude + t * (b.latitude - a.latitude),
        a.longitude + t * (b.longitude - a.longitude),
      );
      final distM =
          NetworkGpsMonitorService.distanceKmBetween(pos, proj) * 1000.0;
      if (distM < bestDistM) {
        bestDistM = distM;
        bestPoint = proj;
      }
    }
    return (nearestPoint: bestPoint, distanceMeters: bestDistM);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'destination_id': destinationId,
        'trail_name': trailName,
        'trailhead_name': trailheadName,
        'trailhead_lat': trailhead.latitude,
        'trailhead_lng': trailhead.longitude,
        'distance_km': distanceKm,
        'estimated_walk_minutes': estimatedWalkMinutes,
        'elevation_gain_m': elevationGainM,
        'difficulty': difficulty,
        'guide_required': guideRequired,
        'water_sources_note': waterSourcesNote,
        'safety_notes': safetyNotes,
        'waypoints': waypoints.map((p) => [p.latitude, p.longitude]).toList(),
        'checkpoints': checkpoints.map((c) => c.toJson()).toList(),
      };

  factory CachedTrekkingTrail.fromJson(Map<String, dynamic> json) {
    final rawWp = json['waypoints'] as List<dynamic>? ?? const [];
    final parsedWp = <LatLng>[];
    for (final p in rawWp) {
      if (p is List && p.length >= 2) {
        parsedWp.add(
          LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
        );
      }
    }
    final rawCp = json['checkpoints'] as List<dynamic>? ?? const [];
    final parsedCp = rawCp
        .whereType<Map<String, dynamic>>()
        .map(OfflineTrailCheckpoint.fromJson)
        .toList();
    final thLat = (json['trailhead_lat'] as num?)?.toDouble() ??
        (parsedWp.isNotEmpty ? parsedWp.first.latitude : -0.55);
    final thLng = (json['trailhead_lng'] as num?)?.toDouble() ??
        (parsedWp.isNotEmpty ? parsedWp.first.longitude : 100.45);
    return CachedTrekkingTrail(
      id: json['id'] as String? ?? 'trail-curated',
      destinationId: json['destination_id'] as String? ?? '',
      trailName: json['trail_name'] as String? ?? 'Jalur Trekking Wisata',
      trailheadName:
          json['trailhead_name'] as String? ?? 'Posko / Parkiran Terakhir',
      trailhead: LatLng(thLat, thLng),
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 1.5,
      estimatedWalkMinutes:
          (json['estimated_walk_minutes'] as num?)?.toInt() ?? 35,
      elevationGainM: (json['elevation_gain_m'] as num?)?.toInt() ?? 0,
      difficulty: json['difficulty'] as String? ?? 'Sedang',
      guideRequired: json['guide_required'] as bool? ?? false,
      waterSourcesNote: json['water_sources_note'] as String? ?? '',
      safetyNotes: json['safety_notes'] as String? ?? '',
      waypoints: parsedWp,
      checkpoints: parsedCp,
    );
  }
}

/// 3 pilihan gaya peta Mapbox yang dapat diunduh & dipakai saat offline.
/// Default ringan: `medan` (kontur wisata alam & jalan). Pengguna dapat memilih
/// 1 gaya (hemat memori) atau kombinasi 2–3 gaya sekaligus.
enum OfflineMapStyle {
  jalan(
    key: 'jalan',
    label: 'Jalan',
    shortDesc: 'Ringan • Jalan & nama lokasi',
    icon: Icons.map_rounded,
    avgTileKb: 16.0,
  ),
  medan(
    key: 'medan',
    label: 'Medan',
    shortDesc: 'Kontur gunung & wisata alam',
    icon: Icons.terrain_rounded,
    avgTileKb: 20.0,
  ),
  satelit(
    key: 'satelit',
    label: 'Satelit',
    shortDesc: 'Citra bumi • ukuran lebih besar',
    icon: Icons.satellite_alt_rounded,
    avgTileKb: 34.0,
  );

  const OfflineMapStyle({
    required this.key,
    required this.label,
    required this.shortDesc,
    required this.icon,
    required this.avgTileKb,
  });

  final String key;
  final String label;
  final String shortDesc;
  final IconData icon;
  final double avgTileKb;

  String get tileUrlTemplate {
    switch (this) {
      case OfflineMapStyle.jalan:
        return MapboxConfig.streetsTileUrl;
      case OfflineMapStyle.medan:
        return MapboxConfig.outdoorsTileUrl;
      case OfflineMapStyle.satelit:
        return MapboxConfig.satelliteStreetsTileUrl;
    }
  }

  static OfflineMapStyle fromKey(String raw) {
    final k = raw.trim().toLowerCase();
    for (final s in OfflineMapStyle.values) {
      if (s.key == k) return s;
    }
    return OfflineMapStyle.medan;
  }
}

/// Katalog wilayah siap unduh dari Backend Hybrid (`GET /api/v1/offline-maps/regions`).
class OfflineRegionPreset {
  final String id;
  final String name;
  final String regency;
  final String category;
  final String description;
  final String imageUrl;
  final String entryFee;
  final LatLng center;
  final double defaultRadiusKm;
  final bool isCurrentLocationPreset;
  final bool isBlankSpotZone;
  final String signalStatus;

  const OfflineRegionPreset({
    required this.id,
    required this.name,
    required this.regency,
    this.category = 'Alam & Geopark',
    this.description =
        'Peta offline & informasi lengkap destinasi siap diakses 100% tanpa sinyal.',
    required this.imageUrl,
    this.entryFee = 'Gratis',
    required this.center,
    this.defaultRadiusKm = 15.0,
    this.isCurrentLocationPreset = false,
    this.isBlankSpotZone = false,
    this.signalStatus = '4G Normal',
  });
}

/// Satu langkah panduan arah belokan (Turn-by-Turn) yang disimpan permanen untuk Mode Offline.
class CachedOfflineRouteStep {
  final String instructionId;
  final String instructionEn;
  final String roadName;
  final double distanceMeters;

  const CachedOfflineRouteStep({
    required this.instructionId,
    required this.instructionEn,
    required this.roadName,
    required this.distanceMeters,
  });

  String get instruction => AppLocale.isEn ? instructionEn : instructionId;

  String get formattedDistance {
    if (distanceMeters >= 1000) {
      return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
    }
    return '${distanceMeters.round()} m';
  }

  Map<String, dynamic> toJson() => {
        'instruction_id': instructionId,
        'instruction_en': instructionEn,
        'road_name': roadName,
        'distance_meters': distanceMeters,
      };

  factory CachedOfflineRouteStep.fromJson(Map<String, dynamic> json) {
    return CachedOfflineRouteStep(
      instructionId: json['instruction_id'] as String? ?? 'Lanjutkan perjalanan',
      instructionEn: json['instruction_en'] as String? ?? 'Continue',
      roadName: json['road_name'] as String? ?? '',
      distanceMeters: (json['distance_meters'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Rute jalan raya OSRM yang diunduh saat online dan disimpan permanen agar tetap terlihat saat offline.
class CachedOfflineRoute {
  final LatLng origin;
  final LatLng destination;
  final List<LatLng> points;
  final double distanceKm;
  final int durationMinutes;
  final List<CachedOfflineRouteStep> steps;
  final DateTime cachedAt;

  const CachedOfflineRoute({
    required this.origin,
    required this.destination,
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
    required this.steps,
    required this.cachedAt,
  });

  String get formattedDistance => '${distanceKm.toStringAsFixed(1)} km';

  String get formattedDuration {
    if (durationMinutes >= 60) {
      final h = durationMinutes ~/ 60;
      final m = durationMinutes % 60;
      return m > 0 ? '$h jam $m mnt' : '$h jam';
    }
    return '$durationMinutes mnt';
  }

  static List<LatLng> _downsamplePoints(List<LatLng> raw, {int maxPoints = 220}) {
    if (raw.length <= maxPoints) return raw;
    final out = <LatLng>[raw.first];
    final step = (raw.length - 1) / (maxPoints - 1);
    for (int i = 1; i < maxPoints - 1; i++) {
      final idx = (i * step).round().clamp(1, raw.length - 2);
      out.add(raw[idx]);
    }
    out.add(raw.last);
    return out;
  }

  static double _round5(double v) => (v * 100000).round() / 100000.0;

  factory CachedOfflineRoute.fromRoadRouteOption({
    required LatLng origin,
    required LatLng destination,
    required RoadRouteOption option,
  }) {
    final compactPoints = _downsamplePoints(option.points);
    return CachedOfflineRoute(
      origin: origin,
      destination: destination,
      points: compactPoints,
      distanceKm: option.distanceKm,
      durationMinutes: option.durationMinutes,
      steps: option.steps
          .take(25)
          .map(
            (s) => CachedOfflineRouteStep(
              instructionId: s.instructionId,
              instructionEn: s.instructionEn,
              roadName: s.roadName,
              distanceMeters: s.distanceMeters,
            ),
          )
          .toList(),
      cachedAt: DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'origin': [_round5(origin.latitude), _round5(origin.longitude)],
        'destination': [
          _round5(destination.latitude),
          _round5(destination.longitude),
        ],
        'points': points
            .map((p) => [_round5(p.latitude), _round5(p.longitude)])
            .toList(),
        'distance_km': distanceKm,
        'duration_minutes': durationMinutes,
        'steps': steps.map((s) => s.toJson()).toList(),
        'cached_at': cachedAt.toIso8601String(),
      };

  factory CachedOfflineRoute.fromJson(Map<String, dynamic> json) {
    LatLng parsePair(dynamic raw, LatLng fallback) {
      if (raw is List && raw.length >= 2) {
        return LatLng(
          (raw[0] as num).toDouble(),
          (raw[1] as num).toDouble(),
        );
      }
      return fallback;
    }

    final rawPoints = (json['points'] as List<dynamic>? ?? const []);
    final parsedPoints = <LatLng>[];
    for (final p in rawPoints) {
      if (p is List && p.length >= 2) {
        parsedPoints.add(
          LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
        );
      }
    }
    final rawSteps = (json['steps'] as List<dynamic>? ?? const []);
    return CachedOfflineRoute(
      origin: parsePair(
        json['origin'],
        NetworkGpsMonitorService.kDefaultPadangPosition,
      ),
      destination: parsePair(
        json['destination'],
        NetworkGpsMonitorService.kDefaultPadangPosition,
      ),
      points: parsedPoints,
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0.0,
      durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 0,
      steps: rawSteps
          .whereType<Map<String, dynamic>>()
          .map(CachedOfflineRouteStep.fromJson)
          .toList(),
      cachedAt: DateTime.tryParse(json['cached_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// Satu Pos / Checkpoint penting di sepanjang jalur jalan kaki / trekking wisata terpencil.
class OfflineTrailCheckpoint {
  final String name;
  final String type; // trailhead | checkpoint | water | danger | destination
  final LatLng point;
  final double kmFromStart;
  final String note;

  const OfflineTrailCheckpoint({
    required this.name,
    required this.type,
    required this.point,
    required this.kmFromStart,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'type': type,
        'lat': point.latitude,
        'lng': point.longitude,
        'km_from_start': kmFromStart,
        'note': note,
      };

  factory OfflineTrailCheckpoint.fromJson(Map<String, dynamic> json) {
    return OfflineTrailCheckpoint(
      name: json['name'] as String? ?? 'Pos Trekking',
      type: json['type'] as String? ?? 'checkpoint',
      point: LatLng(
        (json['lat'] as num?)?.toDouble() ?? -0.55,
        (json['lng'] as num?)?.toDouble() ?? 100.45,
      ),
      kmFromStart: (json['km_from_start'] as num?)?.toDouble() ?? 0.0,
      note: json['note'] as String? ?? '',
    );
  }
}

/// Jalur Trekking Kurasi (Tahap 2: Jalan Kaki dari Posko / Parkiran Terakhir menuju Destinasi).
/// Tersimpan 100% permanen di HP untuk navigasi hutan/lembah tanpa sinyal + Off-Trail Alert.
class CachedTrekkingTrail {
  final String id;
  final String destinationId;
  final String trailName;
  final String trailheadName;
  final LatLng trailhead;
  final double distanceKm;
  final int estimatedWalkMinutes;
  final int elevationGainM;
  final String difficulty;
  final bool guideRequired;
  final String waterSourcesNote;
  final String safetyNotes;
  final List<LatLng> waypoints;
  final List<OfflineTrailCheckpoint> checkpoints;

  const CachedTrekkingTrail({
    required this.id,
    required this.destinationId,
    required this.trailName,
    required this.trailheadName,
    required this.trailhead,
    required this.distanceKm,
    required this.estimatedWalkMinutes,
    this.elevationGainM = 0,
    this.difficulty = 'Sedang',
    this.guideRequired = false,
    this.waterSourcesNote = '',
    this.safetyNotes = '',
    required this.waypoints,
    required this.checkpoints,
  });

  String get formattedDuration {
    if (estimatedWalkMinutes >= 60) {
      final h = estimatedWalkMinutes ~/ 60;
      final m = estimatedWalkMinutes % 60;
      return m > 0 ? '$h jam $m mnt jalan kaki' : '$h jam jalan kaki';
    }
    return '$estimatedWalkMinutes mnt jalan kaki';
  }

  /// Menghitung titik terdekat di sepanjang segmen jalur setapak & jarak deviasi (meter)
  /// untuk memicu **Off-Trail Alert** bila wisatawan melenceng > 60 meter dari jalur.
  ({LatLng nearestPoint, double distanceMeters}) nearestPointAndDistanceMeters(
    LatLng pos,
  ) {
    if (waypoints.isEmpty) {
      return (
        nearestPoint: trailhead,
        distanceMeters:
            NetworkGpsMonitorService.distanceKmBetween(pos, trailhead) * 1000.0,
      );
    }
    if (waypoints.length == 1) {
      return (
        nearestPoint: waypoints.first,
        distanceMeters:
            NetworkGpsMonitorService.distanceKmBetween(pos, waypoints.first) *
                1000.0,
      );
    }

    LatLng bestPoint = waypoints.first;
    double bestDistM = double.infinity;
    final cosLat = math.cos(pos.latitude * math.pi / 180.0).abs().clamp(0.2, 1.0);

    for (int i = 0; i < waypoints.length - 1; i++) {
      final a = waypoints[i];
      final b = waypoints[i + 1];

      // Proyeksi lokal Euclidean berbobot cos(lat) (akurat hingga <1m di skala <50km)
      final ax = a.longitude * cosLat;
      final ay = a.latitude;
      final bx = b.longitude * cosLat;
      final by = b.latitude;
      final px = pos.longitude * cosLat;
      final py = pos.latitude;

      final dx = bx - ax;
      final dy = by - ay;
      final lenSq = dx * dx + dy * dy;
      final t = lenSq == 0
          ? 0.0
          : (((px - ax) * dx + (py - ay) * dy) / lenSq).clamp(0.0, 1.0);

      final proj = LatLng(
        a.latitude + t * (b.latitude - a.latitude),
        a.longitude + t * (b.longitude - a.longitude),
      );
      final distM =
          NetworkGpsMonitorService.distanceKmBetween(pos, proj) * 1000.0;
      if (distM < bestDistM) {
        bestDistM = distM;
        bestPoint = proj;
      }
    }
    return (nearestPoint: bestPoint, distanceMeters: bestDistM);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'destination_id': destinationId,
        'trail_name': trailName,
        'trailhead_name': trailheadName,
        'trailhead_lat': trailhead.latitude,
        'trailhead_lng': trailhead.longitude,
        'distance_km': distanceKm,
        'estimated_walk_minutes': estimatedWalkMinutes,
        'elevation_gain_m': elevationGainM,
        'difficulty': difficulty,
        'guide_required': guideRequired,
        'water_sources_note': waterSourcesNote,
        'safety_notes': safetyNotes,
        'waypoints': waypoints.map((p) => [p.latitude, p.longitude]).toList(),
        'checkpoints': checkpoints.map((c) => c.toJson()).toList(),
      };

  factory CachedTrekkingTrail.fromJson(Map<String, dynamic> json) {
    final rawWp = json['waypoints'] as List<dynamic>? ?? const [];
    final parsedWp = <LatLng>[];
    for (final p in rawWp) {
      if (p is List && p.length >= 2) {
        parsedWp.add(
          LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
        );
      }
    }
    final rawCp = json['checkpoints'] as List<dynamic>? ?? const [];
    final parsedCp = rawCp
        .whereType<Map<String, dynamic>>()
        .map(OfflineTrailCheckpoint.fromJson)
        .toList();
    final thLat = (json['trailhead_lat'] as num?)?.toDouble() ??
        (parsedWp.isNotEmpty ? parsedWp.first.latitude : -0.55);
    final thLng = (json['trailhead_lng'] as num?)?.toDouble() ??
        (parsedWp.isNotEmpty ? parsedWp.first.longitude : 100.45);
    return CachedTrekkingTrail(
      id: json['id'] as String? ?? 'trail-curated',
      destinationId: json['destination_id'] as String? ?? '',
      trailName: json['trail_name'] as String? ?? 'Jalur Trekking Wisata',
      trailheadName:
          json['trailhead_name'] as String? ?? 'Posko / Parkiran Terakhir',
      trailhead: LatLng(thLat, thLng),
      distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 1.5,
      estimatedWalkMinutes:
          (json['estimated_walk_minutes'] as num?)?.toInt() ?? 35,
      elevationGainM: (json['elevation_gain_m'] as num?)?.toInt() ?? 0,
      difficulty: json['difficulty'] as String? ?? 'Sedang',
      guideRequired: json['guide_required'] as bool? ?? false,
      waterSourcesNote: json['water_sources_note'] as String? ?? '',
      safetyNotes: json['safety_notes'] as String? ?? '',
      waypoints: parsedWp,
      checkpoints: parsedCp,
    );
  }
}

/// Katalog wilayah siap unduh dari Backend Hybrid (`GET /api/v1/offline-maps/regions`).
class OfflineRegionPreset {
  final String id;
  final String name;
  final String regency;
  final String category;
  final String description;
  final String imageUrl;
  final String entryFee;
  final LatLng center;
  final double defaultRadiusKm;
  final bool isCurrentLocationPreset;
  final bool isBlankSpotZone;
  final String signalStatus;

  const OfflineRegionPreset({
    required this.id,
    required this.name,
    required this.regency,
    this.category = 'Alam & Geopark',
    this.description =
        'Peta offline & informasi lengkap destinasi siap diakses 100% tanpa sinyal.',
    required this.imageUrl,
    this.entryFee = 'Gratis',
    required this.center,
    this.defaultRadiusKm = 15.0,
    this.isCurrentLocationPreset = false,
    this.isBlankSpotZone = false,
    this.signalStatus = '4G Normal',
  });
}


/// Data lengkap 1 lokasi/kawasan peta yang sudah disimpan untuk Mode Offline.
/// Menyimpan koordinat, radius cakupan (5–100 km), info wisata, rute OSRM offline,
/// status sinkronisasi Backend Hybrid, jumlah tile, & ukuran byte.
class DownloadedMapArea {
  final String id;
  final String name;
  final String regency;
  final String category;
  final String imageUrl;
  final String entryFee;
  final String description;
  final LatLng center;
  final double radiusKm;
  final int minZoom;
  final int maxZoom;
  final int tileCount;
  final int sizeBytes;
  final DateTime downloadedAt;
  final List<OfflineMapStyle> downloadedStyles;
  final bool needsLocalDownload;
  final bool syncedToBackend;
  final CachedOfflineRoute? cachedRoute;
  final CachedOfflineRoute? walkingRoute;
  final CachedTrekkingTrail? trekkingTrail;
  final String? emergencyTips;

  const DownloadedMapArea({
    required this.id,
    required this.name,
    this.regency = 'Sumatera Barat',
    this.category = 'Alam & Geopark',
    this.imageUrl = 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg',
    this.entryFee = 'Rp 10.000',
    this.description =
        'Peta offline & informasi lengkap destinasi siap diakses 100% tanpa sinyal.',
    required this.center,
    required this.radiusKm,
    this.minZoom = 10,
    this.maxZoom = 13,
    required this.tileCount,
    this.sizeBytes = 0,
    required this.downloadedAt,
    this.downloadedStyles = const [OfflineMapStyle.medan],
    this.needsLocalDownload = false,
    this.syncedToBackend = false,
    this.cachedRoute,
    this.walkingRoute,
    this.trekkingTrail,
    this.emergencyTips,
  });

  List<OfflineMapStyle> get effectiveStyles =>
      downloadedStyles.isEmpty ? const [OfflineMapStyle.medan] : downloadedStyles;

  String get stylesLabel => effectiveStyles.map((s) => s.label).join(' • ');

  double get sizeMb => sizeBytes > 0
      ? sizeBytes / (1024 * 1024)
      : (tileCount * 18.0) / 1024.0;

  bool get hasOfflineRoute =>
      cachedRoute != null && cachedRoute!.points.length >= 2;

  bool get hasTrekkingTrail =>
      trekkingTrail != null && trekkingTrail!.waypoints.length >= 2;

  bool get hasWalkingGuide =>
      hasTrekkingTrail ||
      (walkingRoute != null && walkingRoute!.points.length >= 2);

  DownloadedMapArea copyWith({
    String? id,
    String? name,
    String? regency,
    String? category,
    String? imageUrl,
    String? entryFee,
    String? description,
    LatLng? center,
    double? radiusKm,
    int? minZoom,
    int? maxZoom,
    int? tileCount,
    int? sizeBytes,
    DateTime? downloadedAt,
    List<OfflineMapStyle>? downloadedStyles,
    bool? needsLocalDownload,
    bool? syncedToBackend,
    CachedOfflineRoute? cachedRoute,
    CachedOfflineRoute? walkingRoute,
    CachedTrekkingTrail? trekkingTrail,
    String? emergencyTips,
  }) {
    return DownloadedMapArea(
      id: id ?? this.id,
      name: name ?? this.name,
      regency: regency ?? this.regency,
      category: category ?? this.category,
      imageUrl: imageUrl ?? this.imageUrl,
      entryFee: entryFee ?? this.entryFee,
      description: description ?? this.description,
      center: center ?? this.center,
      radiusKm: radiusKm ?? this.radiusKm,
      minZoom: minZoom ?? this.minZoom,
      maxZoom: maxZoom ?? this.maxZoom,
      tileCount: tileCount ?? this.tileCount,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      downloadedAt: downloadedAt ?? this.downloadedAt,
      downloadedStyles: downloadedStyles ?? this.downloadedStyles,
      needsLocalDownload: needsLocalDownload ?? this.needsLocalDownload,
      syncedToBackend: syncedToBackend ?? this.syncedToBackend,
      cachedRoute: cachedRoute ?? this.cachedRoute,
      walkingRoute: walkingRoute ?? this.walkingRoute,
      trekkingTrail: trekkingTrail ?? this.trekkingTrail,
      emergencyTips: emergencyTips ?? this.emergencyTips,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'regency': regency,
        'category': category,
        'image_url': imageUrl,
        'entry_fee': entryFee,
        'description': description,
        'center_lat': center.latitude,
        'center_lng': center.longitude,
        'radius_km': radiusKm,
        'min_zoom': minZoom,
        'max_zoom': maxZoom,
        'tile_count': tileCount,
        'size_bytes': sizeBytes,
        'downloaded_at': downloadedAt.toIso8601String(),
        'downloaded_styles': effectiveStyles.map((s) => s.key).toList(),
        'needs_local_download': needsLocalDownload,
        'synced_to_backend': syncedToBackend,
        if (cachedRoute != null) 'cached_route': cachedRoute!.toJson(),
        if (walkingRoute != null) 'walking_route': walkingRoute!.toJson(),
        if (trekkingTrail != null) 'trekking_trail': trekkingTrail!.toJson(),
        if (emergencyTips != null) 'emergency_tips': emergencyTips,
      };

  factory DownloadedMapArea.fromJson(Map<String, dynamic> json) {
    final routeRaw = json['cached_route'];
    final walkRaw = json['walking_route'];
    final trailRaw = json['trekking_trail'];
    final rawStyles = json['downloaded_styles'];
    final parsedStyles = rawStyles is List
        ? rawStyles
            .map((e) => OfflineMapStyle.fromKey(e.toString()))
            .toSet()
            .toList()
        : const [OfflineMapStyle.medan];
    return DownloadedMapArea(
      id: json['id'] as String? ?? json['area_id'] as String? ?? 'area-unknown',
      name: json['name'] as String? ??
          json['area_name'] as String? ??
          'Area Peta Offline',
      regency: json['regency'] as String? ?? 'Sumatera Barat',
      category: json['category'] as String? ?? 'Alam & Geopark',
      imageUrl: json['image_url'] as String? ??
          'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg',
      entryFee: json['entry_fee'] as String? ?? 'Gratis',
      description: json['description'] as String? ??
          'Peta offline & informasi lengkap destinasi siap diakses 100% tanpa sinyal.',
      center: LatLng(
        (json['center_lat'] as num?)?.toDouble() ?? -0.9471,
        (json['center_lng'] as num?)?.toDouble() ?? 100.4172,
      ),
      radiusKm: (json['radius_km'] as num?)?.toDouble() ?? 15.0,
      minZoom: (json['min_zoom'] as num?)?.toInt() ?? 10,
      maxZoom: (json['max_zoom'] as num?)?.toInt() ?? 13,
      tileCount: (json['tile_count'] as num?)?.toInt() ?? 0,
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
      downloadedAt:
          DateTime.tryParse(json['downloaded_at'] as String? ?? '') ??
              DateTime.now(),
      downloadedStyles:
          parsedStyles.isEmpty ? const [OfflineMapStyle.medan] : parsedStyles,
      needsLocalDownload: json['needs_local_download'] as bool? ?? false,
      syncedToBackend: json['synced_to_backend'] as bool? ?? false,
      cachedRoute: routeRaw is Map<String, dynamic>
          ? CachedOfflineRoute.fromJson(routeRaw)
          : null,
      walkingRoute: walkRaw is Map<String, dynamic>
          ? CachedOfflineRoute.fromJson(walkRaw)
          : null,
      trekkingTrail: trailRaw is Map<String, dynamic>
          ? CachedTrekkingTrail.fromJson(trailRaw)
          : null,
      emergencyTips: json['emergency_tips'] as String?,
    );
  }

  DestinationModel toDestinationModel() {
    return DestinationModel(
      id: id,
      name: name,
      category: category,
      cityRegency: regency,
      description: description,
      latitude: center.latitude,
      longitude: center.longitude,
      coverImage: imageUrl,
      crowdLevel: 'Sedang',
      distanceKm: 'Radius ${radiusKm.toStringAsFixed(0)} km',
      travelTime: hasOfflineRoute
          ? 'Rute ${cachedRoute!.formattedDistance} (${cachedRoute!.formattedDuration})'
          : 'Tersimpan Offline',
      entryFee: entryFee,
    );
  }
}

/// Layanan Unduh, Persistensi Lokal, & Cloud Sync Peta Offline Hybrid WISGO.
///
/// Fitur utama:
/// - **Local-First Permanen**: daftar peta terunduh + rute jalan raya OSRM disimpan di
///   `SharedPreferences`, sementara tile PNG disimpan di `OfflineTileStore`, sehingga
///   100% tetap muncul meski aplikasi ditutup-buka dalam keadaan offline total.
/// - **Backend Hybrid Cloud Sync**: otomatis terhubung ke `/api/v1/offline-maps/regions`,
///   `/api/v1/destinations/:id/offline-bundle`, serta `GET/POST/DELETE /api/v1/offline-maps/my-areas`.
/// - **Adaptive Zoom 5–100 km**: cakupan dari kawasan wisata hingga lintas provinsi Sumbar.
class OfflineMapTileService extends ChangeNotifier {
  OfflineMapTileService._();
  static final OfflineMapTileService instance = OfflineMapTileService._();

  static const String _prefsAreasKey = 'wisgo_offline_map_areas_v2';
  static const String _prefsBlankSpotConfigKey = 'wisgo_blank_spot_prefetch_v1';

  /// Pilihan radius cakupan peta offline (5 km hingga 100 km lintas provinsi)
  static const List<double> supportedRadiusOptionsKm = [
    5.0,
    15.0,
    30.0,
    50.0,
    100.0,
  ];

  /// Pilihan jarak pemicu sebelum pengguna masuk ke zona blank spot (km)
  static const List<double> supportedBlankSpotTriggerRadiiKm = [
    5.0,
    10.0,
    15.0,
    25.0,
    50.0,
  ];

  static const List<OfflineRegionPreset> _fallbackPresets = [
    OfflineRegionPreset(
      id: 'gps-current',
      name: 'Sekitar Lokasi Saya',
      regency: 'GPS Satelit Aktif',
      category: 'Lokasi Saat Ini',
      description:
          'Unduh peta di sekitar koordinat GPS posisi Anda saat ini untuk perjalanan tanpa sinyal.',
      imageUrl: 'assets/images/gambar_asli/16_taplau_pantai_padang.jpg',
      entryFee: 'Gratis',
      center: LatLng(-0.9471, 100.4172),
      defaultRadiusKm: 15.0,
      isCurrentLocationPreset: true,
    ),
    OfflineRegionPreset(
      id: 'dest-001',
      name: 'Lembah Harau & Tebing Granit',
      regency: 'Kab. Lima Puluh Kota',
      category: 'Alam & Geopark',
      imageUrl: 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg',
      entryFee: 'Rp 10.000',
      center: LatLng(-0.1025, 100.6710),
      defaultRadiusKm: 15.0,
      isBlankSpotZone: true,
      signalStatus: 'Sinyal Lemah (Lembah)',
    ),
    OfflineRegionPreset(
      id: 'dest-002',
      name: 'Bukittinggi, Ngarai Sianok & Maninjau',
      regency: 'Kota Bukittinggi & Kab. Agam',
      category: 'Budaya & Panorama',
      imageUrl: 'assets/images/gambar_asli/10_danau_maninjau_kelok_44.jpg',
      entryFee: 'Gratis',
      center: LatLng(-0.3052, 100.3692),
      defaultRadiusKm: 30.0,
      isBlankSpotZone: false,
      signalStatus: '4G Kuat (Area Kota)',
    ),
    OfflineRegionPreset(
      id: 'dest_nyarai',
      name: 'Hutan Gamaran & Air Terjun Nyarai',
      regency: 'Padang Pariaman',
      category: 'Alam & Trekking',
      imageUrl: 'assets/images/gambar_asli/06_air_terjun_nyarai.jpg',
      entryFee: 'Rp 30.000',
      center: LatLng(-0.6590, 100.3260),
      defaultRadiusKm: 15.0,
      isBlankSpotZone: true,
      signalStatus: 'Area Blank Spot',
    ),
    OfflineRegionPreset(
      id: 'dest_silokek',
      name: 'Geopark Nasional Silokek',
      regency: 'Sijunjung',
      category: 'Alam & Geopark',
      imageUrl: 'assets/images/gambar_asli/11_geopark_silokek.jpg',
      entryFee: 'Rp 10.000',
      center: LatLng(-0.6315, 100.9852),
      defaultRadiusKm: 15.0,
      isBlankSpotZone: true,
      signalStatus: 'Area Blank Spot',
    ),
    OfflineRegionPreset(
      id: 'dest-005',
      name: 'Kawasan Kepulauan Mandeh',
      regency: 'Kab. Pesisir Selatan',
      category: 'Bahari & Pulau',
      imageUrl: 'assets/images/gambar_asli/08_kawasan_mandeh.jpg',
      entryFee: 'Rp 15.000',
      center: LatLng(-1.2015, 100.4180),
      defaultRadiusKm: 30.0,
      isBlankSpotZone: true,
      signalStatus: 'Sinyal Lemah (Pulau/Pesisir)',
    ),
  ];

  /// URL aktif untuk unduh & baca ubin offline (Mapbox Outdoors jika token aktif,
  /// atau Voyager modern sebagai fallback bebas layar blank).
  static String get activeTileUrlTemplate => MapboxConfig.activeOfflineTileUrl;

  /// Alias kompatibilitas untuk referensi lama.
  static String get osmTileUrlTemplate => activeTileUrlTemplate;

  static const Map<String, String> _tileHeaders = {
    'User-Agent': 'WISGO-Sumbar-Mobile/1.0 (https://wisgo.id)',
  };

  bool _hydrated = false;
  bool _isSyncingCloud = false;
  bool _regionsLoadedFromBackend = false;
  int _cachedTileCount = 0;
  int _cachedTotalBytes = 0;
  bool _isDownloading = false;
  bool _cancelRequested = false;
  double _downloadProgress = 0.0;
  int _downloadedInSession = 0;
  int _totalInSession = 0;
  String _activeDownloadLabel = '';
  bool _blankSpotPrefetchEnabled = true;
  bool _blankSpotAutoDownloadSilent = false;
  double _blankSpotTriggerRadiusKm = 25.0;
  double _blankSpotDefaultDownloadRadiusKm = 15.0;
  final List<DownloadedMapArea> _downloadedAreas = [];
  List<OfflineRegionPreset> _regionPresets = List<OfflineRegionPreset>.from(
    _fallbackPresets,
  );

  int get cachedTileCount => _cachedTileCount;
  int get cachedTotalBytes => _cachedTotalBytes;
  double get cachedTotalMb => _cachedTotalBytes / (1024 * 1024);
  bool get hasOfflineTiles =>
      _cachedTileCount > 0 ||
      _downloadedAreas.any((a) => !a.needsLocalDownload);
  bool get isDownloading => _isDownloading;
  bool get isSyncingCloud => _isSyncingCloud;
  bool get regionsLoadedFromBackend => _regionsLoadedFromBackend;
  double get downloadProgress => _downloadProgress;
  int get downloadedInSession => _downloadedInSession;
  int get totalInSession => _totalInSession;
  String get activeDownloadLabel => _activeDownloadLabel;
  bool get blankSpotPrefetchEnabled => _blankSpotPrefetchEnabled;
  bool get blankSpotAutoDownloadSilent => _blankSpotAutoDownloadSilent;
  double get blankSpotTriggerRadiusKm => _blankSpotTriggerRadiusKm;
  double get blankSpotDefaultDownloadRadiusKm =>
      _blankSpotDefaultDownloadRadiusKm;
  List<DownloadedMapArea> get downloadedAreas =>
      List.unmodifiable(_downloadedAreas);
  List<OfflineRegionPreset> get regionPresets =>
      List.unmodifiable(_regionPresets);

  /// Memperbarui preferensi pemicu & unduh otomatis sebelum masuk zona blank spot
  /// sesuai pilihan radius pengguna dan menyimpannya permanen di SharedPreferences.
  Future<void> updateBlankSpotPrefetchSettings({
    bool? enabled,
    bool? autoDownloadSilent,
    double? triggerRadiusKm,
    double? defaultDownloadRadiusKm,
  }) async {
    if (enabled != null) _blankSpotPrefetchEnabled = enabled;
    if (autoDownloadSilent != null) {
      _blankSpotAutoDownloadSilent = autoDownloadSilent;
    }
    if (triggerRadiusKm != null && triggerRadiusKm > 0) {
      _blankSpotTriggerRadiusKm = triggerRadiusKm;
    }
    if (defaultDownloadRadiusKm != null && defaultDownloadRadiusKm > 0) {
      _blankSpotDefaultDownloadRadiusKm = defaultDownloadRadiusKm;
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsBlankSpotConfigKey,
        jsonEncode({
          'enabled': _blankSpotPrefetchEnabled,
          'auto_download_silent': _blankSpotAutoDownloadSilent,
          'trigger_radius_km': _blankSpotTriggerRadiusKm,
          'default_download_radius_km': _blankSpotDefaultDownloadRadiusKm,
        }),
      );
    } catch (_) {}
  }

  String get _activeUserId {
    final id = ApiConfig.currentUser?.id.trim();
    if (id != null && id.isNotEmpty) return id;
    return 'usr-001';
  }

  Map<String, String> _apiHeaders({bool jsonBody = false}) {
    final headers = <String, String>{
      'Accept': 'application/json',
      if (jsonBody) 'Content-Type': 'application/json',
    };
    final token = ApiConfig.authToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static String _resolveImageForArea(String id, String name) {
    final hay = '$id $name'.toLowerCase();
    if (hay.contains('harau') || hay.contains('kelok 9')) {
      return 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg';
    }
    if (hay.contains('maninjau') ||
        hay.contains('bukittinggi') ||
        hay.contains('sianok')) {
      return 'assets/images/gambar_asli/10_danau_maninjau_kelok_44.jpg';
    }
    if (hay.contains('mandeh') || hay.contains('carocok')) {
      return 'assets/images/gambar_asli/08_kawasan_mandeh.jpg';
    }
    if (hay.contains('nyarai')) {
      return 'assets/images/gambar_asli/06_air_terjun_nyarai.jpg';
    }
    if (hay.contains('silokek')) {
      return 'assets/images/gambar_asli/11_geopark_silokek.jpg';
    }
    if (hay.contains('anai') || hay.contains('pagaruyung')) {
      return 'assets/images/gambar_asli/04_istano_basa_pagaruyung.jpg';
    }
    if (hay.contains('padang') || hay.contains('gps-current')) {
      return 'assets/images/gambar_asli/16_taplau_pantai_padang.jpg';
    }
    return 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg';
  }

  /// Muat daftar peta offline tersimpan dari SharedPreferences (100% offline-safe),
  /// lalu sinkronisasi preset wilayah & riwayat cloud saat online.
  Future<void> initializeAndSync() async {
    await hydrateFromLocalStorage();
    await refreshStats();
    if (!NetworkGpsMonitorService.instance.isOffline) {
      unawaited(syncWithBackend());
    }
  }

  /// Membaca kembali Mapbox token tersimpan & daftar peta + rute offline dari memori permanen HP.
  Future<void> hydrateFromLocalStorage() async {
    if (_hydrated) return;
    _hydrated = true;
    await MapboxConfig.hydrateRuntimeToken();
    try {
      final prefs = await SharedPreferences.getInstance();
      final cfgRaw = prefs.getString(_prefsBlankSpotConfigKey);
      if (cfgRaw != null && cfgRaw.isNotEmpty) {
        final cfg = jsonDecode(cfgRaw);
        if (cfg is Map<String, dynamic>) {
          _blankSpotPrefetchEnabled = cfg['enabled'] as bool? ?? true;
          _blankSpotAutoDownloadSilent =
              cfg['auto_download_silent'] as bool? ?? false;
          _blankSpotTriggerRadiusKm =
              (cfg['trigger_radius_km'] as num?)?.toDouble() ?? 25.0;
          _blankSpotDefaultDownloadRadiusKm =
              (cfg['default_download_radius_km'] as num?)?.toDouble() ?? 15.0;
        }
      }
      final raw = prefs.getString(_prefsAreasKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final loaded = decoded
              .whereType<Map<String, dynamic>>()
              .map(DownloadedMapArea.fromJson)
              .toList();
          if (loaded.isNotEmpty) {
            _downloadedAreas
              ..clear()
              ..addAll(loaded);
            notifyListeners();
          }
        }
      }
    } catch (_) {
      // Aman di lingkungan widget test tanpa SharedPreferences plugin
    }
  }

  Future<void> _persistAreasToLocalStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode(
        _downloadedAreas.map((a) => a.toJson()).toList(),
      );
      await prefs.setString(_prefsAreasKey, payload);
    } catch (_) {}
  }

  /// Sinkronisasi dua arah dengan Backend Hybrid:
  /// 1. `GET /api/v1/offline-maps/regions` untuk katalog wilayah terbaru.
  /// 2. `GET /api/v1/offline-maps/my-areas` untuk memulihkan riwayat akun dari perangkat lain.
  /// 3. `POST /api/v1/offline-maps/my-areas` untuk area lokal yang belum sempat tersinkron.
  Future<void> syncWithBackend() async {
    if (_isSyncingCloud || NetworkGpsMonitorService.instance.isOffline) return;
    _isSyncingCloud = true;
    notifyListeners();

    try {
      await Future.wait([
        _fetchBackendRegionPresets(),
        _syncCloudUserAreas(),
      ]);
    } finally {
      _isSyncingCloud = false;
      notifyListeners();
    }
  }

  Future<void> _fetchBackendRegionPresets() async {
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/offline-maps/regions');
      final resp = await http
          .get(uri, headers: _apiHeaders())
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return;

      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded is! Map<String, dynamic>) return;

      // Sinkronkan Mapbox Public Token (pk.*) dari backend/.env agar Peta Offline memakai Mapbox Outdoors v12 asli
      final backendToken = (decoded['mapbox_public_token'] as String? ?? '').trim();
      if (backendToken.startsWith('pk.')) {
        final changed = await MapboxConfig.saveRuntimeToken(backendToken);
        if (changed) notifyListeners();
      }

      final rawList = decoded['regions'];
      if (rawList is! List || rawList.isEmpty) return;

      final synced = <OfflineRegionPreset>[_fallbackPresets.first];
      for (final item in rawList.whereType<Map<String, dynamic>>()) {
        final pack = item['map_pack'] as Map<String, dynamic>?;
        final regionId = item['region_id'] as String? ?? '';
        final destId = item['destination_id'] as String? ?? '';
        final title = item['title'] as String? ?? '';
        if (title.isEmpty || pack == null) continue;
        final id = destId.isNotEmpty ? destId : regionId;
        final signalInfo = _classifyRegionSignalStatus(id, title);
        synced.add(
          OfflineRegionPreset(
            id: id.isNotEmpty ? id : title,
            name: title,
            regency: item['regency'] as String? ?? 'Sumatera Barat',
            category: item['category'] as String? ?? 'Alam & Geopark',
            description: item['description'] as String? ??
                'Paket wilayah Sumatera Barat siap diakses offline.',
            imageUrl: _resolveImageForArea(id, title),
            entryFee: 'Info Offline',
            center: LatLng(
              (pack['center_lat'] as num?)?.toDouble() ?? -0.55,
              (pack['center_lng'] as num?)?.toDouble() ?? 100.45,
            ),
            defaultRadiusKm: (pack['radius_km'] as num?)?.toDouble() ?? 15.0,
            isBlankSpotZone: signalInfo.isBlankSpot,
            signalStatus: signalInfo.label,
          ),
        );
      }
      if (synced.length > 1) {
        _regionPresets = synced;
        _regionsLoadedFromBackend = true;
        notifyListeners();
      }
    } catch (_) {
      // Fallback mulus ke preset lokal jika Backend belum menyala
    }
  }

  Future<void> _syncCloudUserAreas() async {
    try {
      final uid = Uri.encodeQueryComponent(_activeUserId);
      final uri =
          Uri.parse('${ApiConfig.baseUrl}/offline-maps/my-areas?user_id=$uid');
      final resp = await http
          .get(uri, headers: _apiHeaders())
          .timeout(const Duration(seconds: 5));

      if (resp.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
        if (decoded is Map<String, dynamic> && decoded['areas'] is List) {
          final cloudAreas = (decoded['areas'] as List)
              .whereType<Map<String, dynamic>>()
              .toList();
          bool changed = false;

          for (final item in cloudAreas) {
            final areaId = (item['area_id'] as String? ?? '').trim();
            final areaName = (item['area_name'] as String? ?? '').trim();
            if (areaId.isEmpty || areaName.isEmpty) continue;

            final existingIdx = _downloadedAreas.indexWhere(
              (a) => a.id.trim().toLowerCase() == areaId.toLowerCase(),
            );
            if (existingIdx >= 0) {
              if (!_downloadedAreas[existingIdx].syncedToBackend) {
                _downloadedAreas[existingIdx] =
                    _downloadedAreas[existingIdx].copyWith(
                  syncedToBackend: true,
                );
                changed = true;
              }
              continue;
            }

            // Area tersimpan di cloud (misal dari HP lain): cek apakah tile pusat ada di perangkat ini
            final center = LatLng(
              (item['center_lat'] as num?)?.toDouble() ?? -0.9471,
              (item['center_lng'] as num?)?.toDouble() ?? 100.4172,
            );
            final minZ = (item['min_zoom'] as num?)?.toInt() ?? 10;
            final centerTile = _latLngToTile(
              center.latitude,
              center.longitude,
              minZ,
            );
            final localBytes = await OfflineTileStore.readTile(
              minZ,
              centerTile.x,
              centerTile.y,
            );
            final hasLocalTile = localBytes != null && localBytes.isNotEmpty;

            _downloadedAreas.add(
              DownloadedMapArea(
                id: areaId,
                name: areaName,
                regency: item['regency'] as String? ?? 'Sumatera Barat',
                category: item['category'] as String? ?? 'Alam & Geopark',
                imageUrl: _resolveImageForArea(areaId, areaName),
                entryFee: 'Tersinkron Cloud',
                description: hasLocalTile
                    ? 'Peta offline & informasi destinasi siap dibuka tanpa sinyal.'
                    : 'Tersimpan di akun cloud Anda. Unduh tile di perangkat ini agar siap dibuka tanpa sinyal.',
                center: center,
                radiusKm: (item['radius_km'] as num?)?.toDouble() ?? 15.0,
                minZoom: minZ,
                maxZoom: (item['max_zoom'] as num?)?.toInt() ?? 13,
                tileCount: (item['tile_count'] as num?)?.toInt() ?? 0,
                sizeBytes: (item['size_bytes'] as num?)?.toInt() ?? 0,
                downloadedAt:
                    DateTime.tryParse(item['downloaded_at'] as String? ?? '') ??
                        DateTime.now(),
                needsLocalDownload: !hasLocalTile,
                syncedToBackend: true,
              ),
            );
            changed = true;
          }

          if (changed) {
            await _persistAreasToLocalStorage();
            notifyListeners();
          }
        }
      }

      // Push area lokal yang sudah diunduh di HP ini namun belum tersinkron ke Backend
      final unsyncedLocal = _downloadedAreas
          .where((a) => !a.needsLocalDownload && !a.syncedToBackend)
          .toList();
      for (final area in unsyncedLocal) {
        final ok = await _pushAreaToBackend(area);
        if (ok) {
          final idx = _downloadedAreas.indexWhere((a) => a.id == area.id);
          if (idx >= 0) {
            _downloadedAreas[idx] =
                _downloadedAreas[idx].copyWith(syncedToBackend: true);
          }
        }
      }
      if (unsyncedLocal.isNotEmpty) {
        await _persistAreasToLocalStorage();
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<bool> _pushAreaToBackend(DownloadedMapArea area) async {
    if (NetworkGpsMonitorService.instance.isOffline) return false;
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/offline-maps/my-areas');
      final body = jsonEncode({
        'user_id': _activeUserId,
        'area_id': area.id,
        'area_name': area.name,
        'regency': area.regency,
        'category': area.category,
        'center_lat': area.center.latitude,
        'center_lng': area.center.longitude,
        'radius_km': area.radiusKm,
        'min_zoom': area.minZoom,
        'max_zoom': area.maxZoom,
        'tile_count': area.tileCount,
        'size_bytes': area.sizeBytes,
        'tile_provider': MapboxConfig.activeProviderLabel,
        'tile_url_template': activeTileUrlTemplate,
      });
      final resp = await http
          .post(uri, headers: _apiHeaders(jsonBody: true), body: body)
          .timeout(const Duration(seconds: 5));
      return resp.statusCode == 200 || resp.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  Future<void> _deleteAreaFromBackend(String areaId) async {
    if (NetworkGpsMonitorService.instance.isOffline) return;
    try {
      final encodedId = Uri.encodeComponent(areaId);
      final uid = Uri.encodeQueryComponent(_activeUserId);
      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/offline-maps/my-areas/$encodedId?user_id=$uid',
      );
      await http
          .delete(uri, headers: _apiHeaders())
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  /// Fallback lokal jalur trekking unggulan Sumatera Barat apabila perangkat offline
  /// atau server Backend lokal sedang tidak aktif.
  static CachedTrekkingTrail? fallbackCuratedTrail(
    String areaId,
    String areaName,
  ) {
    final hay = '$areaId $areaName'.toLowerCase();
    if (hay.contains('nyarai') || hay.contains('gamaran')) {
      return const CachedTrekkingTrail(
        id: 'trail-nyarai',
        destinationId: 'dest_nyarai',
        trailName: 'Jalur Trekking Hutan Gamaran — Air Terjun Nyarai',
        trailheadName: 'Posko Pokdarwis Salibutan (Parkiran Terakhir)',
        trailhead: LatLng(-0.6845, 100.3075),
        distanceKm: 5.2,
        estimatedWalkMinutes: 110,
        elevationGainM: 240,
        difficulty: 'Sedang - Curam',
        guideRequired: true,
        waterSourcesNote: 'Aliran Sungai Gamaran di Pos 1 & Pos 2 (bawa 1,5L air).',
        safetyNotes:
            'Wajib pemandu lokal Pokdarwis. Cek debit sungai sebelum menyeberang.',
        waypoints: [
          LatLng(-0.6845, 100.3075),
          LatLng(-0.6805, 100.3112),
          LatLng(-0.6762, 100.3148),
          LatLng(-0.6718, 100.3185),
          LatLng(-0.6672, 100.3212),
          LatLng(-0.6630, 100.3238),
          LatLng(-0.6590, 100.3260),
        ],
        checkpoints: [
          OfflineTrailCheckpoint(
            name: 'Posko Pokdarwis Salibutan',
            type: 'trailhead',
            point: LatLng(-0.6845, 100.3075),
            kmFromStart: 0.0,
            note: 'Parkiran terakhir kendaraan & titik kumpul pemandu resmi.',
          ),
          OfflineTrailCheckpoint(
            name: 'Pos 1 — Jembatan Rimba Gamaran',
            type: 'checkpoint',
            point: LatLng(-0.6762, 100.3148),
            kmFromStart: 1.7,
            note: 'Area teduh hutan tropis, jalur tanah & akar pohon.',
          ),
          OfflineTrailCheckpoint(
            name: 'Pos 2 — Penyeberangan Sungai',
            type: 'water',
            point: LatLng(-0.6672, 100.3212),
            kmFromStart: 3.5,
            note: 'Area blank spot seluler; cek arus sungai sebelum melintas.',
          ),
          OfflineTrailCheckpoint(
            name: 'Air Terjun Nyarai',
            type: 'destination',
            point: LatLng(-0.6590, 100.3260),
            kmFromStart: 5.2,
            note: 'Kolam zamrud alami di tengah Hutan Gamaran.',
          ),
        ],
      );
    }
    if (hay.contains('harau') || hay.contains('sarasah')) {
      return const CachedTrekkingTrail(
        id: 'trail-harau',
        destinationId: 'dest-001',
        trailName: 'Jalur Setapak Lembah Harau — Sarasah Bunta & Aie Luluih',
        trailheadName: 'Parkiran Utama Lembah Harau (Aka Barayun)',
        trailhead: LatLng(-0.1095, 100.6685),
        distanceKm: 2.4,
        estimatedWalkMinutes: 45,
        elevationGainM: 115,
        difficulty: 'Mudah - Sedang',
        guideRequired: false,
        waterSourcesNote: 'Warung tersedia di Aka Barayun & sekitar Sarasah Bunta.',
        safetyNotes:
            'Batu setapak menuju Sarasah Aie Luluih bisa licin di pagi hari; pakai sepatu anti-selip.',
        waypoints: [
          LatLng(-0.1095, 100.6685),
          LatLng(-0.1072, 100.6696),
          LatLng(-0.1048, 100.6708),
          LatLng(-0.1025, 100.6710),
          LatLng(-0.0998, 100.6724),
          LatLng(-0.0972, 100.6740),
        ],
        checkpoints: [
          OfflineTrailCheckpoint(
            name: 'Parkiran Utama Lembah Harau',
            type: 'trailhead',
            point: LatLng(-0.1095, 100.6685),
            kmFromStart: 0.0,
            note: 'Akses kendaraan roda 4 berhenti di sini.',
          ),
          OfflineTrailCheckpoint(
            name: 'Jembatan Lembah & Sawah Granit',
            type: 'checkpoint',
            point: LatLng(-0.1048, 100.6708),
            kmFromStart: 0.8,
            note: 'Spot panorama tebing granit 100m.',
          ),
          OfflineTrailCheckpoint(
            name: 'Air Terjun Sarasah Bunta',
            type: 'water',
            point: LatLng(-0.1025, 100.6710),
            kmFromStart: 1.3,
            note: 'Kolam air terjun jernih ramah keluarga di Lembah Harau.',
          ),
          OfflineTrailCheckpoint(
            name: 'Air Terjun Sarasah Aie Luluih',
            type: 'destination',
            point: LatLng(-0.0972, 100.6740),
            kmFromStart: 2.4,
            note:
                'Air terjun alami bertingkat di dalam kawasan Lembah Harau, Kab. Lima Puluh Kota.',
          ),
        ],
      );
    }
    if (hay.contains('sianok') ||
        hay.contains('bukittinggi') ||
        hay.contains('koto gadang')) {
      return const CachedTrekkingTrail(
        id: 'trail-ngarai',
        destinationId: 'dest-002',
        trailName: 'Jalur Jalan Kaki Janjang Koto Gadang — Ngarai Sianok',
        trailheadName: 'Gerbang Janjang Koto Gadang',
        trailhead: LatLng(-0.3088, 100.3652),
        distanceKm: 1.8,
        estimatedWalkMinutes: 40,
        elevationGainM: 130,
        difficulty: 'Sedang',
        guideRequired: false,
        waterSourcesNote: 'Pos istirahat & kedai minuman tersedia di kedua gerbang.',
        safetyNotes: 'Tangga curam dan bisa licin saat hujan atau kabut sore.',
        waypoints: [
          LatLng(-0.3088, 100.3652),
          LatLng(-0.3074, 100.3665),
          LatLng(-0.3061, 100.3679),
          LatLng(-0.3052, 100.3692),
          LatLng(-0.3038, 100.3706),
        ],
        checkpoints: [
          OfflineTrailCheckpoint(
            name: 'Gerbang Janjang Koto Gadang',
            type: 'trailhead',
            point: LatLng(-0.3088, 100.3652),
            kmFromStart: 0.0,
            note: 'Awal jalur anak tangga Koto Gadang.',
          ),
          OfflineTrailCheckpoint(
            name: 'Jembatan Gantung Ngarai Sianok',
            type: 'checkpoint',
            point: LatLng(-0.3061, 100.3679),
            kmFromStart: 0.9,
            note: 'Melintasi sungai di dasar ngarai.',
          ),
          OfflineTrailCheckpoint(
            name: 'Panorama Ngarai Sianok',
            type: 'destination',
            point: LatLng(-0.3052, 100.3692),
            kmFromStart: 1.8,
            note: 'Titik pandang utama Ngarai Sianok.',
          ),
        ],
      );
    }
    if (hay.contains('silokek')) {
      return const CachedTrekkingTrail(
        id: 'trail-silokek',
        destinationId: 'dest_silokek',
        trailName: 'Jalur Geopark Nasional Silokek — Pasir Putih & Gua Basurek',
        trailheadName: 'Posko Geopark Silokek',
        trailhead: LatLng(-0.6425, 100.9765),
        distanceKm: 3.1,
        estimatedWalkMinutes: 65,
        elevationGainM: 145,
        difficulty: 'Sedang',
        guideRequired: false,
        waterSourcesNote: 'Bawa air minum dari Posko Silokek.',
        safetyNotes: 'Jalur karst berbatu & blank spot; bawa senter dekat gua.',
        waypoints: [
          LatLng(-0.6425, 100.9765),
          LatLng(-0.6392, 100.9794),
          LatLng(-0.6360, 100.9818),
          LatLng(-0.6336, 100.9837),
          LatLng(-0.6315, 100.9852),
        ],
        checkpoints: [
          OfflineTrailCheckpoint(
            name: 'Posko Geopark Silokek',
            type: 'trailhead',
            point: LatLng(-0.6425, 100.9765),
            kmFromStart: 0.0,
            note: 'Pusat informasi & parkir kendaraan.',
          ),
          OfflineTrailCheckpoint(
            name: 'Jembatan Gantung Batang Kuantan',
            type: 'checkpoint',
            point: LatLng(-0.6360, 100.9818),
            kmFromStart: 1.6,
            note: 'Menyusuri tebing karst purba.',
          ),
          OfflineTrailCheckpoint(
            name: 'Pasir Putih & Gua Basurek',
            type: 'destination',
            point: LatLng(-0.6315, 100.9852),
            kmFromStart: 3.1,
            note: 'Area pasir putih tepi sungai & mulut gua.',
          ),
        ],
      );
    }
    if (hay.contains('mandeh')) {
      return const CachedTrekkingTrail(
        id: 'trail-mandeh',
        destinationId: 'dest-005',
        trailName: 'Jalur Trekking Bukit Puncak Mandeh',
        trailheadName: 'Pos Parkir Carocok Tarusan',
        trailhead: LatLng(-1.2088, 100.4128),
        distanceKm: 1.6,
        estimatedWalkMinutes: 35,
        elevationGainM: 120,
        difficulty: 'Mudah - Sedang',
        guideRequired: false,
        waterSourcesNote: 'Warung tersedia di dermaga dan puncak.',
        safetyNotes: 'Jalur tanjakan terbuka; bawa topi & air minum.',
        waypoints: [
          LatLng(-1.2088, 100.4128),
          LatLng(-1.2064, 100.4146),
          LatLng(-1.2040, 100.4164),
          LatLng(-1.2015, 100.4180),
        ],
        checkpoints: [
          OfflineTrailCheckpoint(
            name: 'Pos Parkir Carocok Tarusan',
            type: 'trailhead',
            point: LatLng(-1.2088, 100.4128),
            kmFromStart: 0.0,
            note: 'Parkir kendaraan sebelum jalur bukit.',
          ),
          OfflineTrailCheckpoint(
            name: 'Pos Pandang Teluk Mandeh',
            type: 'checkpoint',
            point: LatLng(-1.2040, 100.4164),
            kmFromStart: 0.9,
            note: 'Panorama pulau-pulau gugusan Mandeh.',
          ),
          OfflineTrailCheckpoint(
            name: 'Puncak Mandeh',
            type: 'destination',
            point: LatLng(-1.2015, 100.4180),
            kmFromStart: 1.6,
            note: 'Titik pandang 360° Teluk Mandeh.',
          ),
        ],
      );
    }
    return null;
  }

  /// Cek apakah sebuah destinasi/area sudah siap offline (tile sudah terunduh di HP ini).
  bool isAreaDownloaded(String areaId, {String? areaName}) {
    final normId = areaId.trim().toLowerCase();
    final normName = areaName?.trim().toLowerCase();
    return _downloadedAreas.any((a) {
      if (a.needsLocalDownload) return false;
      if (a.id.trim().toLowerCase() == normId) return true;
      if (normName != null &&
          normName.isNotEmpty &&
          a.name.trim().toLowerCase() == normName) {
        return true;
      }
      return false;
    });
  }

  /// Cari paket peta offline berdasarkan ID atau nama.
  DownloadedMapArea? findArea(String areaId, {String? areaName}) {
    final normId = areaId.trim().toLowerCase();
    final normName = areaName?.trim().toLowerCase();
    for (final a in _downloadedAreas) {
      if (a.id.trim().toLowerCase() == normId) return a;
      if (normName != null &&
          normName.isNotEmpty &&
          a.name.trim().toLowerCase() == normName) {
        return a;
      }
    }
    return null;
  }

  /// Mencari peta offline yang sudah terunduh di HP ini dan paling dekat dari posisi GPS pengguna
  /// (digunakan untuk Smart Auto-Direct ketika sinyal internet tiba-tiba terputus).
  DownloadedMapArea? findNearestReadyArea(LatLng pos) {
    DownloadedMapArea? best;
    double bestDistKm = double.infinity;
    for (final area in _downloadedAreas) {
      if (area.needsLocalDownload) continue;
      final d = NetworkGpsMonitorService.distanceKmBetween(pos, area.center);
      if (d < bestDistKm) {
        bestDistKm = d;
        best = area;
      }
    }
    return best;
  }

  /// Klasifikasi jujur status sinyal wilayah — wisata kota (Padang, Bukittinggi, dll.)
  /// TIDAK ditandai sebagai blank spot agar tidak memicu pengingat otomatis palsu.
  static ({bool isBlankSpot, String label}) _classifyRegionSignalStatus(
    String id,
    String title,
  ) {
    final hay = '$id $title'.toLowerCase();
    if (hay.contains('nyarai') ||
        hay.contains('gamaran') ||
        hay.contains('silokek') ||
        hay.contains('mentawai') ||
        hay.contains('marapi') ||
        hay.contains('singgalang') ||
        hay.contains('talang') ||
        hay.contains('hutan') ||
        hay.contains('rimba')) {
      return (isBlankSpot: true, label: 'Area Blank Spot');
    }
    if (hay.contains('harau') || hay.contains('mandeh')) {
      return (isBlankSpot: true, label: 'Sinyal Lemah');
    }
    return (isBlankSpot: false, label: '4G Normal');
  }

  /// Mendeteksi destinasi wisata alam / blank spot terdekat dalam radius pemicu (default 25 km)
  /// yang **benar-benar berstatus Blank Spot / Sinyal Lemah** dan **belum diunduh** ke HP ini.
  /// Wisata kota dengan sinyal 4G kuat (Padang, Bukittinggi, dll.) otomatis dilewati.
  ({OfflineRegionPreset preset, double distanceKm})?
      findNearbyUndownloadedBlankSpot(
    LatLng pos, {
    double triggerRadiusKm = 25.0,
    Set<String> dismissedAreaIds = const {},
  }) {
    final seenIds = <String>{};
    final candidates = <OfflineRegionPreset>[];
    for (final p in [..._regionPresets, ..._fallbackPresets]) {
      if (p.isCurrentLocationPreset) continue;
      if (!p.isBlankSpotZone) continue;
      if (p.defaultRadiusKm >= 100.0) continue;
      final normId = p.id.trim().toLowerCase();
      if (!seenIds.add(normId)) continue;
      candidates.add(p);
    }

    OfflineRegionPreset? bestPreset;
    double bestDistKm = double.infinity;

    for (final preset in candidates) {
      if (dismissedAreaIds.contains(preset.id)) continue;
      if (isAreaDownloaded(preset.id, areaName: preset.name)) continue;
      final distKm = NetworkGpsMonitorService.distanceKmBetween(
        pos,
        preset.center,
      );
      if (distKm <= triggerRadiusKm && distKm < bestDistKm) {
        bestDistKm = distKm;
        bestPreset = preset;
      }
    }

    if (bestPreset == null) return null;
    return (preset: bestPreset, distanceKm: bestDistKm);
  }

  /// Label cakupan yang ramah pengguna untuk setiap pilihan radius.
  static String radiusScopeLabel(double radiusKm) {
    if (radiusKm <= 5) return 'Kawasan Wisata (Detail Penuh)';
    if (radiusKm <= 15) return 'Area Kecamatan & Akses Jalan';
    if (radiusKm <= 30) return '1 Kabupaten / Koridor Wisata';
    if (radiusKm <= 50) return 'Lintas Kota / Jalur Panjang';
    return '1 Provinsi / Lintas Sumatera Barat';
  }

  /// Rentang zoom adaptif agar cakupan luas (30–100 km) tetap cepat & hemat memori.
  static ({int minZoom, int maxZoom}) zoomRangeForRadius(double radiusKm) {
    if (radiusKm <= 5) return (minZoom: 11, maxZoom: 14);
    if (radiusKm <= 15) return (minZoom: 10, maxZoom: 13);
    if (radiusKm <= 30) return (minZoom: 9, maxZoom: 13);
    if (radiusKm <= 50) return (minZoom: 9, maxZoom: 12);
    return (minZoom: 8, maxZoom: 11);
  }

  Future<void> refreshStats() async {
    final stats = await OfflineTileStore.getStats();
    _cachedTileCount = stats.tileCount;
    _cachedTotalBytes = stats.totalBytes;
    notifyListeners();
  }

  void cancelActiveDownload() {
    if (_isDownloading) {
      _cancelRequested = true;
    }
  }

  /// Menghitung daftar koordinat tile `(z, x, y)` untuk titik pusat & radius (km).
  List<({int z, int x, int y})> computeTilesForRadius({
    required LatLng center,
    required double radiusKm,
    int? minZoom,
    int? maxZoom,
  }) {
    final adaptive = zoomRangeForRadius(radiusKm);
    final zMin = minZoom ?? adaptive.minZoom;
    final zMax = maxZoom ?? adaptive.maxZoom;

    final latDelta = radiusKm / 111.0;
    final cosLat =
        math.cos(center.latitude * math.pi / 180.0).abs().clamp(0.2, 1.0);
    final lngDelta = radiusKm / (111.32 * cosLat);

    final north = (center.latitude + latDelta).clamp(-85.0, 85.0);
    final south = (center.latitude - latDelta).clamp(-85.0, 85.0);
    final west = (center.longitude - lngDelta).clamp(-180.0, 180.0);
    final east = (center.longitude + lngDelta).clamp(-180.0, 180.0);

    final tiles = <({int z, int x, int y})>[];
    for (int z = zMin; z <= zMax; z++) {
      final topLeft = _latLngToTile(north, west, z);
      final bottomRight = _latLngToTile(south, east, z);
      final minX = math.min(topLeft.x, bottomRight.x);
      final maxX = math.max(topLeft.x, bottomRight.x);
      final minY = math.min(topLeft.y, bottomRight.y);
      final maxY = math.max(topLeft.y, bottomRight.y);
      for (int x = minX; x <= maxX; x++) {
        for (int y = minY; y <= maxY; y++) {
          tiles.add((z: z, x: x, y: y));
        }
      }
    }
    return tiles;
  }

  /// Menghitung daftar ubin Base Overview Sumatera Barat (`z7–z9`, ~33 tile / ~0,5 MB)
  /// yang diunduh sekali dan dipakai bersama semua peta offline agar saat zoom out
  /// lintas kota (misal Padang ↔ Lembah Harau) layar tidak pernah polos.
  List<({int z, int x, int y})> computeSumbarOverviewTiles() {
    const north = 0.7;
    const south = -2.2;
    const west = 99.4;
    const east = 101.8;
    final tiles = <({int z, int x, int y})>[];
    for (int z = 7; z <= 9; z++) {
      final topLeft = _latLngToTile(north, west, z);
      final bottomRight = _latLngToTile(south, east, z);
      final minX = math.min(topLeft.x, bottomRight.x);
      final maxX = math.max(topLeft.x, bottomRight.x);
      final minY = math.min(topLeft.y, bottomRight.y);
      final maxY = math.max(topLeft.y, bottomRight.y);
      for (int x = minX; x <= maxX; x++) {
        for (int y = minY; y <= maxY; y++) {
          tiles.add((z: z, x: x, y: y));
        }
      }
    }
    return tiles;
  }

  /// Menghitung ubin tajam zoom tinggi (`z15`) KHUSUS di sepanjang koridor jalur setapak trekking
  /// (+1 ubin bantalan di sekitar titik jalur, dibatasi maksimal 45 ubin ≈ 0,4–0,7 MB)
  /// agar kontur bukit, sungai, dan jalur hutan Mapbox Outdoors tampil sangat jelas.
  List<({int z, int x, int y})> computeTrailCorridorTiles(
    List<LatLng> waypoints, {
    int zoom = 15,
    int maxTiles = 45,
  }) {
    if (waypoints.length < 2) return const [];
    final seen = <String>{};
    final out = <({int z, int x, int y})>[];
    final maxIdx = math.pow(2.0, zoom).toInt() - 1;

    void addAround(LatLng pt) {
      final c = _latLngToTile(pt.latitude, pt.longitude, zoom);
      for (int dx = -1; dx <= 1; dx++) {
        for (int dy = -1; dy <= 1; dy++) {
          if (out.length >= maxTiles) return;
          final tx = (c.x + dx).clamp(0, maxIdx);
          final ty = (c.y + dy).clamp(0, maxIdx);
          final key = '$zoom/$tx/$ty';
          if (seen.add(key)) {
            out.add((z: zoom, x: tx, y: ty));
          }
        }
      }
    }

    for (int i = 0; i < waypoints.length; i++) {
      addAround(waypoints[i]);
      if (i + 1 < waypoints.length) {
        final mid = LatLng(
          (waypoints[i].latitude + waypoints[i + 1].latitude) / 2.0,
          (waypoints[i].longitude + waypoints[i + 1].longitude) / 2.0,
        );
        addAround(mid);
      }
      if (out.length >= maxTiles) break;
    }
    return out;
  }

  /// Menggabungkan daftar tile area + Base Overview Sumbar (`z7–z9`) + opsional koridor jalur z15.
  List<({int z, int x, int y})> _mergeWithSumbarOverview(
    List<({int z, int x, int y})> areaTiles, {
    List<({int z, int x, int y})> extraTiles = const [],
  }) {
    final seen = <String>{};
    final merged = <({int z, int x, int y})>[];
    for (final t in [
      ...computeSumbarOverviewTiles(),
      ...areaTiles,
      ...extraTiles,
    ]) {
      final k = '${t.z}/${t.x}/${t.y}';
      if (seen.add(k)) {
        merged.add(t);
      }
    }
    return merged;
  }

  /// Estimasi cepat jumlah tile & MB untuk radius 5 / 15 / 30 / 50 / 100 km
  /// dan 1–3 pilihan gaya peta (Jalan / Medan / Satelit), sudah termasuk Base Overview Sumbar z7–z9.
  ({int tileCount, double estimatedMb, int minZoom, int maxZoom})
      estimateDownload({
    required LatLng center,
    required double radiusKm,
    Set<OfflineMapStyle> styles = const {OfflineMapStyle.medan},
  }) {
    final effective = styles.isEmpty ? const {OfflineMapStyle.medan} : styles;
    final range = zoomRangeForRadius(radiusKm);
    final areaList = computeTilesForRadius(
      center: center,
      radiusKm: radiusKm,
      minZoom: range.minZoom,
      maxZoom: range.maxZoom,
    );
    final merged = _mergeWithSumbarOverview(areaList);
    final totalKb = effective.fold<double>(
      0.0,
      (sum, style) => sum + (merged.length * style.avgTileKb),
    );
    return (
      tileCount: merged.length * effective.length,
      estimatedMb: totalKb / 1024.0,
      minZoom: math.min(7, range.minZoom),
      maxZoom: range.maxZoom,
    );
  }

  /// Mengunduh murni ubin peta area dalam radius pilihan (1–3 gaya: Jalan / Medan / Satelit)
  /// beserta Base Overview Sumbar (`z7–z9`), persist ke SharedPreferences, lalu menyinkronkan ke cloud.
  /// Fokus murni pada Peta Area Offline + Posisi GPS Satelit (tanpa direction/rute OSRM).
  Future<int> downloadRegionTiles({
    required String areaId,
    required String areaName,
    required LatLng center,
    required double radiusKm,
    Set<OfflineMapStyle> styles = const {OfflineMapStyle.medan},
    String regency = 'Sumatera Barat',
    String category = 'Alam & Geopark',
    String imageUrl =
        'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg',
    String entryFee = 'Rp 10.000',
    String description =
        'Peta area offline dalam radius pilihan siap dibuka tanpa sinyal untuk memantau posisi GPS Anda.',
    void Function(double progress, int done, int total)? onProgress,
  }) async {
    if (_isDownloading) return 0;

    final selectedStyles = (styles.isEmpty
            ? const [OfflineMapStyle.medan]
            : OfflineMapStyle.values.where(styles.contains).toList())
        .toList();
    final styleNames = selectedStyles.map((s) => s.label).join('+');

    _isDownloading = true;
    _cancelRequested = false;
    _downloadProgress = 0.0;
    _downloadedInSession = 0;
    _totalInSession = 1;
    _activeDownloadLabel =
        '$areaName (${radiusKm.toStringAsFixed(0)} km • $styleNames)';
    notifyListeners();

    // Hitung gabungan tile: Base Overview Sumbar z7–z9 + Area Radius pilihan
    final range = zoomRangeForRadius(radiusKm);
    final areaTiles = computeTilesForRadius(
      center: center,
      radiusKm: radiusKm,
      minZoom: range.minZoom,
      maxZoom: range.maxZoom,
    );
    final baseTiles = _mergeWithSumbarOverview(areaTiles);
    final jobs = <({OfflineMapStyle style, int z, int x, int y})>[
      for (final style in selectedStyles)
        for (final t in baseTiles)
          (style: style, z: t.z, x: t.x, y: t.y),
    ];
    _totalInSession = jobs.length;
    notifyListeners();

    // 2. Ambil info bundle & jalur trekking destinasi dari Backend Hybrid (atau kurasi lokal)
    final bundleInfo = await _fetchDestinationOfflineBundleInfo(
      areaId,
      areaName,
      radiusKm,
    );
    final trekkingTrail = bundleInfo.trekkingTrail;

    // 3. Jalankan fetch rute Tahap 1 (Kendaraan ke Posko/Destinasi) & Walking secara paralel
    final stage1Target = trekkingTrail != null ? trekkingTrail.trailhead : center;
    final routeFuture = _fetchAndCacheOfflineRoute(
      areaId: areaId,
      destination: stage1Target,
      profile: 'driving',
    );
    final walkingFuture = trekkingTrail == null
        ? _fetchAndCacheOfflineRoute(
            areaId: areaId,
            destination: center,
            profile: 'walking',
          )
        : Future<CachedOfflineRoute?>.value(null);

    int successCount = 0;
    int sessionBytes = 0;
    const batchSize = 6;
    final client = http.Client();

    try {
      for (int i = 0; i < jobs.length; i += batchSize) {
        if (_cancelRequested) break;
        final batch = jobs.sublist(i, math.min(i + batchSize, jobs.length));
        await Future.wait(batch.map((job) async {
          try {
            final existing = await OfflineTileStore.readTile(
              job.z,
              job.x,
              job.y,
              styleKey: job.style.key,
            );
            if (existing != null && existing.isNotEmpty) {
              successCount++;
              sessionBytes += existing.length;
              return;
            }
            final url = job.style.tileUrlTemplate
                .replaceAll('{z}', '${job.z}')
                .replaceAll('{x}', '${job.x}')
                .replaceAll('{y}', '${job.y}');
            final resp = await client
                .get(Uri.parse(url), headers: _tileHeaders)
                .timeout(const Duration(seconds: 8));
            if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
              await OfflineTileStore.writeTile(
                job.z,
                job.x,
                job.y,
                resp.bodyBytes,
                styleKey: job.style.key,
              );
              successCount++;
              sessionBytes += resp.bodyBytes.length;
            }
          } catch (_) {
            // Lanjutkan ke tile berikutnya agar 1 error jaringan tidak membatalkan unduhan
          }
        }));

        _downloadedInSession = math.min(i + batch.length, jobs.length);
        _downloadProgress =
            jobs.isEmpty ? 1.0 : _downloadedInSession / jobs.length;
        onProgress?.call(_downloadProgress, _downloadedInSession, jobs.length);
        notifyListeners();
      }

      if (!_cancelRequested) {
        // Gabungkan gaya yang sebelumnya sudah tersimpan untuk area yang sama (jika ada)
        final prev = findArea(areaId, areaName: areaName);
        final mergedStyles = <OfflineMapStyle>{
          ...?prev?.effectiveStyles,
          ...selectedStyles,
        };
        final orderedMerged =
            OfflineMapStyle.values.where(mergedStyles.contains).toList();

        final cachedRoute = await routeFuture;
        final walkingRoute = await walkingFuture;
        final resolvedDescription =
            (bundleInfo.description != null && bundleInfo.description!.trim().isNotEmpty)
                ? bundleInfo.description!.trim()
                : description;

        final newArea = DownloadedMapArea(
          id: areaId,
          name: areaName,
          regency: regency,
          category: category,
          imageUrl: imageUrl,
          entryFee: entryFee,
          description: description,
          center: center,
          radiusKm: radiusKm,
          minZoom: math.min(7, range.minZoom),
          description: resolvedDescription,
          center: center,
          radiusKm: radiusKm,
          minZoom: range.minZoom,
          maxZoom: range.maxZoom,
          tileCount: successCount > 0 ? successCount : jobs.length,
          sizeBytes: sessionBytes,
          downloadedAt: DateTime.now(),
          downloadedStyles: orderedMerged,
          needsLocalDownload: false,
          syncedToBackend: false,
          cachedRoute: cachedRoute,
          walkingRoute: walkingRoute,
          trekkingTrail: trekkingTrail,
          emergencyTips: bundleInfo.emergencyTips,
        );

        _downloadedAreas.removeWhere((a) => a.id == areaId);
        _downloadedAreas.insert(0, newArea);
        await _persistAreasToLocalStorage();

        // Sinkronisasi metadata area ke Backend Hybrid tanpa memblokir pengguna
        unawaited(_pushAreaToBackend(newArea).then((ok) async {
          if (ok) {
            final idx = _downloadedAreas.indexWhere((a) => a.id == areaId);
            if (idx >= 0) {
              _downloadedAreas[idx] =
                  _downloadedAreas[idx].copyWith(syncedToBackend: true);
              await _persistAreasToLocalStorage();
              notifyListeners();
            }
          }
        }));
      }
    } finally {
      client.close();
      _isDownloading = false;
      _activeDownloadLabel = '';
      await refreshStats();
    }

    return successCount;
  }

  /// Mengunduh ulang ubin lokal untuk area yang dipulihkan dari cloud (perangkat lain).
  Future<int> downloadTilesForCloudArea(
    DownloadedMapArea area, {
    Set<OfflineMapStyle>? styles,
    void Function(double progress, int done, int total)? onProgress,
  }) {
    return downloadRegionTiles(
      areaId: area.id,
      areaName: area.name,
      regency: area.regency,
      category: area.category,
      imageUrl: area.imageUrl,
      entryFee: area.entryFee,
      description: area.description,
      center: area.center,
      radiusKm: area.radiusKm,
      styles: styles ?? area.effectiveStyles.toSet(),
      onProgress: onProgress,
    );
  }

  /// Menyimpan 1 destinasi wisata langsung dari halaman Detail Destinasi.
  Future<int> saveDestinationOffline({
    required DestinationModel destination,
    required double radiusKm,
    Set<OfflineMapStyle> styles = const {OfflineMapStyle.medan},
    void Function(double progress, int done, int total)? onProgress,
  }) {
    final safeLat =
        destination.latitude == 0.0 ? -0.9471 : destination.latitude;
    final safeLng =
        destination.longitude == 0.0 ? 100.4172 : destination.longitude;
    return downloadRegionTiles(
      areaId: destination.id.isNotEmpty ? destination.id : destination.name,
      areaName: destination.name,
      regency: destination.cityRegency,
      category: destination.category,
      imageUrl: destination.coverImage,
      entryFee: destination.entryFee,
      description: destination.description,
      center: LatLng(safeLat, safeLng),
      radiusKm: radiusKm,
      styles: styles,
      onProgress: onProgress,
    );
  }

  /// Menghapus 1 lokasi dari daftar Peta Lokasi Offline Saya (lokal + cloud).
  void removeSavedArea(String areaId) {
    _downloadedAreas.removeWhere((a) => a.id == areaId);
    unawaited(_persistAreasToLocalStorage());
    unawaited(_deleteAreaFromBackend(areaId));
    notifyListeners();
  }

  Future<void> clearAllOfflineTiles() async {
    final idsToDelete = _downloadedAreas.map((a) => a.id).toList();
    await OfflineTileStore.clearAll();
    _downloadedAreas.clear();
    await _persistAreasToLocalStorage();
    for (final id in idsToDelete) {
      unawaited(_deleteAreaFromBackend(id));
    }
    await refreshStats();
  }

  static ({int x, int y}) _latLngToTile(double lat, double lng, int zoom) {
    final n = math.pow(2.0, zoom).toDouble();
    final x = ((lng + 180.0) / 360.0 * n).floor().clamp(0, n.toInt() - 1);
    final latRad = lat * math.pi / 180.0;
    final y = ((1.0 -
                math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) /
            2.0 *
            n)
        .floor()
        .clamp(0, n.toInt() - 1);
    return (x: x, y: y);
  }
}

/// Custom `TileProvider` untuk `flutter_map` v8 dengan strategi **Offline-First**:
/// 1. Cek tile di penyimpanan lokal terlebih dahulu (instan & 0 internet).
/// 2. Jika belum ada dan perangkat online, unduh dari Mapbox/Voyager lalu simpan
///    otomatis ke cache lokal.
/// 3. Jika perangkat offline dan tile belum diunduh, tampilkan tile fallback krem
///    lembut (bebas error merah/kotak rusak).
class WisgoOfflineFirstTileProvider extends TileProvider {
  WisgoOfflineFirstTileProvider({
    this.cacheFetchedTiles = true,
    this.styleKey = 'medan',
  });

  final bool cacheFetchedTiles;
  final String styleKey;

  // 1x1 PNG warna krem hangat WISGO (#EFE7D8) untuk fallback halus area belum terunduh
  static final Uint8List _offlinePlaceholderPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR42mP89+8fAAgBAwKf0c+YAAAAAElFTkSuQmCC',
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final url = getTileUrl(coordinates, options);
    return _WisgoCachedTileImageProvider(
      z: coordinates.z,
      x: coordinates.x,
      y: coordinates.y,
      styleKey: styleKey,
      url: url,
      cacheFetchedTiles: cacheFetchedTiles,
      fallbackBytes: _offlinePlaceholderPng,
    );
  }
}

class _WisgoCachedTileImageProvider
    extends ImageProvider<_WisgoCachedTileImageProvider> {
  const _WisgoCachedTileImageProvider({
    required this.z,
    required this.x,
    required this.y,
    required this.styleKey,
    required this.url,
    required this.cacheFetchedTiles,
    required this.fallbackBytes,
  });

  final int z;
  final int x;
  final int y;
  final String styleKey;
  final String url;
  final bool cacheFetchedTiles;
  final Uint8List fallbackBytes;

  @override
  Future<_WisgoCachedTileImageProvider> obtainKey(
    ImageConfiguration configuration,
  ) {
    return SynchronousFuture<_WisgoCachedTileImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _WisgoCachedTileImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(decode),
      scale: 1.0,
      debugLabel: 'WisgoTile($styleKey/$z/$x/$y)',
    );
  }

  Future<ui.Codec> _loadAsync(ImageDecoderCallback decode) async {
    // 1. Cek cache lokal sesuai gaya peta terlebih dahulu (instan & jalan 100% di Mode Pesawat)
    final cached = await OfflineTileStore.readTile(
      z,
      x,
      y,
      styleKey: styleKey,
    );
    if (cached != null && cached.isNotEmpty) {
      final buffer = await ui.ImmutableBuffer.fromUint8List(cached);
      return decode(buffer);
    }

    // 2. Jika perangkat offline: potong & perbesar ubin induk terdekat (z-1..z7) agar tidak pernah polos
    if (NetworkGpsMonitorService.instance.isOffline) {
      final overzoomBytes = await _tryBuildOverzoomTileFromParent();
      if (overzoomBytes != null && overzoomBytes.isNotEmpty) {
        final buffer = await ui.ImmutableBuffer.fromUint8List(overzoomBytes);
        return decode(buffer);
      }
      final buffer = await ui.ImmutableBuffer.fromUint8List(fallbackBytes);
      return decode(buffer);
    }

    // 3. Online: ambil dari Mapbox / Esri lalu simpan opportunistically ke cache lokal sesuai gaya
    try {
      final resp = await http
          .get(
            Uri.parse(url),
            headers: const {'User-Agent': 'WISGO-Sumbar-Mobile/1.0'},
          )
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
        if (cacheFetchedTiles) {
          unawaited(
            OfflineTileStore.writeTile(
              z,
              x,
              y,
              resp.bodyBytes,
              styleKey: styleKey,
            ),
          );
        }
        final buffer = await ui.ImmutableBuffer.fromUint8List(resp.bodyBytes);
        return await decode(buffer);
      }
    } catch (_) {
      // Fallback ke ubin induk bila jaringan putus mendadak saat memuat tile
    }

    final overzoomBytes = await _tryBuildOverzoomTileFromParent();
    if (overzoomBytes != null && overzoomBytes.isNotEmpty) {
      final buffer = await ui.ImmutableBuffer.fromUint8List(overzoomBytes);
      return decode(buffer);
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(fallbackBytes);
    return decode(buffer);
  }

  /// Memotong & memperbesar bagian yang tepat dari ubin induk terdekat (z-1 .. z7)
  /// agar saat zoom sangat dekat atau di pinggir area offline peta tidak pernah polos abu-abu.
  Future<Uint8List?> _tryBuildOverzoomTileFromParent() async {
    // Jika sedang di gaya lain yang belum diunduh saat offline, cek dulu ubin exact di 'medan'
    if (styleKey != 'medan') {
      final medanExact = await OfflineTileStore.readTile(
        z,
        x,
        y,
        styleKey: 'medan',
      );
      if (medanExact != null && medanExact.isNotEmpty) {
        return medanExact;
      }
    }

    for (int parentZ = z - 1; parentZ >= 7; parentZ--) {
      final dz = z - parentZ;
      if (dz > 6) break;
      final px = x >> dz;
      final py = y >> dz;
      Uint8List? parentBytes = await OfflineTileStore.readTile(
        parentZ,
        px,
        py,
        styleKey: styleKey,
      );
      if ((parentBytes == null || parentBytes.isEmpty) && styleKey != 'medan') {
        parentBytes = await OfflineTileStore.readTile(
          parentZ,
          px,
          py,
          styleKey: 'medan',
        );
      }
      if (parentBytes == null || parentBytes.isEmpty) continue;

      ui.Codec? parentCodec;
      ui.Image? parentImg;
      ui.Image? croppedImg;
      try {
        parentCodec = await ui.instantiateImageCodec(parentBytes);
        final frame = await parentCodec.getNextFrame();
        parentImg = frame.image;

        final scale = 1 << dz;
        final subX = x - (px * scale);
        final subY = y - (py * scale);
        final srcW = parentImg.width / scale;
        final srcH = parentImg.height / scale;
        final srcRect = Rect.fromLTWH(subX * srcW, subY * srcH, srcW, srcH);
        const outSize = 256.0;
        const dstRect = Rect.fromLTWH(0, 0, outSize, outSize);

        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder, dstRect);
        final paint = ui.Paint()..filterQuality = ui.FilterQuality.medium;
        canvas.drawImageRect(parentImg, srcRect, dstRect, paint);
        final picture = recorder.endRecording();
        croppedImg = await picture.toImage(outSize.toInt(), outSize.toInt());
        picture.dispose();
        final byteData = await croppedImg.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (byteData != null) {
          return byteData.buffer.asUint8List();
        }
      } catch (_) {
        // Coba parent zoom lebih rendah bila decode gagal
      } finally {
        croppedImg?.dispose();
        parentImg?.dispose();
        parentCodec?.dispose();
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is _WisgoCachedTileImageProvider &&
      other.z == z &&
      other.x == x &&
      other.y == y &&
      other.styleKey == styleKey &&
      other.url == url;

  @override
  int get hashCode => Object.hash(z, x, y, styleKey, url);
}
