import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:geolocator/geolocator.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/security/safe_logger.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../trip_planner/models/travel_experience_model.dart';
import '../models/gamification_model.dart';

/// Hasil pengajuan klaim hadiah tantangan 2-tahap (DALAM_PROGRES -> SIAP_KLAIM -> HADIAH_TERKIRIM)
class ChallengeClaimResult {
  final bool success;
  final String message;
  final ChallengeMission? challenge;

  const ChallengeClaimResult({
    required this.success,
    required this.message,
    this.challenge,
  });
}

/// Service Gamifikasi WISGO terpusat (ChangeNotifier Singleton):
/// Satu sumber kebenaran untuk Paspor Digital Minang (10 Destinasi Ikonik Admin),
/// Validasi Anti-Fake GPS (<= 200m), Akumulasi XP/Level, Lencana, dan Sertifikat Gubernur.
class GamificationService extends ChangeNotifier {
  static final GamificationService _instance = GamificationService._internal();
  static GamificationService get instance => _instance;

  static const PostingShareTemplate _fallbackShareTemplate = PostingShareTemplate(
    id: 'tpl-transparent',
    templateName: 'Jejak WISGO — Stiker Transparan PNG (IG Story / TikTok)',
    watermarkText: 'Dijelajahi bersama WISGO',
    qrDownloadUrl: 'https://wisgo.sumbarprov.go.id/download',
    qrImageUrl: '',
  );

  GamificationService._internal() {
    _initializeData();
    ApiConfig.authNotifier.addListener(_onAuthStateChanged);
  }

  // --- STATE ---
  late int _currentXp;
  late int _currentPoints;
  late int _totalTrips;
  late int _totalCheckpoints;
  int _approvedChallengeXp = 0;
  int _manualBonusXp = 0;
  List<AdventurerGrade> _dynamicGrades =
      List<AdventurerGrade>.from(AdventurerGrade.allGrades);
  List<PostingShareTemplate> _shareTemplates = const [];
  List<TravelExperience> _userTrips = const [];
  JejakWisgoSummary _tripsSummary = const JejakWisgoSummary();
  late List<ChallengeMission> _challenges;
  late List<GamificationBadge> _badges;
  late List<CheckInActivity> _activityHistory;
  late List<PassportSpotItem> _passportSpots;
  GovernorCertificateModel? _governorCertificate;
  int? _serverTier5MinXp;
  int? _serverXpToTier5;
  bool _certificateIssued = false;
  bool? _serverIsEligibleForCertificate;
  bool _isSyncingPassport = false;
  bool _isSyncingChallenges = false;
  bool _hasLoadedLiveChallenges = false;
  int _passportSyncEpoch = 0;
  int _challengesSyncEpoch = 0;
  int _tripsSyncEpoch = 0;
  String? _lastChallengeSyncError;
  String _lastSyncedUserId = '';

  /// Khusus unit/widget test tanpa server aktif. Di produksi selalu `false`
  /// agar stempel tidak pernah dipalsukan secara lokal saat offline / server 500.
  @visibleForTesting
  bool allowLocalCheckInFallback = false;

  @visibleForTesting
  Future<ApiResponse<dynamic>> Function({String? userId})? passportFetcherOverride;

  @visibleForTesting
  Future<ApiResponse<dynamic>> Function({String? userId})?
      challengesFetcherOverride;

  @visibleForTesting
  Future<ApiResponse<dynamic>> Function()? levelsFetcherOverride;

  @visibleForTesting
  Future<ApiResponse<dynamic>> Function()? shareTemplatesFetcherOverride;

  @visibleForTesting
  Future<ApiResponse<dynamic>> Function({String? userId})? tripsFetcherOverride;

  @visibleForTesting
  Future<ApiResponse<dynamic>> Function({
    required String challengeId,
    String? userId,
  })? claimChallengeFetcherOverride;

  // --- GETTERS ---
  int get currentXp => _currentXp;
  int get currentPoints => _currentPoints;
  int get totalTrips => _totalTrips;
  int get totalCheckpoints => _totalCheckpoints;
  int get approvedChallengeXp => _approvedChallengeXp;
  int get manualBonusXp => _manualBonusXp;
  List<AdventurerGrade> get grades => List.unmodifiable(_dynamicGrades);
  List<PostingShareTemplate> get shareTemplates =>
      List.unmodifiable(_shareTemplates);
  List<TravelExperience> get userTrips => List.unmodifiable(_userTrips);
  JejakWisgoSummary get tripsSummary => _tripsSummary;
  PostingShareTemplate get primaryShareTemplate =>
      _shareTemplates.isNotEmpty ? _shareTemplates.first : _fallbackShareTemplate;
  List<ChallengeMission> get challenges => List.unmodifiable(_challenges);
  List<GamificationBadge> get badges => List.unmodifiable(_badges);
  List<CheckInActivity> get activityHistory => List.unmodifiable(_activityHistory);
  List<PassportSpotItem> get passportSpots => List.unmodifiable(_passportSpots);
  GovernorCertificateModel? get governorCertificate => _governorCertificate;
  bool get isSyncingPassport => _isSyncingPassport;
  bool get isSyncingChallenges => _isSyncingChallenges;
  String? get lastChallengeSyncError => _lastChallengeSyncError;

  int get completedStampsCount => _passportSpots.where((s) => s.isCompleted).length;
  int get requiredStampsCount => _passportSpots.length;

  int get tier5MinXp {
    if (_serverTier5MinXp != null && _serverTier5MinXp! >= 0) {
      return _serverTier5MinXp!;
    }
    for (final g in _dynamicGrades) {
      if (g.level == 5) return g.minXp;
    }
    if (_dynamicGrades.isNotEmpty) {
      final sorted = List<AdventurerGrade>.from(_dynamicGrades)
        ..sort((a, b) => a.level.compareTo(b.level));
      return sorted.last.minXp;
    }
    return 2000;
  }

  String get tier5LevelName {
    for (final g in _dynamicGrades) {
      if (g.level == 5 && g.title.trim().isNotEmpty) return g.title.trim();
    }
    return 'Wanderer';
  }

  int get xpToTier5 {
    if (_serverXpToTier5 != null && _serverXpToTier5! >= 0) {
      return _serverXpToTier5!;
    }
    return math.max(0, tier5MinXp - _currentXp);
  }

  double get tier5ProgressRatio {
    final target = tier5MinXp;
    if (target <= 0) return 1.0;
    return (_currentXp / target).clamp(0.0, 1.0);
  }

  bool get isCertificateIssued =>
      _certificateIssued || _governorCertificate != null;
  bool get isEligibleForCertificate =>
      isCertificateIssued ||
      (_serverIsEligibleForCertificate ?? (_currentXp >= tier5MinXp));

  ChallengeMission get primaryChallenge => _challenges.isNotEmpty
      ? _challenges.first
      : const ChallengeMission(
          id: 'chl-empty',
          title: 'Belum Ada Tantangan Aktif',
          description: 'Pantau tantangan terbaru dari Admin Dispar Sumbar.',
          targetCheckpoints: 1,
          currentCheckpoints: 0,
        );

  AdventurerGrade get currentGrade =>
      AdventurerGrade.fromXpWithLevels(_currentXp, _dynamicGrades);

  AdventurerGrade? get nextGrade {
    final sorted = List<AdventurerGrade>.from(_dynamicGrades)
      ..sort((a, b) => a.level.compareTo(b.level));
    final curLevel = currentGrade.level;
    for (final grade in sorted) {
      if (grade.level > curLevel) return grade;
    }
    return null;
  }

  int get nextLevelMinXp => nextGrade?.minXp ?? currentGrade.maxXp;

  int get xpIntoCurrentLevel => math.max(0, _currentXp - currentGrade.minXp);

  int get xpSpanForCurrentLevel {
    final next = nextGrade;
    if (next == null) {
      final span = currentGrade.maxXp - currentGrade.minXp;
      return span > 0 ? span : 1000;
    }
    return math.max(1, next.minXp - currentGrade.minXp);
  }

  int get targetXpForNextLevel => nextLevelMinXp;

  double get levelProgressRatio {
    if (nextGrade == null) return 1.0;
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
    _approvedChallengeXp = 0;
    _manualBonusXp = 0;
    _dynamicGrades = List<AdventurerGrade>.from(AdventurerGrade.allGrades);
    _shareTemplates = const [];
    _userTrips = const [];
    _tripsSummary = const JejakWisgoSummary();
    _isSyncingChallenges = false;
    _hasLoadedLiveChallenges = false;
    _lastChallengeSyncError = null;
    _governorCertificate = null;
    _serverTier5MinXp = null;
    _serverXpToTier5 = null;
    _certificateIssued = false;
    _serverIsEligibleForCertificate = null;
    // Produksi: nol destinasi dummy — spot diisi 100% dari API backend pilihan Admin.
    // Hanya mode uji lokal (allowLocalCheckInFallback == true) yang memuat fixture spot bawaan.
    _passportSpots = allowLocalCheckInFallback
        ? List<PassportSpotItem>.from(defaultIconicSpots())
        : <PassportSpotItem>[];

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

      ({double? latitude, double? longitude, String? error}) validatePosition(Position p) {
        if (p.isMocked) {
          return (
            latitude: null,
            longitude: null,
            error:
                'Check-in ditolak (Anti-Fake GPS): Lokasi palsu (Mock Location) terdeteksi pada perangkat Anda. Nonaktifkan aplikasi Fake GPS lalu coba lagi.',
          );
        }
        return (latitude: p.latitude, longitude: p.longitude, error: null);
      }

      // 1. Coba akurasi tinggi (GPS fisik / Wi-Fi akurat)
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
        return validatePosition(pos);
      } catch (_) {
        // 2. Fallback akurasi rendah/sedang (jauh lebih stabil di Chrome Desktop & ruangan tertutup)
        try {
          final fallbackPos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.low,
              timeLimit: Duration(seconds: 10),
            ),
          );
          return validatePosition(fallbackPos);
        } catch (fallbackErr) {
          // 3. Fallback posisi terakhir tersimpan (khusus native Android/iOS, tidak tersedia di Web)
          if (!kIsWeb) {
            final lastPos = await Geolocator.getLastKnownPosition();
            if (lastPos != null) {
              return validatePosition(lastPos);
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
      SafeLogger.recordError('GamificationGPS', e);
      return (
        latitude: null,
        longitude: null,
        error: 'GPS gagal dibaca saat ini. Pastikan akses lokasi perangkat aktif atau gunakan tombol simulasi.',
      );
    }
  }

  void _applyDynamicLevels(dynamic rawLevels) {
    if (rawLevels is! List || rawLevels.isEmpty) return;
    final parsed = <AdventurerGrade>[
      for (final item in rawLevels)
        if (item is Map)
          AdventurerGrade.fromJson(Map<String, dynamic>.from(item)),
    ];
    if (parsed.isEmpty) return;
    parsed.sort((a, b) => a.level.compareTo(b.level));
    _dynamicGrades = parsed;
  }

  void _syncGradeBadges({bool? isPassportCompleted}) {
    final currentLvl = currentGrade.level;
    final passportDone = isPassportCompleted ?? isEligibleForCertificate;
    for (int i = 0; i < _badges.length; i++) {
      final b = _badges[i];
      if (b.id.startsWith('badge_grade_')) {
        final lvl = int.tryParse(b.id.replaceFirst('badge_grade_', '')) ?? 1;
        _badges[i] = b.copyWith(isUnlocked: lvl <= currentLvl);
      } else if (b.id == 'badge_wanderer_master') {
        _badges[i] = b.copyWith(isUnlocked: passportDone);
      }
    }
  }

  void _rebuildDerivedProgressFromSpots() {
    final completedSpots = _passportSpots.where((s) => s.isCompleted).toList();
    final completedCount = completedSpots.length;
    final requiredCount = _passportSpots.length;
    final isNowCompleted = requiredCount > 0 && completedCount >= requiredCount;

    _totalCheckpoints = completedCount;
    _totalTrips = completedCount;
    final stampXp = completedSpots.fold<int>(
      0,
      (sum, s) => sum + (s.xpEarned ?? (s.xpReward > 0 ? s.xpReward : 50)),
    );
    _currentXp = stampXp +
        (isNowCompleted ? 500 : 0) +
        _approvedChallengeXp +
        _manualBonusXp;
    _currentPoints = (completedCount * 100) + (isNowCompleted ? 500 : 0);

    final isLegacyBaselineChallenge = !_hasLoadedLiveChallenges &&
        _challenges.length == 1 &&
        _challenges[0].id == 'chl-10-destinasi' &&
        _challenges[0].targetDestinationIds.isEmpty;
    if (isLegacyBaselineChallenge) {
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

    _syncGradeBadges(isPassportCompleted: isNowCompleted);

    final sortedCompleted = List<PassportSpotItem>.from(completedSpots)
      ..sort((a, b) => (b.completedAt ?? DateTime(2000)).compareTo(a.completedAt ?? DateTime(2000)));
    _activityHistory = sortedCompleted
        .map(
          (s) => CheckInActivity(
            id: 'stamp-${s.id}',
            destinationTitle: s.name,
            region: s.regency,
            timestamp: s.completedAt ?? DateTime.now(),
            xpEarned: s.xpEarned ?? (s.xpReward > 0 ? s.xpReward : 50),
            pointsEarned: 100,
            note: 'Stempel Paspor Digital Terverifikasi (≤ ${s.checkinRadiusM}m) • ${s.badgeName}',
            icon: Icons.verified_rounded,
            iconColor: AppColors.success,
          ),
        )
        .toList();
  }

  /// Sinkronkan riwayat Jejak WISGO nyata milik akun aktif dari backend (`GET /api/v1/gamification/trips`).
  Future<void> syncTripsFromBackend() async {
    final syncEpoch = ++_tripsSyncEpoch;
    if (!ApiConfig.isAuthenticated || ApiConfig.currentUserId.isEmpty) {
      _userTrips = const [];
      _tripsSummary = const JejakWisgoSummary();
      notifyListeners();
      return;
    }

    try {
      final fetcher = tripsFetcherOverride ?? ApiService.getGamificationTrips;
      final res = await fetcher(userId: ApiConfig.currentUserId);
      if (syncEpoch != _tripsSyncEpoch) return;
      if (res.isSuccess && res.data is Map) {
        final data = Map<String, dynamic>.from(res.data as Map);
        final summary = data['summary'] is Map
            ? JejakWisgoSummary.fromJson(
                Map<String, dynamic>.from(data['summary'] as Map),
              )
            : JejakWisgoSummary(
                visitedCount: completedStampsCount,
                totalDestinations: 20,
                level: currentGrade.level,
                levelTitle: currentGrade.title,
                totalXp: _currentXp,
              );
        final rawTrips = data['trips'];
        final parsedTrips = <TravelExperience>[];
        if (rawTrips is List) {
          for (var i = 0; i < rawTrips.length; i++) {
            final item = rawTrips[i];
            if (item is Map) {
              parsedTrips.add(
                TravelExperience.fromJson(
                  Map<String, dynamic>.from(item),
                  summary: summary,
                  stampIndex: rawTrips.length - i,
                ),
              );
            }
          }
        }
        _tripsSummary = summary;
        _userTrips = parsedTrips;
        notifyListeners();
      }
    } catch (e) {
      SafeLogger.recordError('GamificationService.syncTripsFromBackend', e);
    }
  }

  /// Sinkronkan konfigurasi tingkatan (Adventurer Levels) dinamis dari server
  Future<void> syncLevelsFromBackend() async {
    try {
      final fetcher = levelsFetcherOverride ?? ApiService.getAdventurerLevels;
      final resp = await fetcher();
      if (resp.isSuccess && resp.data is Map) {
        final data = Map<String, dynamic>.from(resp.data as Map);
        _applyDynamicLevels(data['levels']);
        _syncGradeBadges();
        notifyListeners();
      }
    } catch (_) {
      // Tetap gunakan daftar level lokal / terakhir saat offline
    }
  }

  /// Sinkronkan seluruh tantangan aktif beserta progres & status klaim 2-tahap dari backend
  Future<void> syncChallengesFromBackend() async {
    if (_isSyncingChallenges && challengesFetcherOverride == null) return;
    final syncEpoch = ++_challengesSyncEpoch;
    _isSyncingChallenges = true;
    notifyListeners();

    try {
      final fetcher = challengesFetcherOverride ?? ApiService.getChallenges;
      final res = await fetcher(userId: ApiConfig.currentUserId);
      if (syncEpoch != _challengesSyncEpoch) return;
      if (res.isSuccess &&
          res.data is Map &&
          (res.data as Map)['challenges'] is List) {
        final rawList = (res.data as Map)['challenges'] as List;
        _challenges = [
          for (final item in rawList)
            if (item is Map)
              ChallengeMission.fromJson(Map<String, dynamic>.from(item)),
        ];
        _hasLoadedLiveChallenges = true;
        _lastChallengeSyncError = null;
      } else {
        _lastChallengeSyncError = res.message.isNotEmpty
            ? res.message
            : 'Gagal menyinkronkan daftar tantangan.';
        if (!_hasLoadedLiveChallenges && !allowLocalCheckInFallback) {
          _challenges = [];
        }
      }
    } catch (_) {
      if (syncEpoch != _challengesSyncEpoch) return;
      _lastChallengeSyncError =
          'Gagal terhubung ke server untuk memuat daftar tantangan.';
      if (!_hasLoadedLiveChallenges && !allowLocalCheckInFallback) {
        _challenges = [];
      }
    } finally {
      if (syncEpoch == _challengesSyncEpoch) {
        _isSyncingChallenges = false;
        notifyListeners();
      }
    }
  }

  /// Sinkronkan daftar template Stiker & Kartu Bagikan Jejak WISGO dari backend
  Future<List<PostingShareTemplate>> syncShareTemplatesFromBackend() async {
    try {
      final fetcher =
          shareTemplatesFetcherOverride ?? ApiService.getShareTemplates;
      final res = await fetcher();
      if (res.isSuccess && res.data is Map) {
        final rawTemplates = (res.data as Map)['templates'];
        if (rawTemplates is List) {
          _shareTemplates = [
            for (final item in rawTemplates)
              if (item is Map)
                PostingShareTemplate.fromJson(Map<String, dynamic>.from(item)),
          ];
          notifyListeners();
        }
      }
    } catch (_) {
      // Tetap gunakan template fallback atau data tersimpan saat offline
    }
    return shareTemplates;
  }

  /// Ajukan klaim hadiah tantangan 2-tahap (`DALAM_PROGRES` -> `SIAP_KLAIM` -> `HADIAH_TERKIRIM`).
  /// XP hadiah tantangan baru masuk saat Admin Dispar menyetujui (`HADIAH_TERKIRIM`).
  Future<ChallengeClaimResult> claimChallengeReward(String challengeId) async {
    if (!ApiConfig.isAuthenticated) {
      return const ChallengeClaimResult(
        success: false,
        message:
            'Silakan masuk terlebih dahulu untuk mengklaim hadiah tantangan.',
      );
    }

    final existingIdx = _challenges.indexWhere((c) => c.id == challengeId);
    final ChallengeMission? existing =
        existingIdx != -1 ? _challenges[existingIdx] : null;

    try {
      final fetcher =
          claimChallengeFetcherOverride ?? ApiService.claimChallengeReward;
      final res = await fetcher(
        challengeId: challengeId,
        userId: ApiConfig.currentUserId,
      );

      if (!res.isSuccess) {
        final errMsg = res.message.isNotEmpty
            ? res.message
            : 'Gagal mengirim klaim hadiah tantangan.';
        _lastChallengeSyncError = errMsg;
        notifyListeners();
        return ChallengeClaimResult(
          success: false,
          message: errMsg,
          challenge: existing,
        );
      }

      final data = res.data is Map
          ? Map<String, dynamic>.from(res.data as Map)
          : <String, dynamic>{};
      final rawStatus =
          (data['status'] ?? data['claim_status'] ?? 'SIAP_KLAIM')
              .toString()
              .trim()
              .toUpperCase();
      final updatedStatus = rawStatus.isEmpty ? 'SIAP_KLAIM' : rawStatus;

      final certCode = (data['certificate_code'] ?? '').toString().trim();
      final certUrl = (data['certificate_url'] ?? '').toString().trim();
      final rewardNotes = (data['reward_notes'] ?? '').toString().trim();
      final claimedAtRaw = data['claimed_at'];
      final approvedAtRaw = data['approved_at'];
      final claimedAt = claimedAtRaw is String && claimedAtRaw.trim().isNotEmpty
          ? DateTime.tryParse(claimedAtRaw.trim())
          : null;
      final approvedAt =
          approvedAtRaw is String && approvedAtRaw.trim().isNotEmpty
              ? DateTime.tryParse(approvedAtRaw.trim())
              : null;

      ChallengeMission? updatedChallenge = existing;
      if (existingIdx != -1) {
        updatedChallenge = _challenges[existingIdx].copyWith(
          claimStatus: updatedStatus,
          isRewardClaimed: updatedStatus == 'HADIAH_TERKIRIM',
          certificateCode: certCode.isNotEmpty ? certCode : null,
          certificateUrl: certUrl.isNotEmpty ? certUrl : null,
          rewardNotes: rewardNotes.isNotEmpty ? rewardNotes : null,
          claimedAt: claimedAt,
          approvedAt: approvedAt,
        );
        _challenges[existingIdx] = updatedChallenge;
      }

      _lastChallengeSyncError = null;
      notifyListeners();

      if (updatedStatus == 'HADIAH_TERKIRIM' &&
          (claimChallengeFetcherOverride == null ||
              passportFetcherOverride != null)) {
        await syncPassportFromBackend();
        if (existingIdx != -1 && existingIdx < _challenges.length) {
          updatedChallenge = _challenges[existingIdx];
        }
      }

      return ChallengeClaimResult(
        success: true,
        challenge: updatedChallenge,
        message: res.message.isNotEmpty
            ? res.message
            : 'Klaim hadiah dikirim dan menunggu verifikasi Admin Dispar.',
      );
    } catch (_) {
      const errMsg =
          'Gagal terhubung ke server untuk mengklaim hadiah tantangan.';
      _lastChallengeSyncError = errMsg;
      notifyListeners();
      return ChallengeClaimResult(
        success: false,
        message: errMsg,
        challenge: existing,
      );
    }
  }

  /// Sinkronkan 10 destinasi ikonik, progres stempel, level, XP server, & tantangan dari PostgreSQL backend
  Future<void> syncPassportFromBackend() async {
    if (_isSyncingPassport && passportFetcherOverride == null) return;
    final syncEpoch = ++_passportSyncEpoch;
    _isSyncingPassport = true;
    notifyListeners();

    try {
      if (ApiConfig.isAuthenticated && ApiConfig.currentUserId.isNotEmpty) {
        _lastSyncedUserId = ApiConfig.currentUserId;
        final fetcher = passportFetcherOverride ?? ApiService.getUserPassport;
        final response = await fetcher(userId: ApiConfig.currentUserId);
        if (syncEpoch != _passportSyncEpoch) return;
        if (response.isSuccess && response.data is Map) {
          final data = Map<String, dynamic>.from(response.data as Map);
          final rawSpots = data['spots'];
          if (rawSpots is List) {
            _passportSpots = [
              for (final item in rawSpots)
                if (item is Map)
                  PassportSpotItem.fromJson(Map<String, dynamic>.from(item)),
            ];
            _rebuildDerivedProgressFromSpots();
          }

          final rawLevels = data['levels'];
          if (rawLevels is List && rawLevels.isNotEmpty) {
            _applyDynamicLevels(rawLevels);
          } else {
            await syncLevelsFromBackend();
            if (syncEpoch != _passportSyncEpoch) return;
          }

          if (data['total_xp'] is num) {
            _currentXp = (data['total_xp'] as num).toInt();
          }
          if (data['total_points'] is num) {
            _currentPoints = (data['total_points'] as num).toInt();
          }
          if (data['approved_challenge_xp'] is num) {
            _approvedChallengeXp =
                (data['approved_challenge_xp'] as num).toInt();
          }
          if (data['manual_bonus_xp'] is num) {
            _manualBonusXp = (data['manual_bonus_xp'] as num).toInt();
          }
          if (data['tier5_min_xp'] is num) {
            _serverTier5MinXp = (data['tier5_min_xp'] as num).toInt();
          } else {
            _serverTier5MinXp = null;
          }
          if (data['xp_to_tier5'] is num) {
            _serverXpToTier5 = (data['xp_to_tier5'] as num).toInt();
          } else {
            _serverXpToTier5 = null;
          }
          _serverIsEligibleForCertificate =
              data['is_eligible_for_certificate'] is bool
                  ? data['is_eligible_for_certificate'] as bool
                  : null;
          _certificateIssued = data['certificate_issued'] == true;
          if (data['certificate'] is Map) {
            _governorCertificate = GovernorCertificateModel.fromJson(
              Map<String, dynamic>.from(data['certificate'] as Map),
            );
            _certificateIssued = true;
          } else if (!_certificateIssued) {
            _governorCertificate = null;
          }
          _syncGradeBadges();

          if (isEligibleForCertificate && _governorCertificate == null) {
            final certResp = await ApiService.getGovernorCertificate(
              userId: ApiConfig.currentUserId,
            );
            if (syncEpoch != _passportSyncEpoch) return;
            if (certResp.isSuccess && certResp.data is Map<String, dynamic>) {
              _governorCertificate = GovernorCertificateModel.fromJson(
                certResp.data as Map<String, dynamic>,
              );
              _certificateIssued = true;
            }
          }
        }
      } else {
        // Tamu tetap bisa melihat 10 destinasi ikonik aktif pilihan Admin (0/10)
        final spotsResp = await ApiService.getPassportSpots();
        if (syncEpoch != _passportSyncEpoch) return;
        if (spotsResp.isSuccess && spotsResp.data is Map<String, dynamic>) {
          final rawSpots = (spotsResp.data as Map<String, dynamic>)['spots'];
          if (rawSpots is List) {
            _passportSpots = [
              for (final item in rawSpots)
                if (item is Map<String, dynamic>) PassportSpotItem.fromJson(item),
            ];
            _rebuildDerivedProgressFromSpots();
          }
        }
        await syncLevelsFromBackend();
        if (syncEpoch != _passportSyncEpoch) return;
      }

      if (syncEpoch == _passportSyncEpoch) {
        await syncChallengesFromBackend();
        if (ApiConfig.isAuthenticated && ApiConfig.currentUserId.isNotEmpty) {
          await syncTripsFromBackend();
        }
      }
    } catch (_) {
      // Tetap gunakan daftar spot lokal saat offline / jaringan tidak terjangkau
    } finally {
      if (syncEpoch == _passportSyncEpoch) {
        _isSyncingPassport = false;
        notifyListeners();
      }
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

        final result = _applyLocalCheckInState(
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
        if (!allowLocalCheckInFallback) {
          await syncChallengesFromBackend();
          await syncTripsFromBackend();
        }
        return result;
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

    // Fallback khusus widget test (allowLocalCheckInFallback == true): tetap tegakkan Haversine <= radius destinasi & anti-duplikasi
    final localDist = calculateDistanceMeters(latitude, longitude, spot.latitude, spot.longitude);
    final maxRadiusM = spot.checkinRadiusM >= 50 ? spot.checkinRadiusM.toDouble() : 200.0;
    if (localDist > maxRadiusM) {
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
            'Check-in ditolak (Anti-Fake GPS): Lokasi Anda berjarak ${localDist.toStringAsFixed(1)} meter dari ${spot.name} (Maksimal radius valid ${maxRadiusM.toInt()} meter)',
      );
    }

    final idx = _passportSpots.indexWhere((s) => s.id == spot.id);
    final isAlready = idx != -1 && _passportSpots[idx].isCompleted;
    final spotXp = spot.xpReward > 0 ? spot.xpReward : 50;
    return _applyLocalCheckInState(
      spotId: spot.id,
      spotName: spot.name,
      regency: spot.regency,
      distanceMeters: localDist,
      alreadyCheckedIn: isAlready,
      xpEarned: isAlready ? 0 : spotXp,
      pointsEarned: isAlready ? 0 : 100,
      checkedInAt: DateTime.now(),
      oldGrade: oldGrade,
      serverMessage: isAlready
          ? 'Anda sudah pernah check-in di "${spot.name}" sebelumnya.'
          : 'Check-in GPS Valid (${localDist.toStringAsFixed(0)} m)! +$spotXp XP & +100 Poin Geode.',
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
      final existingSpot = _passportSpots[idx];
      final resolvedEarned = existingSpot.xpEarned ??
          (xpEarned > 0
              ? xpEarned
              : (existingSpot.xpReward > 0 ? existingSpot.xpReward : 50));
      _passportSpots[idx] = existingSpot.copyWith(
        isCompleted: true,
        completedAt: existingSpot.completedAt ?? checkedInAt,
        xpEarned: resolvedEarned,
        distanceMeters: distanceMeters,
      );
    }

    _rebuildDerivedProgressFromSpots();
    if (!alreadyCheckedIn) {
      for (int i = 0; i < _challenges.length; i++) {
        final challenge = _challenges[i];
        final isLegacyBaseline = !_hasLoadedLiveChallenges &&
            _challenges.length == 1 &&
            challenge.id == 'chl-10-destinasi' &&
            challenge.targetDestinationIds.isEmpty;
        if (isLegacyBaseline) continue;

        final matchesTarget = challenge.targetDestinationIds.isEmpty ||
            challenge.targetDestinationIds.contains(spotId);
        if (matchesTarget && !challenge.matchedDestinationIds.contains(spotId)) {
          _challenges[i] = challenge.copyWith(
            currentCheckpoints: challenge.currentCheckpoints + 1,
            matchedDestinationIds: [...challenge.matchedDestinationIds, spotId],
          );
        }
      }
    }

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
    if (_governorCertificate != null) return _governorCertificate;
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

  /// Reset data ke kondisi awal (0/10) dan bersihkan override khusus pengujian
  void resetToBaseline() {
    _passportSyncEpoch++;
    _challengesSyncEpoch++;
    _isSyncingPassport = false;
    _lastSyncedUserId = '';
    passportFetcherOverride = null;
    challengesFetcherOverride = null;
    levelsFetcherOverride = null;
    shareTemplatesFetcherOverride = null;
    claimChallengeFetcherOverride = null;
    _initializeData();
    notifyListeners();
  }
}
