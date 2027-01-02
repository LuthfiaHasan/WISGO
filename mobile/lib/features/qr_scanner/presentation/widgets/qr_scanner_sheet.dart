import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/config/mapbox_config.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../../core/widgets/wisgo_tab_header.dart';
import '../../../fe1_visual_map/offline_pocket/services/offline_map_tile_service.dart';
import '../../../gamification/models/gamification_model.dart';
import '../../../gamification/services/gamification_service.dart';
import '../../../gamification/widgets/level_up_dialog.dart';
import '../../../passport/presentation/widgets/digital_passport_sheet.dart';

/// Halaman Penuh Tab Check-In Berbasis Radius Lokasi GPS Destinasi WISGO (Tanpa QR).
/// - Menggunakan validasi koordinat GPS perangkat terhadap radius dinamis destinasi (50–2000 m)
///   yang terhubung live ke `POST /api/v1/gamification/checkin`.
/// - Dilengkapi Kartu Misi Tantangan Dispar progresif 5 tahap, Peta Mini Radius Interaktif
///   (`FlutterMap` dengan lingkaran geofencing + pin destinasi + titik biru posisi GPS),
///   Dropdown pilih destinasi live, serta Panduan Check-In & pintasan Paspor Digital.
class QrScannerSheet extends StatefulWidget {
  final VoidCallback? onOpenSiteMap;
  final VoidCallback? onNavigateToProfile;
  final Future<({double? latitude, double? longitude, String? error})> Function()?
      onFetchDeviceGps;
  final bool embedded;

  const QrScannerSheet({
    super.key,
    this.onOpenSiteMap,
    this.onNavigateToProfile,
    this.onFetchDeviceGps,
    this.embedded = false,
  });

  @override
  State<QrScannerSheet> createState() => _QrScannerSheetState();
}

class _QrScannerSheetState extends State<QrScannerSheet> {
  double _radiusFor(PassportSpotItem? spot) =>
      (spot != null && spot.checkinRadiusM >= 50)
          ? spot.checkinRadiusM.toDouble()
          : 200.0;

  int _xpFor(PassportSpotItem? spot) =>
      (spot != null && spot.xpReward > 0) ? spot.xpReward : 50;

  final GamificationService _gamification = GamificationService.instance;
  final NetworkGpsMonitorService _gpsMonitor = NetworkGpsMonitorService.instance;
  final MapController _mapController = MapController();
  final WisgoOfflineFirstTileProvider _offlineTileProvider =
      WisgoOfflineFirstTileProvider(cacheFetchedTiles: true);

  String? _selectedSpotId;
  bool _isLocationDropdownOpen = false;
  bool _isProcessingCheckIn = false;
  bool _isStatusError = false;
  bool _needsDevSimulateFallback = false;
  String? _statusMessage;
  LatLng? _liveUserPosition;

  List<PassportSpotItem> get _spots => _gamification.passportSpots;

  PassportSpotItem? get _selectedSpot {
    final list = _spots;
    if (list.isEmpty) return null;
    if (_selectedSpotId != null) {
      for (final s in list) {
        if (s.id == _selectedSpotId) return s;
      }
    }
    return list.first;
  }

  LatLng get _destinationPoint {
    final spot = _selectedSpot;
    if (spot == null) return const LatLng(-0.3051, 100.3692);
    return LatLng(spot.latitude, spot.longitude);
  }

  LatLng? get _currentUserPoint {
    if (_liveUserPosition != null) return _liveUserPosition;
    if (_gpsMonitor.hasRealOrCachedFix) return _gpsMonitor.currentPosition;
    return null;
  }

  double? _distanceMetersTo(PassportSpotItem spot) {
    final userPos = _currentUserPoint;
    if (userPos != null) {
      return _haversineMeters(
        userPos.latitude,
        userPos.longitude,
        spot.latitude,
        spot.longitude,
      );
    }
    return spot.distanceMeters;
  }

  String _formatDistance(double? meters) {
    if (meters == null || !meters.isFinite) {
      return AppLocale.tr('GPS menunggu', 'Waiting for GPS');
    }
    if (meters < 1000) return '${meters.round()} m';
    final km = meters / 1000.0;
    return '${km.toStringAsFixed(km >= 10 ? 0 : 1)} km';
  }

  static double _haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusM = 6371000.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLon = (lon2 - lon1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180.0) *
            math.cos(lat2 * math.pi / 180.0) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusM * c;
  }

  void _onServiceUpdated() {
    if (!mounted) return;
    if (_gpsMonitor.hasRealOrCachedFix && _liveUserPosition == null) {
      _liveUserPosition = _gpsMonitor.currentPosition;
    }
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _gamification.addListener(_onServiceUpdated);
    _gpsMonitor.addListener(_onServiceUpdated);
    _gpsMonitor.ensureStarted();
    _gamification.syncPassportFromBackend();
    _refreshUserGpsSilently();
  }

  @override
  void dispose() {
    _gamification.removeListener(_onServiceUpdated);
    _gpsMonitor.removeListener(_onServiceUpdated);
    super.dispose();
  }

  Future<void> _refreshUserGpsSilently() async {
    try {
      final gps = widget.onFetchDeviceGps != null
          ? await widget.onFetchDeviceGps!()
          : await _gamification.fetchDeviceGpsPosition();
      if (!mounted) return;
      if (gps.latitude != null && gps.longitude != null) {
        setState(() {
          _liveUserPosition = LatLng(gps.latitude!, gps.longitude!);
        });
      }
    } catch (_) {
      // Tetap gunakan status GPS monitor bila tersedia
    }
  }

  void _recenterMap({LatLng? target}) {
    final point = target ?? _destinationPoint;
    try {
      _mapController.move(point, 15.6);
    } catch (_) {
      // Abaikan jika map controller belum terpasang pada widget tree
    }
  }

  void _handleRadiusCheckInTap() {
    if (_isProcessingCheckIn) return;
    final spot = _selectedSpot;
    if (spot == null) return;

    AuthGuard.check(
      context,
      featureName: AppLocale.tr(
        'Check-In Radius Lokasi',
        'Location Radius Check-In',
      ),
      onAuthenticated: () => _performRadiusCheckIn(spot),
    );
  }

  Future<void> _performRadiusCheckIn(PassportSpotItem spot) async {
    if (!mounted) return;
    final radiusM = _radiusFor(spot).round();
    setState(() {
      _isProcessingCheckIn = true;
      _isStatusError = false;
      _needsDevSimulateFallback = false;
      _statusMessage = AppLocale.tr(
        'Membaca koordinat GPS perangkat untuk verifikasi radius ≤ $radiusM m di ${spot.name}...',
        'Reading device GPS coordinates to verify ≤ $radiusM m radius at ${spot.name}...',
      );
    });

    final usedDeviceGps = widget.onFetchDeviceGps == null;
    final gps = usedDeviceGps
        ? await _gamification.fetchDeviceGpsPosition()
        : await widget.onFetchDeviceGps!();
    if (!mounted) return;

    if (gps.latitude == null || gps.longitude == null) {
      setState(() {
        _isProcessingCheckIn = false;
        _isStatusError = true;
        _needsDevSimulateFallback = true;
        _statusMessage = gps.error ??
            AppLocale.tr(
              'GPS perangkat belum aktif atau lokasi tidak dapat dibaca. Aktifkan layanan lokasi (GPS) lalu coba lagi.',
              'Device GPS is off or location could not be read. Please enable Location Services (GPS) and try again.',
            );
      });
      return;
    }

    setState(() {
      _liveUserPosition = LatLng(gps.latitude!, gps.longitude!);
    });

    final result = await _gamification.submitCheckInToBackend(
      spot: spot,
      latitude: gps.latitude!,
      longitude: gps.longitude!,
      accuracyMeters: usedDeviceGps ? _gamification.consumeLastDeviceGpsAccuracy() : null,
    );
    if (!mounted) return;
    _applyCheckInOutcome(result);
  }

  Future<void> _runDevSimulateAtSelectedSpot() async {
    final spot = _selectedSpot;
    if (spot == null || _isProcessingCheckIn || !kDebugMode) return;
    final radiusM = _radiusFor(spot).round();
    setState(() {
      _isProcessingCheckIn = true;
      _isStatusError = false;
      _statusMessage = AppLocale.tr(
        'Mode Dev: memvalidasi Check-In Radius di ${spot.name} (≤ $radiusM m)...',
        'Dev Mode: validating Radius Check-In at ${spot.name} (≤ $radiusM m)...',
      );
    });

    final result = await _gamification.submitCheckInToBackend(
      spot: spot,
      latitude: spot.latitude,
      longitude: spot.longitude,
    );
    if (!mounted) return;
    if (result.success) {
      _liveUserPosition = LatLng(spot.latitude, spot.longitude);
    }
    _applyCheckInOutcome(result);
  }

  void _applyCheckInOutcome(CheckInResult result) {
    setState(() {
      _isProcessingCheckIn = false;
      if (result.success) {
        _isStatusError = false;
        _needsDevSimulateFallback = false;
        _statusMessage = result.message;
      } else {
        _isStatusError = true;
        _needsDevSimulateFallback = true;
        _statusMessage = result.message;
      }
    });

    if (!result.success) return;

    if (result.leveledUp) {
      LevelUpDialog.show(
        context: context,
        oldGrade: result.oldGrade,
        newGrade: result.newGrade,
        totalXp: _gamification.currentXp,
        onGoToProfile: () {
          if (!widget.embedded) Navigator.pop(context);
          widget.onNavigateToProfile?.call();
        },
      );
    } else {
      final challenge = _gamification.primaryChallenge;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.alreadyCheckedIn
                ? 'ℹ️ ${result.message}'
                : AppLocale.tr(
                    '🎉 CHECK-IN BERHASIL! "${result.destinationTitle}" (+${result.xpEarned} XP, +${result.pointsEarned} GP). Progres: ${challenge.currentCheckpoints}/${challenge.targetCheckpoints} Check Point!',
                    '🎉 CHECK-IN SUCCESS! "${result.destinationTitle}" (+${result.xpEarned} XP, +${result.pointsEarned} GP). Progress: ${challenge.currentCheckpoints}/${challenge.targetCheckpoints} Checkpoints!',
                  ),
          ),
          backgroundColor: result.alreadyCheckedIn
              ? const Color(0xFFB45309)
              : AppColors.forest,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _openPassport() {
    if (!widget.embedded) Navigator.pop(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const DigitalPassportSheet(),
    );
  }

  void _goToProfile() {
    if (!widget.embedded) Navigator.pop(context);
    widget.onNavigateToProfile?.call();
  }

  ({
    Color bgStart,
    Color bgEnd,
    Color accent,
    Color darkAccent,
    String label,
  }) _stageForProgress(double ratio) {
    if (ratio >= 1.0) {
      return (
        bgStart: const Color(0xFFE6F4EA),
        bgEnd: const Color(0xFFD1ECD8),
        accent: const Color(0xFF1E7E45),
        darkAccent: const Color(0xFF14532D),
        label: AppLocale.tr('Misi Tuntas', 'Mission Complete'),
      );
    }
    if (ratio >= 0.6) {
      return (
        bgStart: const Color(0xFFEDF6E8),
        bgEnd: const Color(0xFFDFEFD7),
        accent: const Color(0xFF2D7A4D),
        darkAccent: const Color(0xFF1B4D30),
        label: AppLocale.tr('Hampir Selesai', 'Almost Done'),
      );
    }
    if (ratio >= 0.3) {
      return (
        bgStart: const Color(0xFFF6F4E2),
        bgEnd: const Color(0xFFECEAD1),
        accent: const Color(0xFF6B8A3A),
        darkAccent: const Color(0xFF3E521F),
        label: AppLocale.tr('Sedang Berjalan', 'In Progress'),
      );
    }
    return (
      bgStart: const Color(0xFFFBF4E4),
      bgEnd: const Color(0xFFF6E9CC),
      accent: const Color(0xFFC89242),
      darkAccent: const Color(0xFF8C5C1E),
      label: AppLocale.tr('Mulai Eksplorasi', 'Start Exploring'),
    );
  }

  Widget _buildHeader() {
    if (widget.embedded) {
      // Header Halaman Tab Penuh (seragam 1:1 dengan Beranda, Trip Go, Peta, Profil)
      return WisgoTabHeader(
        eyebrow: AppLocale.tr('CHECK-IN RADIUS GPS', 'GPS RADIUS CHECK-IN'),
        title: AppLocale.tr('Check-In Lokasi', 'Location Check-In'),
        actions: [
          WisgoTabHeader.circleButton(
            tooltip: AppLocale.tr('Panduan Check-In', 'Check-In Guide'),
            onTap: _showCheckInGuideDialog,
            icon: const Icon(
              Icons.help_outline_rounded,
              size: 17,
              color: AppColors.forest,
            ),
          ),
          WisgoTabHeader.pill(
            tooltip: AppLocale.tr(
              'Buka Paspor Digital Minang',
              'Open Minang Digital Passport',
            ),
            onTap: _openPassport,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.verified_rounded,
                  size: 15,
                  color: AppColors.goldMinang,
                ),
                const SizedBox(width: 5),
                Text(
                  AppLocale.tr('Paspor', 'Passport'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 2),
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.warmBorder,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              Material(
                color: Colors.white,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: () => Navigator.pop(context),
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  AppLocale.tr(
                    'Check-In Radius Lokasi',
                    'Location Radius Check-In',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              Material(
                color: Colors.white,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: _showCheckInGuideDialog,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.help_outline_rounded,
                      size: 18,
                      color: AppColors.forest,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Dialog Panduan Cara Check-In Radius Lokasi GPS (Tanpa QR).
  void _showCheckInGuideDialog() {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(18, 15, 12, 14),
                decoration: BoxDecoration(
                  color: AppColors.sage.withValues(alpha: 0.55),
                  border: const Border(
                    bottom: BorderSide(color: AppColors.sageBorder, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.forest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.where_to_vote_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocale.tr(
                              'Cara Check-In Lokasi',
                              'How to Check In',
                            ),
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            AppLocale.tr(
                              'Panduan singkat verifikasi Radius GPS WISGO',
                              'Quick guide to WISGO GPS Radius verification',
                            ),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.forest,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 19,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildGuideStepRow(
                      step: '1',
                      title: AppLocale.tr(
                        'Pilih Destinasi yang Dikunjungi',
                        'Select the Destination You Are Visiting',
                      ),
                      desc: AppLocale.tr(
                        'Pilih destinasi wisata tujuan dari daftar Lokasi Check-In untuk melihat titik koordinat dan zona radiusnya di peta.',
                        'Pick your destination from the Check-In Location list to inspect its coordinates and radius zone on the map.',
                      ),
                    ),
                    const Divider(height: 18, color: AppColors.warmBorder),
                    _buildGuideStepRow(
                      step: '2',
                      title: AppLocale.tr(
                        'Masuk ke Dalam Radius Lokasi Resmi',
                        'Enter Within the Official Location Radius',
                      ),
                      desc: AppLocale.tr(
                        'Pastikan GPS aktif saat Anda berada di dalam radius resmi destinasi (50–2000 m sesuai ketetapan Admin Dispar) tanpa perlu scan QR.',
                        'Keep GPS enabled when you arrive within the official destination radius (50–2000 m set by Admin) with no QR scan required.',
                      ),
                    ),
                    const Divider(height: 18, color: AppColors.warmBorder),
                    _buildGuideStepRow(
                      step: '3',
                      title: AppLocale.tr(
                        'Tekan Check-In & Klaim XP Destinasi',
                        'Tap Check-In & Claim Destination XP',
                      ),
                      desc: AppLocale.tr(
                        'Stempel kunjungan resmi dan poin XP langsung tercatat pada Paspor Digital serta progres Misi Tantangan Dispar.',
                        'Official visit stamps and XP points are instantly logged in your Digital Passport and Tourism Challenge progress.',
                      ),
                    ),
                    const Divider(height: 18, color: AppColors.warmBorder),
                    _buildGuideStepRow(
                      step: '4',
                      title: AppLocale.tr(
                        'Buka Akses Ulasan Terverifikasi',
                        'Unlock Verified Reviews',
                      ),
                      desc: AppLocale.tr(
                        'Setelah Check-In berhasil, Anda dapat menulis ulasan terverifikasi GPS untuk membantu wisatawan lainnya.',
                        'After checking in, you can publish GPS-verified reviews to help fellow travelers.',
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 42,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          AppLocale.tr('Mengerti', 'Got It'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGuideStepRow({
    required String step,
    required String title,
    required String desc,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: AppColors.sage,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            step,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.forest,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBodyContent() {
    return AnimatedBuilder(
      animation: _gamification,
      builder: (context, _) {
        final challenge = _gamification.primaryChallenge;
        final grade = _gamification.currentGrade;
        final ratio = challenge.progressRatio.clamp(0.0, 1.0);
        final stage = _stageForProgress(ratio);
        final spot = _selectedSpot;
        final isSpotCompleted = spot?.isCompleted ?? false;
        final spotRadiusM = _radiusFor(spot);
        final spotXp = _xpFor(spot);
        final distM = spot != null ? _distanceMetersTo(spot) : null;
        final inRadius = distM != null && distM <= spotRadiusM;
        final userPos = _currentUserPoint;
        final destPoint = _destinationPoint;

        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: EdgeInsets.fromLTRB(
            18,
            6,
            18,
            widget.embedded ? 116 : 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Kartu Misi Tantangan Dispar (Gradien Progresif 5 Tahap)
              AnimatedContainer(
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeInOutCubic,
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      stage.bgStart.withValues(alpha: 0.94),
                      stage.bgEnd.withValues(alpha: 0.76),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: stage.accent.withValues(alpha: 0.44),
                    width: 1.15,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                width: 25,
                                height: 25,
                                decoration: BoxDecoration(
                                  color: stage.accent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.military_tech_rounded,
                                  size: 14.5,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  AppLocale.tr(
                                    'Misi Tantangan Dispar',
                                    'Tourism Challenge Mission',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: stage.darkAccent,
                                    letterSpacing: -0.1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: stage.accent.withValues(alpha: 0.36),
                            ),
                          ),
                          child: Text(
                            'Lv.${grade.level} • ${_gamification.currentXp} XP',
                            style: TextStyle(
                              fontSize: 10.8,
                              fontWeight: FontWeight.w800,
                              color: stage.darkAccent,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            AppLocale.tr(
                              '${challenge.currentCheckpoints} dari ${challenge.targetCheckpoints} Check Point • ${stage.label}',
                              '${challenge.currentCheckpoints} of ${challenge.targetCheckpoints} Checkpoints • ${stage.label}',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${challenge.progressPercent}%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: stage.darkAccent,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 7.5,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: stage.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: AnimatedFractionallySizedBox(
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutCubic,
                          widthFactor: ratio,
                          heightFactor: 1.0,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(99),
                              gradient: LinearGradient(
                                colors: [
                                  const Color(0xFFE0A938),
                                  stage.accent,
                                ],
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // 2. Peta Mini Radius Lokasi Nyata (atau Empty State jujur bila 0 spot aktif)
              if (spot == null)
                Container(
                  key: const Key('checkin_tab_empty_spots_state'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 28,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.warmBorder, width: 1.1),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.location_off_rounded,
                          size: 24,
                          color: AppColors.forest,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        AppLocale.tr(
                          'Belum Ada Destinasi Check-In Aktif',
                          'No Active Check-In Destinations Yet',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        AppLocale.tr(
                          'Admin Dispar belum menetapkan titik lokasi check-in resmi. Peta radius GPS akan tampil otomatis setelah destinasi diaktifkan.',
                          'Tourism Admin has not enabled any check-in locations yet. The GPS radius map will appear automatically once destinations are activated.',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                )
              else
              Container(
                height: 232,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.warmBorder, width: 1.1),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.ink.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18.9),
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: destPoint,
                          initialZoom: 15.6,
                          minZoom: 11.0,
                          maxZoom: 18.0,
                          interactionOptions: const InteractionOptions(
                            flags: InteractiveFlag.drag |
                                InteractiveFlag.pinchZoom |
                                InteractiveFlag.doubleTapZoom,
                          ),
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: _gpsMonitor.isOffline
                                ? OfflineMapTileService.activeTileUrlTemplate
                                : MapboxConfig.outdoorsTileUrl,
                            fallbackUrl: MapboxConfig.streetsTileUrl,
                            tileProvider: _offlineTileProvider,
                            userAgentPackageName: 'com.wisgo.rancakin',
                            maxNativeZoom: 15,
                            maxZoom: 18,
                          ),
                          // Zona Lingkaran Radius Validasi GPS Dinamis
                          CircleLayer(
                            circles: [
                              CircleMarker(
                                point: destPoint,
                                radius: spotRadiusM,
                                useRadiusInMeter: true,
                                color: (isSpotCompleted || inRadius
                                        ? AppColors.success
                                        : AppColors.forest)
                                    .withValues(alpha: 0.16),
                                borderColor: (isSpotCompleted || inRadius
                                        ? AppColors.success
                                        : AppColors.forest)
                                    .withValues(alpha: 0.8),
                                borderStrokeWidth: 2.0,
                              ),
                            ],
                          ),
                          if (userPos != null)
                            PolylineLayer(
                              polylines: [
                                Polyline(
                                  points: [userPos, destPoint],
                                  strokeWidth: 2.2,
                                  color: AppColors.pinNavigasiBiru
                                      .withValues(alpha: 0.65),
                                ),
                              ],
                            ),
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: destPoint,
                                width: 42,
                                height: 42,
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: isSpotCompleted
                                        ? AppColors.success
                                        : AppColors.forest,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.24),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    isSpotCompleted
                                        ? Icons.verified_rounded
                                        : Icons.location_on_rounded,
                                    size: 19,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              if (userPos != null)
                                Marker(
                                  point: userPos,
                                  width: 22,
                                  height: 22,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF2563EB),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2.8,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF2563EB)
                                              .withValues(alpha: 0.35),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),

                      // Tombol Recenter & Refresh GPS di pojok kanan atas peta
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Column(
                          children: [
                            Material(
                              color: Colors.white.withValues(alpha: 0.94),
                              shape: const CircleBorder(),
                              elevation: 2,
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () {
                                  _refreshUserGpsSilently();
                                  _recenterMap(target: destPoint);
                                },
                                child: const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Icon(
                                    Icons.my_location_rounded,
                                    size: 17,
                                    color: AppColors.forest,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Badge Radius di pojok kiri atas peta
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AppColors.sageBorder),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.radar_rounded,
                                size: 13,
                                color: AppColors.forest,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Radius ${spotRadiusM.round()} m',
                                style: const TextStyle(
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Pil Status Radius di bagian bawah peta
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 10,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6.5,
                            ),
                            decoration: BoxDecoration(
                              color: isSpotCompleted
                                  ? AppColors.success
                                  : (inRadius
                                      ? AppColors.forest
                                      : AppColors.ink.withValues(alpha: 0.82)),
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.16),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isSpotCompleted
                                      ? Icons.verified_rounded
                                      : (inRadius
                                          ? Icons.gps_fixed_rounded
                                          : Icons.near_me_outlined),
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    isSpotCompleted
                                        ? AppLocale.tr(
                                            'Check-In Radius Terkonfirmasi',
                                            'Radius Check-In Confirmed',
                                          )
                                        : (inRadius
                                            ? AppLocale.tr(
                                                '${_formatDistance(distM)} • Di Dalam Radius • Siap Check-In',
                                                '${_formatDistance(distM)} • Inside Radius • Ready to Check In',
                                              )
                                            : (distM != null
                                                ? AppLocale.tr(
                                                    '${_formatDistance(distM)} dari lokasi • Dekati ≤ ${spotRadiusM.round()} m',
                                                    '${_formatDistance(distM)} away • Move within ≤ ${spotRadiusM.round()} m',
                                                  )
                                                : AppLocale.tr(
                                                    'Aktifkan GPS untuk ukur jarak ke lokasi',
                                                    'Enable GPS to measure distance to spot',
                                                  ))),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // 3. Kartu Lokasi & Aksi Check-In Radius GPS Terpadu
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.warmBorder),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.ink.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppLocale.tr(
                              'Lokasi Check-In',
                              'Check-In Location',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${_spots.length} ${AppLocale.tr('destinasi', 'places')}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (spot != null)
                      _SmoothSpotDropdown(
                        selected: spot,
                        spots: _spots,
                        isOpen: _isLocationDropdownOpen,
                        distanceLabelFor: (s) =>
                            _formatDistance(_distanceMetersTo(s)),
                        onToggle: () {
                          setState(
                            () => _isLocationDropdownOpen =
                                !_isLocationDropdownOpen,
                          );
                        },
                        onSelected: (picked) {
                          setState(() {
                            _selectedSpotId = picked.id;
                            _isLocationDropdownOpen = false;
                            _statusMessage = null;
                            _isStatusError = false;
                            _needsDevSimulateFallback = false;
                          });
                          _recenterMap(
                            target: LatLng(picked.latitude, picked.longitude),
                          );
                        },
                      ),
                    const SizedBox(height: 12),

                    // Tombol Utama Pil Gradien: Check-In Radius GPS
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        key: const Key('btn_submit_radius_checkin'),
                        onTap: (_isProcessingCheckIn || spot == null)
                            ? null
                            : _handleRadiusCheckInTap,
                        borderRadius: BorderRadius.circular(999),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 46,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(
                              colors: spot == null
                                  ? const [Color(0xFF9CA3AF), Color(0xFF6B7280)]
                                  : (isSpotCompleted
                                      ? const [AppColors.success, AppColors.brush]
                                      : const [AppColors.brush, AppColors.forest]),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.forest.withValues(alpha: 0.22),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: _isProcessingCheckIn
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      spot == null
                                          ? Icons.location_off_rounded
                                          : (isSpotCompleted
                                              ? Icons.verified_rounded
                                              : Icons.where_to_vote_rounded),
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      spot == null
                                          ? AppLocale.tr(
                                              'Belum Ada Titik Check-In',
                                              'No Check-In Spots Yet',
                                            )
                                          : (isSpotCompleted
                                              ? AppLocale.tr(
                                                  'Sudah Check-In di Lokasi Ini ✓',
                                                  'Already Checked In Here ✓',
                                                )
                                              : AppLocale.tr(
                                                  'Check-In Radius Lokasi (+$spotXp XP)',
                                                  'Location Radius Check-In (+$spotXp XP)',
                                                )),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),

                    if (kDebugMode && spot != null && !isSpotCompleted) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('btn_qr_demo_simulate'),
                          onPressed: _isProcessingCheckIn
                              ? null
                              : () {
                                  AuthGuard.check(
                                    context,
                                    featureName: AppLocale.tr(
                                      'Simulasi Check-In (Dev)',
                                      'Check-In Simulation (Dev)',
                                    ),
                                    onAuthenticated:
                                        _runDevSimulateAtSelectedSpot,
                                  );
                                },
                          icon: const Icon(Icons.bolt_rounded, size: 15),
                          label: Text(
                            AppLocale.tr(
                              'Simulasi Tiba di Radius Lokasi (Dev)',
                              'Simulate Arrival in Radius (Dev)',
                            ),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFB45309),
                            side: const BorderSide(color: Color(0xFFF59E0B)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // 4. Kartu Status Hasil Verifikasi GPS / Aksi Lanjutan
              if (_statusMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  key: const Key('card_qr_checkin_status'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: _isStatusError
                        ? const Color(0xFFFEF2F2)
                        : const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _isStatusError
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFF86EFAC),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (spot != null) ...[
                        Text(
                          spot.name,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _isStatusError
                              ? const Color(0xFFB91C1C)
                              : const Color(0xFF166534),
                          height: 1.4,
                        ),
                      ),
                      if (kDebugMode &&
                          _needsDevSimulateFallback &&
                          spot != null) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            key: const Key('btn_qr_open_hybrid_fallback'),
                            onPressed: _isProcessingCheckIn
                                ? null
                                : _runDevSimulateAtSelectedSpot,
                            icon: const Icon(
                              Icons.my_location_rounded,
                              size: 15,
                            ),
                            label: Text(
                              AppLocale.tr(
                                'Simulasi Tiba di Lokasi (Dev)',
                                'Simulate Arrival at Spot (Dev)',
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFB45309),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (!_isStatusError && isSpotCompleted) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _openPassport,
                                icon: const Icon(
                                  Icons.verified_rounded,
                                  size: 15,
                                  color: Color(0xFFC89242),
                                ),
                                label: Text(
                                  AppLocale.tr(
                                    'Paspor Digital',
                                    'Digital Passport',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFC89242),
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(
                                    color: Color(0xFFC89242),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 9,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _goToProfile,
                                icon: const Icon(
                                  Icons.person_rounded,
                                  size: 15,
                                ),
                                label: Text(
                                  AppLocale.tr('Lihat Profil', 'View Profile'),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.forest,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 9,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: ColoredBox(
          color: AppColors.cream,
          child: Column(
            children: [
              _buildHeader(),
              Expanded(child: _buildBodyContent()),
            ],
          ),
        ),
      );
    }

    final screenHeight = MediaQuery.of(context).size.height;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Container(
        height: screenHeight * 0.94,
        decoration: const BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              _buildHeader(),
              Expanded(child: _buildBodyContent()),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dropdown animasi halus pemilihan destinasi Check-In Radius GPS.
class _SmoothSpotDropdown extends StatelessWidget {
  final PassportSpotItem selected;
  final List<PassportSpotItem> spots;
  final bool isOpen;
  final String Function(PassportSpotItem spot) distanceLabelFor;
  final VoidCallback onToggle;
  final ValueChanged<PassportSpotItem> onSelected;

  const _SmoothSpotDropdown({
    required this.selected,
    required this.spots,
    required this.isOpen,
    required this.distanceLabelFor,
    required this.onToggle,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: AppColors.cream,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            key: const Key('btn_checkin_spot_dropdown'),
            onTap: onToggle,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isOpen ? AppColors.forest : AppColors.sageBorder,
                  width: isOpen ? 1.3 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: selected.isCompleted
                          ? AppColors.sage
                          : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      selected.isCompleted
                          ? Icons.verified_rounded
                          : Icons.place_rounded,
                      size: 17,
                      color: AppColors.forest,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selected.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 1.5),
                        Text(
                          '${selected.regency} • ${distanceLabelFor(selected)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: isOpen ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 21,
                      color: AppColors.forest,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 220),
          crossFadeState:
              isOpen ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          firstChild: const SizedBox.shrink(),
          secondChild: Container(
            margin: const EdgeInsets.only(top: 8),
            constraints: const BoxConstraints(maxHeight: 240),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.warmBorder.withValues(alpha: 0.95),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink.withValues(alpha: 0.06),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: spots.length,
              itemBuilder: (_, i) {
                final item = spots[i];
                final isSelected = item.id == selected.id;
                return Material(
                  color: isSelected
                      ? AppColors.sage.withValues(alpha: 0.48)
                      : Colors.white,
                  child: InkWell(
                    onTap: () => onSelected(item),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      decoration: i < spots.length - 1
                          ? BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: AppColors.warmBorder
                                      .withValues(alpha: 0.55),
                                ),
                              ),
                            )
                          : null,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: isSelected
                                        ? AppColors.forest
                                        : AppColors.ink,
                                  ),
                                ),
                                Text(
                                  item.regency,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.8,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.isCompleted
                                ? AppLocale.tr('Stempel ✓', 'Stamped ✓')
                                : distanceLabelFor(item),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: item.isCompleted
                                  ? AppColors.success
                                  : AppColors.forest,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (isSelected) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppColors.forest,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
