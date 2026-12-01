/// Konfigurasi terpusat Mapbox untuk WISGO (Android, iOS, & Web).
///
/// Cara mengaktifkan Mapbox Outdoors / Streets asli:
/// 1. Tempelkan Mapbox Public Access Token (`pk.eyJ1...`) pada [defaultPublicToken]
///    ATAU jalankan Flutter dengan `--dart-define=MAPBOX_ACCESS_TOKEN=pk.eyJ1...`
/// 2. Tanpa token pun peta tetap tampil modern & bersih menggunakan fallback
///    basemap **CartoDB Voyager** (warna krem-hijau-biru lembut) sehingga tidak
///    pernah layar kosong saat demo.
class MapboxConfig {
  MapboxConfig._();

  /// Tempelkan Mapbox Access Token (`pk.eyJ1...`) di sini jika sudah tersedia.
  static const String defaultPublicToken = '';

  static const String _envToken = String.fromEnvironment(
    'MAPBOX_ACCESS_TOKEN',
    defaultValue: '',
  );

  static String? _runtimeToken;

  /// Mengatur token secara dinamis saat runtime (opsional, misal dari env/pengaturan).
  static void setRuntimeToken(String? token) {
    _runtimeToken = token?.trim();
  }

  static String get effectiveToken {
    if (_runtimeToken != null && _runtimeToken!.isNotEmpty) {
      return _runtimeToken!;
    }
    if (_envToken.isNotEmpty) return _envToken;
    return defaultPublicToken;
  }

  static bool get hasValidToken => effectiveToken.startsWith('pk.');

  /// Basemap cadangan tajam, bebas API Key & bebas watermark (Esri Street & Topo).
  static const String fallbackStreetTileUrl =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}';

  static const String fallbackTopoTileUrl =
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Topo_Map/MapServer/tile/{z}/{y}/{x}';

  /// URL Mapbox Outdoors v12 (kontur gunung, bayangan bukit 3D, hutan & danau jernih).
  /// Otomatis fallback ke Esri World Topo Map (bebas API Key) jika token Mapbox belum diisi.
  static String get outdoorsTileUrl {
    if (!hasValidToken) return fallbackTopoTileUrl;
    return 'https://api.mapbox.com/styles/v1/mapbox/outdoors-v12/tiles/256/{z}/{x}/{y}@2x?access_token=$effectiveToken';
  }

  /// URL Mapbox Streets v12 (jalan raya & kota bersih minimalis).
  /// Otomatis fallback ke Esri World Street Map (bebas API Key) jika token Mapbox belum diisi.
  static String get streetsTileUrl {
    if (!hasValidToken) return fallbackStreetTileUrl;
    return 'https://api.mapbox.com/styles/v1/mapbox/streets-v12/tiles/256/{z}/{x}/{y}@2x?access_token=$effectiveToken';
  }

  /// URL Mapbox Satellite Streets v12 (citra satelit + label jalan).
  static String get satelliteStreetsTileUrl {
    if (!hasValidToken) {
      return 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
    }
    return 'https://api.mapbox.com/styles/v1/mapbox/satellite-streets-v12/tiles/256/{z}/{x}/{y}@2x?access_token=$effectiveToken';
  }

  /// URL utama untuk render & unduh ubin Peta Offline WISGO.
  static String get activeOfflineTileUrl => outdoorsTileUrl;

  /// Label penyedia peta aktif untuk ditampilkan di UI.
  static String get activeProviderLabel =>
      hasValidToken ? 'Mapbox Outdoors' : 'Mapbox Engine (Esri Topo)';
}
