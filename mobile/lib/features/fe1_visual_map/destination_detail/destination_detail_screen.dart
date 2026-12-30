import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/auth_guard_dialog.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
import '../../../core/widgets/wisgo_facility_icon.dart';
import '../../auth/services/auth_session.dart';
import '../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../reports/presentation/widgets/destination_closure_report_sheet.dart';
import '../../reports/services/destination_closure_report_service.dart';
import '../../saved/presentation/widgets/add_review_modal.dart';
import '../../saved/presentation/widgets/review_photo_helper.dart';
import '../../saved/services/destination_review_store.dart';
import '../hazard_alert_sos/hazard_sos_screen.dart';
import '../models/destination_model.dart';
import '../offline_pocket/services/offline_map_tile_service.dart';
import '../offline_pocket/widgets/save_offline_map_sheet.dart';
import '../virtual_tour_360/virtual_tour_360_screen.dart';
import 'widgets/destination_share_poster_sheet.dart';

/// Halaman Panduan & Detail Lengkap Destinasi (FE-1)
/// Tampilan clean, terstruktur dalam 2 tab (Panduan & Ulasan)
/// agar informatif, visual, dan tidak monoton.
class DestinationDetailScreen extends StatefulWidget {
  final DestinationModel destination;
  final Widget? fe2FairPriceSlot;
  final SavedDestinationModel? fullData;
  final bool initialBookmarked;
  final VoidCallback? onToggleBookmark;
  final VoidCallback? onOpenBarometer;
  final int initialSection;

  const DestinationDetailScreen({
    super.key,
    required this.destination,
    this.fe2FairPriceSlot,
    this.fullData,
    this.initialBookmarked = false,
    this.onToggleBookmark,
    this.onOpenBarometer,
    this.initialSection = 0,
  });

  @override
  State<DestinationDetailScreen> createState() =>
      _DestinationDetailScreenState();
}

class _VehicleTravelEstimate {
  final String mode;
  final String durationLabel;
  final String note;
  final IconData icon;
  final Color accent;
  final bool isFinalLeg;

  const _VehicleTravelEstimate({
    required this.mode,
    required this.durationLabel,
    required this.note,
    required this.icon,
    required this.accent,
    this.isFinalLeg = false,
  });
}

class _DestinationDetailScreenState extends State<DestinationDetailScreen> {
  bool _isSavedOffline = false;
  late bool _isBookmarked;
  int _selectedSection = 0; // 0: Panduan, 1: Ulasan
  bool _isDescriptionExpanded = false;
  late SavedDestinationModel _matchedPlace;
  late List<UserReview> _reviews;
  List<UserReview> _remoteReviews = <UserReview>[];
  double _summaryAvgRating = 0.0;
  int _summaryTotalReviews = 0;
  int _summaryVerifiedCount = 0;
  bool _isLoadingReviews = false;
  bool _hasLoadedLiveReviews = false;
  final Set<String> _helpfulInFlight = <String>{};
  int _extraReviewsCount = 0;
  DestinationModel? _liveDestination;

  DestinationModel get _activeDestination =>
      _liveDestination ?? widget.destination;

  int get _effectiveTotalReviews {
    if (_hasLoadedLiveReviews) {
      if (_summaryTotalReviews > 0) return _summaryTotalReviews;
      return _reviews.length;
    }
    if (_summaryTotalReviews > 0) return _summaryTotalReviews;
    if (_reviews.isNotEmpty) return _reviews.length;
    return _matchedPlace.reviewsCount + _extraReviewsCount;
  }

  double get _effectiveAvgRating {
    if (_effectiveTotalReviews <= 0) return 0.0;
    if (_summaryAvgRating > 0) return _summaryAvgRating;
    if (_reviews.isNotEmpty) {
      final sum = _reviews.fold<double>(0.0, (acc, r) => acc + r.rating);
      return sum / _reviews.length;
    }
    if (_hasLoadedLiveReviews) return 0.0;
    if (_matchedPlace.rating > 0) return _matchedPlace.rating;
    return 0.0;
  }

  @override
  void initState() {
    super.initState();
    DestinationClosureReportService.instance.closedDestinations
        .addListener(_onClosureChanged);
    _selectedSection = widget.initialSection >= 1 ? 1 : 0;
    _isBookmarked = widget.initialBookmarked;
    _matchedPlace = widget.fullData ??
        kAllSumbarDestinations.firstWhere(
          (d) => d.id == widget.destination.id,
          orElse: () => kAllSumbarDestinations.firstWhere(
            (d) =>
                d.title.toLowerCase().trim() ==
                widget.destination.name.toLowerCase().trim(),
            orElse: () => _buildFallbackPlaceFromDestination(widget.destination),
          ),
        );
    _extraReviewsCount =
        DestinationReviewStore.instance.extraCountFor(_matchedPlace.id);
    _isSavedOffline = OfflineMapTileService.instance.isAreaDownloaded(
      widget.destination.id,
      areaName: widget.destination.name,
      center: LatLng(
        widget.destination.latitude,
        widget.destination.longitude,
      ),
    );
    OfflineMapTileService.instance.addListener(_onOfflineMapChanged);
    _rebuildCombinedReviews();
    _loadLiveDestinationDetailFromBackend();
    _loadLiveReviewsFromBackend();
  }

  Future<void> _loadLiveDestinationDetailFromBackend() async {
    final candidateId = (_matchedPlace.backendId != null &&
            _matchedPlace.backendId!.trim().isNotEmpty)
        ? _matchedPlace.backendId!.trim()
        : widget.destination.id.trim();
    if (candidateId.isEmpty) return;

    try {
      final res = await ApiService.getDestinationDetail(candidateId);
      if (!mounted || !res.isSuccess || res.data is! Map<String, dynamic>) {
        return;
      }
      final raw = res.data as Map<String, dynamic>;
      final detailJson = raw['data'] is Map<String, dynamic>
          ? raw['data'] as Map<String, dynamic>
          : raw;
      if (detailJson.isEmpty) return;

      final liveDest = DestinationModel.fromJson(detailJson);
      final livePlace = SavedDestinationModel.fromBackendJson(
        detailJson,
        baroIndex: _matchedPlace.baroIndex,
      );
      if (!mounted) return;
      setState(() {
        _liveDestination = liveDest;
        _matchedPlace = livePlace;
      });
    } catch (_) {
      // Tetap gunakan data lokal/initial bila server tidak terjangkau
    }
  }

  void _rebuildCombinedReviews() {
    final seenIds = <String>{};
    final combined = <UserReview>[];
    for (final r in _remoteReviews) {
      if (r.id.isEmpty || seenIds.add(r.id)) combined.add(r);
    }
    for (final r
        in DestinationReviewStore.instance.reviewsForDestination(_matchedPlace)) {
      if (r.id.isEmpty || seenIds.add(r.id)) combined.add(r);
    }
    _reviews = combined;
  }

  Future<void> _loadLiveReviewsFromBackend() async {
    if (!mounted) return;
    setState(() => _isLoadingReviews = true);
    final targetDestId = (_matchedPlace.backendId != null &&
            _matchedPlace.backendId!.trim().isNotEmpty)
        ? _matchedPlace.backendId!.trim()
        : _matchedPlace.id;
    final res = await ApiService.getDestinationReviews(targetDestId);
    if (!mounted) return;
    if (res.isSuccess && res.data is Map<String, dynamic>) {
      final data = res.data as Map<String, dynamic>;
      final rawReviews = data['reviews'];
      final remote = rawReviews is List
          ? [
              for (final item in rawReviews)
                if (item is Map<String, dynamic>)
                  UserReview.fromBackendJson(item),
            ]
          : <UserReview>[];
      final summary = data['summary'] is Map<String, dynamic>
          ? data['summary'] as Map<String, dynamic>
          : const <String, dynamic>{};
      setState(() {
        _remoteReviews = remote;
        _summaryAvgRating = (summary['avg_rating'] as num?)?.toDouble() ??
            (data['avg_rating'] as num?)?.toDouble() ??
            0.0;
        _summaryTotalReviews = (summary['total_reviews'] as num?)?.toInt() ??
            (data['total_reviews'] as num?)?.toInt() ??
            remote.length;
        _summaryVerifiedCount = (summary['verified_count'] as num?)?.toInt() ??
            (data['verified_reviews_count'] as num?)?.toInt() ??
            0;
        _hasLoadedLiveReviews = true;
        _isLoadingReviews = false;
        _rebuildCombinedReviews();
      });
    } else {
      setState(() {
        _isLoadingReviews = false;
        _rebuildCombinedReviews();
      });
    }
  }

  @override
  void dispose() {
    OfflineMapTileService.instance.removeListener(_onOfflineMapChanged);
    DestinationClosureReportService.instance.closedDestinations
        .removeListener(_onClosureChanged);
    super.dispose();
  }

  void _onOfflineMapChanged() {
    if (!mounted) return;
    final nowSaved = OfflineMapTileService.instance.isAreaDownloaded(
      widget.destination.id,
      areaName: widget.destination.name,
      center: LatLng(
        widget.destination.latitude,
        widget.destination.longitude,
      ),
    );
    if (nowSaved != _isSavedOffline) {
      setState(() => _isSavedOffline = nowSaved);
    }
  }

  void _onClosureChanged() {
    if (mounted) setState(() {});
  }

  void _openSharePosterSheet() {
    showDestinationSharePosterSheet(
      context,
      destination: _activeDestination,
      provinceName: _matchedPlace.province,
      rating: _effectiveAvgRating,
      proposerName: _matchedPlace.resolvedProposerName,
      facilities: _matchedPlace.facilities,
    );
  }

  void _openHazardSosScreen() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const HazardSosScreen()),
    );
  }

  IconData _getFacilityIcon(String facility) {
    final f = facility.toLowerCase();
    if (f.contains('parkir')) return Icons.local_parking_rounded;
    if (f.contains('toilet') || f.contains('bilas')) return Icons.wc_rounded;
    if (f.contains('musholla') || f.contains('musala') || f.contains('masjid')) {
      return Icons.mosque_rounded;
    }
    if (f.contains('warung') || f.contains('kuliner') || f.contains('umkm') || f.contains('kopi')) {
      return Icons.restaurant_rounded;
    }
    if (f.contains('tiket') || f.contains('loket') || f.contains('registrasi')) {
      return Icons.confirmation_number_rounded;
    }
    if (f.contains('air panas')) return Icons.hot_tub_rounded;
    if (f.contains('kapal') || f.contains('dermaga')) return Icons.directions_boat_rounded;
    return Icons.check_circle_outline_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final dest = _activeDestination;
    final medan = dest.medanIndicator ??
        const MedanIndicatorModel(
          vehicleAccess: '-',
          trekkingLevel: '-',
          cellularSignal: '-',
          facilities: '-',
          guideNeed: '-',
        );

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: CustomScrollView(
        slivers: [
          // 1. IMMERSIVE HERO HEADER (Foto Jernih Tanpa Overlay Hijau Pekat)
          SliverAppBar(
            expandedHeight: 256,
            pinned: true,
            stretch: true,
            backgroundColor: AppColors.forest,
            surfaceTintColor: Colors.transparent,
            leadingWidth: 56,
            leading: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Center(
                child: _buildHeroCircleAction(
                  icon: Icons.arrow_back_ios_new_rounded,
                  tooltip: AppLocale.tr('Kembali', 'Back'),
                  onTap: () => Navigator.pop(context),
                ),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: _buildHeroCircleAction(
                    icon: Icons.share_rounded,
                    tooltip: AppLocale.tr('Bagikan Poster Foto', 'Share Photo Poster'),
                    onTap: _openSharePosterSheet,
                  ),
                ),
              ),
              if (widget.onToggleBookmark != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Center(
                    child: _buildHeroCircleAction(
                      icon: _isBookmarked
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      tooltip: _isBookmarked
                          ? AppLocale.tr('Tersimpan', 'Saved')
                          : AppLocale.tr('Simpan', 'Save'),
                      isActive: _isBookmarked,
                      onTap: () {
                        _runWithAuthGuard(
                          title: AppLocale.tr(
                            'Masuk untuk Simpan Destinasi',
                            'Sign In to Save Destination',
                          ),
                          description: AppLocale.tr(
                            'Masuk ke akun WISGO agar destinasi favorit Anda tersimpan aman dan tersinkron di akun Anda.',
                            'Sign in to your WISGO account so your favorite destinations are saved and synced.',
                          ),
                          onAllowed: () {
                            setState(() => _isBookmarked = !_isBookmarked);
                            widget.onToggleBookmark?.call();
                          },
                        );
                      },
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: _buildHeroCircleAction(
                    icon: _isSavedOffline
                        ? Icons.download_done_rounded
                        : Icons.download_for_offline_outlined,
                    tooltip: _isSavedOffline
                        ? AppLocale.tr('Tersimpan Offline', 'Saved Offline')
                        : AppLocale.tr('Simpan Offline', 'Save Offline'),
                    isActive: _isSavedOffline,
                    onTap: () {
                      showSaveOfflineMapSheet(
                        context,
                        destination: dest,
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: _buildHeroSosAction(
                    onTap: _openHazardSosScreen,
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: _buildHeroPhoto(dest),
            ),
          ),

          // 2. BODY CONTENT
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Banner Peringatan Jika Destinasi Ditutup Permanen (Galodo/Banjir/Adat)
                  Builder(
                    builder: (context) {
                      final closure = DestinationClosureReportService.instance
                          .getClosureStatus(_matchedPlace.id);
                      if (closure != null) {
                        return _buildClosureNoticeBanner(closure);
                      }
                      return const SizedBox.shrink();
                    },
                  ),

                  // Segmented Switcher: Panduan | Ulasan
                  _buildSectionSwitcher(),
                  const SizedBox(height: 18),

                  // Dynamic Tab Body
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: _selectedSection == 0
                        ? _buildPanduanSection(dest, medan)
                        : _buildUlasanSection(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Tombol pil SOS berwarna merah tegas di AppBar Detail Destinasi
  /// (seragam tingginya 38px dengan tombol bulat di sebelahnya).
  Widget _buildHeroSosAction({required VoidCallback onTap}) {
    return Tooltip(
      message: AppLocale.tr(
        'Darurat SOS & Laporan Bencana',
        'Emergency SOS & Disaster Report',
      ),
      child: Material(
        color: const Color(0xFFDC2626).withValues(alpha: 0.92),
        shape: StadiumBorder(
          side: BorderSide(
            color: Colors.white.withValues(alpha: 0.32),
            width: 1.0,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: const SizedBox(
            height: 38,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.health_and_safety_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'SOS',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroCircleAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        // Tetap memakai lingkaran gelap transparan yang konsisten agar tidak
        // menyatu/hilang saat SliverAppBar menyusut ke warna hijau forest.
        color: AppColors.ink.withValues(alpha: isActive ? 0.50 : 0.42),
        shape: CircleBorder(
          side: BorderSide(
            color: isActive
                ? AppColors.goldSoft.withValues(alpha: 0.65)
                : Colors.white.withValues(alpha: 0.14),
            width: isActive ? 1.2 : 0.8,
          ),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(
              icon,
              size: 18,
              color: isActive ? AppColors.goldSoft : Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroPhoto(DestinationModel dest) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(color: AppColors.forest),
        if (isReviewPhotoDataUri(dest.coverImage))
          ReviewPhotoImage(
            photoUrl: dest.coverImage,
            fit: BoxFit.cover,
            errorBuilder: (_) => const ColoredBox(color: AppColors.forest),
          )
        else
          WisgoDestinationImage(
            source: dest.coverImage,
            destinationId: dest.id,
            destinationTitle: dest.name,
            fit: BoxFit.cover,
            cacheWidth: 1080,
            fallback: const ColoredBox(color: AppColors.forest),
          ),
        // Scrim natural hanya di tepi atas & bawah agar foto asli tetap jernih
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x55000000),
                Color(0x08000000),
                Color(0xB80F1E14),
              ],
              stops: [0.0, 0.42, 1.0],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Baris atas hero: Kredit Foto Pengusul (kiri) + Tombol Panorama 360° (kanan)
              Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.24),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.camera_alt_rounded,
                            color: AppColors.goldSoft,
                            size: 11,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              AppLocale.tr(
                                'Foto: ${_matchedPlace.resolvedProposerName}',
                                'Photo: ${_matchedPlace.resolvedProposerName}',
                              ),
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
                  const SizedBox(width: 8),
                  Tooltip(
                    message: AppLocale.tr(
                      'Lihat Panorama 360°',
                      'View 360° Panorama',
                    ),
                    child: Material(
                      color: AppColors.forest.withValues(alpha: 0.92),
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: AppColors.goldSoft.withValues(alpha: 0.72),
                          width: 1.0,
                        ),
                      ),
                      child: InkWell(
                        key: const Key('btn_detail_open_360'),
                        customBorder: const StadiumBorder(),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => VirtualTour360Screen(
                                destination: dest,
                              ),
                            ),
                          );
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.threesixty_rounded,
                                color: AppColors.goldSoft,
                                size: 15,
                              ),
                              SizedBox(width: 4),
                              Text(
                                '360°',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Nama Destinasi di dalam foto hero
              Text(
                dest.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              // Baris bawah: Lokasi (kiri) & Rating (kanan)
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    color: Colors.white70,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      dest.cityRegency,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_effectiveAvgRating > 0 &&
                            _effectiveTotalReviews > 0) ...[
                          const Icon(
                            Icons.star_rounded,
                            color: Colors.amber,
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _effectiveAvgRating.toStringAsFixed(1),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ] else
                          Text(
                            AppLocale.tr('Belum ada ulasan', 'No reviews yet'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionSwitcher() {
    final labels = [
      AppLocale.tr('Panduan', 'Guide'),
      AppLocale.tr('Ulasan (${_reviews.length})', 'Reviews (${_reviews.length})'),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.creamSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warmBorder),
      ),
      child: Row(
        children: List.generate(labels.length, (i) {
          final active = _selectedSection == i;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedSection = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                decoration: BoxDecoration(
                  color: active ? AppColors.forest : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: active ? AppColors.cream : AppColors.muted,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ===========================================================================
  // TAB 1: PANDUAN & KESIAPAN MEDAN
  // ===========================================================================
  Widget _buildPanduanSection(
    DestinationModel dest,
    MedanIndicatorModel medan,
  ) {
    return Column(
      key: const ValueKey('tab-panduan'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Kartu Atribusi Pengusul & Hak Cipta Foto + Tombol Share Story Foto
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(13),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.sageBorder),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.camera_enhance_rounded,
                  size: 18,
                  color: AppColors.forest,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Diusulkan & Foto oleh ${_matchedPlace.resolvedProposerName}',
                        'Submitted & Photo by ${_matchedPlace.resolvedProposerName}',
                      ),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocale.tr(
                        '© Hak Cipta Foto Terlindungi • Lokasi ${_matchedPlace.province}',
                        '© Photo Copyright Protected • ${_matchedPlace.province}',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.forest,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Kartu Tentang Destinasi (Terstruktur & Informatif)
        _buildAboutDestinationCard(dest),
        const SizedBox(height: 18),

        // Ringkasan Perjalanan (Jarak Tempuh + Akses Kendaraan & Estimasi Waktu per Moda)
        Text(
          AppLocale.tr('Ringkasan Perjalanan', 'Trip Summary'),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          AppLocale.tr(
            'Jarak tempuh, akses kendaraan, dan estimasi waktu per moda',
            'Distance, vehicle access, and est. travel time by mode',
          ),
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 10),
        _buildTravelSummaryCard(dest, medan),
        const SizedBox(height: 18),

        // 3 Indikator Kesiapan Medan Lapangan (Simetris 3 Kolom, tanpa duplikasi Akses Kendaraan)
        Text(
          AppLocale.tr('Kesiapan Medan Lapangan', 'Field & Terrain Readiness'),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 10),
        _buildThreeMedanRow(medan),
        const SizedBox(height: 18),

        // Fasilitas Kawasan (Dipindahkan ke Tab Panduan)
        _buildFacilitiesSectionCard(),
        const SizedBox(height: 18),

        // Tips Menjaga Tempat Ini
        _buildTipsCard(dest.tips),
        const SizedBox(height: 18),

        // Suara Wisatawan • Lapor Kendala Lapangan (Dipindahkan ke Tab Panduan)
        _buildNegativeReportCard(),
        const SizedBox(height: 14),

        // Lapor Lokasi Tutup / Bencana Alam (Galodo/Banjir)
        _buildReportClosureCard(),
      ],
    );
  }

  SavedDestinationModel _buildFallbackPlaceFromDestination(
    DestinationModel dest,
  ) {
    final parsedKm =
        double.tryParse(dest.distanceKm.replaceAll(RegExp(r'[^0-9.]'), '')) ??
            0.0;
    final regionName = dest.cityRegency.trim().isNotEmpty
        ? dest.cityRegency.trim()
        : dest.province;
    return SavedDestinationModel(
      id: dest.id,
      baroIndex: 0,
      region: regionName,
      subRegion: regionName,
      natureType: dest.category.trim().isNotEmpty
          ? dest.category.trim()
          : 'Wisata Alam',
      categoryTag: dest.category.trim().isNotEmpty
          ? dest.category.trim()
          : 'Wisata Alam',
      title: dest.name,
      distance: dest.distanceKm.trim().isNotEmpty ? dest.distanceKm : '0 km',
      distanceKm: parsedKm,
      duration: dest.travelTime.trim().isNotEmpty ? dest.travelTime : '-',
      terrainNote: '',
      imageUrl: dest.coverImage,
      perdaRef: '',
      rating: 0.0,
      reviewsCount: 0,
      facilities: const [],
      reviews: const [],
      denahPoints: const [],
      verticalFees: const [],
      calcRates: const CalcRates(tiket: 0, motor: 0, mobil: 0),
      tariffs: const [],
      latitude: dest.latitude,
      longitude: dest.longitude,
      province: dest.province,
    );
  }

  Widget _buildAboutDestinationCard(DestinationModel dest) {
    final categoryLabel = dest.category.trim().isNotEmpty
        ? dest.category.trim()
        : _matchedPlace.natureType;
    final locationLabel = dest.cityRegency.trim().isNotEmpty
        ? (dest.cityRegency.toLowerCase().contains(_matchedPlace.province.toLowerCase())
            ? dest.cityRegency.trim()
            : '${dest.cityRegency.trim()}, ${_matchedPlace.province}')
        : (_matchedPlace.subRegion.trim().isNotEmpty
            ? '${_matchedPlace.subRegion}, ${_matchedPlace.province}'
            : _matchedPlace.province);
    final rawDesc = dest.description.trim();
    final isLongDescription = rawDesc.length > 175;
    final hasValidCoords = dest.latitude != 0.0 || dest.longitude != 0.0;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card Bersih + Badge Kategori
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 14, 15, 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.auto_stories_rounded,
                    size: 18,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocale.tr('Tentang Destinasi', 'About Destination'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        AppLocale.tr(
                          'Gambaran lokasi & panduan kunjungan',
                          'Location overview & visitor guide',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (categoryLabel.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sage,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: Text(
                      categoryLabel.toLowerCase() == 'wisata alam'
                          ? AppLocale.tr(categoryLabel, 'Nature')
                          : AppLocale.translateCategory(categoryLabel),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Divider(
            height: 1,
            color: AppColors.warmBorder.withValues(alpha: 0.8),
          ),

          // Deskripsi + Info Kunci Terstruktur
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 13, 15, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rawDesc.isNotEmpty
                      ? rawDesc
                      : AppLocale.tr(
                          'Belum ada deskripsi dari pengusul.',
                          'No description provided yet.',
                        ),
                  maxLines: _isDescriptionExpanded ? null : 4,
                  overflow: _isDescriptionExpanded
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    color: rawDesc.isNotEmpty ? AppColors.ink : AppColors.muted,
                    fontStyle:
                        rawDesc.isNotEmpty ? FontStyle.normal : FontStyle.italic,
                  ),
                ),
                if (isLongDescription) ...[
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: () => setState(
                      () => _isDescriptionExpanded = !_isDescriptionExpanded,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _isDescriptionExpanded
                              ? AppLocale.tr('Ringkas deskripsi', 'Show less')
                              : AppLocale.tr('Baca selengkapnya', 'Read more'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          _isDescriptionExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: AppColors.forest,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 13),

                // Kotak Info Kunci Terstruktur (Data Real Destinasi: Lokasi, Koordinat, Catatan Rute)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.creamSubtle.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.warmBorder.withValues(alpha: 0.9),
                    ),
                  ),
                  child: Column(
                    children: [
                      _buildAboutInfoRow(
                        icon: Icons.location_on_outlined,
                        label: AppLocale.tr(
                          'Lokasi Administratif',
                          'Administrative Location',
                        ),
                        value: locationLabel,
                      ),
                      if (hasValidCoords) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Divider(
                            height: 1,
                            color: AppColors.warmBorder.withValues(alpha: 0.85),
                          ),
                        ),
                        _buildAboutInfoRow(
                          icon: Icons.my_location_rounded,
                          label: AppLocale.tr(
                            'Titik Koordinat GPS',
                            'GPS Coordinates',
                          ),
                          value:
                              '${dest.latitude.toStringAsFixed(5)}, ${dest.longitude.toStringAsFixed(5)}',
                        ),
                      ],
                      if (_matchedPlace.terrainNote.trim().isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Divider(
                            height: 1,
                            color: AppColors.warmBorder.withValues(alpha: 0.85),
                          ),
                        ),
                        _buildAboutInfoRow(
                          icon: Icons.alt_route_rounded,
                          label: AppLocale.tr(
                            'Catatan Rute Lapangan',
                            'Field Route Notes',
                          ),
                          value: _matchedPlace.terrainNote,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Icon(icon, size: 15, color: AppColors.forest),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 1.5),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  double _parseDistanceKm(DestinationModel dest) {
    final match = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(dest.distanceKm);
    if (match != null) {
      final parsed = double.tryParse(match.group(1)!.replaceAll(',', '.'));
      if (parsed != null && parsed > 0) return parsed;
    }
    return _matchedPlace.distanceKm > 0 ? _matchedPlace.distanceKm : 0.0;
  }

  String _formatEstimatedMinutes(int totalMinutes) {
    final clamped = totalMinutes.clamp(5, 720);
    final hours = clamped ~/ 60;
    final mins = clamped % 60;
    if (hours == 0) return AppLocale.tr('± $mins mnt', '± $mins min');
    if (mins == 0) return AppLocale.tr('± $hours jam', '± $hours hr');
    return AppLocale.tr('± ${hours}j ${mins}m', '± ${hours}h ${mins}m');
  }

  List<_VehicleTravelEstimate> _resolveVehicleEstimates(
    DestinationModel dest,
    MedanIndicatorModel medan,
  ) {
    final distKm = _parseDistanceKm(dest);
    final raw = medan.vehicleAccess.trim().toLowerCase();
    if (raw.isEmpty || raw == '-') return const [];

    final allowMotor = raw.contains('motor');
    final allowMobil = raw.contains('mobil');
    final allowMinibus = raw.contains('minibus') || raw.contains('hiace');
    final allowBus = raw.contains('bus');
    final allowWalk = raw.contains('jalan kaki') || raw.contains('trekking');
    final allowBoat =
        raw.contains('perahu') || raw.contains('boat') || raw.contains('kapal');

    final list = <_VehicleTravelEstimate>[];

    if (allowMotor) {
      final duration = distKm > 0
          ? _formatEstimatedMinutes((distKm / 46.0 * 60).round().clamp(10, 600))
          : '-';
      list.add(
        _VehicleTravelEstimate(
          mode: AppLocale.tr('Motor', 'Motorcycle'),
          durationLabel: duration,
          note: AppLocale.tr('Akses roda dua', 'Motorcycle access'),
          icon: Icons.two_wheeler_rounded,
          accent: AppColors.forest,
        ),
      );
    }

    if (allowMobil) {
      final duration = distKm > 0
          ? _formatEstimatedMinutes((distKm / 40.0 * 60).round().clamp(12, 660))
          : '-';
      list.add(
        _VehicleTravelEstimate(
          mode: AppLocale.tr('Mobil Pribadi', 'Private Car'),
          durationLabel: duration,
          note: AppLocale.tr('Akses mobil pribadi', 'Private car access'),
          icon: Icons.directions_car_rounded,
          accent: AppColors.info,
        ),
      );
    }

    if (allowMinibus) {
      final duration = distKm > 0
          ? _formatEstimatedMinutes((distKm / 36.0 * 60).round().clamp(15, 700))
          : '-';
      list.add(
        _VehicleTravelEstimate(
          mode: AppLocale.tr('Minibus / HiAce', 'Minibus / Van'),
          durationLabel: duration,
          note: AppLocale.tr('Akses minibus / rombongan', 'Minibus / group access'),
          icon: Icons.airport_shuttle_rounded,
          accent: AppColors.brush,
        ),
      );
    }

    if (allowBus) {
      final duration = distKm > 0
          ? _formatEstimatedMinutes((distKm / 32.0 * 60).round().clamp(18, 720))
          : '-';
      list.add(
        _VehicleTravelEstimate(
          mode: AppLocale.tr('Bus Pariwisata', 'Tour Bus'),
          durationLabel: duration,
          note: AppLocale.tr('Akses bus pariwisata', 'Tour bus access'),
          icon: Icons.directions_bus_rounded,
          accent: AppColors.brush,
        ),
      );
    }

    if (allowBoat) {
      list.add(
        _VehicleTravelEstimate(
          mode: AppLocale.tr('Perahu / Boat', 'Boat / Ferry'),
          durationLabel: AppLocale.tr('Lanjutan', 'Continuing'),
          note: AppLocale.tr('Akses perahu / penyeberangan', 'Boat / crossing access'),
          icon: Icons.directions_boat_rounded,
          accent: AppColors.info,
          isFinalLeg: true,
        ),
      );
    }

    if (allowWalk) {
      final isDirectWalk = !allowMotor && !allowMobil && distKm > 0 && distKm <= 4.0;
      final walkLabel = isDirectWalk
          ? _formatEstimatedMinutes((distKm / 4.0 * 60).round())
          : AppLocale.tr('Lanjutan', 'Trail leg');
      list.add(
        _VehicleTravelEstimate(
          mode: AppLocale.tr('Jalan Kaki', 'On Foot'),
          durationLabel: walkLabel,
          note: AppLocale.tr('Akses jalan kaki / trekking', 'Walking / trekking access'),
          icon: Icons.directions_walk_rounded,
          accent: AppColors.terracotta,
          isFinalLeg: !isDirectWalk,
        ),
      );
    }

    // Jika pengusul mengisi teks kustom yang tidak cocok pola baku, tampilkan apa adanya
    if (list.isEmpty) {
      list.add(
        _VehicleTravelEstimate(
          mode: medan.vehicleAccess.trim(),
          durationLabel: '-',
          note: AppLocale.tr('Sesuai catatan pengusul', 'As provided by contributor'),
          icon: Icons.directions_car_filled_outlined,
          accent: AppColors.forest,
        ),
      );
    }

    return list;
  }

  Widget _buildTravelSummaryCard(
    DestinationModel dest,
    MedanIndicatorModel medan,
  ) {
    final modes = _resolveVehicleEstimates(dest, medan);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Strip: Jarak Tempuh + Jumlah Moda Akses
          Container(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            decoration: BoxDecoration(
              color: AppColors.sage.withValues(alpha: 0.55),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(19),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  alignment: Alignment.center,
                  child: Image.asset(
                    'assets/images/ikon-detail/det_jarak.png',
                    width: 24,
                    height: 24,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.route_outlined,
                      size: 20,
                      color: AppColors.forest,
                    ), cacheWidth: 800),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocale.tr('Jarak Tempuh', 'Distance'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        dest.distanceKm,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.directions_car_filled_outlined,
                        size: 13.5,
                        color: AppColors.forest,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        AppLocale.tr(
                          '${modes.length} Moda Akses',
                          '${modes.length} Access Modes',
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Daftar Akses Kendaraan & Estimasi Waktu
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: AppColors.forest,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        AppLocale.tr(
                          'Akses Kendaraan & Estimasi Waktu',
                          'Vehicle Access & Est. Travel Time',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (modes.isEmpty)
                  Text(
                    AppLocale.tr(
                      'Belum ada data akses kendaraan dari pengusul.',
                      'No vehicle access info provided yet.',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      fontStyle: FontStyle.italic,
                    ),
                  )
                else
                  ...List.generate(modes.length, (index) {
                  final item = modes[index];
                  final isLast = index == modes.length - 1;
                  return Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: item.accent.withValues(alpha: 0.11),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              item.icon,
                              size: 19,
                              color: item.accent,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.mode,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  item.note,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: item.isFinalLeg
                                  ? AppColors.coralTint
                                  : AppColors.creamSubtle,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: item.isFinalLeg
                                    ? AppColors.terracotta.withValues(
                                        alpha: 0.3,
                                      )
                                    : AppColors.warmBorder,
                              ),
                            ),
                            child: Text(
                              item.durationLabel,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: item.isFinalLeg
                                    ? AppColors.terracotta
                                    : AppColors.ink,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!isLast)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Divider(
                            height: 1,
                            color: AppColors.warmBorder.withValues(alpha: 0.75),
                          ),
                        ),
                    ],
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _translateGuideNeed(String raw) {
    final trimmed = raw.trim();
    if (!AppLocale.isEn || trimmed.isEmpty || trimmed == '-') return trimmed;
    final low = trimmed.toLowerCase();
    if (low.contains('tidak wajib') || low.contains('tidak perlu')) {
      return 'Not Required';
    }
    if (low.contains('wajib')) return 'Required';
    if (low.contains('disarankan') || low.contains('dianjurkan')) {
      return 'Recommended';
    }
    if (low.contains('opsional')) return 'Optional';
    return trimmed;
  }

  Widget _buildThreeMedanRow(MedanIndicatorModel medan) {
    final trimmedTrekking = medan.trekkingLevel.trim();
    final signalValue = medan.cellularSignal.trim().isNotEmpty
        ? medan.cellularSignal.trim()
        : '-';
    final guideValue =
        medan.guideNeed.trim().isNotEmpty ? medan.guideNeed.trim() : '-';
    final items = [
      if (trimmedTrekking.isNotEmpty && trimmedTrekking != '-')
        (
          asset: 'assets/images/ikon-fasilitas/fac_trekking.png',
          icon: Icons.nordic_walking_outlined,
          title: AppLocale.tr('Level Jalur', 'Trail Level'),
          value: AppLocale.translateDifficulty(trimmedTrekking),
          color: trimmedTrekking.contains('Ekstrem')
              ? AppColors.terracotta
              : AppColors.forest,
        ),
      (
        asset: 'assets/images/ikon-detail/det_sinyal.png',
        icon: Icons.cell_tower_rounded,
        title: AppLocale.tr('Sinyal Seluler', 'Cell Signal'),
        value: signalValue == '-'
            ? '-'
            : AppLocale.translateSignalStrength(signalValue),
        color: signalValue == '-'
            ? AppColors.muted
            : (signalValue.contains('Blank')
                ? AppColors.terracotta
                : AppColors.success),
      ),
      (
        asset: 'assets/images/ikon-fasilitas/fac_pemandu.png',
        icon: Icons.person_pin_circle_outlined,
        title: AppLocale.tr('Pemandu', 'Guide'),
        value: _translateGuideNeed(guideValue),
        color: guideValue == '-'
            ? AppColors.muted
            : (guideValue.contains('Wajib')
                ? AppColors.warningDark
                : AppColors.forest),
      ),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(items.length, (index) {
        final item = items[index];
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: index < items.length - 1 ? 8 : 0),
            child: Container(
              constraints: const BoxConstraints(minHeight: 112),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.bgCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: item.color.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Image.asset(
                      item.asset,
                      width: 21,
                      height: 21,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, __, ___) =>
                          Icon(item.icon, size: 17, color: item.color), cacheWidth: 800),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: item.color,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildTipsCard(List<LocalTipModel> tips) {
    final displayTips = tips.where((t) => t.content.trim().isNotEmpty).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.sage,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.eco_rounded, color: AppColors.forest, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppLocale.tr(
                    'Tips Menjaga Tempat Ini',
                    'Tips to Preserve This Place',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (displayTips.isEmpty)
            Text(
              AppLocale.tr(
                'Belum ada catatan tips khusus dari pengusul untuk destinasi ini.',
                'No special visitor tips have been added for this destination yet.',
              ),
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.muted,
                fontStyle: FontStyle.italic,
                height: 1.45,
              ),
            )
          else
            ...displayTips.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 12,
                      color: AppColors.forest,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t.content,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.ink,
                        fontWeight:
                            t.isImportant ? FontWeight.w600 : FontWeight.normal,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClosureNoticeBanner(DestinationClosureStatus closure) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFA39E), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.terracotta.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(
                  color: Color(0xFFCF1322),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.do_not_disturb_on_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppLocale.tr(
                    'DESTINASI RESMI DITUTUP PERMANEN',
                    'DESTINATION PERMANENTLY CLOSED',
                  ),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFCF1322),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            AppLocale.tr(
              'Penyebab: ${closure.reason}',
              'Reason: ${closure.reason}',
            ),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            closure.description,
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.4,
              color: Color(0xFF595959),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  AppLocale.tr(
                    'Diverifikasi: ${closure.verifiedBy}',
                    'Verified by: ${closure.verifiedBy}',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFCF1322),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TextButton(
                onPressed: () {
                  DestinationClosureReportService.instance
                      .reopenDestination(closure.destinationId);
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        AppLocale.tr(
                          'Status destinasi dinormalisasi kembali.',
                          'Destination status restored to normal.',
                        ),
                      ),
                      backgroundColor: AppColors.forest,
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  AppLocale.tr('Buka Kembali (Admin)', 'Reopen (Admin)'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.forest,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReportClosureCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.coralTint,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.terracotta.withValues(alpha: 0.32),
          width: 1.1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.terracotta,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.report_problem_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Lapor Lokasi Hilang / Tutup Permanen',
                        'Report Missing / Closed Location',
                      ),
                      style: AppTypography.title.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocale.tr(
                        'Tertimbun galodo, banjir, longsor, atau ditutup adat? Laporkan agar diverifikasi dan ditutup dari WISGO.',
                        'Affected by flash flood, landslide, or customary closure? Report it for verification and update on WISGO.',
                      ),
                      style: AppTypography.bodySmall.copyWith(
                        fontSize: 11.5,
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: _openClosureReportSheet,
              icon: const Icon(Icons.campaign_rounded, size: 18),
              label: Text(
                AppLocale.tr(
                  'Lapor Lokasi Tutup / Bencana',
                  'Report Closure / Disaster',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySmall.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.terracotta,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openClosureReportSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DestinationClosureReportSheet(
        destination: _matchedPlace,
        onReportProcessed: () {
          setState(() {});
        },
      ),
    );
  }

  // ===========================================================================
  // FASILITAS & LAPORAN LANGSUNG KE PUSAT DARURAT SOS
  // ===========================================================================

  String _cleanFacilityLabel(String raw) {
    return raw
        .replaceAll(RegExp(r'^[^\p{L}\p{N}]+', unicode: true), '')
        .trim();
  }

  /// Kartu Fasilitas Kawasan yang rapi, terstruktur, dan bebas chip berantakan
  Widget _buildFacilitiesSectionCard() {
    final facilities = _matchedPlace.facilities;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 14, 15, 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.widgets_outlined,
                    size: 18,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocale.tr(
                          'Fasilitas di Kawasan Wisata',
                          'On-Site Facilities',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        AppLocale.tr(
                          'Sarana pendukung yang tersedia di lokasi',
                          'Amenities available at this location',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  child: Text(
                    AppLocale.tr(
                      '${facilities.length} Tersedia',
                      '${facilities.length} Available',
                    ),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.forest,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: AppColors.warmBorder.withValues(alpha: 0.8),
          ),

          // Daftar Fasilitas Vertikal Rapi (1 baris per fasilitas, tidak patah/acak)
          if (facilities.isEmpty)
            Padding(
              padding: const EdgeInsets.all(15),
              child: Text(
                AppLocale.tr(
                  'Informasi fasilitas belum dilengkapi untuk lokasi ini.',
                  'Facility information has not been added for this location yet.',
                ),
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 10, 15, 12),
              child: Column(
                children: List.generate(facilities.length, (index) {
                  final rawFac = facilities[index];
                  final label = AppLocale.translateFacility(
                    _cleanFacilityLabel(rawFac),
                  );
                  final isLast = index == facilities.length - 1;
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.creamSubtle.withValues(
                                  alpha: 0.85,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppColors.warmBorder.withValues(
                                    alpha: 0.9,
                                  ),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: WisgoFacilityIcon(
                                facilityName: rawFac,
                                size: 20,
                                fallbackIcon: _getFacilityIcon(rawFac),
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Text(
                                label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppColors.success,
                            ),
                          ],
                        ),
                      ),
                      if (!isLast)
                        Divider(
                          height: 1,
                          color: AppColors.warmBorder.withValues(alpha: 0.65),
                        ),
                    ],
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }

  /// Kartu Suara Wisatawan • Lapor Kendala Lapangan (langsung mengarah ke halaman Darurat SOS)
  Widget _buildNegativeReportCard() {
    if (widget.fe2FairPriceSlot != null) {
      return widget.fe2FairPriceSlot!;
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFDC2626).withValues(alpha: 0.32),
          width: 1.1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.health_and_safety_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Suara Wisatawan • Lapor Kendala Lapangan',
                        'Traveler Voice • Report Field Issue',
                      ),
                      style: AppTypography.title.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocale.tr(
                        'Menemui kendala lapangan, pungli, cuaca ekstrem, atau kondisi darurat? Laporkan langsung melalui Pusat SOS.',
                        'Facing field issues, illegal fees, severe weather, or an emergency? Report directly via the SOS Center.',
                      ),
                      style: AppTypography.bodySmall.copyWith(
                        fontSize: 11.5,
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: _openHazardSosScreen,
              icon: const Icon(Icons.sos_rounded, size: 18),
              label: Text(
                AppLocale.tr(
                  'Buka Darurat SOS & Laporan',
                  'Open Emergency SOS & Reports',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodySmall.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // AUTH GUARD HELPER (Mode Tamu -> Arahkan ke Login WISGO)
  // ===========================================================================
  Future<void> _runWithAuthGuard({
    required String title,
    required String description,
    required VoidCallback onAllowed,
  }) async {
    if (!AuthSession.instance.isGuest) {
      onAllowed();
      return;
    }
    AuthGuard.check(
      context,
      featureName: title,
      actionTitle: title,
      actionDescription: description,
      onAuthenticated: onAllowed,
    );
  }

  // ===========================================================================
  // TAB 3: ULASAN WISATAWAN TERVERIFIKASI (+ TAMBAH ULASAN)
  // ===========================================================================
  void _openAddReviewSheet() {
    AuthGuard.check(
      context,
      featureName: AppLocale.tr('Tulis Ulasan Destinasi', 'Write Destination Review'),
      onAuthenticated: () {
        if (!mounted) return;
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => AddReviewModal(
            destination: _matchedPlace,
            onReviewSubmitted: (newReview) {
              DestinationReviewStore.instance
                  .addReview(_matchedPlace.id, newReview);
              setState(() {
                _remoteReviews.insert(0, newReview);
                _extraReviewsCount = DestinationReviewStore.instance
                    .extraCountFor(_matchedPlace.id);
                _summaryTotalReviews++;
                if (newReview.isGpsVerified) _summaryVerifiedCount++;
                _rebuildCombinedReviews();
              });
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: AppColors.forest,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  content: Row(
                    children: [
                      const Icon(Icons.verified_rounded, color: AppColors.goldSoft, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          newReview.isGpsVerified
                              ? AppLocale.tr(
                                  'Ulasan Terverifikasi Check-In GPS berhasil diterbitkan!',
                                  'GPS Check-In Verified review published!',
                                )
                              : AppLocale.tr(
                                  'Ulasan tersimpan! Check-In di Paspor Minang saat tiba di lokasi agar ulasan berikutnya bertanda Terverifikasi GPS.',
                                  'Review saved! Check in via Minang Passport on arrival to earn a GPS Verified badge next time.',
                                ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.cream,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _toggleHelpful(UserReview rev) async {
    if (rev.id.isNotEmpty) {
      if (_helpfulInFlight.contains(rev.id)) return;
      AuthGuard.check(
        context,
        featureName: AppLocale.tr('Tandai Ulasan Bermanfaat', 'Mark Review Helpful'),
        onAuthenticated: () async {
          setState(() => _helpfulInFlight.add(rev.id));
          final res = await ApiService.toggleReviewHelpful(reviewId: rev.id);
          if (!mounted) return;
          setState(() {
            _helpfulInFlight.remove(rev.id);
            if (res.isSuccess && res.data is Map<String, dynamic>) {
              final resData = res.data as Map<String, dynamic>;
              final idx = _remoteReviews.indexWhere((r) => r.id == rev.id);
              if (idx != -1) {
                final cur = _remoteReviews[idx];
                _remoteReviews[idx] = cur.copyWith(
                  helpfulCount:
                      (resData['helpful_count'] as num?)?.toInt() ?? cur.helpfulCount,
                  isHelpfulByMe:
                      (resData['is_helpful'] as bool?) ?? !cur.isHelpfulByMe,
                );
                _rebuildCombinedReviews();
              }
            }
          });
        },
      );
      return;
    }

    setState(() {
      final idx = _reviews.indexOf(rev);
      if (idx != -1) {
        final cur = _reviews[idx];
        final nextStatus = !cur.isHelpfulByMe;
        final nextCount = cur.helpfulCount + (nextStatus ? 1 : -1);
        _reviews[idx] = cur.copyWith(
          isHelpfulByMe: nextStatus,
          helpfulCount: nextCount < 0 ? 0 : nextCount,
        );
      }
    });
  }

  void _showFullPhotoPreview(String photoPath) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: ReviewPhotoImage(
                photoUrl: photoPath,
                fit: BoxFit.contain,
                errorBuilder: (_) => Container(
                  height: 240,
                  color: AppColors.creamSubtle,
                  alignment: Alignment.center,
                  child: const Icon(Icons.broken_image_rounded, size: 48, color: AppColors.muted),
                ),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: GestureDetector(
                key: const Key('btn_close_review_photo_preview'),
                onTap: () => Navigator.pop(ctx),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openCommentSheet(UserReview rev) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ReviewCommentSheet(review: rev),
    );
  }

  void _shareReview(UserReview rev) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppLocale.tr(
            'Membagikan ulasan dari ${rev.author}…',
            'Sharing review from ${rev.author}…',
          ),
        ),
        duration: const Duration(seconds: 2),
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildCustomerReviewCard(UserReview rev) {
    final starCount = rev.rating.round().clamp(1, 5);
    final photos = rev.displayPhotos;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header: Avatar + Nama & Verified + Star Rating & Nilai
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: AppColors.forest,
                backgroundImage: rev.avatarUrl != null && rev.avatarUrl!.isNotEmpty
                    ? (rev.avatarUrl!.startsWith('assets/')
                        ? AssetImage(rev.avatarUrl!) as ImageProvider
                        : NetworkImage(rev.avatarUrl!))
                    : null,
                child: rev.avatarUrl == null || rev.avatarUrl!.isEmpty
                    ? Text(
                        rev.author.trim().isNotEmpty
                            ? rev.author.trim().substring(0, 1).toUpperCase()
                            : 'U',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.cream,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rev.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          rev.isGpsVerified
                              ? Icons.verified_rounded
                              : Icons.check_circle_rounded,
                          size: 13,
                          color: const Color(0xFF2E7D32),
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            rev.isGpsVerified
                                ? AppLocale.tr(
                                    'Terverifikasi Check-In GPS',
                                    'GPS Check-In Verified',
                                  )
                                : rev.authorBadge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF2E7D32),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...List.generate(
                    5,
                    (i) => Icon(
                      i < starCount ? Icons.star_rounded : Icons.star_outline_rounded,
                      size: 16,
                      color: i < starCount ? const Color(0xFFF59E0B) : AppColors.warmBorder,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    rev.rating.toStringAsFixed(1),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. Judul Ulasan (Bold)
          Text(
            rev.displayTitle,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 4),

          // 3. Deskripsi Ulasan
          Text(
            '"${rev.comment}"',
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: Color(0xFF374151),
            ),
          ),

          if (rev.realLocation != null && rev.realLocation!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  size: 11.5,
                  color: AppColors.forest,
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    rev.realLocation!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.forest,
                    ),
                  ),
                ),
              ],
            ),
          ],

          // 4. Unggahan Foto Pengunjung (mendukung asset, network, dan Base64 data URI)
          if (photos.isNotEmpty) ...[
            const SizedBox(height: 11),
            SizedBox(
              height: 94,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, pIdx) {
                  final photoUrl = photos[pIdx];
                  return GestureDetector(
                    onTap: () => _showFullPhotoPreview(photoUrl),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 90,
                        height: 94,
                        decoration: BoxDecoration(
                          color: AppColors.creamSubtle,
                          border: Border.all(color: const Color(0xFFE5E7EB)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ReviewPhotoImage(
                          photoUrl: photoUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_) => const Center(
                            child: Icon(Icons.broken_image_rounded, color: AppColors.muted),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          const SizedBox(height: 13),
          Divider(height: 1, color: AppColors.warmBorder.withValues(alpha: 0.6)),
          const SizedBox(height: 9),

          // 5. Footer Aksi: Bermanfaat Â· Komentar Â· Bagikan
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _toggleHelpful(rev),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          rev.isHelpfulByMe
                              ? Icons.thumb_up_rounded
                              : Icons.thumb_up_alt_outlined,
                          size: 14,
                          color: rev.isHelpfulByMe ? AppColors.forest : AppColors.muted,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            AppLocale.tr(
                              'Bermanfaat (${rev.helpfulCount})',
                              'Helpful (${rev.helpfulCount})',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: rev.isHelpfulByMe ? AppColors.forest : const Color(0xFF4B5563),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Container(width: 1, height: 14, color: AppColors.warmBorder),
              Expanded(
                child: InkWell(
                  onTap: () => _openCommentSheet(rev),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 14,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Comment${rev.commentCount > 0 ? ' (${rev.commentCount})' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Container(width: 1, height: 14, color: AppColors.warmBorder),
              Expanded(
                child: InkWell(
                  onTap: () => _shareReview(rev),
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.share_outlined,
                          size: 14,
                          color: AppColors.muted,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Share',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF4B5563),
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

  Widget _buildUlasanSection() {
    return Column(
      key: const ValueKey('tab-ulasan'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Rating Summary Card + Tombol Tulis Ulasan
        Container(
          key: const Key('card_review_summary'),
          width: double.infinity,
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: (_effectiveAvgRating > 0 &&
                              _effectiveTotalReviews > 0)
                          ? AppColors.warningBg
                          : AppColors.creamSubtle,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        if (_effectiveAvgRating > 0 &&
                            _effectiveTotalReviews > 0) ...[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded,
                                  size: 18, color: Colors.amber),
                              const SizedBox(width: 3),
                              Text(
                                _effectiveAvgRating.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            AppLocale.tr(
                              '$_effectiveTotalReviews Ulasan',
                              '$_effectiveTotalReviews Reviews',
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ] else ...[
                          const Text(
                            '-',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.muted,
                            ),
                          ),
                          Text(
                            AppLocale.tr('Belum ada ulasan', 'No reviews yet'),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                AppLocale.tr(
                                  'Ulasan Terverifikasi GPS',
                                  'GPS Verified Reviews',
                                ),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            if (_isLoadingReviews)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _summaryVerifiedCount > 0
                              ? AppLocale.tr(
                                  '$_summaryVerifiedCount ulasan terverifikasi check-in GPS di lokasi wisata.',
                                  '$_summaryVerifiedCount GPS check-in verified reviews at this destination.',
                                )
                              : AppLocale.tr(
                                  'Ditulis oleh pengunjung yang benar-benar check-in di lokasi wisata.',
                                  'Written by visitors who actually checked in on site.',
                                ),
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Builder(
                builder: (context) {
                  final canWriteReview = DestinationReviewStore.instance
                      .canWriteReviewForDestination(_matchedPlace);
                  if (canWriteReview) {
                    return SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        key: const Key('btn_open_add_review'),
                        onPressed: _openAddReviewSheet,
                        icon: const Icon(Icons.add_a_photo_rounded, size: 16),
                        label: Text(
                          AppLocale.tr('Tambah Ulasan', 'Add Review'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: AppColors.cream,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    );
                  }
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.creamSubtle,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.lock_outline_rounded,
                          size: 18,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppLocale.tr(
                              'Ulasan Terkunci — Selesaikan kunjungan (Check-In GPS) atau selesaikan Open Trip di destinasi ini terlebih dahulu untuk membuka akses tambah ulasan.',
                              'Reviews Locked — Complete a GPS Check-In visit or an Open Trip at this destination first to unlock adding a review.',
                            ),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Daftar Ulasan Pelanggan (UI Terbaru FE-2 + Integrasi API Live BE-2)
        if (_reviews.isEmpty && !_isLoadingReviews)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
            decoration: BoxDecoration(
              color: AppColors.bgCard,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.rate_review_outlined,
                  size: 32,
                  color: AppColors.muted,
                ),
                const SizedBox(height: 8),
                Text(
                  AppLocale.tr(
                    'Belum ada ulasan pengunjung',
                    'No visitor reviews yet',
                  ),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppLocale.tr(
                    'Jadilah pengunjung pertama yang membagikan pengalaman setelah Check-In GPS di lokasi ini.',
                    'Be the first visitor to share your experience after a GPS Check-In here.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          )
        else
          ..._reviews.map((rev) => _buildCustomerReviewCard(rev)),
      ],
    );
  }
}

/// Modal Bottom Sheet Komentar Ulasan Pengunjung
class _ReviewCommentSheet extends StatefulWidget {
  final UserReview review;

  const _ReviewCommentSheet({required this.review});

  @override
  State<_ReviewCommentSheet> createState() => _ReviewCommentSheetState();
}

class _ReviewCommentSheetState extends State<_ReviewCommentSheet> {
  final _commentController = TextEditingController();
  final List<Map<String, String>> _sampleComments = [
    {
      'author': 'Fajar Ramadhan',
      'time': '1 jam lalu',
      'text': 'Terima kasih informasinya kak! Sangat membantu rencana liburan akhir pekan kami.',
    },
    {
      'author': 'Dewi Lestari',
      'time': '30 menit lalu',
      'text': 'Bagus banget fotonya! Akses jalannya apakah ramah untuk mobil keluarga?',
    },
  ];

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  void _sendComment() {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _sampleComments.insert(0, {
        'author': AppLocale.tr('Anda', 'You'),
        'time': AppLocale.tr('Baru saja', 'Just now'),
        'text': text,
      });
      _commentController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.warmBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                AppLocale.tr(
                  'Komentar Ulasan (${_sampleComments.length})',
                  'Review Comments (${_sampleComments.length})',
                ),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          Text(
            AppLocale.tr(
              'Menanggapi ulasan dari ${widget.review.author}',
              'Replying to ${widget.review.author}\'s review',
            ),
            style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _sampleComments.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, idx) {
                final c = _sampleComments[idx];
                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.warmBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            c['author']!,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                          Text(
                            c['time']!,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        c['text']!,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.ink),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _commentController,
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: AppLocale.tr(
                      'Tulis komentar balasan…',
                      'Write a reply…',
                    ),
                    hintStyle: const TextStyle(fontSize: 12, color: AppColors.muted),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.warmBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.warmBorder),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _sendComment,
                icon: const Icon(Icons.send_rounded, color: AppColors.forest),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.sage,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
