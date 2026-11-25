import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:geolocator/geolocator.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../models/gamification_model.dart';

/// Service Gamifikasi WISGO terpusat (ChangeNotifier Singleton):
/// Satu sumber kebenaran untuk Paspor Digital Minang (10 Destinasi Ikonik Admin),
/// Validasi Anti-Fake GPS (<= 200m), Akumulasi XP/Level, Lencana, dan Sertifikat Gubernur.
class GamificationService extends ChangeNotifier {
  static final GamificationService _instance = GamificationService._internal();
  static GamificationService get instance => _instance;

  GamificationService._internal() {
    _initializeData();
    ApiConfig.authNotifier.addListener(_onAuthStateChanged);
  }

  // --- STATE ---
  late int _currentXp;
  late int _currentPoints;
  late int _totalTrips;
  late int _totalCheckpoints;
  late List<ChallengeMission> _challenges;
  late List<GamificationBadge> _badges;
  late List<CheckInActivity> _activityHistory;
  late List<PassportSpotItem> _passportSpots;
  GovernorCertificateModel? _governorCertificate;
  bool _isSyncingPassport = false;
  String _lastSyncedUserId = '';

  /// Khusus unit/widget test tanpa server aktif. Di produksi selalu `false`
  /// agar stempel tidak pernah dipalsukan secara lokal saat offline / server 500.
  @visibleForTesting
  bool allowLocalCheckInFallback = false;

  // --- GETTERS ---
  int get currentXp => _currentXp;
  int get currentPoints => _currentPoints;
  int get totalTrips => _totalTrips;
  int get totalCheckpoints => _totalCheckpoints;
  List<ChallengeMission> get challenges => List.unmodifiable(_challenges);
  List<GamificationBadge> get badges => List.unmodifiable(_badges);
  List<CheckInActivity> get activityHistory => List.unmodifiable(_activityHistory);
  List<PassportSpotItem> get passportSpots => List.unmodifiable(_passportSpots);
  GovernorCertificateModel? get governorCertificate => _governorCertificate;
  bool get isSyncingPassport => _isSyncingPassport;

  int get completedStampsCount => _passportSpots.where((s) => s.isCompleted).length;
  int get requiredStampsCount => _passportSpots.isEmpty ? 10 : _passportSpots.length;
  bool get isEligibleForCertificate =>
      requiredStampsCount > 0 && completedStampsCount >= requiredStampsCount;

  ChallengeMission get primaryChallenge => _challenges.first;
  AdventurerGrade get currentGrade => AdventurerGrade.fromXp(_currentXp);

  AdventurerGrade? get nextGrade {
    final curLevel = currentGrade.level;
    if (curLevel >= 5) return null;
    return AdventurerGrade.allGrades[curLevel];
  }

  int get xpIntoCurrentLevel => _currentXp - currentGrade.minXp;

  int get xpSpanForCurrentLevel {
    final next = nextGrade;
    if (next == null) return 1000;
    return next.minXp - currentGrade.minXp;
  }

  int get targetXpForNextLevel => nextGrade?.minXp ?? 3000;

  double get levelProgressRatio {
    final span = xpSpanForCurrentLevel;
    if (span <= 0) return 1.0;
    return (xpIntoCurrentLevel / span).clamp(0.0, 1.0);
  }

  int get levelProgressPercent => (levelProgressRatio * 100).toInt();
  int get unlockedBadgeCount => _badges.where((b) => b.isUnlocked).length;
  int get lockedBadgeCount => _badges.where((b) => !b.isUnlocked).length;

  void _onAuthStateChanged() {
    final uid = ApiConfig.isAuthenticated ? ApiConfig.currentUserId : '';
    if (uid != _lastSyncedUserId) {
      _lastSyncedUserId = uid;
      _initializeData();
      notifyListeners();
      if (uid.isNotEmpty) {
        syncPassportFromBackend();
      }
    }
  }

  static List<PassportSpotItem> defaultIconicSpots() {
    return const [
      PassportSpotItem(
        id: 'dest-001',
        name: 'Lembah Harau (Aka Barayun & Sarasah Bunta)',
        regency: 'Kab. Lima Puluh Kota',
        latitude: -0.1023,
        longitude: 100.6728,
        badgeName: 'Lencana Geopark Lembah Harau',
        qrPlacardCode: 'QR-SMBR-LPK-001',
      ),
      PassportSpotItem(
        id: 'dest-002',
        name: 'Jam Gadang & Taman Panorama Bukittinggi',
        regency: 'Kota Bukittinggi',
        latitude: -0.30519,
        longitude: 100.36947,
        badgeName: 'Lencana Penjaga Waktu Minang',
        qrPlacardCode: 'QR-SMBR-BKT-002',
      ),
      PassportSpotItem(
        id: 'dest-003',
        name: 'Istano Basa Pagaruyung Batusangkar',
        regency: 'Kab. Tanah Datar',
        latitude: -0.47126,
        longitude: 100.62142,
        badgeName: 'Lencana Pusaka Pagaruyung',
        qrPlacardCode: 'QR-SMBR-TND-003',
      ),
      PassportSpotItem(
        id: 'dest-005',
        name: 'Kawasan Bahari Terpadu Mandeh',
        regency: 'Kab. Pesisir Selatan',
        latitude: -1.2186,
        longitude: 100.4192,
        badgeName: 'Lencana Raja Ampat Ranah Minang',
        qrPlacardCode: 'QR-SMBR-PSL-005',
      ),
      PassportSpotItem(
        id: 'dest-006',
        name: 'Jembatan Layang & Panorama Kelok 9',
        regency: 'Kab. Lima Puluh Kota',
        latitude: -0.0681,
        longitude: 100.6978,
        badgeName: 'Lencana Ikon Kelok Sembilan',
        qrPlacardCode: 'QR-SMBR-LPK-006',
      ),
      PassportSpotItem(
        id: 'dest-007',
        name: 'Puncak Lawang & Panorama Danau Maninjau',
        regency: 'Kab. Agam',
        latitude: -0.2683,
        longitude: 100.2375,
        badgeName: 'Lencana Panorama Danau Maninjau',
        qrPlacardCode: 'QR-SMBR-AGM-007',
      ),
      PassportSpotItem(
        id: 'dest-009',
        name: 'Pantai Air Manis & Batu Malin Kundang',
        regency: 'Kota Padang',
        latitude: -0.9897,
        longitude: 100.3592,
        badgeName: 'Lencana Legenda Pantai Air Manis',
        qrPlacardCode: 'QR-SMBR-PDG-009',
      ),
      PassportSpotItem(
        id: 'dest-013',
        name: 'Nagari Tuo Pariangan (Desa Terindah)',
        regency: 'Kab. Tanah Datar',
        latitude: -0.4578,
        longitude: 100.4936,
        badgeName: 'Lencana Nagari Tuo Pariangan',
        qrPlacardCode: 'QR-SMBR-TND-013',
      ),
      PassportSpotItem(
        id: 'dest-018',
        name: 'Danau Singkarak & Sentra Kuliner Ikan Bilih',
        regency: 'Kab. Tanah Datar',
        latitude: -0.6175,
        longitude: 100.5367,
        badgeName: 'Lencana Danau Singkarak',
        qrPlacardCode: 'QR-SMBR-TND-018',
      ),
      PassportSpotItem(
        id: 'dest-019',
        name: 'Cagar Alam & Air Terjun Lembah Anai',
        regency: 'Kab. Tanah Datar',
        latitude: -0.4836,
        longitude: 100.3389,
        badgeName: 'Lencana Pesona Lembah Anai',
        qrPlacardCode: 'QR-SMBR-TND-019',
      ),
    ];
  }

  /// Cocokkan hasil scan QR atau ketikan manual kode plakat (mis. `QR-SMBR-LPK-001`,
  /// `dest-001`, atau URL `https://.../qr/QR-SMBR-LPK-001`) ke salah satu 10 spot ikonik aktif.
  PassportSpotItem? resolveSpotByQrOrCode(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;

    String candidate = trimmed;
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.hasScheme) {
      final qCode = uri.queryParameters['code'] ??
          uri.queryParameters['qr'] ??
          uri.queryParameters['destination_id'];
      if (qCode != null && qCode.trim().isNotEmpty) {
        candidate = qCode.trim();
      } else if (uri.pathSegments.isNotEmpty) {
        candidate = uri.pathSegments.last.trim();
      }
    }

    final lower = candidate.toLowerCase();
    for (final spot in _passportSpots) {
      if (spot.id.toLowerCase() == lower ||
          (spot.qrPlacardCode.isNotEmpty && spot.qrPlacardCode.toLowerCase() == lower) ||
          spot.name.toLowerCase() == lower) {
        return spot;
      }
    }
    return null;
  }

  /// Baseline bersih (0/10 stempel untuk user baru / tamu)
  void _initializeData() {
    _currentXp = 0;
    _currentPoints = 0;
    _totalTrips = 0;
    _totalCheckpoints = 0;
    _governorCertificate = null;
    _passportSpots = List<PassportSpotItem>.from(defaultIconicSpots());

    _challenges = [
      ChallengeMission(
        id: 'chl-10-destinasi',
        title: 'Tantangan 10 Destinasi Ikonik Sumbar',
        tagline: 'Tandai Check Point, Kumpulkan XP & Buka Sertifikat Gubernur',
        description:
            'Check-in GPS (≤ 200m) pada 10 Kawasan Destinasi Ikonik Resmi pilihan Admin Dispar Sumbar.',
        region: 'Sumatera Barat',
        targetCheckpoints: _passportSpots.length,
        currentCheckpoints: 0,
        xpReward: 500,
        pointsReward: 500,
        isCompleted: false,
        badgeRewardId: 'badge_wanderer_master',
        checkpointLocations: _passportSpots.map((s) => s.name).toList(),
      ),
    ];

    _badges = [
      const GamificationBadge(
        id: 'badge_grade_1',
        title: 'Lencana Beginner',
        subtitle: 'Level 1 – Awal Penjelajahan',
        category: 'Grade',
        icon: Icons.hiking_rounded,
        color: AppColors.muted,
        isUnlocked: true,
        requirementDescription: 'Mulai perjalanan dan check-in GPS pertama di Sumatera Barat',
      ),
      const GamificationBadge(
        id: 'badge_grade_2',
        title: 'Lencana Explorer',
        subtitle: 'Level 2 – Penjelajah Aktif',
        category: 'Grade',
        icon: Icons.explore_rounded,
        color: AppColors.pinNavigasiBiru,
        isUnlocked: false,
        xpReward: 200,
        requirementDescription: 'Raih minimal 300 XP dari check-in & misi destinasi',
      ),
      const GamificationBadge(
        id: 'badge_grade_3',
        title: 'Lencana Adventurer',
        subtitle: 'Level 3 – Penakluk Medan',
        category: 'Grade',
        icon: Icons.terrain_rounded,
        color: AppColors.success,
        isUnlocked: false,
        xpReward: 300,
        requirementDescription: 'Raih minimal 700 XP penjelajahan',
      ),
      const GamificationBadge(
        id: 'badge_grade_4',
        title: 'Lencana Trailblazer',
        subtitle: 'Level 4 – Perintis Rute',
        category: 'Grade',
        icon: Icons.stars_rounded,
        color: AppColors.warning,
        isUnlocked: false,
        xpReward: 400,
        requirementDescription: 'Raih minimal 1.200 XP penjelajahan',
      ),
      const GamificationBadge(
        id: 'badge_grade_5',
        title: 'Lencana Wanderer',
        subtitle: 'Level 5 – Maestro Ranah Minang',
        category: 'Grade',
        icon: Icons.auto_awesome_rounded,
        color: AppColors.forest,
        isUnlocked: false,
        requirementDescription: 'Raih 2.000+ XP dan tuntaskan 10/10 Paspor Digital',
      ),
      const GamificationBadge(
        id: 'badge_wanderer_master',
        title: 'Sertifikat Gubernur Sumbar',
        subtitle: '10/10 Destinasi Ikonik Tuntas',
        category: 'Tantangan',
        icon: Icons.workspace_premium_rounded,
        color: AppColors.goldMinang,
        isUnlocked: false,
        xpReward: 500,
        requirementDescription: 'Kumpulkan seluruh 10 stempel Paspor Digital Minang',
      ),
    ];

    _activityHistory = [];
  }

  bool _isBusinessRejection4xx(ApiResponse<dynamic> response) {
    return !response.isSuccess &&
        response.statusCode >= 400 &&
        response.statusCode < 500 &&
        response.statusCode != 408 &&
        !response.message.startsWith('Respon server tidak valid');
  }

  /// Haversine jarak dalam meter (sinkron dengan backend Go `CalculateHaversineDistance`)
  static double calculateDistanceMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthRadiusMeters = 6371000.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLng = (lng2 - lng1) * math.pi / 180.0;
    final rLat1 = lat1 * math.pi / 180.0;
    final rLat2 = lat2 * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rLat1) * math.cos(rLat2) * math.sin(dLng / 2) * math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusMeters * c;
  }

  /// Ambil koordinat GPS perangkat asli menggunakan `geolocator`.
  /// Mencoba akurasi tinggi terlebih dahulu lalu fallback ke akurasi sedang/rendah
  /// agar stabil di Chrome Web / Laptop Windows maupun Android/iOS.
  Future<({double? latitude, double? longitude, String? error})> fetchDeviceGpsPosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return (
          latitude: null,
          longitude: null,
          error: 'Layanan GPS perangkat sedang nonaktif. Aktifkan Lokasi/GPS di perangkat atau gunakan tombol simulasi.',
        );
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return (
          latitude: null,
          longitude: null,
          error: 'Izin lokasi ditolak. Izinkan akses lokasi di browser/perangkat atau gunakan tombol simulasi.',
        );
      }

      // 1. Coba akurasi tinggi (GPS fisik / Wi-Fi akurat)
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
        return (latitude: pos.latitude, longitude: pos.longitude, error: null);
      } catch (_) {
        // 2. Fallback akurasi rendah/sedang (jauh lebih stabil di Chrome Desktop & ruangan tertutup)
        try {
          final fallbackPos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.low,
              timeLimit: Duration(seconds: 10),
            ),
          );
          return (latitude: fallbackPos.latitude, longitude: fallbackPos.longitude, error: null);
        } catch (fallbackErr) {
          // 3. Fallback posisi terakhir tersimpan (khusus native Android/iOS, tidak tersedia di Web)
          if (!kIsWeb) {
            final lastPos = await Geolocator.getLastKnownPosition();
            if (lastPos != null) {
              return (latitude: lastPos.latitude, longitude: lastPos.longitude, error: null);
            }
          }
          rethrow;
        }
      }
    } on MissingPluginException {
      return (
        latitude: null,
        longitude: null,
        error: 'Plugin GPS belum termuat. Hentikan lalu jalankan ulang aplikasi (full restart, bukan hot reload).',
      );
    } on TimeoutException {
      return (
        latitude: null,
        longitude: null,
        error: 'Sinyal GPS timeout. Pastikan Lokasi di Windows/HP aktif dan coba lagi, atau gunakan tombol simulasi.',
      );
    } on PermissionDeniedException {
      return (
        latitude: null,
        longitude: null,
        error: 'Izin lokasi ditolak oleh browser/OS. Aktifkan izin lokasi lalu coba lagi.',
      );
    } on LocationServiceDisabledException {
      return (
        latitude: null,
        longitude: null,
        error: 'Layanan lokasi (GPS) pada perangkat sedang mati. Nyalakan GPS atau gunakan tombol simulasi.',
      );
    } catch (e) {
      debugPrint('[Gamification GPS ERROR] $e');
      return (
        latitude: null,
        longitude: null,
        error: 'GPS gagal dibaca ($e). Pastikan akses lokasi browser/OS aktif atau gunakan tombol simulasi.',
      );
    }
  }

  void _rebuildDerivedProgressFromSpots() {
    final completedSpots = _passportSpots.where((s) => s.isCompleted).toList();
    final completedCount = completedSpots.length;
    final requiredCount = _passportSpots.isEmpty ? 10 : _passportSpots.length;
    final isNowCompleted = completedCount >= requiredCount;

    _totalCheckpoints = completedCount;
    _totalTrips = completedCount;
    _currentXp = (completedCount * 50) + (isNowCompleted ? 500 : 0);
    _currentPoints = (completedCount * 100) + (isNowCompleted ? 500 : 0);

    if (_challenges.isNotEmpty) {
      final base = _challenges[0];
      _challenges[0] = ChallengeMission(
        id: base.id,
        title: base.title,
        tagline: base.tagline,
        description: base.description,
        region: base.region,
        targetCheckpoints: requiredCount,
        currentCheckpoints: completedCount,
        xpReward: base.xpReward,
        pointsReward: base.pointsReward,
        isCompleted: isNowCompleted,
        badgeRewardId: base.badgeRewardId,
        checkpointLocations: _passportSpots.map((s) => s.name).toList(),
      );
    }

    final currentLvl = currentGrade.level;
    for (int i = 0; i < _badges.length; i++) {
      final b = _badges[i];
      if (b.id.startsWith('badge_grade_')) {
        final lvl = int.tryParse(b.id.replaceFirst('badge_grade_', '')) ?? 1;
        _badges[i] = b.copyWith(isUnlocked: lvl <= currentLvl);
      } else if (b.id == 'badge_wanderer_master') {
        _badges[i] = b.copyWith(isUnlocked: isNowCompleted);
      }
    }

    final sortedCompleted = List<PassportSpotItem>.from(completedSpots)
      ..sort((a, b) => (b.completedAt ?? DateTime(2000)).compareTo(a.completedAt ?? DateTime(2000)));
    _activityHistory = sortedCompleted
        .map(
          (s) => CheckInActivity(
            id: 'stamp-${s.id}',
            destinationTitle: s.name,
            region: s.regency,
            timestamp: s.completedAt ?? DateTime.now(),
            xpEarned: 50,
            pointsEarned: 100,
            note: 'Stempel Paspor Digital Terverifikasi (≤ 200m) • ${s.badgeName}',
            icon: Icons.verified_rounded,
            iconColor: AppColors.success,
          ),
        )
        .toList();
  }

  /// Sinkronkan 10 destinasi ikonik & progres stempel dari PostgreSQL backend
  Future<void> syncPassportFromBackend() async {
    if (_isSyncingPassport) return;
    _isSyncingPassport = true;
    notifyListeners();

    try {
      if (ApiConfig.isAuthenticated && ApiConfig.currentUserId.isNotEmpty) {
        _lastSyncedUserId = ApiConfig.currentUserId;
        final response = await ApiService.getUserPassport(userId: ApiConfig.currentUserId);
        if (response.isSuccess && response.data is Map<String, dynamic>) {
          final rawSpots = (response.data as Map<String, dynamic>)['spots'];
          if (rawSpots is List && rawSpots.isNotEmpty) {
            _passportSpots = [
              for (final item in rawSpots)
                if (item is Map<String, dynamic>) PassportSpotItem.fromJson(item),
            ];
            _rebuildDerivedProgressFromSpots();
          }
          if (isEligibleForCertificate) {
            final certResp = await ApiService.getGovernorCertificate(
              userId: ApiConfig.currentUserId,
            );
            if (certResp.isSuccess && certResp.data is Map<String, dynamic>) {
              _governorCertificate = GovernorCertificateModel.fromJson(
                certResp.data as Map<String, dynamic>,
              );
            }
          }
        }
      } else {
        // Tamu tetap bisa melihat 10 destinasi ikonik aktif pilihan Admin (0/10)
        final spotsResp = await ApiService.getPassportSpots();
        if (spotsResp.isSuccess && spotsResp.data is Map<String, dynamic>) {
          final rawSpots = (spotsResp.data as Map<String, dynamic>)['spots'];
          if (rawSpots is List && rawSpots.isNotEmpty) {
            _passportSpots = [
              for (final item in rawSpots)
                if (item is Map<String, dynamic>) PassportSpotItem.fromJson(item),
            ];
            _rebuildDerivedProgressFromSpots();
          }
        }
      }
    } catch (_) {
      // Tetap gunakan daftar spot lokal saat offline / jaringan tidak terjangkau
    } finally {
      _isSyncingPassport = false;
      notifyListeners();
    }
  }

  /// Kirim Check-In GPS ke backend (`POST /api/v1/gamification/checkin`) dengan validasi
  /// Haversine <= 200m dan anti-duplikasi XP.
  Future<CheckInResult> submitCheckInToBackend({
    required PassportSpotItem spot,
    required double latitude,
    required double longitude,
  }) async {
    final oldGrade = currentGrade;

    try {
      final response = await ApiService.checkInPassport(
        destinationId: spot.id,
        latitude: latitude,
        longitude: longitude,
        userId: ApiConfig.currentUserId,
      );

      if (_isBusinessRejection4xx(response)) {
        return CheckInResult(
          success: false,
          destinationTitle: spot.name,
          region: spot.regency,
          xpEarned: 0,
          pointsEarned: 0,
          leveledUp: false,
          oldGrade: oldGrade,
          newGrade: oldGrade,
          message: response.message.isNotEmpty
              ? response.message
              : 'Check-in ditolak oleh server.',
        );
      }

      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        final alreadyCheckedIn = data['already_checked_in'] == true;
        final dist = (data['distance_meters'] is num)
            ? (data['distance_meters'] as num).toDouble()
            : 0.0;
        final xpEarned = (data['xp_earned'] is num) ? (data['xp_earned'] as num).toInt() : 0;
        final pointsEarned =
            (data['points_earned'] is num) ? (data['points_earned'] as num).toInt() : 0;
        final checkedInAt = (data['checked_in_at'] is String)
            ? (DateTime.tryParse(data['checked_in_at'] as String) ?? DateTime.now())
            : DateTime.now();

        return _applyLocalCheckInState(
          spotId: spot.id,
          spotName: spot.name,
          regency: spot.regency,
          distanceMeters: dist,
          alreadyCheckedIn: alreadyCheckedIn,
          xpEarned: xpEarned,
          pointsEarned: pointsEarned,
          checkedInAt: checkedInAt,
          oldGrade: oldGrade,
          serverMessage: response.message,
        );
      }
    } catch (_) {
      // Tangani kegagalan jaringan di bawah
    }

    if (!allowLocalCheckInFallback) {
      return CheckInResult(
        success: false,
        destinationTitle: spot.name,
        region: spot.regency,
        xpEarned: 0,
        pointsEarned: 0,
        leveledUp: false,
        oldGrade: oldGrade,
        newGrade: oldGrade,
        message:
            'Gagal terhubung ke server WISGO. Pastikan koneksi internet aktif lalu coba Check-In kembali.',
      );
    }

    // Fallback khusus widget test (allowLocalCheckInFallback == true): tetap tegakkan Haversine <= 200m & anti-duplikasi
    final localDist = calculateDistanceMeters(latitude, longitude, spot.latitude, spot.longitude);
    if (localDist > 200.0) {
      return CheckInResult(
        success: false,
        distanceMeters: localDist,
        destinationTitle: spot.name,
        region: spot.regency,
        xpEarned: 0,
        pointsEarned: 0,
        leveledUp: false,
        oldGrade: oldGrade,
        newGrade: oldGrade,
        message:
            'Check-in ditolak (Anti-Fake GPS): Lokasi Anda berjarak ${localDist.toStringAsFixed(1)} meter dari ${spot.name} (Maksimal radius valid 200 meter)',
      );
    }

    final idx = _passportSpots.indexWhere((s) => s.id == spot.id);
    final isAlready = idx != -1 && _passportSpots[idx].isCompleted;
    return _applyLocalCheckInState(
      spotId: spot.id,
      spotName: spot.name,
      regency: spot.regency,
      distanceMeters: localDist,
      alreadyCheckedIn: isAlready,
      xpEarned: isAlready ? 0 : 50,
      pointsEarned: isAlready ? 0 : 100,
      checkedInAt: DateTime.now(),
      oldGrade: oldGrade,
      serverMessage: isAlready
          ? 'Anda sudah pernah check-in di "${spot.name}" sebelumnya.'
          : 'Check-in GPS Valid (${localDist.toStringAsFixed(0)} m)! +50 XP & +100 Poin Geode.',
    );
  }

  CheckInResult _applyLocalCheckInState({
    required String spotId,
    required String spotName,
    required String regency,
    required double distanceMeters,
    required bool alreadyCheckedIn,
    required int xpEarned,
    required int pointsEarned,
    required DateTime checkedInAt,
    required AdventurerGrade oldGrade,
    required String serverMessage,
  }) {
    final idx = _passportSpots.indexWhere((s) => s.id == spotId);
    if (idx != -1) {
      _passportSpots[idx] = _passportSpots[idx].copyWith(
        isCompleted: true,
        completedAt: _passportSpots[idx].completedAt ?? checkedInAt,
        distanceMeters: distanceMeters,
      );
    }

    _rebuildDerivedProgressFromSpots();
    final newGrade = currentGrade;
    final leveledUp = !alreadyCheckedIn && newGrade.level > oldGrade.level;
    GamificationBadge? newlyUnlocked;
    if (leveledUp) {
      final gradeBadgeId = 'badge_grade_${newGrade.level}';
      final bIdx = _badges.indexWhere((b) => b.id == gradeBadgeId);
      if (bIdx != -1) {
        newlyUnlocked = _badges[bIdx];
      }
    }

    notifyListeners();

    return CheckInResult(
      success: true,
      alreadyCheckedIn: alreadyCheckedIn,
      distanceMeters: distanceMeters,
      destinationTitle: spotName,
      region: regency,
      xpEarned: xpEarned,
      pointsEarned: pointsEarned,
      leveledUp: leveledUp,
      oldGrade: oldGrade,
      newGrade: newGrade,
      updatedChallenge: _challenges.isNotEmpty ? _challenges.first : null,
      unlockedBadge: newlyUnlocked,
      message: serverMessage,
    );
  }

  /// Klaim / terbitkan Sertifikat Gubernur persisten ke PostgreSQL
  Future<GovernorCertificateModel?> claimGovernorCertificate() async {
    if (!isEligibleForCertificate || !ApiConfig.isAuthenticated) return null;

    try {
      final response = await ApiService.generateGovernorCertificate(
        userId: ApiConfig.currentUserId,
        fullName: ApiConfig.currentUserName,
      );
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        _governorCertificate = GovernorCertificateModel.fromJson(
          response.data as Map<String, dynamic>,
        );
        notifyListeners();
        return _governorCertificate;
      }
    } catch (_) {
      // Fallback offline jika 10/10 tuntas saat tanpa koneksi
    }

    _governorCertificate ??= GovernorCertificateModel(
      certificateId: 'WISGO-GUB-SB-${DateTime.now().year}-${DateTime.now().millisecondsSinceEpoch % 10000}',
      recipientName: ApiConfig.currentUserName.isNotEmpty
          ? ApiConfig.currentUserName
          : 'Wisatawan Teladan Ranah Minang',
      issuedAt: DateTime.now(),
      totalSpotsVisited: completedStampsCount,
      signatoryTitle: 'Gubernur Sumatera Barat & Kepala Dinas Pariwisata Prov. Sumbar',
      signatoryName: 'H. Mahyeldi Ansharullah, S.P. (Gubernur Sumbar)',
      verificationUrl: 'https://wisgo.sumbarprov.go.id/verify/cert',
    );
    notifyListeners();
    return _governorCertificate;
  }

  /// Reset data ke kondisi awal (0/10)
  void resetToBaseline() {
    _lastSyncedUserId = '';
    _initializeData();
    notifyListeners();
  }
}
