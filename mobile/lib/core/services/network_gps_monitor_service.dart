import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Layanan Global Pemantau Koneksi Jaringan & GPS Satelit WISGO.
///
/// - Memantau perubahan sinyal internet secara real-time (`connectivity_plus`)
///   plus dukungan Mode Pesawat / simulasi offline manual.
/// - Menjaga pelacakan GPS satelit (`geolocator`) tetap aktif meskipun internet
///   terputus (chip GPS HP tetap menerima sinyal satelit di area Blank Spot).
/// - Memberi sinyal event `wentOfflineTick` agar aplikasi dapat otomatis
///   mengalihkan (auto-redirect) ke Peta Offline saat sinyal hilang.
class NetworkGpsMonitorService extends ChangeNotifier {
  NetworkGpsMonitorService._();
  static final NetworkGpsMonitorService instance = NetworkGpsMonitorService._();

  static const LatLng kDefaultPadangPosition = LatLng(-0.9471, 100.4172);

  bool _started = false;
  bool _isHardwareOffline = false;
  bool _isSimulatedOffline = false;
  int _wentOfflineTick = 0;

  LatLng _currentPosition = kDefaultPadangPosition;
  bool _isGpsLocked = false;
  double? _accuracyMeters;
  double? _headingDegrees;
  final List<LatLng> _trailPoints = <LatLng>[];
  String _gpsNote = 'GPS Siaga (Sumatera Barat)';

  StreamSubscription<List<ConnectivityResult>>? _connSub;
  StreamSubscription<Position>? _gpsSub;

  bool get isHardwareOffline => _isHardwareOffline;
  bool get isSimulatedOffline => _isSimulatedOffline;
  bool get isOffline => _isHardwareOffline || _isSimulatedOffline;
  int get wentOfflineTick => _wentOfflineTick;

  LatLng get currentPosition => _currentPosition;
  bool get isGpsLocked => _isGpsLocked;
  double? get accuracyMeters => _accuracyMeters;
  double? get headingDegrees => _headingDegrees;
  List<LatLng> get trailPoints => List.unmodifiable(_trailPoints);
  String get gpsNote => _gpsNote;

  void clearTrail() {
    _trailPoints.clear();
    notifyListeners();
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
  /// pengguna menekan tombol "Aktifkan Lokasi" di layar Izin Lokasi), lalu mulai
  /// melacak GPS satelit sebelum masuk ke Beranda.
  Future<LocationPermission> requestLocationPermissionAndStart() async {
    if (!_started) {
      _started = true;
      await _startConnectivityListener();
    }
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _gpsNote = 'GPS Perangkat Nonaktif (Pakai Titik Padang)';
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
        _gpsNote = 'Izin GPS Ditolak (Pakai Titik Padang)';
        notifyListeners();
      }
      return permission;
    } catch (_) {
      return LocationPermission.denied;
    }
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
    notifyListeners();
  }

  /// Mengaktifkan/mematikan simulasi Mode Offline / Mode Pesawat secara manual.
  void setSimulatedOffline(bool offline, {bool triggerAutoRedirect = true}) {
    final wasOffline = isOffline;
    _isSimulatedOffline = offline;
    if (!wasOffline && isOffline && triggerAutoRedirect) {
      _wentOfflineTick++;
    }
    notifyListeners();
  }

  /// Menjalankan pelacakan koordinat satelit GPS (berfungsi 100% tanpa internet).
  Future<void> _startSatelliteGpsTracking({
    bool requestPermissionIfDenied = false,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _gpsNote = 'GPS Perangkat Nonaktif (Pakai Titik Padang)';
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
        _gpsNote = 'Izin GPS Belum Aktif (Pakai Titik Padang)';
        notifyListeners();
        return;
      }

      // Ambil posisi awal dengan cepat
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 6),
          ),
        );
        _updateGpsPosition(pos);
      } catch (_) {}

      // Streaming posisi GPS satelit berkelanjutan (tetap jalan saat sinyal hilang, sensitif 3 m)
      _gpsSub?.cancel();
      _gpsSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 3,
        ),
      ).listen(
        _updateGpsPosition,
        onError: (_) {},
      );
    } catch (_) {
      // Aman di widget test / web tanpa izin lokasi
    }
  }

  void _updateGpsPosition(Position pos) {
    final nextPos = LatLng(pos.latitude, pos.longitude);
    _currentPosition = nextPos;
    _isGpsLocked = true;
    _accuracyMeters = pos.accuracy;
    if (pos.heading >= 0 && pos.speed > 0.3) {
      _headingDegrees = pos.heading;
    }
    if (_trailPoints.isEmpty) {
      _trailPoints.add(nextPos);
    } else {
      final last = _trailPoints.last;
      final movedMeters = const Distance().as(LengthUnit.Meter, last, nextPos);
      if (movedMeters >= 5) {
        _trailPoints.add(nextPos);
        if (_trailPoints.length > 120) {
          _trailPoints.removeAt(0);
        }
      }
    }
    _gpsNote = isOffline
        ? 'GPS Satelit Aktif (Tanpa Internet • ±${pos.accuracy.round()}m)'
        : 'GPS Aktif (±${pos.accuracy.round()}m)';
    notifyListeners();
  }

  /// Meminta pembaruan posisi GPS satu kali (misal saat pengguna mengetuk tombol Pusatkan).
  Future<LatLng> refreshLocationNow() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 5),
          ),
        );
        _updateGpsPosition(pos);
      }
    } catch (_) {}
    return _currentPosition;
  }

  void disposeStreams() {
    _connSub?.cancel();
    _gpsSub?.cancel();
    _started = false;
  }
}
