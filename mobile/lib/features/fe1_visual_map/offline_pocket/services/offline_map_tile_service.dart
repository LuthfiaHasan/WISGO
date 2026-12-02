import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../../../../core/config/mapbox_config.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../models/destination_model.dart';
import 'offline_tile_store.dart';

/// Data lengkap 1 lokasi/kawasan peta yang sudah disimpan untuk Mode Offline.
/// Menyimpan koordinat, radius cakupan (5–50 km), info wisata, jumlah tile, & ukuran byte.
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
  });

  double get sizeMb => sizeBytes > 0
      ? sizeBytes / (1024 * 1024)
      : (tileCount * 18.0) / 1024.0;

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
      travelTime: 'Tersimpan Offline',
      entryFee: entryFee,
    );
  }
}

/// Layanan Unduh & Cache Ubin Peta Offline WISGO (Mapbox Outdoors / Voyager).
///
/// Fitur utama:
/// - Mendukung cakupan luas **5 km, 15 km, 30 km, hingga 50 km** (1 Kabupaten /
///   Lintas Kota) dengan **Adaptive Zoom** agar cepat diunduh & hemat memori HP.
/// - Tersinkronisasi langsung antara tombol `Simpan Offline` di **Detail Destinasi**,
///   daftar **"Peta Lokasi Offline Saya"** di **Kantong Offline**, dan chip pintasan
///   di atas **Tab Peta**.
class OfflineMapTileService extends ChangeNotifier {
  OfflineMapTileService._();
  static final OfflineMapTileService instance = OfflineMapTileService._();

  /// Pilihan radius cakupan peta offline (5 km hingga 100 km lintas provinsi)
  static const List<double> supportedRadiusOptionsKm = [
    5.0,
    15.0,
    30.0,
    50.0,
    100.0,
  ];

  /// URL aktif untuk unduh & baca ubin offline (Mapbox Outdoors jika token aktif,
  /// atau Voyager modern sebagai fallback bebas layar blank).
  static String get activeTileUrlTemplate => MapboxConfig.activeOfflineTileUrl;

  /// Alias kompatibilitas untuk referensi lama.
  static String get osmTileUrlTemplate => activeTileUrlTemplate;

  static const Map<String, String> _tileHeaders = {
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
  bool get hasOfflineTiles =>
      _cachedTileCount > 0 || _downloadedAreas.isNotEmpty;
  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  int get downloadedInSession => _downloadedInSession;
  int get totalInSession => _totalInSession;
  String get activeDownloadLabel => _activeDownloadLabel;
  List<DownloadedMapArea> get downloadedAreas =>
      List.unmodifiable(_downloadedAreas);

  /// Cek apakah sebuah destinasi/area sudah disimpan untuk Mode Offline.
  bool isAreaDownloaded(String areaId, {String? areaName}) {
    final normId = areaId.trim().toLowerCase();
    final normName = areaName?.trim().toLowerCase();
    return _downloadedAreas.any((a) {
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

  /// Estimasi cepat jumlah tile & MB untuk radius 5 / 15 / 30 / 50 km.
  ({int tileCount, double estimatedMb, int minZoom, int maxZoom})
      estimateDownload({
    required LatLng center,
    required double radiusKm,
  }) {
    final range = zoomRangeForRadius(radiusKm);
    final list = computeTilesForRadius(
      center: center,
      radiusKm: radiusKm,
      minZoom: range.minZoom,
      maxZoom: range.maxZoom,
    );
    final mb = (list.length * 20.0) / 1024.0;
    return (
      tileCount: list.length,
      estimatedMb: mb,
      minZoom: range.minZoom,
      maxZoom: range.maxZoom,
    );
  }

  /// Mengunduh ubin peta Mapbox/Voyager untuk area & radius tertentu dan menyimpannya
  /// ke daftar "Peta Lokasi Offline Saya".
  Future<int> downloadRegionTiles({
    required String areaId,
    required String areaName,
    required LatLng center,
    required double radiusKm,
    String regency = 'Sumatera Barat',
    String category = 'Alam & Geopark',
    String imageUrl =
        'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg',
    String entryFee = 'Rp 10.000',
    String description =
        'Peta offline & informasi lengkap destinasi siap diakses 100% tanpa sinyal.',
    void Function(double progress, int done, int total)? onProgress,
  }) async {
    if (_isDownloading) return 0;

    final range = zoomRangeForRadius(radiusKm);
    final tiles = computeTilesForRadius(
      center: center,
      radiusKm: radiusKm,
      minZoom: range.minZoom,
      maxZoom: range.maxZoom,
    );

    _isDownloading = true;
    _cancelRequested = false;
    _downloadProgress = 0.0;
    _downloadedInSession = 0;
    _totalInSession = tiles.length;
    _activeDownloadLabel =
        '$areaName (Radius ${radiusKm.toStringAsFixed(0)} km)';
    notifyListeners();

    int successCount = 0;
    int sessionBytes = 0;
    const batchSize = 6;
    final client = http.Client();
    final template = activeTileUrlTemplate;

    try {
      for (int i = 0; i < tiles.length; i += batchSize) {
        if (_cancelRequested) break;
        final batch = tiles.sublist(i, math.min(i + batchSize, tiles.length));
        await Future.wait(batch.map((t) async {
          try {
            final existing = await OfflineTileStore.readTile(t.z, t.x, t.y);
            if (existing != null && existing.isNotEmpty) {
              successCount++;
              sessionBytes += existing.length;
              return;
            }
            final url = template
                .replaceAll('{z}', '${t.z}')
                .replaceAll('{x}', '${t.x}')
                .replaceAll('{y}', '${t.y}');
            final resp = await client
                .get(Uri.parse(url), headers: _tileHeaders)
                .timeout(const Duration(seconds: 8));
            if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
              await OfflineTileStore.writeTile(t.z, t.x, t.y, resp.bodyBytes);
              successCount++;
              sessionBytes += resp.bodyBytes.length;
            }
          } catch (_) {
            // Lanjutkan ke tile berikutnya agar 1 error jaringan tidak membatalkan unduhan
          }
        }));

        _downloadedInSession = math.min(i + batch.length, tiles.length);
        _downloadProgress =
            tiles.isEmpty ? 1.0 : _downloadedInSession / tiles.length;
        onProgress?.call(_downloadProgress, _downloadedInSession, tiles.length);
        notifyListeners();
      }

      if (!_cancelRequested) {
        // Simpan ke daftar "Peta Lokasi Offline Saya" walau sebagian tile offline/terbatas
        _downloadedAreas.removeWhere((a) => a.id == areaId);
        _downloadedAreas.insert(
          0,
          DownloadedMapArea(
            id: areaId,
            name: areaName,
            regency: regency,
            category: category,
            imageUrl: imageUrl,
            entryFee: entryFee,
            description: description,
            center: center,
            radiusKm: radiusKm,
            minZoom: range.minZoom,
            maxZoom: range.maxZoom,
            tileCount: successCount > 0 ? successCount : tiles.length,
            sizeBytes: sessionBytes,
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

  /// Menyimpan 1 destinasi wisata langsung dari halaman Detail Destinasi.
  Future<int> saveDestinationOffline({
    required DestinationModel destination,
    required double radiusKm,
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
      onProgress: onProgress,
    );
  }

  /// Menghapus 1 lokasi dari daftar Peta Lokasi Offline Saya.
  void removeSavedArea(String areaId) {
    _downloadedAreas.removeWhere((a) => a.id == areaId);
    notifyListeners();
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
/// 1. Cek tile di penyimpanan lokal terlebih dahulu (instan & 0 internet).
/// 2. Jika belum ada dan perangkat online, unduh dari Mapbox/Voyager lalu simpan
///    otomatis ke cache lokal.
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

    // 3. Online: ambil dari Mapbox / Voyager lalu simpan opportunistically ke cache lokal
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
