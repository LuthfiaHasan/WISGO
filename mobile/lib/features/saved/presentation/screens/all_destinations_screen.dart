import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../widgets/destination_filter_sort_sheets.dart';

/// Halaman khusus **Semua Destinasi Wisata** Sumatera Barat.
///
/// Dibuka dari tombol **"Lihat Semua Destinasi"** (maupun pintasan kategori *Wisata*)
/// di Beranda. Dilengkapi pencarian, tombol **Urutkan**, serta **Filter Daerah & Kategori**
/// agar Beranda cukup menampilkan 4 destinasi pilihan sementara katalog lengkap dikelola di sini.
class AllDestinationsScreen extends StatefulWidget {
  final List<SavedDestinationModel> destinations;
  final bool Function(String destinationId) isBookmarkedResolver;
  final void Function(String destinationId) onToggleBookmark;
  final void Function(SavedDestinationModel place) onOpenDestination;
  final void Function(SavedDestinationModel place)? onOpen360;
  final String initialRegion;
  final String initialType;
  final String initialSearchQuery;
  final String initialSortMode;

  const AllDestinationsScreen({
    super.key,
    required this.destinations,
    required this.isBookmarkedResolver,
    required this.onToggleBookmark,
    required this.onOpenDestination,
    this.onOpen360,
    this.initialRegion = 'ALL',
    this.initialType = 'ALL',
    this.initialSearchQuery = '',
    this.initialSortMode = 'default',
  });

  @override
  State<AllDestinationsScreen> createState() => _AllDestinationsScreenState();
}

class _AllDestinationsScreenState extends State<AllDestinationsScreen> {
  late final TextEditingController _searchCtrl;
  late String _selectedRegion;
  late String _selectedType;
  late String _sortMode;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selectedRegion = widget.initialRegion;
    _selectedType = widget.initialType;
    _sortMode = widget.initialSortMode;
    _query = widget.initialSearchQuery;
    _searchCtrl = TextEditingController(text: widget.initialSearchQuery);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<SavedDestinationModel> get _filteredDestinations {
    final q = _query.trim().toLowerCase();
    final list = widget.destinations.where((item) {
      final regionOk = matchesWisgoRegion(item, _selectedRegion);
      final typeOk = matchesWisgoCategory(item, _selectedType);
      final queryOk = q.isEmpty ||
          item.title.toLowerCase().contains(q) ||
          item.subRegion.toLowerCase().contains(q) ||
          item.region.toLowerCase().contains(q) ||
          item.categoryTag.toLowerCase().contains(q) ||
          item.natureType.toLowerCase().contains(q);
      return regionOk && typeOk && queryOk;
    }).toList();

    sortWisgoDestinations(list, _sortMode);
    return list;
  }

  String get _sortLabel => wisgoSortButtonLabel(_sortMode);

  void _resetAll() {
    setState(() {
      _selectedRegion = 'ALL';
      _selectedType = 'ALL';
      _sortMode = 'default';
      _query = '';
      _searchCtrl.clear();
    });
  }

  Future<void> _openFilterSheet() async {
    final result = await showWisgoDestinationFilterSheet(
      context,
      initialRegion: _selectedRegion,
      initialCategory: _selectedType,
      destinations: widget.destinations,
    );
    if (!mounted || result == null) return;
    setState(() {
      _selectedRegion = result.region;
      _selectedType = result.category;
    });
  }

  Future<void> _openSortSheet() async {
    final picked = await showWisgoDestinationSortSheet(
      context,
      currentSortMode: _sortMode,
    );
    if (!mounted || picked == null) return;
    setState(() => _sortMode = picked);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredDestinations;

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.ink),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocale.tr('Semua Destinasi Wisata', 'All Destinations'),
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                letterSpacing: -0.3,
              ),
            ),
            Text(
              '${filtered.length} ${AppLocale.tr('lokasi siap dijelajahi di Sumbar', 'places ready to explore')}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.forest,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Search Bar + Urutkan + Filter
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 43,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _query = v),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.ink,
                          ),
                          decoration: InputDecoration(
                            hintText: AppLocale.tr(
                              'Cari nama wisata atau kabupaten...',
                              'Search destination or regency...',
                            ),
                            hintStyle: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.muted,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 19,
                              color: AppColors.muted,
                            ),
                            suffixIcon: _query.isNotEmpty
                                ? IconButton(
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _query = '');
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 17,
                                      color: AppColors.muted,
                                    ),
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 11,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: _openSortSheet,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        height: 43,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        decoration: BoxDecoration(
                          color: _sortMode == 'default'
                              ? Colors.white
                              : AppColors.forest,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _sortMode == 'default'
                                ? AppColors.warmBorder
                                : AppColors.forest,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.swap_vert_rounded,
                              size: 16,
                              color: _sortMode == 'default'
                                  ? AppColors.forest
                                  : Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _sortLabel,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: _sortMode == 'default'
                                    ? AppColors.ink
                                    : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),

                // Bar Filter + Chip Kategori Cepat (seragam dengan Beranda)
                WisgoQuickFilterStrip(
                  selectedRegion: _selectedRegion,
                  selectedCategory: _selectedType,
                  filterButtonIdleLabel: AppLocale.tr(
                    'Filter Daerah',
                    'Filter Region',
                  ),
                  onOpenFilterSheet: _openFilterSheet,
                  onSelectCategory: (cat) =>
                      setState(() => _selectedType = cat),
                  onClearRegion: () => setState(() => _selectedRegion = 'ALL'),
                ),
              ],
            ),
          ),

          // Grid Semua Destinasi
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.explore_off_rounded,
                            size: 46,
                            color: AppColors.muted,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Destinasi tidak ditemukan',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Coba ubah kata kunci atau reset filter wilayah & kategori.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 14),
                          ElevatedButton(
                            onPressed: _resetAll,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.forest,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Reset Semua Filter'),
                          ),
                        ],
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    physics: const BouncingScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 236,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (_, idx) => _buildGridCard(filtered[idx]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildGridCard(SavedDestinationModel place) {
    final isSaved = widget.isBookmarkedResolver(place.id);
    final distText =
        '${place.distanceKm.toStringAsFixed(place.distanceKm.truncateToDouble() == place.distanceKm ? 0 : 1)} km';
    const cardBg = Color(0xFFFFFCF7);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder.withValues(alpha: 0.85)),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Foto Penuh + Blur Progresif Lebih Rendah (Identik Gaya Beranda)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 152,
            child: Stack(
              fit: StackFit.expand,
              children: [
                WisgoDestinationImage(
                  source: place.imageUrl,
                  destinationId: place.id,
                  destinationTitle: place.title,
                  fit: BoxFit.cover,
                  cacheWidth: 480,
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 40,
                  child: ClipRect(
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
                      child: ShaderMask(
                        shaderCallback: (rect) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.white],
                          stops: [0.0, 0.65],
                        ).createShader(rect),
                        blendMode: BlendMode.dstIn,
                        child: WisgoDestinationImage(
                          source: place.imageUrl,
                          destinationId: place.id,
                          destinationTitle: place.title,
                          fit: BoxFit.cover,
                          cacheWidth: 320,
                          alignment: Alignment.bottomCenter,
                          filterQuality: FilterQuality.low,
                          fallback: const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Gradasi Full-Card Menyatu Halus ke Ivory (Foto Lebih Lega & Jelas)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.ink.withValues(alpha: 0.20),
                      Colors.transparent,
                      cardBg.withValues(alpha: 0.80),
                      cardBg,
                      cardBg,
                    ],
                    stops: const [0.0, 0.36, 0.54, 0.64, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // Badge Rating + Jarak (Kiri Atas) & Bookmark (Kanan Atas) — Seragam Beranda
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.ink.withValues(alpha: 0.56),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 12,
                          color: AppColors.goldSoft,
                        ),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            '${place.rating.toStringAsFixed(1)} • $distText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () {
                    widget.onToggleBookmark(place.id);
                    setState(() {});
                  },
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppColors.ink.withValues(alpha: 0.44),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.30),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      isSaved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 15,
                      color: isSaved ? AppColors.goldSoft : Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Konten Bawah Kartu (Judul + Lokasi + 2 Tombol Panorama 360° & Detail)
          Positioned.fill(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => widget.onOpenDestination(place),
                    behavior: HitTestBehavior.translucent,
                    child: const SizedBox.expand(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(9, 0, 9, 9),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () => widget.onOpenDestination(place),
                        child: Text(
                          place.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.8,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            height: 1.18,
                            letterSpacing: -0.25,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            size: 11,
                            color: AppColors.brush,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              place.subRegion,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 29,
                              child: OutlinedButton(
                                onPressed: () =>
                                    (widget.onOpen360 ?? widget.onOpenDestination)(
                                  place,
                                ),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: AppColors.creamSubtle,
                                  foregroundColor: AppColors.forest,
                                  side: const BorderSide(
                                    color: AppColors.sageBorder,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    AppLocale.tr('Panorama 360°', '360°'),
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: SizedBox(
                              height: 29,
                              child: ElevatedButton(
                                onPressed: () => widget.onOpenDestination(place),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.forest,
                                  foregroundColor: AppColors.cream,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    AppLocale.tr('Detail', 'Details'),
                                    style: const TextStyle(
                                      fontSize: 10.8,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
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
        ],
      ),
    );
  }
}
