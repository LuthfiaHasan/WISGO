import 'package:latlong2/latlong.dart';

class BmkgWeatherCoverage {
  final DateTime syncedAt;
  final bool complete;
  final List<BmkgAreaWarning> warnings;

  const BmkgWeatherCoverage({
    required this.syncedAt,
    required this.complete,
    required this.warnings,
  });

  factory BmkgWeatherCoverage.fromJson(Map<String, dynamic> json) {
    return BmkgWeatherCoverage(
      syncedAt: DateTime.parse(json['synced_at'] as String),
      complete: json['complete'] == true,
      warnings: (json['warnings'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(BmkgAreaWarning.fromJson)
          .toList(),
    );
  }

  BmkgAreaWarning? warningAt(LatLng location, DateTime now) {
    BmkgAreaWarning? match;
    for (final warning in warnings) {
      if (warning.expires.isAfter(now) &&
          warning.rings.any((ring) => _containsPoint(ring, location)) &&
          (match == null || warning.expires.isAfter(match.expires))) {
        match = warning;
      }
    }
    return match;
  }
}

class BmkgAreaWarning {
  final String title;
  final String area;
  final DateTime expires;
  final List<List<LatLng>> rings;

  String get headline => title.trim().isNotEmpty ? title.trim() : area.trim();

  const BmkgAreaWarning({
    required this.title,
    required this.area,
    required this.expires,
    required this.rings,
  });

  factory BmkgAreaWarning.fromJson(Map<String, dynamic> json) {
    final rings = <List<LatLng>>[];
    for (final encodedRing in json['rings'] as List<dynamic>) {
      rings.add([
        for (final pair in encodedRing as List<dynamic>)
          LatLng(
            (pair[0] as num).toDouble(),
            (pair[1] as num).toDouble(),
          ),
      ]);
    }
    return BmkgAreaWarning(
      title: json['title'] as String,
      area: json['area'] as String,
      expires: DateTime.parse(json['expires'] as String),
      rings: rings,
    );
  }
}

// CAP coordinates are latitude, longitude. Count crossings of an eastward ray
// from the GPS fix, including points on the polygon boundary as affected.
bool _containsPoint(List<LatLng> ring, LatLng point) {
  var inside = false;
  for (var i = 1; i < ring.length; i++) {
    final a = ring[i - 1];
    final b = ring[i];
    final minLat = a.latitude < b.latitude ? a.latitude : b.latitude;
    final maxLat = a.latitude > b.latitude ? a.latitude : b.latitude;
    final minLng = a.longitude < b.longitude ? a.longitude : b.longitude;
    final maxLng = a.longitude > b.longitude ? a.longitude : b.longitude;
    if (point.latitude >= minLat &&
        point.latitude <= maxLat &&
        point.longitude >= minLng &&
        point.longitude <= maxLng) {
      final cross =
          (point.latitude - a.latitude) * (b.longitude - a.longitude) -
              (point.longitude - a.longitude) * (b.latitude - a.latitude);
      if (cross.abs() < 1e-12) return true;
    }
    if ((a.latitude > point.latitude) != (b.latitude > point.latitude)) {
      final edgeLng = a.longitude +
          (b.longitude - a.longitude) *
              (point.latitude - a.latitude) /
              (b.latitude - a.latitude);
      if (point.longitude < edgeLng) inside = !inside;
    }
  }
  return inside;
}
