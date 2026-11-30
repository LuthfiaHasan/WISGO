import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import 'offline_tile_store.dart';

class DownloadedMapArea {
  final String id;
  final String name;
  final LatLng center;
  final double radiusKm;
  final int tileCount;
  final DateTime downloadedAt;

  const DownloadedMapArea({
    required this.id,
    required this.name,
    required this.center,
    required this.radiusKm,
    required this.tileCount,
    required this.downloadedAt,
  });
}

/// Layanan Unduh & Cache Ubin Peta OpenStreetMap (OSM) untuk Mode Zero-Signal.
///
/// - Menghitung grid tile Slippy Map `(z, x, y)` berdasarkan titik pusat & radius (km).
/// - Mengunduh tile OSM nyata dengan indikator progres real-time (`0.0 -> 1.0`).
/// - Menyimpan tile secara permanen di perangkat (`path_provider`) agar peta tetap
///   terbuka 100% saat sinyal hilang / Mode Pesawat.
class OfflineMapTileService extends ChangeNotifier {
  OfflineMapTileService._();
  static final OfflineMapTileService instance = OfflineMapTileService._();

  static const String osmTileUrlTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static const Map<String, String> _osmHeaders = {
    'User-Agent': 'WISGO-Sumbar-Mobile/1.0 (https://wisgo.id)',
  };

  int _cachedTileCount = 0;
  int _cachedTotalBytes = 0;
  bool _isDownloading = false;
  bool _cancelRequested = false;
  double _downloadProgress = 0.0;
  int _downloadedInSession = 0;
  int _totalInSession = 0;
  String _activeDownloadLabel = '';
  final List<DownloadedMapArea> _downloadedAreas = [];

  int get cachedTileCount => _cachedTileCount;
  int get cachedTotalBytes => _cachedTotalBytes;
  double get cachedTotalMb => _cachedTotalBytes / (1024 * 1024);
  bool get hasOfflineTiles => _cachedTileCount > 0;
  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  int get downloadedInSession => _downloadedInSession;
  int get totalInSession => _totalInSession;
  String get activeDownloadLabel => _activeDownloadLabel;
  List<DownloadedMapArea> get downloadedAreas =>
      List.unmodifiable(_downloadedAreas);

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

  /// Menghitung estimasi daftar koordinat tile `(z, x, y)` untuk radius tertentu.
  List<({int z, int x, int y})> computeTilesForRadius({
    required LatLng center,
    required double radiusKm,
    int minZoom = 11,
    int maxZoom = 14,
  }) {
    final latDelta = radiusKm / 111.0;
    final cosLat = math.cos(center.latitude * math.pi / 180.0).abs().clamp(0.2, 1.0);
    final lngDelta = radiusKm / (111.32 * cosLat);

    final north = (center.latitude + latDelta).clamp(-85.0, 85.0);
    final south = (center.latitude - latDelta).clamp(-85.0, 85.0);
    final west = (center.longitude - lngDelta).clamp(-180.0, 180.0);
    final east = (center.longitude + lngDelta).clamp(-180.0, 180.0);

    final tiles = <({int z, int x, int y})>[];
    for (int z = minZoom; z <= maxZoom; z++) {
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

  /// Estimasi cepat ukuran unduhan (rata-rata ~18 KB per tile OSM).
  ({int tileCount, double estimatedMb}) estimateDownload({
    required LatLng center,
    required double radiusKm,
  }) {
    final maxZoom = radiusKm <= 5 ? 14 : 13;
    final list = computeTilesForRadius(
      center: center,
      radiusKm: radiusKm,
      minZoom: 10,
      maxZoom: maxZoom,
    );
    final mb = (list.length * 18.0) / 1024.0;
    return (tileCount: list.length, estimatedMb: mb);
  }

  /// Mengunduh ubin peta OpenStreetMap untuk area & radius tertentu.
  Future<int> downloadRegionTiles({
    required String areaId,
    required String areaName,
    required LatLng center,
    required double radiusKm,
    void Function(double progress, int done, int total)? onProgress,
  }) async {
    if (_isDownloading) return 0;

    final maxZoom = radiusKm <= 5 ? 14 : 13;
    final tiles = computeTilesForRadius(
      center: center,
      radiusKm: radiusKm,
      minZoom: 10,
      maxZoom: maxZoom,
    );

    _isDownloading = true;
    _cancelRequested = false;
    _downloadProgress = 0.0;
    _downloadedInSession = 0;
    _totalInSession = tiles.length;
    _activeDownloadLabel = '$areaName (Radius ${radiusKm.toStringAsFixed(0)} km)';
    notifyListeners();

    int successCount = 0;
    const batchSize = 4;
    final client = http.Client();

    try {
      for (int i = 0; i < tiles.length; i += batchSize) {
        if (_cancelRequested) break;
        final batch = tiles.sublist(i, math.min(i + batchSize, tiles.length));
        await Future.wait(batch.map((t) async {
          try {
            if (await OfflineTileStore.hasTile(t.z, t.x, t.y)) {
              successCount++;
              return;
            }
            final url = osmTileUrlTemplate
                .replaceAll('{z}', '${t.z}')
                .replaceAll('{x}', '${t.x}')
                .replaceAll('{y}', '${t.y}');
            final resp = await client
                .get(Uri.parse(url), headers: _osmHeaders)
                .timeout(const Duration(seconds: 8));
            if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
              await OfflineTileStore.writeTile(t.z, t.x, t.y, resp.bodyBytes);
              successCount++;
            }
          } catch (_) {
            // Lanjutkan ke tile berikutnya agar 1 error jaringan tidak membatalkan semua
          }
        }));

        _downloadedInSession = math.min(i + batch.length, tiles.length);
        _downloadProgress =
            tiles.isEmpty ? 1.0 : _downloadedInSession / tiles.length;
        onProgress?.call(_downloadProgress, _downloadedInSession, tiles.length);
        notifyListeners();
      }

      if (!_cancelRequested && successCount > 0) {
        _downloadedAreas.removeWhere((a) => a.id == areaId);
        _downloadedAreas.insert(
          0,
          DownloadedMapArea(
            id: areaId,
            name: areaName,
            center: center,
            radiusKm: radiusKm,
            tileCount: successCount,
            downloadedAt: DateTime.now(),
          ),
        );
      }
    } finally {
      client.close();
      _isDownloading = false;
      _activeDownloadLabel = '';
      await refreshStats();
    }

    return successCount;
  }

  Future<void> clearAllOfflineTiles() async {
    await OfflineTileStore.clearAll();
    _downloadedAreas.clear();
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
/// 1. Cek tile OSM di penyimpanan lokal terlebih dahulu (instan & 0 internet).
/// 2. Jika belum ada dan perangkat sedang online, unduh tile lalu simpan ke cache
///    lokal (ketika layer OSM aktif).
/// 3. Jika perangkat offline dan tile belum diunduh, tampilkan tile fallback krem
///    lembut (bebas error merah/kotak rusak).
class WisgoOfflineFirstTileProvider extends TileProvider {
  WisgoOfflineFirstTileProvider({
    this.cacheFetchedTiles = true,
  });

  final bool cacheFetchedTiles;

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
    required this.url,
    required this.cacheFetchedTiles,
    required this.fallbackBytes,
  });

  final int z;
  final int x;
  final int y;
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
      debugLabel: 'WisgoTile($z/$x/$y)',
    );
  }

  Future<ui.Codec> _loadAsync(ImageDecoderCallback decode) async {
    // 1. Cek cache lokal terlebih dahulu (instan & jalan 100% di Mode Pesawat)
    final cached = await OfflineTileStore.readTile(z, x, y);
    if (cached != null && cached.isNotEmpty) {
      final buffer = await ui.ImmutableBuffer.fromUint8List(cached);
      return decode(buffer);
    }

    // 2. Jika perangkat offline, langsung gunakan ubin krem halus tanpa hang jaringan
    if (NetworkGpsMonitorService.instance.isOffline) {
      final buffer = await ui.ImmutableBuffer.fromUint8List(fallbackBytes);
      return decode(buffer);
    }

    // 3. Online: ambil dari server lalu simpan opportunistically ke cache lokal
    try {
      final resp = await http
          .get(
            Uri.parse(url),
            headers: const {'User-Agent': 'WISGO-Sumbar-Mobile/1.0'},
          )
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
        if (cacheFetchedTiles) {
          unawaited(OfflineTileStore.writeTile(z, x, y, resp.bodyBytes));
        }
        final buffer = await ui.ImmutableBuffer.fromUint8List(resp.bodyBytes);
        return await decode(buffer);
      }
    } catch (_) {
      // Fallback mulus bila jaringan putus mendadak saat memuat tile
    }

    final buffer = await ui.ImmutableBuffer.fromUint8List(fallbackBytes);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) =>
      other is _WisgoCachedTileImageProvider &&
      other.z == z &&
      other.x == x &&
      other.y == y &&
      other.url == url;

  @override
  int get hashCode => Object.hash(z, x, y, url);
}
