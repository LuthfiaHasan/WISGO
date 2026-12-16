import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rancakin_mobile/core/security/secure_photo_picker.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/wisgo_logo.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../fe1_visual_map/destination_detail/utils/poster_share_helper.dart';
import '../../../gamification/models/gamification_model.dart';
import '../../../trip_planner/presentation/widgets/travel_share_card_sheet.dart'
    show WisgoQrCodePainter;

enum ProfileShareMode { penjelajah, kontributor }

/// Satu entri foto unggahan Kontributor (wajib diinput per foto dengan destinasi & catatan sendiri).
class _ContributorPhotoItem {
  final Uint8List bytes;
  final String fileName;
  final String destinationName;
  final TextEditingController captionController;

  _ContributorPhotoItem({
    required this.bytes,
    required this.fileName,
    required this.destinationName,
    String initialCaption = '',
  }) : captionController = TextEditingController(text: initialCaption);

  void dispose() => captionController.dispose();
}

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
  late String _selectedDestination;
  late List<String> _destinationOptions;
  final List<_ContributorPhotoItem> _contributorPhotos = [];
  int _activeContributorPhotoIndex = 0;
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
    final optionsSet = <String>{
      ...widget.contributedLocations,
      ...widget.visitedLocations,
      ...kAllSumbarDestinations.map((d) => d.title),
    };
    _destinationOptions = optionsSet.toList();
    _selectedDestination = _destinationOptions.isNotEmpty
        ? _destinationOptions.first
        : 'Lembah Harau';
  }

  @override
  void dispose() {
    for (final item in _contributorPhotos) {
      item.dispose();
    }
    super.dispose();
  }

  bool get _isContributor => _mode == ProfileShareMode.kontributor;

  ContributorTier get _contributorTier {
    final total = widget.proposedCount +
        widget.reviewAndReportCount +
        widget.hostedTripsCount +
        _contributorPhotos.length;
    return ContributorTier.fromContributionCount(total);
  }

  String get _contributorTierLabel =>
      'Tier ${_contributorTier.tier}/3 • ${_contributorTier.name}';

  Future<void> _pickCustomPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: kStandardPhotoMaxDimension,
        maxHeight: kStandardPhotoMaxDimension,
        imageQuality: kHighQualityPhotoCompression,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final validationError = SecurePhotoPicker.validatePhotoBytes(
        bytes,
        maxBytes: kMaxUploadPhotoBytes,
      );
      if (validationError != null) {
        setState(() => _statusMessage = validationError);
        return;
      }
      setState(() {
        if (_isContributor) {
          _contributorPhotos.add(
            _ContributorPhotoItem(
              bytes: bytes,
              fileName: picked.name,
              destinationName: _selectedDestination,
            ),
          );
          _activeContributorPhotoIndex = _contributorPhotos.length - 1;
          _customPhotoBytes = bytes;
          _customPhotoName = picked.name;
          _statusMessage = AppLocale.tr(
            'Foto #${_contributorPhotos.length} untuk "$_selectedDestination" ditambahkan (input per foto) ✓',
            'Photo #${_contributorPhotos.length} for "$_selectedDestination" added (per-photo input) ✓',
          );
        } else {
          _customPhotoBytes = bytes;
          _customPhotoName = picked.name;
          _statusMessage = AppLocale.tr(
            'Foto pribadi terpasang pada kartu pencapaian ✓',
            'Personal photo applied to achievement card ✓',
          );
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage = AppLocale.tr(
          'Gagal membuka ${source == ImageSource.camera ? "kamera" : "galeri"} — gunakan preset foto atau coba lagi.',
          'Failed to open ${source == ImageSource.camera ? "camera" : "gallery"} — use a preset photo or try again.',
        );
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
          _statusMessage = AppLocale.tr(
            'Gagal merender kartu foto pencapaian.',
            'Failed to render achievement photo card.',
          );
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
            ? AppLocale.tr(
                'Kartu pencapaian siap dibagikan ke media sosial!',
                'Achievement card is ready to share on social media!',
              )
            : AppLocale.tr(
                'Kartu pencapaian berhasil disimpan.',
                'Achievement card saved successfully.',
              );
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocale.tr(
                            'Bagikan Pencapaian Profil',
                            'Share Profile Achievements',
                          ),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          AppLocale.tr(
                            'Gunakan foto sendiri sebagai latar kartu Penjelajah / Kontributor',
                            'Use your own photo as the background of your Explorer / Contributor card',
                          ),
                          style: const TextStyle(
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
                      label: AppLocale.tr('+Penjelajah', '+Explorer'),
                      icon: Icons.explore_rounded,
                      active: !_isContributor,
                      onTap: () =>
                          setState(() => _mode = ProfileShareMode.penjelajah),
                    ),
                    _buildModeTab(
                      key: const Key('profile_share_mode_kontributor'),
                      label: AppLocale.tr('+Kontributor', '+Contributor'),
                      icon: Icons.volunteer_activism_rounded,
                      active: _isContributor,
                      onTap: () =>
                          setState(() => _mode = ProfileShareMode.kontributor),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            // Penjelasan Perbedaan Fungsi Mode Penjelajah vs Kontributor
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: _isContributor
                      ? AppColors.coralTint
                      : AppColors.sage.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _isContributor
                        ? AppColors.terracotta.withValues(alpha: 0.3)
                        : AppColors.sageBorder,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _isContributor
                          ? Icons.add_photo_alternate_rounded
                          : Icons.workspace_premium_rounded,
                      size: 16,
                      color: _isContributor
                          ? AppColors.terracotta
                          : AppColors.forest,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _isContributor
                            ? AppLocale.tr(
                                'Mode Kontributor: Pilih destinasi lalu unggah foto kontribusi satu per satu (per foto dengan keterangan sendiri).',
                                'Contributor Mode: Select a destination and upload contribution photos one by one (each with its own caption).',
                              )
                            : AppLocale.tr(
                                'Mode Penjelajah: Bagikan pencapaian kunjungan, stempel Paspor Digital, & Grade Penjelajah dengan foto pribadimu.',
                                'Explorer Mode: Share your visits, Digital Passport stamps, & Explorer Grade with your own photo.',
                              ),
                        style: AppTypography.caption.copyWith(
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0,
                          color: _isContributor
                              ? AppColors.terracotta
                              : AppColors.forest,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            // Dropdown Pilih Destinasi yang Ingin Diunggah / Dibagikan
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.place_rounded,
                      size: 17,
                      color: AppColors.forest,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          key: const Key('dropdown_share_destination'),
                          value: _selectedDestination,
                          isExpanded: true,
                          isDense: true,
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: AppColors.forest,
                          ),
                          style: AppTypography.bodySmall.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                          items: _destinationOptions
                              .map(
                                (dest) => DropdownMenuItem<String>(
                                  value: dest,
                                  child: Text(
                                    dest,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val == null) return;
                            setState(() => _selectedDestination = val);
                          },
                        ),
                      ),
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
                                  ), cacheWidth: 800),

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
                                                        ? AppLocale.tr('KONTRIBUTOR WISGO', 'WISGO CONTRIBUTOR')
                                                        : AppLocale.tr('PENJELAJAH WISGO', 'WISGO EXPLORER'),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 11,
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
                                        Flexible(
                                          child: Container(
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
                                                Flexible(
                                                  child: Text(
                                                    _isContributor
                                                        ? _contributorTierLabel
                                                        : 'Grade ${widget.explorerLevel}/5',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),

                                    const Spacer(),

                                    // User Name & Achievement Title
                                    Text(
                                      _isContributor
                                          ? AppLocale.tr(
                                              'PENCAPAIAN KONTRIBUTOR LOKASI',
                                              'LOCATION CONTRIBUTOR ACHIEVEMENT',
                                            )
                                          : AppLocale.tr(
                                              'PENCAPAIAN PENJELAJAH LOKASI',
                                              'LOCATION EXPLORER ACHIEVEMENT',
                                            ),
                                      style: const TextStyle(
                                        fontSize: 11,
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
                                        fontWeight: FontWeight.w800,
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
                                                AppLocale.tr('Lokasi Diusulkan', 'Proposed Spots'),
                                              ),
                                              const SizedBox(width: 7),
                                              _buildGlassStat(
                                                '${widget.reviewAndReportCount}',
                                                AppLocale.tr('Ulasan & Lapor', 'Reviews & Reports'),
                                              ),
                                              const SizedBox(width: 7),
                                              _buildGlassStat(
                                                '${widget.hostedTripsCount}',
                                                AppLocale.tr('Trip Dikelola', 'Hosted Trips'),
                                              ),
                                            ]
                                          : [
                                              _buildGlassStat(
                                                '${widget.totalCheckIns}',
                                                AppLocale.tr('Check-In GPS', 'GPS Check-Ins'),
                                              ),
                                              const SizedBox(width: 7),
                                              _buildGlassStat(
                                                '${widget.passportStamps}/${widget.passportTarget}',
                                                AppLocale.tr('Stempel Nagari', 'Nagari Stamps'),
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
                                                      fontSize: 11,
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
                                                    ? AppLocale.tr(
                                                        'Ikut berkontribusi memetakan wisata Sumbar',
                                                        'Helping map West Sumatra tourism',
                                                      )
                                                    : AppLocale.tr(
                                                        'Jelajahi ranah Minang tanpa sinyal di WISGO',
                                                        'Explore West Sumatra offline with WISGO',
                                                      ),
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              const Text(
                                                'wisgo.sumbar • Sumatera Barat',
                                                style: TextStyle(
                                                  fontSize: 11,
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
                              _isContributor
                                  ? AppLocale.tr('+ Tambah Foto Kontribusi', '+ Add Contribution Photo')
                                  : (_customPhotoBytes != null
                                      ? AppLocale.tr('Ganti Foto Sendiri', 'Change Own Photo')
                                      : AppLocale.tr('Pilih Foto Sendiri', 'Choose Own Photo')),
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
                          label: Text(
                            AppLocale.tr('Kamera', 'Camera'),
                            style: const TextStyle(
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

                    if (_isContributor) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.collections_rounded,
                                  size: 16,
                                  color: AppColors.forest,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    AppLocale.tr(
                                      'Daftar Unggahan Kontributor (Input Per Foto)',
                                      'Contributor Uploads (Per-Photo Input)',
                                    ),
                                    style: AppTypography.bodySmall.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                                Text(
                                  AppLocale.tr(
                                    '${_contributorPhotos.length} Foto',
                                    '${_contributorPhotos.length} Photos',
                                  ),
                                  style: AppTypography.withTabularFigures(
                                    AppTypography.caption.copyWith(
                                      color: AppColors.forest,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (_contributorPhotos.isEmpty)
                              Text(
                                AppLocale.tr(
                                  'Belum ada foto kontribusi untuk "$_selectedDestination". Ketuk "+ Tambah Foto Kontribusi" atau "Kamera" untuk mengunggah satu per satu per foto.',
                                  'No contribution photos for "$_selectedDestination" yet. Tap "+ Add Contribution Photo" or "Camera" to upload one by one.',
                                ),
                                style: AppTypography.caption.copyWith(
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0,
                                ),
                              )
                            else
                              ...List.generate(_contributorPhotos.length, (i) {
                                final item = _contributorPhotos[i];
                                final isActive =
                                    i == _activeContributorPhotoIndex;
                                return Container(
                                  margin: const EdgeInsets.only(top: 8),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? AppColors.sage.withValues(alpha: 0.45)
                                        : AppColors.cream,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isActive
                                          ? AppColors.forest
                                          : AppColors.warmBorder,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          GestureDetector(
                                            onTap: () => setState(() {
                                              _activeContributorPhotoIndex = i;
                                              _customPhotoBytes = item.bytes;
                                              _customPhotoName = item.fileName;
                                            }),
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: Image.memory(
                                                item.bytes,
                                                width: 48,
                                                height: 48,
                                                fit: BoxFit.cover,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  AppLocale.tr(
                                                    'Foto #${i + 1} • ${item.destinationName}',
                                                    'Photo #${i + 1} • ${item.destinationName}',
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: AppTypography.bodySmall
                                                      .copyWith(
                                                    fontWeight: FontWeight.w800,
                                                    color: AppColors.ink,
                                                  ),
                                                ),
                                                Text(
                                                  item.fileName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: AppTypography.caption
                                                      .copyWith(
                                                    fontWeight: FontWeight.w500,
                                                    letterSpacing: 0,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Hapus foto ini',
                                            onPressed: () {
                                              setState(() {
                                                item.dispose();
                                                _contributorPhotos.removeAt(i);
                                                if (_contributorPhotos
                                                    .isEmpty) {
                                                  _customPhotoBytes = null;
                                                  _customPhotoName = null;
                                                  _activeContributorPhotoIndex =
                                                      0;
                                                } else {
                                                  _activeContributorPhotoIndex =
                                                      _activeContributorPhotoIndex
                                                          .clamp(
                                                            0,
                                                            _contributorPhotos
                                                                    .length -
                                                                1,
                                                          );
                                                  final cur = _contributorPhotos[
                                                      _activeContributorPhotoIndex];
                                                  _customPhotoBytes = cur.bytes;
                                                  _customPhotoName =
                                                      cur.fileName;
                                                }
                                              });
                                            },
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 18,
                                              color: AppColors.terracotta,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      TextField(
                                        controller: item.captionController,
                                        style: AppTypography.bodySmall.copyWith(
                                          color: AppColors.ink,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: AppLocale.tr(
                                            'Keterangan khusus foto #${i + 1} (opsional)...',
                                            'Caption for photo #${i + 1} (optional)...',
                                          ),
                                          hintStyle: AppTypography.caption
                                              .copyWith(
                                            fontWeight: FontWeight.w500,
                                            letterSpacing: 0,
                                          ),
                                          filled: true,
                                          fillColor: Colors.white,
                                          isDense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            borderSide: const BorderSide(
                                              color: AppColors.warmBorder,
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            borderSide: const BorderSide(
                                              color: AppColors.warmBorder,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    ],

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
                              AppLocale.tr(
                                'Foto sendiri: $_customPhotoName',
                                'Own photo: $_customPhotoName',
                              ),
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
                    Text(
                      AppLocale.tr(
                        'Atau pilih foto lanskap Sumatera Barat:',
                        'Or choose a West Sumatra landscape photo:',
                      ),
                      style: const TextStyle(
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
                                    fit: BoxFit.cover, cacheWidth: 800),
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
                                        fontSize: 11,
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
                            label: Text(
                              AppLocale.tr('Simpan Foto', 'Save Photo'),
                              style: const TextStyle(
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
                                  ? AppLocale.tr('Menyiapkan...', 'Preparing...')
                                  : AppLocale.tr('Bagikan Pencapaian', 'Share Achievement'),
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
                fontWeight: FontWeight.w800,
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
                fontSize: 11,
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
