import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/auth_guard_dialog.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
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
import 'widgets/destination_guide_tab.dart';
import 'widgets/destination_reviews_tab.dart';
import 'widgets/destination_share_poster_sheet.dart';
import 'widgets/review_comments_sheet.dart';

/// Halaman Panduan & Detail Lengkap Destinasi (FE-1).
/// Koordinator state untuk 2 tab (Panduan & Ulasan), Hero AppBar,
/// sinkronisasi live detail/ulasan, status offline, dan penutupan lokasi.
class DestinationDetailScreen extends StatefulWidget {
  final DestinationModel destination;
  final SavedDestinationModel? fullData;
  final bool initialBookmarked;
  final VoidCallback? onToggleBookmark;
  final int initialSection;

  const DestinationDetailScreen({
    super.key,
    required this.destination,
    this.fullData,
    this.initialBookmarked = false,
    this.onToggleBookmark,
    this.initialSection = 0,
  });

  @override
  State<DestinationDetailScreen> createState() =>
      _DestinationDetailScreenState();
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
    _isSavedOffline = _checkIsSavedOffline(_activeDestination);
    OfflineMapTileService.instance.addListener(_onOfflineMapChanged);
    _rebuildCombinedReviews();
    _loadLiveDestinationDetailFromBackend();
    _loadLiveReviewsFromBackend();
  }

  @override
  void didUpdateWidget(covariant DestinationDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destination.id != widget.destination.id ||
        oldWidget.destination.takenBy != widget.destination.takenBy ||
        oldWidget.fullData?.id != widget.fullData?.id) {
      _liveDestination = null;
      _matchedPlace = widget.fullData ??
          kAllSumbarDestinations.firstWhere(
            (d) => d.id == widget.destination.id,
            orElse: () => kAllSumbarDestinations.firstWhere(
              (d) =>
                  d.title.toLowerCase().trim() ==
                  widget.destination.name.toLowerCase().trim(),
              orElse: () =>
                  _buildFallbackPlaceFromDestination(widget.destination),
            ),
          );
      _isSavedOffline = _checkIsSavedOffline(_activeDestination);
    }
  }

  bool _checkIsSavedOffline(DestinationModel dest) {
    return OfflineMapTileService.instance.isAreaDownloaded(
      dest.id,
      areaName: dest.name,
      center: LatLng(dest.latitude, dest.longitude),
    );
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
        _isSavedOffline = _checkIsSavedOffline(liveDest);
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

  Future<void> _loadLiveReviewsFromBackend({bool showLoader = true}) async {
    if (!mounted) return;
    if (showLoader) {
      setState(() => _isLoadingReviews = true);
    }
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
    final nowSaved = _checkIsSavedOffline(_activeDestination);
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

  void _openClosureReportSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DestinationClosureReportSheet(
        destination: _matchedPlace,
        onReportProcessed: () {
          if (mounted) setState(() {});
        },
      ),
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
      takenBy: dest.takenBy,
      province: dest.province,
    );
  }

  // ===========================================================================
  // TAB 2: ULASAN WISATAWAN TERVERIFIKASI (+ TAMBAH ULASAN)
  // ===========================================================================
  void _openAddReviewSheet() {
    AuthGuard.check(
      context,
      featureName:
          AppLocale.tr('Tulis Ulasan Destinasi', 'Write Destination Review'),
      onAuthenticated: () {
        if (!mounted) return;
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => AddReviewModal(
            destination: _matchedPlace,
            onReviewSubmitted: _handleReviewSubmitted,
          ),
        );
      },
    );
  }

  void _handleReviewSubmitted(UserReview newReview) {
    final prevCount = _effectiveTotalReviews;
    final prevAvg = _effectiveAvgRating;
    DestinationReviewStore.instance.addReview(_matchedPlace.id, newReview);
    if (!mounted) return;
    setState(() {
      if (newReview.id.isNotEmpty) {
        _remoteReviews.insert(0, newReview);
      }
      _extraReviewsCount =
          DestinationReviewStore.instance.extraCountFor(_matchedPlace.id);
      final nextCount = prevCount + 1;
      _summaryTotalReviews = nextCount;
      _summaryAvgRating = prevCount > 0
          ? ((prevAvg * prevCount) + newReview.rating) / nextCount
          : newReview.rating;
      if (newReview.isGpsVerified) _summaryVerifiedCount++;
      _rebuildCombinedReviews();
    });
    _loadLiveReviewsFromBackend(showLoader: false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        content: Row(
          children: [
            const Icon(
              Icons.verified_rounded,
              color: AppColors.goldSoft,
              size: 18,
            ),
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
  }

  void _openReviewCommentsSheet(UserReview rev) {
    if (rev.id.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.terracotta,
          behavior: SnackBarBehavior.floating,
          content: Text(
            AppLocale.tr(
              'Ulasan ini belum tersinkron dengan server.',
              'This review is not synced with the server yet.',
            ),
          ),
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ReviewCommentsSheet(
        review: rev,
        onCommentCountChanged: (nextCount) {
          if (!mounted) return;
          setState(() {
            final remoteIdx =
                _remoteReviews.indexWhere((r) => r.id == rev.id);
            if (remoteIdx != -1) {
              _remoteReviews[remoteIdx] =
                  _remoteReviews[remoteIdx].copyWith(commentCount: nextCount);
              _rebuildCombinedReviews();
            } else {
              final idx = _reviews.indexWhere((r) => r.id == rev.id);
              if (idx != -1) {
                _reviews[idx] =
                    _reviews[idx].copyWith(commentCount: nextCount);
              }
            }
          });
        },
      ),
    );
  }

  Future<void> _toggleHelpful(UserReview rev) async {
    if (rev.id.isNotEmpty) {
      if (_helpfulInFlight.contains(rev.id)) return;
      AuthGuard.check(
        context,
        featureName:
            AppLocale.tr('Tandai Ulasan Bermanfaat', 'Mark Review Helpful'),
        onAuthenticated: () async {
          setState(() => _helpfulInFlight.add(rev.id));
          try {
            final res = await ApiService.toggleReviewHelpful(reviewId: rev.id);
            if (!mounted) return;
            if (res.isSuccess && res.data is Map<String, dynamic>) {
              final resData = res.data as Map<String, dynamic>;
              setState(() {
                final remoteIdx =
                    _remoteReviews.indexWhere((r) => r.id == rev.id);
                if (remoteIdx != -1) {
                  final cur = _remoteReviews[remoteIdx];
                  _remoteReviews[remoteIdx] = cur.copyWith(
                    helpfulCount:
                        (resData['helpful_count'] as num?)?.toInt() ??
                            cur.helpfulCount,
                    isHelpfulByMe:
                        (resData['is_helpful'] as bool?) ?? !cur.isHelpfulByMe,
                  );
                  _rebuildCombinedReviews();
                } else {
                  final idx = _reviews.indexWhere((r) => r.id == rev.id);
                  if (idx != -1) {
                    final cur = _reviews[idx];
                    _reviews[idx] = cur.copyWith(
                      helpfulCount:
                          (resData['helpful_count'] as num?)?.toInt() ??
                              cur.helpfulCount,
                      isHelpfulByMe: (resData['is_helpful'] as bool?) ??
                          !cur.isHelpfulByMe,
                    );
                  }
                }
              });
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: AppColors.terracotta,
                  behavior: SnackBarBehavior.floating,
                  content: Text(
                    res.message.isNotEmpty
                        ? res.message
                        : AppLocale.tr(
                            'Gagal memperbarui tanda bermanfaat. Coba lagi.',
                            'Failed to update helpful vote. Please try again.',
                          ),
                  ),
                ),
              );
            }
          } catch (_) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: AppColors.terracotta,
                behavior: SnackBarBehavior.floating,
                content: Text(
                  AppLocale.tr(
                    'Gagal terhubung ke server saat memperbarui ulasan.',
                    'Could not reach server while updating helpful vote.',
                  ),
                ),
              ),
            );
          } finally {
            if (mounted) {
              setState(() => _helpfulInFlight.remove(rev.id));
            }
          }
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

  Future<void> _shareReview(UserReview rev) async {
    final dest = _activeDestination;
    final shareText = AppLocale.tr(
      'Ulasan ${dest.name} (${dest.cityRegency}) oleh ${rev.author} • ★ ${rev.rating.toStringAsFixed(1)}\n'
      '"${rev.comment}"\n'
      'Lihat panduan lengkapnya di WISGO.',
      'Review of ${dest.name} (${dest.cityRegency}) by ${rev.author} • ★ ${rev.rating.toStringAsFixed(1)}\n'
      '"${rev.comment}"\n'
      'Explore the full guide on WISGO.',
    );
    try {
      await Share.share(
        shareText,
        subject: AppLocale.tr(
          'Ulasan ${dest.name} — WISGO',
          '${dest.name} Review — WISGO',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.tr(
              'Tidak dapat membuka menu berbagi di perangkat ini.',
              'Unable to open share sheet on this device.',
            ),
          ),
          duration: const Duration(seconds: 2),
          backgroundColor: AppColors.terracotta,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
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
          // 1. IMMERSIVE HERO HEADER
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
                    tooltip: AppLocale.tr(
                      'Bagikan Poster Foto',
                      'Share Photo Poster',
                    ),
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
                        final title = AppLocale.tr(
                          'Masuk untuk Simpan Destinasi',
                          'Sign In to Save Destination',
                        );
                        AuthGuard.check(
                          context,
                          featureName: title,
                          actionTitle: title,
                          actionDescription: AppLocale.tr(
                            'Masuk ke akun WISGO agar destinasi favorit Anda tersimpan aman dan tersinkron di akun Anda.',
                            'Sign in to your WISGO account so your favorite destinations are saved and synced.',
                          ),
                          onAuthenticated: () {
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
                  _buildSectionSwitcher(),
                  const SizedBox(height: 18),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: _selectedSection == 0
                        ? DestinationGuideTab(
                            destination: dest,
                            matchedPlace: _matchedPlace,
                            medan: medan,
                            isDescriptionExpanded: _isDescriptionExpanded,
                            onToggleDescriptionExpanded: () => setState(
                              () => _isDescriptionExpanded =
                                  !_isDescriptionExpanded,
                            ),
                            onOpenHazardSos: _openHazardSosScreen,
                            onOpenClosureReport: _openClosureReportSheet,
                          )
                        : DestinationReviewsTab(
                            reviews: _reviews,
                            effectiveAvgRating: _effectiveAvgRating,
                            effectiveTotalReviews: _effectiveTotalReviews,
                            summaryVerifiedCount: _summaryVerifiedCount,
                            isLoadingReviews: _isLoadingReviews,
                            canWriteReview: DestinationReviewStore.instance
                                .canWriteReviewForDestination(_matchedPlace),
                            onAddReview: _openAddReviewSheet,
                            onToggleHelpful: _toggleHelpful,
                            onShareReview: _shareReview,
                            onOpenComments: _openReviewCommentsSheet,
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
                              () {
                                final credit =
                                    _activeDestination.takenBy.trim().isNotEmpty
                                        ? _activeDestination.takenBy.trim()
                                        : (_matchedPlace.takenBy
                                                .trim()
                                                .isNotEmpty
                                            ? _matchedPlace.takenBy.trim()
                                            : _matchedPlace
                                                .resolvedProposerName);
                                return AppLocale.tr(
                                  'Foto: $credit',
                                  'Photo: $credit',
                                );
                              }(),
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
      AppLocale.tr(
        'Ulasan ($_effectiveTotalReviews)',
        'Reviews ($_effectiveTotalReviews)',
      ),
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
          Text(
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
        ],
      ),
    );
  }
}
