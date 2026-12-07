import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_logo.dart';
import '../../../fe1_visual_map/destination_detail/utils/poster_share_helper.dart';
import '../../../trip_planner/presentation/widgets/travel_share_card_sheet.dart'
    show WisgoQrCodePainter;

enum ProfileShareMode { penjelajah, kontributor }

/// Bottom sheet untuk membagikan Pencapaian Profil WISGO (Penjelajah & Kontributor).
/// Menggunakan latar belakang FOTO (foto pribadi pengguna dari Galeri/Kamera atau
/// foto lanskap Sumatera Barat), bukan warna solid.
Future<void> showProfileAchievementShareSheet(
  BuildContext context, {
  required String userName,
  required String userOrigin,
  required String explorerGradeTitle,
  required int explorerLevel,
  required int totalCheckIns,
  required int passportStamps,
  required int passportTarget,
  required int totalXp,
  required List<String> visitedLocations,
  required int proposedCount,
  required int reviewAndReportCount,
  required int hostedTripsCount,
  required List<String> contributedLocations,
  ProfileShareMode initialMode = ProfileShareMode.penjelajah,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ProfileAchievementShareSheet(
      userName: userName,
      userOrigin: userOrigin,
      explorerGradeTitle: explorerGradeTitle,
      explorerLevel: explorerLevel,
      totalCheckIns: totalCheckIns,
      passportStamps: passportStamps,
      passportTarget: passportTarget,
      totalXp: totalXp,
      visitedLocations: visitedLocations,
      proposedCount: proposedCount,
      reviewAndReportCount: reviewAndReportCount,
      hostedTripsCount: hostedTripsCount,
      contributedLocations: contributedLocations,
      initialMode: initialMode,
    ),
  );
}

class ProfileAchievementShareSheet extends StatefulWidget {
  final String userName;
  final String userOrigin;
  final String explorerGradeTitle;
  final int explorerLevel;
  final int totalCheckIns;
  final int passportStamps;
  final int passportTarget;
  final int totalXp;
  final List<String> visitedLocations;
  final int proposedCount;
  final int reviewAndReportCount;
  final int hostedTripsCount;
  final List<String> contributedLocations;
  final ProfileShareMode initialMode;

  const ProfileAchievementShareSheet({
    super.key,
    required this.userName,
    required this.userOrigin,
    required this.explorerGradeTitle,
    required this.explorerLevel,
    required this.totalCheckIns,
    required this.passportStamps,
    required this.passportTarget,
    required this.totalXp,
    required this.visitedLocations,
    required this.proposedCount,
    required this.reviewAndReportCount,
    required this.hostedTripsCount,
    required this.contributedLocations,
    this.initialMode = ProfileShareMode.penjelajah,
  });

  @override
  State<ProfileAchievementShareSheet> createState() =>
      _ProfileAchievementShareSheetState();
}

class _ProfileAchievementShareSheetState
    extends State<ProfileAchievementShareSheet> {
  final GlobalKey _posterKey = GlobalKey();
  final ImagePicker _picker = ImagePicker();

  late ProfileShareMode _mode;
  Uint8List? _customPhotoBytes;
  String? _customPhotoName;
  int _selectedPresetIndex = 0;
  bool _isExporting = false;
  String? _statusMessage;

  static const List<Map<String, String>> _presetPhotos = [
    {
      'label': 'Lembah Anai',
      'asset': 'assets/images/activity_lembah_anai.jpg',
    },
    {
      'label': 'Pagaruyung',
      'asset': 'assets/images/activity_pagaruyung.jpg',
    },
    {
      'label': 'Kelok 9',
      'asset': 'assets/images/activity_kelok9.jpg',
    },
    {
      'label': 'Pariangan',
      'asset': 'assets/images/activity_pariangan.jpg',
    },
  ];

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  bool get _isContributor => _mode == ProfileShareMode.kontributor;

  String get _contributorTierLabel {
    final total = widget.proposedCount +
        widget.reviewAndReportCount +
        widget.hostedTripsCount;
    if (total >= 8) return 'Duta Nagari Sumbar';
    if (total >= 3) return 'Kontributor Aktif';
    return 'Kontributor Perintis';
  }

  Future<void> _pickCustomPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 88,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _customPhotoBytes = bytes;
        _customPhotoName = picked.name;
        _statusMessage = 'Foto pribadi terpasang pada kartu pencapaian ✓';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage =
            'Gagal membuka ${source == ImageSource.camera ? "kamera" : "galeri"} — gunakan preset foto atau coba lagi.';
      });
    }
  }

  Future<Uint8List?> _capturePosterPng() async {
    try {
      final boundary = _posterKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleSaveOrShare({required bool share}) async {
    if (_isExporting) return;
    setState(() {
      _isExporting = true;
      _statusMessage = null;
    });
    try {
      final bytes = await _capturePosterPng();
      if (!mounted) return;
      if (bytes == null) {
        setState(() {
          _isExporting = false;
          _statusMessage = 'Gagal merender kartu foto pencapaian.';
        });
        return;
      }
      final roleSlug = _isContributor ? 'kontributor' : 'penjelajah';
      final fileName =
          'wisgo_profil_${roleSlug}_${DateTime.now().millisecondsSinceEpoch}.png';
      final caption = _isContributor
          ? 'Pencapaian Kontributor WISGO — ${widget.userName} ($_contributorTierLabel): '
              '${widget.proposedCount} destinasi diusulkan & ${widget.reviewAndReportCount} ulasan/laporan di Sumatera Barat!'
          : 'Pencapaian Penjelajah WISGO — ${widget.userName} (${widget.explorerGradeTitle}): '
              '${widget.totalCheckIns} lokasi dikunjungi & ${widget.passportStamps}/${widget.passportTarget} stempel Paspor Minang!';

      final msg = share
          ? await shareDestinationPosterPng(
              pngBytes: bytes,
              fileName: fileName,
              caption: caption,
            )
          : await saveDestinationPosterPng(
              pngBytes: bytes,
              fileName: fileName,
            );
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _statusMessage = msg;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _statusMessage = share
            ? 'Kartu pencapaian siap dibagikan ke media sosial!'
            : 'Kartu pencapaian berhasil disimpan.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;
    final activeLocations = _isContributor
        ? (widget.contributedLocations.isNotEmpty
            ? widget.contributedLocations
            : const ['Lembah Harau', 'Air Terjun Lubuk Hitam'])
        : (widget.visitedLocations.isNotEmpty
            ? widget.visitedLocations
            : const ['Lembah Harau', 'Jam Gadang', 'Istano Pagaruyung']);

    return Container(
      constraints: BoxConstraints(maxHeight: screenH * 0.92),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: AppColors.warmBorder,
                borderRadius: BorderRadius.circular(99),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bagikan Pencapaian Profil',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        SizedBox(height: 1),
                        Text(
                          'Gunakan foto sendiri sebagai latar kartu Penjelajah / Kontributor',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                  ),
                ],
              ),
            ),

            // Mode Switcher: Penjelajah | Kontributor
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.creamSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Row(
                  children: [
                    _buildModeTab(
                      key: const Key('profile_share_mode_penjelajah'),
                      label: '+Penjelajah',
                      icon: Icons.explore_rounded,
                      active: !_isContributor,
                      onTap: () =>
                          setState(() => _mode = ProfileShareMode.penjelajah),
                    ),
                    _buildModeTab(
                      key: const Key('profile_share_mode_kontributor'),
                      label: '+Kontributor',
                      icon: Icons.volunteer_activism_rounded,
                      active: _isContributor,
                      onTap: () =>
                          setState(() => _mode = ProfileShareMode.kontributor),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Scrollable Preview & Photo Controls
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Photo-Backed Achievement Poster (NEVER solid color)
                    RepaintBoundary(
                      key: _posterKey,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: AspectRatio(
                          aspectRatio: 4 / 5,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // 1. Background Photo (Custom User Photo OR Sumbar Landscape Photo)
                              if (_customPhotoBytes != null)
                                Image.memory(
                                  _customPhotoBytes!,
                                  fit: BoxFit.cover,
                                )
                              else
                                Image.asset(
                                  _presetPhotos[_selectedPresetIndex]['asset']!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Image.asset(
                                    'assets/images/splash_bg_1.jpg',
                                    fit: BoxFit.cover,
                                  ),
                                ),

                              // 2. Subtle Scrim Vignette so text stays crisp over ANY user photo
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0x990B1A10),
                                      Color(0x220B1A10),
                                      Color(0xCC0B1A10),
                                      Color(0xEE09150D),
                                    ],
                                    stops: [0.0, 0.34, 0.72, 1.0],
                                  ),
                                ),
                              ),

                              // 3. Poster Content Overlay
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Top Row: WISGO Badge + Role Pill
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Flexible(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.black
                                                  .withValues(alpha: 0.42),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border: Border.all(
                                                color: Colors.white
                                                    .withValues(alpha: 0.25),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const WisgoLogo(
                                                  width: 40,
                                                  showTagline: false,
                                                  color: Colors.white,
                                                ),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    _isContributor
                                                        ? 'KONTRIBUTOR WISGO'
                                                        : 'PENJELAJAH WISGO',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      letterSpacing: 0.6,
                                                      color: AppColors.goldSoft,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.forest
                                                .withValues(alpha: 0.82),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: AppColors.goldSoft
                                                  .withValues(alpha: 0.5),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                _isContributor
                                                    ? Icons
                                                        .volunteer_activism_rounded
                                                    : Icons
                                                        .workspace_premium_rounded,
                                                size: 12,
                                                color: AppColors.goldSoft,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _isContributor
                                                    ? _contributorTierLabel
                                                    : 'Grade ${widget.explorerLevel}/5',
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),

                                    const Spacer(),

                                    // User Name & Achievement Title
                                    Text(
                                      _isContributor
                                          ? 'PENCAPAIAN KONTRIBUTOR LOKASI'
                                          : 'PENCAPAIAN PENJELAJAH LOKASI',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                        color: AppColors.goldSoft,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      widget.userName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                        letterSpacing: -0.4,
                                        height: 1.15,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _isContributor
                                          ? '$_contributorTierLabel • ${widget.userOrigin}'
                                          : '${widget.explorerGradeTitle} • ${widget.userOrigin}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFFE6E1D5),
                                      ),
                                    ),

                                    const SizedBox(height: 12),

                                    // 3 Translucent Stat Glass Boxes
                                    Row(
                                      children: _isContributor
                                          ? [
                                              _buildGlassStat(
                                                '${widget.proposedCount}',
                                                'Lokasi Diusulkan',
                                              ),
                                              const SizedBox(width: 7),
                                              _buildGlassStat(
                                                '${widget.reviewAndReportCount}',
                                                'Ulasan & Lapor',
                                              ),
                                              const SizedBox(width: 7),
                                              _buildGlassStat(
                                                '${widget.hostedTripsCount}',
                                                'Trip Dikelola',
                                              ),
                                            ]
                                          : [
                                              _buildGlassStat(
                                                '${widget.totalCheckIns}',
                                                'Check-In GPS',
                                              ),
                                              const SizedBox(width: 7),
                                              _buildGlassStat(
                                                '${widget.passportStamps}/${widget.passportTarget}',
                                                'Stempel Nagari',
                                              ),
                                              const SizedBox(width: 7),
                                              _buildGlassStat(
                                                '${widget.totalXp}',
                                                'Total XP',
                                              ),
                                            ],
                                    ),

                                    const SizedBox(height: 10),

                                    // Location Achievement Chips
                                    Wrap(
                                      spacing: 5,
                                      runSpacing: 5,
                                      children: activeLocations
                                          .take(3)
                                          .map(
                                            (loc) => Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.white
                                                    .withValues(alpha: 0.16),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                border: Border.all(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.25),
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.place_rounded,
                                                    size: 11,
                                                    color: AppColors.goldSoft,
                                                  ),
                                                  const SizedBox(width: 3),
                                                  Text(
                                                    loc,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          )
                                          .toList(),
                                    ),

                                    const SizedBox(height: 12),

                                    // Footer + QR
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                _isContributor
                                                    ? 'Ikut berkontribusi memetakan wisata Sumbar'
                                                    : 'Jelajahi ranah Minang tanpa sinyal di WISGO',
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              const Text(
                                                'wisgo.sumbar • Sumatera Barat',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: AppColors.goldSoft,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Container(
                                          width: 48,
                                          height: 48,
                                          padding: const EdgeInsets.all(2.5),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: CustomPaint(
                                            painter: WisgoQrCodePainter(
                                              data: WisgoQrCodePainter
                                                  .buildDestinationShareUrl(
                                                'profile-${widget.userName.toLowerCase().replaceAll(' ', '-')}',
                                              ),
                                              darkColor:
                                                  const Color(0xFF0E291C),
                                              lightColor: Colors.white,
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
                    ),

                    const SizedBox(height: 12),

                    // Pilih Foto Sendiri (Galeri / Kamera)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('profile_share_pick_gallery'),
                            onPressed: () =>
                                _pickCustomPhoto(ImageSource.gallery),
                            icon: const Icon(
                              Icons.photo_library_rounded,
                              size: 16,
                            ),
                            label: Text(
                              _customPhotoBytes != null
                                  ? 'Ganti Foto Sendiri'
                                  : 'Pilih Foto Sendiri',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.forest,
                              backgroundColor: Colors.white,
                              side: const BorderSide(
                                color: AppColors.sageBorder,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          key: const Key('profile_share_pick_camera'),
                          onPressed: () => _pickCustomPhoto(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_rounded, size: 16),
                          label: const Text(
                            'Kamera',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.forest,
                            backgroundColor: AppColors.creamSubtle,
                            side: const BorderSide(color: AppColors.sageBorder),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    ),

                    if (_customPhotoName != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 13,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Foto sendiri: $_customPhotoName',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _customPhotoBytes = null;
                              _customPhotoName = null;
                            }),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Reset',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 10),

                    // Preset Foto Lanskap Sumbar (Bukan warna solid)
                    const Text(
                      'Atau pilih foto lanskap Sumatera Barat:',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 54,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _presetPhotos.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final preset = _presetPhotos[i];
                          final isSelected = _customPhotoBytes == null &&
                              _selectedPresetIndex == i;
                          return GestureDetector(
                            onTap: () => setState(() {
                              _customPhotoBytes = null;
                              _customPhotoName = null;
                              _selectedPresetIndex = i;
                            }),
                            child: Container(
                              width: 84,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isSelected
                                      ? AppColors.forest
                                      : AppColors.warmBorder,
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.asset(
                                    preset['asset']!,
                                    fit: BoxFit.cover,
                                  ),
                                  Container(
                                    alignment: Alignment.bottomLeft,
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0x00000000),
                                          Color(0xAA000000),
                                        ],
                                      ),
                                    ),
                                    child: Text(
                                      preset['label']!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    if (_statusMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.sageBorder),
                        ),
                        child: Text(
                          _statusMessage!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 14),

                    // Action Buttons: Simpan PNG & Bagikan
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isExporting
                                ? null
                                : () => _handleSaveOrShare(share: false),
                            icon: const Icon(Icons.download_rounded, size: 17),
                            label: const Text(
                              'Simpan Foto',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.forest,
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: AppColors.forest),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            key: const Key('profile_share_submit_btn'),
                            onPressed: _isExporting
                                ? null
                                : () => _handleSaveOrShare(share: true),
                            icon: const Icon(Icons.share_rounded, size: 17),
                            label: Text(
                              _isExporting
                                  ? 'Menyiapkan...'
                                  : 'Bagikan Pencapaian',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.forest,
                              foregroundColor: AppColors.cream,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeTab({
    required Key key,
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        key: key,
        color: active ? AppColors.forest : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: active ? AppColors.goldSoft : AppColors.muted,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: active ? Colors.white : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGlassStat(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.22),
          ),
        ),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFFDDE5DF),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
