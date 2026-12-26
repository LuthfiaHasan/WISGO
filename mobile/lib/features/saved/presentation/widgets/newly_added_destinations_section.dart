import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/services/new_destination_alert_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';

/// Slider kartu ringkas dengan efek **timbul & menonjol di tengah** (*center-focus*)
/// untuk menampilkan **Lokasi Baru Ditambahkan di Sekitarmu (≤ 100 km)** di Beranda.
///
/// Karakteristik:
/// - Hanya tayang sementara selama **14 hari** sejak disetujui Admin (`newListingWindow`).
/// - Ukuran kartu sengaja dibuat **lebih kecil & ramping** dibandingkan kartu
///   *Rekomendasi Terdekat* agar terasa proporsional sebagai slider geser.
/// - Kartu yang berada di tengah otomatis **timbul** (skala lebih besar, bayangan lebih
///   tegas, border aksen), sementara kartu di kiri & kanan mengintip sedikit mengecil.
class NewlyAddedDestinationsSection extends StatefulWidget {
  final List<ApprovedDestinationAnnouncement> items;
  final bool Function(ApprovedDestinationAnnouncement item) isSavedResolver;
  final void Function(ApprovedDestinationAnnouncement item) onTapDestination;
  final void Function(ApprovedDestinationAnnouncement item) onToggleBookmark;
  final double? Function(ApprovedDestinationAnnouncement item) distanceKmResolver;
  final double radiusKm;

  const NewlyAddedDestinationsSection({
    super.key,
    required this.items,
    required this.isSavedResolver,
    required this.onTapDestination,
    required this.onToggleBookmark,
    required this.distanceKmResolver,
    this.radiusKm = 100.0,
  });

  @override
  State<NewlyAddedDestinationsSection> createState() =>
      _NewlyAddedDestinationsSectionState();
}

class _NewlyAddedDestinationsSectionState
    extends State<NewlyAddedDestinationsSection> {
  late PageController _pageController;
  Timer? _autoSlideTimer;
  int _activeIndex = 0;
  bool _isUserInteracting = false;

  int get _initialPage => widget.items.length >= 3 ? 1 : 0;

  bool get _isAutomatedWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _activeIndex = _initialPage;
    _pageController = PageController(
      viewportFraction: 0.56,
      initialPage: _activeIndex,
    );
    _startAutoSlideIfNeeded();
  }

  void _startAutoSlideIfNeeded() {
    _autoSlideTimer?.cancel();
    if (_isAutomatedWidgetTest || widget.items.length <= 1) return;
    _autoSlideTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted ||
          !TickerMode.of(context) ||
          _isUserInteracting ||
          !_pageController.hasClients ||
          widget.items.length <= 1) {
        return;
      }
      final nextIndex = (_activeIndex + 1) % widget.items.length;
      _pageController.animateToPage(
        nextIndex,
        duration: const Duration(milliseconds: 680),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void didUpdateWidget(covariant NewlyAddedDestinationsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items.isNotEmpty && _activeIndex >= widget.items.length) {
      _activeIndex = 0;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
    }
    if (oldWidget.items.length != widget.items.length) {
      _startAutoSlideIfNeeded();
    }
  }

  @override
  void dispose() {
    _autoSlideTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Ringkas + Info Radius ≤ 100 km & Masa Tayang 14 Hari
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(
                  color: AppColors.terracotta,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Baru Ditambahkan di Sekitarmu',
                        'Newly Added Nearby',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.25,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      AppLocale.tr(
                        'Tayang 14 hari • Geser untuk lihat ${widget.items.length} lokasi baru',
                        'Shown for 14 days • Swipe ${widget.items.length} new spots',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.sageBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.radar_rounded,
                      size: 11.5,
                      color: AppColors.forest,
                    ),
                    const SizedBox(width: 3.5),
                    Text(
                      '≤ ${widget.radiusKm.round()} km',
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

        // Center-Focus Elevated Slider (auto-slide halus + support geser jari & mouse)
        SizedBox(
          height: 150,
          child: Listener(
            onPointerDown: (_) => _isUserInteracting = true,
            onPointerUp: (_) => _isUserInteracting = false,
            onPointerCancel: (_) => _isUserInteracting = false,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                  PointerDeviceKind.stylus,
                },
              ),
              child: PageView.builder(
                controller: _pageController,
                physics: const BouncingScrollPhysics(),
                padEnds: true,
                itemCount: widget.items.length,
                onPageChanged: (index) {
                  setState(() => _activeIndex = index);
                },
                itemBuilder: (context, index) {
                  return AnimatedBuilder(
                    animation: _pageController,
                    builder: (context, child) {
                      double page = _activeIndex.toDouble();
                      if (_pageController.hasClients &&
                          _pageController.position.haveDimensions) {
                        page = _pageController.page ?? _activeIndex.toDouble();
                      }
                      final double distance =
                          (page - index).abs().clamp(0.0, 1.0);
                      // Kartu tengah: scale 1.0 (timbul & menonjol), samping: scale 0.87
                      final double scale = 1.0 - (distance * 0.13);
                      final double verticalOffset = distance * 7.0;
                      final double opacity = 1.0 - (distance * 0.24);
                      final bool isFocused = distance < 0.35;

                      return Transform.translate(
                        offset: Offset(0, verticalOffset),
                        child: Transform.scale(
                          scale: scale,
                          alignment: Alignment.center,
                          child: Opacity(
                            opacity: opacity,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              child: _buildCompactSliderCard(
                                item: widget.items[index],
                                isFocused: isFocused,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),

        // Indikator Titik Slider (hanya muncul bila lebih dari 1 lokasi baru)
        if (widget.items.length > 1) ...[
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.items.length, (idx) {
              final active = idx == _activeIndex;
              return GestureDetector(
                onTap: () {
                  _pageController.animateToPage(
                    idx,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                  );
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 6,
                  height: 5.5,
                  decoration: BoxDecoration(
                    color: active
                        ? AppColors.terracotta
                        : AppColors.warmBorder.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }

  Widget _buildCompactSliderCard({
    required ApprovedDestinationAnnouncement item,
    required bool isFocused,
  }) {
    final saved = widget.isSavedResolver(item);
    final distKm = widget.distanceKmResolver(item);
    final distLabel = distKm != null && distKm <= 100
        ? '${math.max(1, distKm.round())} km'
        : item.regency;
    final ageLabel = NewDestinationAlertService.formatApprovedAge(
      item.approvedAt,
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isFocused
              ? AppColors.forest.withValues(alpha: 0.36)
              : AppColors.warmBorder,
          width: isFocused ? 1.35 : 1.0,
        ),
        boxShadow: isFocused
            ? [
                BoxShadow(
                  color: AppColors.forest.withValues(alpha: 0.16),
                  blurRadius: 14,
                  spreadRadius: 0.5,
                  offset: const Offset(0, 6),
                ),
              ]
            : [
                BoxShadow(
                  color: AppColors.ink.withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => widget.onTapDestination(item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Foto Ringkas (74px) + Badge BARU + Jarak + Tombol Cepat Simpan
              SizedBox(
                height: 74,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    WisgoDestinationImage(
                      source: item.imageUrl,
                      destinationId: item.destinationId,
                      destinationTitle: item.name,
                      fit: BoxFit.cover,
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.25),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.58),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2.2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.terracotta,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          AppLocale.tr('BARU', 'NEW'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 5,
                      right: 5,
                      child: Material(
                        color: saved
                            ? AppColors.forest
                            : Colors.white.withValues(alpha: 0.92),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => widget.onToggleBookmark(item),
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: Icon(
                              saved
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              size: 13.5,
                              color: saved ? AppColors.goldSoft : AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 6,
                      right: 6,
                      bottom: 5,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5.5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.near_me_rounded,
                                    size: 9.5,
                                    color: AppColors.goldSoft,
                                  ),
                                  const SizedBox(width: 2.5),
                                  Flexible(
                                    child: Text(
                                      distLabel,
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
                          const SizedBox(width: 4),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                ageLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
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

              // Konten Ringkas Padat
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8.5, 6, 8.5, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.8,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 10.5,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              item.regency,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                          if (item.rating > 0) ...[
                            const Icon(
                              Icons.star_rounded,
                              size: 11.5,
                              color: Color(0xFFD97706),
                            ),
                            const SizedBox(width: 1.5),
                            Text(
                              item.rating.toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ] else
                            Text(
                              AppLocale.tr('Baru', 'New'),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.forest,
                              ),
                            ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              AppLocale.translateCategory(item.category),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                          Text(
                            AppLocale.tr('Lihat →', 'View →'),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.terracotta,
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
      ),
    );
  }
}
