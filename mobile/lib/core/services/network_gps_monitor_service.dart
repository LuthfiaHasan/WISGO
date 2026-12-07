import 'dart:async';
import 'dart:math' as math;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Status kunci sinyal satelit GPS yang jujur (tanpa menyamarkan fallback sebagai GPS asli).
enum GpsFixStatus {
  /// Sinyal satelit GPS aktif dan baru saja terkunci real-time.
  locked,

  /// Menggunakan posisi GPS terakhir yang tersimpan di perangkat sambil mencari satelit baru.
  lastKnown,

  /// Sedang mencari sinyal satelit GPS (belum ada koordinat fix).
  searching,

  /// Izin lokasi OS/Browser belum diberikan oleh pengguna.
  permissionDenied,

  /// Layanan GPS/Lokasi di pengaturan perangkat sedang dimatikan.
  serviceDisabled,

  /// Mode simulasi (Web / Emulator tanpa GPS aktif) memakai titik default Padang.
  simulated,
}

/// Layanan Global Pemantau Koneksi Jaringan & GPS Satelit WISGO.
///
/// - Memantau perubahan sinyal internet secara real-time (`connectivity_plus`)
///   plus dukungan Mode Pesawat / simulasi offline manual.
/// - Menjaga pelacakan GPS satelit (`geolocator`) tetap aktif meskipun internet
///   terputus (chip GPS HP tetap menerima sinyal satelit di area Blank Spot).
/// - Menggunakan `getLastKnownPosition()` untuk warm-start instan di blank spot
///   dan membedakan secara jujur antara GPS satelit terkunci vs pencarian vs simulasi.
/// - Memberi sinyal event `wentOfflineTick` agar aplikasi dapat otomatis
///   mengalihkan (auto-redirect) ke Peta Offline saat sinyal hilang.
class NetworkGpsMonitorService extends ChangeNotifier {
  NetworkGpsMonitorService._();
  static final NetworkGpsMonitorService instance = NetworkGpsMonitorService._();

  static const LatLng kDefaultPadangPosition = LatLng(-0.9471, 100.4172);
  static const Distance _geoDistance = Distance();

  bool _started = false;
  bool _isHardwareOffline = false;
  bool _isSimulatedOffline = false;
  int _wentOfflineTick = 0;

  LatLng _currentPosition = kDefaultPadangPosition;
  bool _isGpsLocked = false;
  GpsFixStatus _gpsStatus =
      kIsWeb ? GpsFixStatus.simulated : GpsFixStatus.searching;
  double? _accuracyMeters;
  double? _headingDegrees;
  double? _speedMps;
  DateTime? _lastFixAt;
  final List<LatLng> _trailPoints = <LatLng>[];
  String _gpsNote = kIsWeb
      ? 'Mode Simulasi (Padang) • Aktifkan GPS Browser'
      : 'Mencari Sinyal Satelit GPS…';

  StreamSubscription<List<ConnectivityResult>>? _connSub;
  StreamSubscription<Position>? _gpsSub;

  bool get isHardwareOffline => _isHardwareOffline;
  bool get isSimulatedOffline => _isSimulatedOffline;
  bool get isOffline => _isHardwareOffline || _isSimulatedOffline;
  int get wentOfflineTick => _wentOfflineTick;

  LatLng get currentPosition => _currentPosition;
  bool get isGpsLocked => _isGpsLocked;
  GpsFixStatus get gpsStatus => _gpsStatus;
  bool get hasRealOrCachedFix =>
      _gpsStatus == GpsFixStatus.locked || _gpsStatus == GpsFixStatus.lastKnown;
  bool get isUsingFallbackPadang => !hasRealOrCachedFix;
  bool get needsGpsAction =>
      _gpsStatus == GpsFixStatus.permissionDenied ||
      _gpsStatus == GpsFixStatus.serviceDisabled;
  double? get accuracyMeters => _accuracyMeters;
  double? get headingDegrees => _headingDegrees;
  double? get speedMps => _speedMps;
  DateTime? get lastFixAt => _lastFixAt;
  List<LatLng> get trailPoints => List.unmodifiable(_trailPoints);
  String get gpsNote => _gpsNote;

  /// Jarak geodesik nyata (km) antara dua koordinat.
  static double distanceKmBetween(LatLng a, LatLng b) {
    final meters = _geoDistance.as(LengthUnit.Meter, a, b);
    return meters / 1000.0;
  }

  /// Format jarak ramah pengguna (`450 m` atau `3.2 km`).
  static String formatDistance(double distanceKm) {
    if (distanceKm < 1.0) {
      final meters = (distanceKm * 1000).round();
      return '$meters m';
    }
    if (distanceKm < 10.0) {
      return '${distanceKm.toStringAsFixed(1)} km';
    }
    return '${distanceKm.toStringAsFixed(0)} km';
  }

  /// Sudut arah kompas (bearing 0°–360°, 0° = Utara, 90° = Timur) dari `from` menuju `to`.
  static double bearingDegrees(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180.0;
    final lat2 = to.latitude * math.pi / 180.0;
    final dLng = (to.longitude - from.longitude) * math.pi / 180.0;

    final y = math.sin(dLng) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    final brng = math.atan2(y, x) * 180.0 / math.pi;
    return (brng + 360.0) % 360.0;
  }

  /// Label arah mata angin Bahasa Indonesia dari sudut bearing (0°–360°).
  static String compassDirectionId(double bearingDeg) {
    const labels = [
      'Utara',
      'Timur Laut',
      'Timur',
      'Tenggara',
      'Selatan',
      'Barat Daya',
      'Barat',
      'Barat Laut',
    ];
    final idx = ((bearingDeg + 22.5) % 360.0 ~/ 45.0) % 8;
    return labels[idx];
  }

  void clearTrail() {
    _trailPoints.clear();
    notifyListeners();
  }

  /// Jarak geodesik nyata (km) antara dua koordinat.
  static double distanceKmBetween(LatLng a, LatLng b) {
    final meters = _geoDistance.as(LengthUnit.Meter, a, b);
    return meters / 1000.0;
  }

  /// Format jarak ramah pengguna (`450 m` atau `3.2 km`).
  static String formatDistance(double distanceKm) {
    if (distanceKm < 1.0) {
      final meters = (distanceKm * 1000).round();
      return '$meters m';
    }
    if (distanceKm < 10.0) {
      return '${distanceKm.toStringAsFixed(1)} km';
    }
    return '${distanceKm.toStringAsFixed(0)} km';
  }

  /// Sudut arah kompas (bearing 0°–360°, 0° = Utara, 90° = Timur) dari `from` menuju `to`.
  static double bearingDegrees(LatLng from, LatLng to) {
    final lat1 = from.latitude * math.pi / 180.0;
    final lat2 = to.latitude * math.pi / 180.0;
    final dLng = (to.longitude - from.longitude) * math.pi / 180.0;

    final y = math.sin(dLng) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    final brng = math.atan2(y, x) * 180.0 / math.pi;
    return (brng + 360.0) % 360.0;
  }

  /// Label arah mata angin Bahasa Indonesia dari sudut bearing (0°–360°).
  static String compassDirectionId(double bearingDeg) {
    const labels = [
      'Utara',
      'Timur Laut',
      'Timur',
      'Tenggara',
      'Selatan',
      'Barat Daya',
      'Barat',
      'Barat Laut',
    ];
    final idx = ((bearingDeg + 22.5) % 360.0 ~/ 45.0) % 8;
    return labels[idx];
  }

  /// Memulai listener koneksi & GPS satelit secara aman (toleran lingkungan test/web).
  /// Secara default TIDAK memunculkan dialog izin lokasi OS secara mendadak di Beranda;
  /// dialog izin lokasi OS diminta secara resmi pada layar LocationOnboardingScreen.
  Future<void> ensureStarted({bool requestPermissionIfDenied = false}) async {
    if (!_started) {
      _started = true;
      await _startConnectivityListener();
    }
    unawaited(
      _startSatelliteGpsTracking(
        requestPermissionIfDenied: requestPermissionIfDenied,
      ),
    );
  }

  /// Meminta persetujuan izin lokasi OS/Browser secara eksplisit (dipanggil saat
  /// pengguna menekan tombol "Aktifkan Lokasi" di layar Izin Lokasi atau Peta Offline),
  /// lalu mulai melacak GPS satelit.
  Future<LocationPermission> requestLocationPermissionAndStart() async {
    if (!_started) {
      _started = true;
      await _startConnectivityListener();
    }
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _gpsStatus = kIsWeb
            ? GpsFixStatus.simulated
            : GpsFixStatus.serviceDisabled;
        _gpsNote = kIsWeb
            ? 'Mode Simulasi (Padang) • Layanan Lokasi Nonaktif'
            : 'GPS Perangkat Nonaktif • Nyalakan Lokasi HP';
        notifyListeners();
        return LocationPermission.denied;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        unawaited(
          _startSatelliteGpsTracking(requestPermissionIfDenied: false),
        );
      } else {
        _gpsStatus = kIsWeb
            ? GpsFixStatus.simulated
            : GpsFixStatus.permissionDenied;
        _gpsNote = kIsWeb
            ? 'Mode Simulasi (Padang) • Izin GPS Ditolak'
            : 'Izin GPS Ditolak • Ketuk untuk Aktifkan';
        notifyListeners();
      }
      return permission;
    } catch (_) {
      return LocationPermission.denied;
    }
  }

  /// Membuka pengaturan lokasi/aplikasi OS apabila GPS dimatikan atau izin ditolak permanen.
  Future<void> openDeviceGpsSettings() async {
    try {
      if (_gpsStatus == GpsFixStatus.serviceDisabled) {
        await Geolocator.openLocationSettings();
      } else {
        await Geolocator.openAppSettings();
      }
    } catch (_) {}
  }

  Future<void> _startConnectivityListener() async {
    try {
      final initial = await Connectivity().checkConnectivity();
      _applyConnectivityResults(initial, triggerRedirectEvent: false);
      _connSub = Connectivity().onConnectivityChanged.listen(
        (results) => _applyConnectivityResults(results, triggerRedirectEvent: true),
        onError: (_) {},
      );
    } catch (_) {
      // Aman di lingkungan widget test / platform tanpa plugin connectivity
    }
  }

  void _applyConnectivityResults(
    List<ConnectivityResult> results, {
    required bool triggerRedirectEvent,
  }) {
    final nowOffline = results.isEmpty ||
        results.every((r) => r == ConnectivityResult.none);
    final wasOffline = isOffline;
    _isHardwareOffline = nowOffline;

    if (!wasOffline && isOffline && triggerRedirectEvent) {
      _wentOfflineTick++;
    }
    _refreshNoteForCurrentMode();
    notifyListeners();
  }

  /// Mengaktifkan/mematikan simulasi Mode Offline / Mode Pesawat secara manual.
  void setSimulatedOffline(bool offline, {bool triggerAutoRedirect = true}) {
    final wasOffline = isOffline;
    _isSimulatedOffline = offline;
    if (!wasOffline && isOffline && triggerAutoRedirect) {
      _wentOfflineTick++;
    }
    _refreshNoteForCurrentMode();
    notifyListeners();
  }

  LocationSettings _buildLocationSettings({
    int distanceFilter = 5,
    Duration? timeLimit,
    bool forceAndroidGpsManager = false,
  }) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilter,
        intervalDuration: const Duration(seconds: 3),
        forceLocationManager: forceAndroidGpsManager,
        timeLimit: timeLimit,
      );
    }
    return LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: distanceFilter,
      timeLimit: timeLimit,
    );
  }

  /// Menjalankan pelacakan koordinat satelit GPS (berfungsi 100% tanpa internet).
  Future<void> _startSatelliteGpsTracking({
    bool requestPermissionIfDenied = false,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _gpsStatus = kIsWeb
            ? GpsFixStatus.simulated
            : GpsFixStatus.serviceDisabled;
        _gpsNote = kIsWeb
            ? 'Mode Simulasi (Padang) • GPS Browser Nonaktif'
            : 'GPS Perangkat Nonaktif • Nyalakan Lokasi HP';
        notifyListeners();
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied &&
          requestPermissionIfDenied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _gpsStatus = kIsWeb
            ? GpsFixStatus.simulated
            : GpsFixStatus.permissionDenied;
        _gpsNote = kIsWeb
            ? 'Mode Simulasi (Padang) • Izin Lokasi Belum Aktif'
            : 'Izin GPS Belum Aktif • Ketuk Aktifkan GPS';
        notifyListeners();
        return;
      }

      // 1. Warm-start instan dari posisi terakhir yang tersimpan di chip/OS (0ms di blank spot)
      if (!kIsWeb && !_isGpsLocked) {
        try {
          final last = await Geolocator.getLastKnownPosition();
          if (last != null && !_isGpsLocked) {
            _currentPosition = LatLng(last.latitude, last.longitude);
            _accuracyMeters = last.accuracy;
            _lastFixAt = last.timestamp;
            _gpsStatus = GpsFixStatus.lastKnown;
            _gpsNote =
                'Posisi Terakhir (±${last.accuracy.round()}m) • Mencari Satelit GPS…';
            notifyListeners();
          } else if (!_isGpsLocked) {
            _gpsStatus = GpsFixStatus.searching;
            _gpsNote = 'Mencari Sinyal Satelit GPS…';
            notifyListeners();
          }
        } catch (_) {}
      }

      // 2. Ambil posisi GPS satelit awal dengan cepat (fallback forceLocationManager di Android offline)
      await _fetchSingleGpsFix();

      // 3. Streaming posisi GPS satelit berkelanjutan (tetap jalan saat sinyal hilang, sensitif 3 m)
      _gpsSub?.cancel();
      _gpsSub = Geolocator.getPositionStream(
        locationSettings: _buildLocationSettings(
          distanceFilter: 3,
          forceAndroidGpsManager: false,
        ),
      ).listen(
        _updateGpsPosition,
        onError: (_) {},
      );
    } catch (_) {
      // Aman di widget test / web tanpa izin lokasi
    }
  }

  Future<bool> _fetchSingleGpsFix() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: _buildLocationSettings(
          timeLimit: const Duration(seconds: 7),
          forceAndroidGpsManager: false,
        ),
      );
      _updateGpsPosition(pos);
      return true;
    } catch (_) {
      // Fallback khusus Android saat sinyal internet mati: paksa baca hardware GPS LocationManager
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: _buildLocationSettings(
              timeLimit: const Duration(seconds: 10),
              forceAndroidGpsManager: true,
            ),
          );
          _updateGpsPosition(pos);
          return true;
        } catch (_) {}
      }
      return false;
    }
  }

  void _updateGpsPosition(Position pos) {
    final nextPos = LatLng(pos.latitude, pos.longitude);
    _currentPosition = nextPos;
    _isGpsLocked = true;
    _gpsStatus = GpsFixStatus.locked;
    _accuracyMeters = pos.accuracy;
    if (pos.heading >= 0 && pos.speed > 0.3) {
      _headingDegrees = pos.heading;
    } else if (pos.heading >= 0 && _headingDegrees == null) {
      _headingDegrees = pos.heading;
    }
    _speedMps = pos.speed >= 0 ? pos.speed : _speedMps;
    _lastFixAt = pos.timestamp;
    if (_trailPoints.isEmpty) {
      _trailPoints.add(nextPos);
    } else {
      final last = _trailPoints.last;
      final movedMeters = _geoDistance.as(LengthUnit.Meter, last, nextPos);
      if (movedMeters >= 5) {
        _trailPoints.add(nextPos);
        if (_trailPoints.length > 120) {
          _trailPoints.removeAt(0);
        }
      }
    }
    _refreshNoteForCurrentMode();
    notifyListeners();
  }

  void _refreshNoteForCurrentMode() {
    if (_gpsStatus == GpsFixStatus.locked) {
      final acc = _accuracyMeters != null ? '±${_accuracyMeters!.round()}m' : '';
      _gpsNote = isOffline
          ? 'GPS Satelit Terkunci (Offline${acc.isNotEmpty ? ' • $acc' : ''})'
          : 'GPS Satelit Aktif${acc.isNotEmpty ? ' ($acc)' : ''}';
    } else if (_gpsStatus == GpsFixStatus.lastKnown) {
      final acc = _accuracyMeters != null ? '±${_accuracyMeters!.round()}m' : '';
      _gpsNote =
          'Posisi Terakhir${acc.isNotEmpty ? ' ($acc)' : ''} • Mencari Satelit GPS…';
    }
  }

  /// Meminta pembaruan posisi GPS satu kali (misal saat pengguna mengetuk tombol Lokasi Saya).
  /// Jika `requestPermission: true` dan izin belum aktif, akan meminta izin OS terlebih dahulu.
  Future<LatLng> refreshLocationNow({bool requestPermission = false}) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _gpsStatus = kIsWeb
            ? GpsFixStatus.simulated
            : GpsFixStatus.serviceDisabled;
        _gpsNote = kIsWeb
            ? 'Mode Simulasi (Padang) • GPS Nonaktif'
            : 'GPS Perangkat Nonaktif • Nyalakan Lokasi HP';
        notifyListeners();
        return _currentPosition;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && requestPermission) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse) {
        if (!_isGpsLocked && _gpsStatus != GpsFixStatus.lastKnown) {
          _gpsStatus = GpsFixStatus.searching;
          _gpsNote = 'Mencari Sinyal Satelit GPS…';
          notifyListeners();
        }
        await _fetchSingleGpsFix();
        if (_gpsSub == null) {
          unawaited(
            _startSatelliteGpsTracking(requestPermissionIfDenied: false),
          );
        }
      } else {
        _gpsStatus = kIsWeb
            ? GpsFixStatus.simulated
            : GpsFixStatus.permissionDenied;
        _gpsNote = kIsWeb
            ? 'Mode Simulasi (Padang) • Izin Lokasi Belum Aktif'
            : 'Izin GPS Belum Aktif • Ketuk Aktifkan GPS';
        notifyListeners();
      }
    } catch (_) {}
    return _currentPosition;
  }

  void disposeStreams() {
    _connSub?.cancel();
    _gpsSub?.cancel();
    _gpsSub = null;
    _started = false;
  }
}
