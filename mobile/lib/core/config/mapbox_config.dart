import 'package:shared_preferences/shared_preferences.dart';

/// Konfigurasi terpusat Mapbox untuk WISGO (Android, iOS, & Web).
///
/// Cara mengaktifkan Mapbox Outdoors v12 asli:
/// 1. (Direkomendasikan) Isi `MAPBOX_ACCESS_TOKEN=pk.eyJ1...` di `backend/.env` —
///    aplikasi Mobile akan otomatis menyinkronkan & menyimpan token publik ini
///    ke `SharedPreferences` saat online.
/// 2. ATAU jalankan Flutter dengan `--dart-define=MAPBOX_ACCESS_TOKEN=pk.eyJ1...`
/// 3. Tanpa token pun peta tetap berjalan mulus memakai fallback **Esri World Topo Map**
///    sehingga tidak pernah error saat demo.
class MapboxConfig {
  MapboxConfig._();

  static const String _prefsTokenKey = 'wisgo_mapbox_public_token_v1';

  /// Biarkan kosong di Git agar tidak membocorkan token; gunakan backend/.env atau --dart-define.
  static const String defaultPublicToken = '';

  static const String _envToken = String.fromEnvironment(
    'MAPBOX_ACCESS_TOKEN',
    defaultValue: '',
  );

  static String? _runtimeToken;
  static bool _hydrated = false;

  /// Memuat Mapbox Public Token yang sebelumnya disinkronkan dari Backend Hybrid.
  static Future<void> hydrateRuntimeToken() async {
    if (_hydrated) return;
    _hydrated = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsTokenKey)?.trim();
      if (saved != null && saved.startsWith('pk.')) {
        _runtimeToken = saved;
      }
    } catch (_) {}
  }

  /// Mengatur token secara dinamis saat runtime (hanya menerima public token `pk.`).
  static void setRuntimeToken(String? token) {
    final trimmed = token?.trim() ?? '';
    if (trimmed.startsWith('pk.')) {
      _runtimeToken = trimmed;
    } else if (trimmed.isEmpty) {
      _runtimeToken = null;
    }
  }

  /// Menyimpan Mapbox Public Token secara permanen di HP agar tetap aktif saat offline.
  static Future<bool> saveRuntimeToken(String token) async {
    final trimmed = token.trim();
    if (!trimmed.startsWith('pk.')) return false;
    final changed = _runtimeToken != trimmed;
    _runtimeToken = trimmed;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsTokenKey, trimmed);
    } catch (_) {}
    return changed;
  }

  static String get effectiveToken {
    if (_envToken.startsWith('pk.')) return _envToken;
    if (_runtimeToken != null && _runtimeToken!.startsWith('pk.')) {
      return _runtimeToken!;
    }
    return defaultPublicToken;
  }

  static bool get hasValidToken => effectiveToken.startsWith('pk.');

  /// Namespace cache tile agar ubin Mapbox Outdoors tidak tercampur dengan ubin fallback Esri.
  static String get cacheNamespace =>
      hasValidToken ? 'mapbox_outdoors_v12' : 'esri_topo';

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

  /// Label penyedia peta aktif yang ramah pengguna untuk ditampilkan di UI.
  static String get activeProviderLabel =>
      hasValidToken ? 'Peta Mapbox Outdoors' : 'Peta Topografi Offline';
}
