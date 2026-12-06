import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/config/mapbox_config.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../fe1_visual_map/destination_detail/destination_detail_screen.dart';
import '../../../fe1_visual_map/models/destination_model.dart';
import '../../../fe1_visual_map/offline_pocket/services/offline_map_tile_service.dart';
import '../../../passport/presentation/widgets/digital_passport_sheet.dart';
import '../../../gamification/services/gamification_service.dart';
import '../../../gamification/widgets/level_up_dialog.dart';

/// Halaman Penuh Tab Check-In Berbasis Radius Lokasi GPS Destinasi WISGO (Tanpa QR).
/// Mendukung mode tab penuh (`embedded: true`, menempel alami di Tab Bar tengah
/// tanpa pop-up) maupun mode modal fallback (`embedded: false`).
/// Dilengkapi warna progresif berurutan 5 tahap pada kartu Misi Tantangan Resmi Dispar
/// sesuai jumlah check point yang telah diselesaikan.
class QrScannerSheet extends StatefulWidget {
  final VoidCallback? onOpenSiteMap;
  final VoidCallback? onNavigateToProfile;
  final bool embedded;

  const QrScannerSheet({
    super.key,
    this.onOpenSiteMap,
    this.onNavigateToProfile,
    this.embedded = false,
  });

  @override
  State<QrScannerSheet> createState() => _QrScannerSheetState();
}

class _QrScannerSheetState extends State<QrScannerSheet> {
  final MapController _mapController = MapController();
  final WisgoOfflineFirstTileProvider _offlineTileProvider =
      WisgoOfflineFirstTileProvider(cacheFetchedTiles: true);
  bool _isScanning = false;
  bool _hasCheckedIn = false;
  bool _isLocationDropdownOpen = false;
  String _selectedDestination = 'Jam Gadang & Ngarai Sianok';

  static const double _checkInRadiusMeters = 100.0;

  // 10 Destinasi Tantangan Resmi Sumatera Barat (static const agar selalu segar saat Hot Reload)
  static const List<Map<String, String>> _challengeDestinations = [
    {
      'title': 'Jam Gadang & Ngarai Sianok',
      'region': 'Kota Bukittinggi',
      'code': 'CHL-BKT-01',
      'gpsDist': '24 m',
      'distM': '24',
      'lat': '-0.3051',
      'lng': '100.3692',
      'pin': 'assets/images/ikon-peta/pin_budaya.png',
      'narasi': 'Mesin Brixet Langka 1926 & Panorama Ngarai Sianok',
    },
    {
      'title': 'Lembah Harau & Sarasah Bunta',
      'region': 'Kab. Lima Puluh Kota',
      'code': 'CHL-HRU-02',
      'gpsDist': '45 m',
      'distM': '45',
      'lat': '-0.1023',
      'lng': '100.6728',
      'pin': 'assets/images/ikon-peta/pin_gunung.png',
      'narasi': 'Tebing Granit 100-500m & Hutan Lindung Tropis Harau',
    },
    {
      'title': 'Istano Basa Pagaruyung',
      'region': 'Kab. Tanah Datar',
      'code': 'CHL-PGR-03',
      'gpsDist': '38 m',
      'distM': '38',
      'lat': '-0.4713',
      'lng': '100.6214',
      'pin': 'assets/images/ikon-peta/pin_budaya.png',
      'narasi': 'Pusat Kebesaran Adat Minang & Mahakarya Rumah Gadang',
    },
    {
      'title': 'Danau Singkarak & Dermaga Ombilin',
      'region': 'Kab. Solok',
      'code': 'CHL-SNK-04',
      'gpsDist': '62 m',
      'distM': '62',
      'lat': '-0.6177',
      'lng': '100.5396',
      'pin': 'assets/images/ikon-peta/pin_pantai.png',
      'narasi': 'Danau Tektonik Terbesar Kedua & Warisan Kereta Tambang Ombilin',
    },
    {
      'title': 'Danau Maninjau & Puncak Lawang',
      'region': 'Kab. Agam',
      'code': 'CHL-MNJ-05',
      'gpsDist': '54 m',
      'distM': '54',
      'lat': '-0.3125',
      'lng': '100.1869',
      'pin': 'assets/images/ikon-peta/pin_gunung.png',
      'narasi': 'Legenda Bujang Sembilan & Jalur Legendaris Kelok 44',
    },
    {
      'title': 'Pantai Air Manis & Batu Malin',
      'region': 'Kota Padang',
      'code': 'CHL-PAM-06',
      'gpsDist': '30 m',
      'distM': '30',
      'lat': '-0.9906',
      'lng': '100.3596',
      'pin': 'assets/images/ikon-peta/pin_pantai.png',
      'narasi': 'Legenda Si Malin Kundang & Garis Pantai Samudera Hindia',
    },
    {
      'title': 'Kawasan Mandeh & Pulau Setan',
      'region': 'Kab. Pesisir Selatan',
      'code': 'CHL-MND-07',
      'gpsDist': '48 m',
      'distM': '48',
      'lat': '-1.2016',
      'lng': '100.4158',
      'pin': 'assets/images/ikon-peta/pin_pantai.png',
      'narasi': 'Surga Bahari Tropis & Gugusan Pulau Eksotis Pesisir Selatan',
    },
    {
      'title': 'Air Terjun Lembah Anai',
      'region': 'Kab. Tanah Datar',
      'code': 'CHL-LBA-08',
      'gpsDist': '18 m',
      'distM': '18',
      'lat': '-0.4836',
      'lng': '100.3376',
      'pin': 'assets/images/ikon-peta/pin_airterjun.png',
      'narasi': 'Air Terjun Ikonik di Tepi Jalur Nasional Trans-Sumatera',
    },
    {
      'title': 'Nagari Tuo Pariangan',
      'region': 'Kab. Tanah Datar',
      'code': 'CHL-PRG-09',
      'gpsDist': '52 m',
      'distM': '52',
      'lat': '-0.4539',
      'lng': '100.4932',
      'pin': 'assets/images/ikon-peta/pin_budaya.png',
      'narasi': 'Nagari Tertua Asal Mula Suku Bangsa Minangkabau',
    },
    {
      'title': 'Air Terjun Lubuk Hitam',
      'region': 'Kota Padang',
      'code': 'CHL-LBH-10',
      'gpsDist': '32 m',
      'distM': '32',
      'lat': '-1.0086',
      'lng': '100.4284',
      'pin': 'assets/images/ikon-peta/pin_airterjun.png',
      'narasi': 'Air Terjun Alami 3 Tingkat di Perbukitan Cindakir',
    },
  ];

  // 5 Tahap Warna Harmonis: Kuning Madu Hangat -> Zaitun -> Hijau Daun -> Hijau WISGO
  // Mengalir natural mengikuti persenan progres (0% -> 100%) agar selalu enak dipandang
  static const List<_MissionColorStage> _colorStages = [
    _MissionColorStage(
      label: 'Mulai',
      accent: Color(0xFFD49A2A),
      darkAccent: Color(0xFF8A5E14),
      bgStart: Color(0xFFFDF8E4),
      bgEnd: Color(0xFFFAF0CE),
    ),
    _MissionColorStage(
      label: 'Menjelajah',
      accent: Color(0xFFB59B2B),
      darkAccent: Color(0xFF6B5D15),
      bgStart: Color(0xFFFAF6E0),
      bgEnd: Color(0xFFF1EED2),
    ),
    _MissionColorStage(
      label: 'Setengah Jalan',
      accent: Color(0xFF6C9A3E),
      darkAccent: Color(0xFF3E611D),
      bgStart: Color(0xFFF3F7E6),
      bgEnd: Color(0xFFE7F1D8),
    ),
    _MissionColorStage(
      label: 'Hampir Tuntas',
      accent: Color(0xFF3B8548),
      darkAccent: Color(0xFF21582C),
      bgStart: Color(0xFFEDF6EE),
      bgEnd: Color(0xFFDDEFE1),
    ),
    _MissionColorStage(
      label: 'Tuntas',
      accent: AppColors.brush,
      darkAccent: AppColors.forest,
      bgStart: Color(0xFFE7F3EB),
      bgEnd: AppColors.sage,
    ),
  ];

  _MissionColorStage _stageForProgress(double ratio) {
    final clamped = ratio.clamp(0.0, 1.0);
    final scaled = clamped * (_colorStages.length - 1);
    final lowerIdx = scaled.floor().clamp(0, _colorStages.length - 1);
    final upperIdx = scaled.ceil().clamp(0, _colorStages.length - 1);
    final t = scaled - lowerIdx;

    final a = _colorStages[lowerIdx];
    final b = _colorStages[upperIdx];
    return _MissionColorStage(
      label: t < 0.5 ? a.label : b.label,
      accent: Color.lerp(a.accent, b.accent, t)!,
      darkAccent: Color.lerp(a.darkAccent, b.darkAccent, t)!,
      bgStart: Color.lerp(a.bgStart, b.bgStart, t)!,
      bgEnd: Color.lerp(a.bgEnd, b.bgEnd, t)!,
    );
  }

  Map<String, String> get _currentDestinationData {
    return _challengeDestinations.firstWhere(
      (d) => d['title'] == _selectedDestination,
      orElse: () => _challengeDestinations.first,
    );
  }

  LatLng get _destinationPoint {
    final data = _currentDestinationData;
    final lat = double.tryParse(data['lat'] ?? '') ?? -0.3051;
    final lng = double.tryParse(data['lng'] ?? '') ?? 100.3692;
    return LatLng(lat, lng);
  }

  LatLng get _userGpsPoint {
    final center = _destinationPoint;
    final distMeters = double.tryParse(_currentDestinationData['distM'] ?? '') ?? 50.0;
    // Offset realistis sesuai jarak meter dari titik pusat (di dalam lingkaran ketat 100 m)
    const bearingRad = 0.72; // Timur Laut
    final dLat = (distMeters * math.cos(bearingRad)) / 111320.0;
    final dLng = (distMeters * math.sin(bearingRad)) /
        (111320.0 * math.cos(center.latitude * math.pi / 180.0));
    return LatLng(center.latitude + dLat, center.longitude + dLng);
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _recenterMap({LatLng? target}) {
    final dest = target ?? _destinationPoint;
    try {
      _mapController.move(dest, 15.4);
    } catch (_) {}
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _mapController.move(dest, 15.4);
      } catch (_) {}
    });
  }

  void _performCheckInScan() {
    setState(() {
      _isScanning = true;
      _hasCheckedIn = false;
    });

    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      final result = GamificationService.instance.performCheckIn(
        destinationTitle: _currentDestinationData['title']!,
        region: _currentDestinationData['region']!,
        xpBonus: 50,
        pointBonus: 100,
      );

      setState(() {
        _isScanning = false;
        _hasCheckedIn = true;
      });

      if (result.leveledUp) {
        LevelUpDialog.show(
          context: context,
          oldGrade: result.oldGrade,
          newGrade: result.newGrade,
          totalXp: GamificationService.instance.currentXp,
          onGoToProfile: () {
            if (!widget.embedded) Navigator.pop(context);
            widget.onNavigateToProfile?.call();
          },
        );
      } else {
        final challenge = GamificationService.instance.primaryChallenge;
        _showPostCheckInReviewNotification(
          destTitle: _currentDestinationData['title']!,
          current: challenge.currentCheckpoints,
          target: challenge.targetCheckpoints,
        );
      }
    });
  }

  SavedDestinationModel _resolveMatchedDestination() {
    final targetTitle = _currentDestinationData['title']!.toLowerCase();
    final firstWord = targetTitle.split(RegExp(r'[\s&]+')).firstWhere(
          (w) => w.length >= 4,
          orElse: () => targetTitle,
        );
    for (final item in kAllSumbarDestinations) {
      final itemLower = item.title.toLowerCase();
      if (itemLower.contains(firstWord) ||
          targetTitle.contains(itemLower.split(' ').first)) {
        return item;
      }
    }
    return kAllSumbarDestinations.first;
  }

  void _openDestinationReviewScreen() {
    final matched = _resolveMatchedDestination();
    final pos = _destinationPoint;
    final model = DestinationModel(
      id: matched.id,
      name: _currentDestinationData['title']!,
      category: matched.categoryTag,
      cityRegency: _currentDestinationData['region']!,
      description: matched.terrainNote,
      latitude: pos.latitude,
      longitude: pos.longitude,
      coverImage: matched.imageUrl,
      crowdLevel: 'Sedang',
      distanceKm: matched.distance,
      travelTime: matched.duration,
      entryFee: 'Rp ${matched.calcRates.tiket}',
    );
    if (!widget.embedded) Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DestinationDetailScreen(
          destination: model,
          fullData: matched,
          initialSection: 1, // Langsung buka Tab Ulasan
        ),
      ),
    );
  }

  void _showPostCheckInReviewNotification({
    required String destTitle,
    required int current,
    required int target,
  }) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 26),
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
              // Header Notifikasi Check-In Berhasil
              Container(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
                decoration: BoxDecoration(
                  color: AppColors.sage.withValues(alpha: 0.6),
                  border: const Border(
                    bottom: BorderSide(color: AppColors.sageBorder, width: 1.0),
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
                        Icons.rate_review_rounded,
                        color: Colors.white,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Check-In Berhasil! (+50 XP)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            'Progres Misi: $current dari $target lokasi',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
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

              // Isi Ajakan Ulasan
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.star_rounded,
                          size: 18,
                          color: Colors.amber,
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Silakan isi ulasan kunjunganmu!',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Kamu baru saja check-in di $destTitle. Bagikan cerita, foto, atau tips perjalananmu untuk membantu wisatawan lain.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.ink,
                              side: const BorderSide(
                                color: AppColors.warmBorder,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'Nanti Saja',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _openDestinationReviewScreen();
                            },
                            icon: const Icon(
                              Icons.edit_note_rounded,
                              size: 17,
                            ),
                            label: const Text(
                              'Isi Ulasan',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.forest,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildFrostedCircleButton({
    required VoidCallback onTap,
    required Widget child,
    Color? fillColor,
    Color? borderColor,
  }) {
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: fillColor ?? Colors.white.withValues(alpha: 0.68),
                shape: BoxShape.circle,
                border: Border.all(
                  color: borderColor ?? AppColors.warmBorder.withValues(alpha: 0.85),
                ),
              ),
              alignment: Alignment.center,
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    if (widget.embedded) {
      // Header Halaman Tab Penuh (serasi pixel-for-pixel dengan Header Peta & Profil)
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
        decoration: const BoxDecoration(
          color: AppColors.cream,
          border: Border(
            bottom: BorderSide(color: AppColors.warmBorder),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CHECK-IN RADIUS LOKASI',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.3,
                      color: AppColors.brush,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Check-In Lokasi',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Tombol Panduan Check-In + Pintasan Paspor Digital
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: 'Panduan Check-In',
                  child: Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: _showCheckInGuideDialog,
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.help_outline_rounded,
                          size: 16,
                          color: AppColors.forest,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    onTap: _openPassport,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            size: 14,
                            color: AppColors.goldMinang,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'Paspor',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // Header fallback jika suatu saat dipanggil sebagai modal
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
              _buildFrostedCircleButton(
                onTap: () => Navigator.pop(context),
                child: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppColors.ink,
                ),
              ),
              const Expanded(
                child: Text(
                  'Check-In Radius Lokasi',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(width: 38),
            ],
          ),
        ),
      ],
    );
  }

  /// Dialog Panduan Cara Check-In Lokasi (header terpisah bersih, 4 langkah ringkas).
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
              // HEADER TERPISAH BERSIH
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
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cara Check-In Lokasi',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.2,
                            ),
                          ),
                          SizedBox(height: 1.5),
                          Text(
                            'Panduan singkat verifikasi GPS WISGO',
                            style: TextStyle(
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

              // ISI PANDUAN 4 LANGKAH
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildGuideStepRow(
                      step: '1',
                      title: 'Pilih Destinasi Tujuan',
                      desc:
                          'Pilih nama wisata pada dropdown Lokasi Check-In untuk memantau titik lokasi di peta mini.',
                    ),
                    const Divider(height: 18, color: AppColors.warmBorder),
                    _buildGuideStepRow(
                      step: '2',
                      title: 'Masuk Radius ≤ 100 Meter',
                      desc:
                          'Kunjungi lokasi secara langsung hingga titik biru GPS Anda masuk ke lingkaran hijau radius 100 m.',
                    ),
                    const Divider(height: 18, color: AppColors.warmBorder),
                    _buildGuideStepRow(
                      step: '3',
                      title: 'Tekan Tombol Check-In',
                      desc:
                          'Dapatkan +50 XP serta stempel resmi destinasi di Paspor Digital WISGO secara otomatis.',
                    ),
                    const Divider(height: 18, color: AppColors.warmBorder),
                    _buildGuideStepRow(
                      step: '4',
                      title: 'Beri Ulasan Terverifikasi',
                      desc:
                          'Setelah Check-In berhasil, akses menulis ulasan resmi untuk destinasi tersebut langsung terbuka.',
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.creamSubtle,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.gps_fixed_rounded,
                            size: 15,
                            color: AppColors.forest,
                          ),
                          SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'Tips: Aktifkan GPS HP dengan akurasi tinggi agar jarak terdeteksi cepat dan akurat.',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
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
                        child: const Text(
                          'Mengerti',
                          style: TextStyle(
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
              fontWeight: FontWeight.w900,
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
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        18,
        14,
        18,
        widget.embedded ? 116 : 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Kartu Misi Tantangan Dispar (Ringkas & Bersih Tanpa Teks Penjelasan Panjang)
          AnimatedBuilder(
            animation: GamificationService.instance,
            builder: (context, _) {
              final challenge = GamificationService.instance.primaryChallenge;
              final grade = GamificationService.instance.currentGrade;
              final ratio = challenge.progressRatio.clamp(0.0, 1.0);
              final stage = _stageForProgress(ratio);

              return AnimatedContainer(
                duration: const Duration(milliseconds: 450),
                curve: Curves.easeInOutCubic,
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      stage.bgStart.withValues(alpha: 0.92),
                      stage.bgEnd.withValues(alpha: 0.72),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: stage.accent.withValues(alpha: 0.42),
                    width: 1.1,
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
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 400),
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: stage.accent,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.military_tech_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Misi Tantangan Dispar',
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
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: stage.accent.withValues(alpha: 0.36),
                            ),
                          ),
                          child: Text(
                            'Level ${grade.level} • ${GamificationService.instance.currentXp} XP',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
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
                            '${challenge.currentCheckpoints} dari ${challenge.targetCheckpoints} Check Point • ${stage.label}',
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
                    // Progress bar gradasi mulus Kuning Madu -> Zaitun -> Hijau Segar
                    Container(
                      height: 7,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: stage.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: AnimatedFractionallySizedBox(
                          duration: const Duration(milliseconds: 450),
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
              );
            },
          ),

          const SizedBox(height: 12),

          // 2. Peta Mini Radius Lokasi Nyata (Geofencing Ketat 100 m Anti-Curang + Pin 3D + Titik Biru GPS)
          Container(
            height: 222,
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
                      initialCenter: _destinationPoint,
                      initialZoom: 15.4,
                      minZoom: 12.0,
                      maxZoom: 18.0,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.drag |
                            InteractiveFlag.pinchZoom |
                            InteractiveFlag.doubleTapZoom,
                      ),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: NetworkGpsMonitorService.instance.isOffline
                            ? OfflineMapTileService.activeTileUrlTemplate
                            : MapboxConfig.outdoorsTileUrl,
                        fallbackUrl: MapboxConfig.streetsTileUrl,
                        tileProvider: _offlineTileProvider,
                        userAgentPackageName: 'com.wisgo.rancakin',
                        maxNativeZoom: 15,
                        maxZoom: 18,
                      ),
                      // Zona Lingkaran Radius Ketat 100 Meter (Anti-Curang)
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: _destinationPoint,
                            radius: _checkInRadiusMeters,
                            useRadiusInMeter: true,
                            color: (_hasCheckedIn
                                    ? AppColors.success
                                    : AppColors.forest)
                                .withValues(alpha: 0.14),
                            borderColor: (_hasCheckedIn
                                    ? AppColors.success
                                    : AppColors.forest)
                                .withValues(alpha: 0.78),
                            borderStrokeWidth: 2.0,
                          ),
                        ],
                      ),
                      // Garis tipis penghubung posisi GPS pengguna ke titik pusat destinasi
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: [_userGpsPoint, _destinationPoint],
                            strokeWidth: 2.2,
                            color: AppColors.pinNavigasiBiru
                                .withValues(alpha: 0.65),
                          ),
                        ],
                      ),
                      // Pin 3D Destinasi + Titik Biru Posisi GPS Pengguna
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _destinationPoint,
                            width: 44,
                            height: 44,
                            alignment: Alignment.bottomCenter,
                            child: Image.asset(
                              _currentDestinationData['pin'] ??
                                  'assets/images/ikon-peta/pin_budaya.png',
                              width: 40,
                              height: 40,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => Container(
                                decoration: BoxDecoration(
                                  color: AppColors.forest,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.location_on_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                          // Titik Biru GPS Live Pengguna
                          Marker(
                            point: _userGpsPoint,
                            width: 34,
                            height: 34,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.pinNavigasiBiru
                                    .withValues(alpha: 0.24),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: AppColors.pinNavigasiBiru,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2.5,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.pinNavigasiBiru
                                          .withValues(alpha: 0.5),
                                      blurRadius: 5,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),

                  // Badge Kiri Atas: Zona Radius Ketat 100 m
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.warmBorder),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.ink.withValues(alpha: 0.08),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: _hasCheckedIn
                                  ? AppColors.success
                                  : AppColors.forest,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _isScanning
                                ? 'Memverifikasi GPS...'
                                : 'Zona Radius 100 m',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Tombol Kanan Atas: Pusatkan Ulang Peta ke Lokasi
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Material(
                      color: Colors.white.withValues(alpha: 0.94),
                      shape: const CircleBorder(),
                      elevation: 1,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _recenterMap,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.warmBorder),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.my_location_rounded,
                            size: 17,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Badge Bawah: Status Jarak & Radius Check-In Nyata
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 10,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: (_hasCheckedIn
                                  ? AppColors.success
                                  : AppColors.forest)
                              .withValues(alpha: 0.95),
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
                              _hasCheckedIn
                                  ? Icons.verified_rounded
                                  : Icons.gps_fixed_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _hasCheckedIn
                                    ? 'Check-In Radius Terkonfirmasi'
                                    : '${_currentDestinationData['gpsDist']} • Di Dalam Radius • Siap Check-In',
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

          // 3. Kartu Lokasi & Aksi Check-In Terpadu (Ringkas, Tanpa Duplikasi Nama Lokasi)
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
                const Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Lokasi Check-In',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    Text(
                      '10 destinasi',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _SmoothLocationDropdown(
                  selected: _currentDestinationData,
                  destinations: _challengeDestinations,
                  isOpen: _isLocationDropdownOpen,
                  onToggle: () {
                    setState(
                      () => _isLocationDropdownOpen = !_isLocationDropdownOpen,
                    );
                  },
                  onSelected: (dest) {
                    final lat = double.tryParse(dest['lat'] ?? '') ?? -0.3051;
                    final lng = double.tryParse(dest['lng'] ?? '') ?? 100.3692;
                    setState(() {
                      _selectedDestination = dest['title']!;
                      _hasCheckedIn = false;
                      _isLocationDropdownOpen = false;
                    });
                    _recenterMap(target: LatLng(lat, lng));
                  },
                ),
                const SizedBox(height: 12),

                // Tombol Utama Pil Halus
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      colors: _hasCheckedIn
                          ? const [AppColors.success, AppColors.brush]
                          : const [AppColors.brush, AppColors.forest],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.forest.withValues(alpha: 0.18),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _isScanning ? null : _performCheckInScan,
                      borderRadius: BorderRadius.circular(999),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_isScanning)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.cream,
                                ),
                              )
                            else
                              Icon(
                                _hasCheckedIn
                                    ? Icons.check_circle_rounded
                                    : Icons.where_to_vote_rounded,
                                size: 18,
                                color: AppColors.cream,
                              ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _isScanning
                                    ? 'Memverifikasi GPS...'
                                    : (_hasCheckedIn
                                        ? 'Check-In Berhasil (+50 XP)'
                                        : 'Check-In Lokasi (+50 XP)'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.cream,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                if (_hasCheckedIn) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _openDestinationReviewScreen,
                      icon: const Icon(
                        Icons.rate_review_rounded,
                        size: 16,
                        color: AppColors.forest,
                      ),
                      label: const Text(
                        'Isi Ulasan Lokasi Ini',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.forest,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.sage.withValues(alpha: 0.45),
                        side: const BorderSide(color: AppColors.sageBorder),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _openPassport,
                          icon: const Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: AppColors.goldMinang,
                          ),
                          label: const Text(
                            'Paspor Digital',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.72),
                            side: const BorderSide(
                              color: AppColors.warmBorder,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: const StadiumBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: _goToProfile,
                          icon: const Icon(
                            Icons.person_outline_rounded,
                            size: 15,
                            color: AppColors.forest,
                          ),
                          label: const Text(
                            'Lihat Profil',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            backgroundColor:
                                AppColors.sage.withValues(alpha: 0.8),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: const StadiumBorder(),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      // Mode Halaman Tab Penuh (menyatu langsung di Tab Check-In, bukan pop-up)
      return ColoredBox(
        color: AppColors.cream,
        child: Column(
          children: [
            _buildHeader(),
            Expanded(child: _buildBodyContent()),
          ],
        ),
      );
    }

    final screenHeight = MediaQuery.of(context).size.height;
    return Container(
      height: screenHeight * 0.96,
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
    );
  }
}

class _MissionColorStage {
  const _MissionColorStage({
    required this.label,
    required this.accent,
    required this.darkAccent,
    required this.bgStart,
    required this.bgEnd,
  });

  final String label;
  final Color accent;
  final Color darkAccent;
  final Color bgStart;
  final Color bgEnd;
}

/// Dropdown smooth elegan khusus pemilih 10 destinasi Check-In (membuka tepat di bawah field)
class _SmoothLocationDropdown extends StatefulWidget {
  final Map<String, String> selected;
  final List<Map<String, String>> destinations;
  final bool isOpen;
  final VoidCallback onToggle;
  final ValueChanged<Map<String, String>> onSelected;

  const _SmoothLocationDropdown({
    required this.selected,
    required this.destinations,
    required this.isOpen,
    required this.onToggle,
    required this.onSelected,
  });

  @override
  State<_SmoothLocationDropdown> createState() =>
      _SmoothLocationDropdownState();
}

class _SmoothLocationDropdownState extends State<_SmoothLocationDropdown>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _sizeCurve;
  late final Animation<double> _fadeCurve;
  late final Animation<double> _chevronTurns;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 220),
      value: widget.isOpen ? 1.0 : 0.0,
    );
    _sizeCurve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _fadeCurve = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.15, 1.0, curve: Curves.easeOut),
      reverseCurve: const Interval(0.0, 0.75, curve: Curves.easeIn),
    );
    _chevronTurns = Tween<double>(begin: 0.0, end: 0.5).animate(_sizeCurve);
  }

  @override
  void didUpdateWidget(covariant _SmoothLocationDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen != oldWidget.isOpen) {
      if (widget.isOpen) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isOpen = widget.isOpen;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: widget.onToggle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: isOpen
                    ? AppColors.sage.withValues(alpha: 0.22)
                    : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isOpen
                      ? AppColors.forest.withValues(alpha: 0.55)
                      : AppColors.warmBorder,
                  width: isOpen ? 1.3 : 1.1,
                ),
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: isOpen
                          ? AppColors.forest
                          : AppColors.sage.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      Icons.location_on_rounded,
                      size: 15,
                      color: isOpen ? Colors.white : AppColors.forest,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.selected['title']!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          widget.selected['region']!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sage.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      widget.selected['gpsDist']!,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  RotationTransition(
                    turns: _chevronTurns,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: isOpen ? AppColors.forest : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ClipRect(
          child: SizeTransition(
            sizeFactor: _sizeCurve,
            axisAlignment: -1.0,
            child: FadeTransition(
              opacity: _fadeCurve,
              child: Container(
                margin: const EdgeInsets.only(top: 6),
                constraints: const BoxConstraints(maxHeight: 230),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.warmBorder.withValues(alpha: 0.95),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.ink.withValues(alpha: 0.07),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(widget.destinations.length, (i) {
                      final dest = widget.destinations[i];
                      final isSelected =
                          dest['title'] == widget.selected['title'];
                      return Material(
                        color: isSelected
                            ? AppColors.sage.withValues(alpha: 0.48)
                            : Colors.white,
                        child: InkWell(
                          onTap: () => widget.onSelected(dest),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 10,
                            ),
                            decoration: i < widget.destinations.length - 1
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        dest['title']!,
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
                                        dest['region']!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  dest['gpsDist']!,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.forest,
                                    fontFeatures: [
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
                    }),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
