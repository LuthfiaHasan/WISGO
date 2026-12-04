import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../core/localization/app_locale.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
import '../data/destination_repository.dart';
import '../models/destination_model.dart';
import 'sumbar_news_detail_screen.dart';
import 'widgets/sumbar_news_section.dart';

/// Halaman Khusus **Semua Berita & Info Sumatera Barat**.
///
/// Dibuka dari tombol **"Lihat Semua"** pada seksi berita di **Beranda** maupun
/// pada halaman **Darurat SOS**, sehingga daftar berita lengkap punya ruang baca
/// sendiri dengan pencarian, filter sumber/kategori, highlight berita utama,
/// dan navigasi langsung ke [SumbarNewsDetailScreen].
class AllSumbarNewsScreen extends StatefulWidget {
  final List<SumbarNewsModel> initialArticles;
  final String initialFilter;

  const AllSumbarNewsScreen({
    super.key,
    this.initialArticles = const [],
    this.initialFilter = 'Semua',
  });

  @override
  State<AllSumbarNewsScreen> createState() => _AllSumbarNewsScreenState();
}

class _AllSumbarNewsScreenState extends State<AllSumbarNewsScreen> {
  final DestinationRepository _repository = DestinationRepository();
  final TextEditingController _searchCtrl = TextEditingController();

  late List<SumbarNewsModel> _articles;
  late String _selectedFilter;
  String _query = '';
  bool _isSyncing = false;
  bool _isScrolled = false;

  bool get _isAutomatedWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  static const List<String> _filters = [
    'Semua',
    'Jalur & Bencana',
    'Info Wisata',
    'ANTARA Sumbar',
    'sumbarkita.id',
    'BPBD Sumbar',
  ];

  @override
  void initState() {
    super.initState();
    _articles = widget.initialArticles.isNotEmpty
        ? List<SumbarNewsModel>.from(widget.initialArticles)
        : List<SumbarNewsModel>.from(kDefaultSumbarNewsArticles);
    _selectedFilter = _filters.contains(widget.initialFilter)
        ? widget.initialFilter
        : 'Semua';

    if (!_isAutomatedWidgetTest) {
      _loadLiveNews();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLiveNews({bool refresh = false}) async {
    if (mounted) setState(() => _isSyncing = true);
    try {
      final fetched = await _repository.getSumbarDisasterNews(refresh: refresh);
      if (mounted && fetched.isNotEmpty) {
        // Gabungkan berita live tanpa duplikasi judul
        final merged = <SumbarNewsModel>[...fetched];
        for (final existing in widget.initialArticles) {
          final dup = merged.any(
            (m) => m.title.toLowerCase() == existing.title.toLowerCase(),
          );
          if (!dup) merged.add(existing);
        }
        setState(() => _articles = merged);
      }
    } catch (_) {
      // Tetap gunakan daftar berita yang tersedia saat offline
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  List<SumbarNewsModel> get _filteredArticles {
    final q = _query.trim().toLowerCase();
    return _articles.where((a) {
      bool filterOk = true;
      if (_selectedFilter == 'Jalur & Bencana') {
        final combined = '${a.category} ${a.severity}'.toLowerCase();
        filterOk = combined.contains('jalur') ||
            combined.contains('bencana') ||
            combined.contains('waspada') ||
            combined.contains('siaga') ||
            combined.contains('awas') ||
            combined.contains('darurat');
      } else if (_selectedFilter == 'Info Wisata') {
        filterOk = a.category.toLowerCase().contains('wisata');
      } else if (_selectedFilter == 'ANTARA Sumbar') {
        filterOk = a.portalDomain.toLowerCase().contains('antara');
      } else if (_selectedFilter == 'sumbarkita.id') {
        filterOk = a.portalDomain.toLowerCase().contains('sumbarkita');
      } else if (_selectedFilter == 'BPBD Sumbar') {
        filterOk = a.portalDomain.toLowerCase().contains('bpbd') ||
            a.source.toLowerCase().contains('bpbd');
      }

      final queryOk = q.isEmpty ||
          a.title.toLowerCase().contains(q) ||
          a.summary.toLowerCase().contains(q) ||
          a.region.toLowerCase().contains(q) ||
          a.category.toLowerCase().contains(q) ||
          a.source.toLowerCase().contains(q);

      return filterOk && queryOk;
    }).toList();
  }

  Color _severityColor(String severity) {
    switch (severity.toUpperCase()) {
      case 'DARURAT':
      case 'AWAS TUTUP TOTAL':
      case 'AWAS':
        return const Color(0xFFB91C1C);
      case 'SIAGA HUJAN':
      case 'SIAGA':
        return AppColors.terracotta;
      case 'WASPADA':
        return AppColors.warning;
      case 'INFO WISATA':
      case 'NORMAL':
      default:
        return AppColors.forest;
    }
  }

  String _portalLabel(String portalDomain) {
    final low = portalDomain.toLowerCase();
    if (low.contains('sumbarkita')) return 'sumbarkita.id';
    if (low.contains('antara')) return 'ANTARA Sumbar';
    if (low.contains('bpbd')) return 'BPBD Sumbar';
    return portalDomain.isNotEmpty ? portalDomain : 'WISGO Sumbar';
  }

  Color _portalColor(String portalDomain) {
    final low = portalDomain.toLowerCase();
    if (low.contains('sumbarkita')) return const Color(0xFF064E3B);
    if (low.contains('antara')) return const Color(0xFF991B1B);
    return AppColors.forest;
  }

  String _formatTime(String publishedAt) {
    final cleaned = publishedAt.split('•').first.trim();
    if (cleaned.isEmpty) return 'Hari ini';
    if (cleaned.contains('lalu') ||
        cleaned.toLowerCase().contains('hari ini') ||
        cleaned.toLowerCase().contains('baru')) {
      return cleaned;
    }
    final parsed = DateTime.tryParse(publishedAt);
    if (parsed != null) {
      final diff = DateTime.now().toUtc().difference(parsed.toUtc());
      if (diff.inHours <= 0) return 'Baru saja';
      if (diff.inHours < 24) return '${diff.inHours} jam lalu';
      return '${parsed.day}/${parsed.month}/${parsed.year}';
    }
    return cleaned;
  }

  void _openDetail(SumbarNewsModel article) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SumbarNewsDetailScreen(
          article: article,
          relatedArticles: _articles,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredArticles;
    final showFeatured = _query.trim().isEmpty && filtered.isNotEmpty;
    final featured = showFeatured ? filtered.first : null;
    final remaining = showFeatured ? filtered.skip(1).toList() : filtered;

    final topContentInset = MediaQuery.paddingOf(context).top + kToolbarHeight;

    return Scaffold(
      backgroundColor: AppColors.cream,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: _isScrolled ? 16 : 0,
              sigmaY: _isScrolled ? 16 : 0,
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              decoration: BoxDecoration(
                color: _isScrolled
                    ? AppColors.cream.withValues(alpha: 0.78)
                    : AppColors.cream,
                border: Border(
                  bottom: BorderSide(
                    color: _isScrolled
                        ? AppColors.warmBorder.withValues(alpha: 0.85)
                        : Colors.transparent,
                    width: 0.8,
                  ),
                ),
              ),
            ),
          ),
        ),
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.ink),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocale.tr('Berita & Info Sumbar', 'West Sumatra News'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                letterSpacing: -0.3,
              ),
            ),
            Text(
              '${filtered.length} ${AppLocale.tr('artikel terkini wisata & jalur', 'latest travel & road articles')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.forest,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: IconButton(
              tooltip: 'Perbarui Berita',
              onPressed: _isSyncing ? null : () => _loadLiveNews(refresh: true),
              icon: _isSyncing
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.forest,
                      ),
                    )
                  : const Icon(
                      Icons.refresh_rounded,
                      color: AppColors.forest,
                    ),
            ),
          ),
        ],
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis == Axis.vertical) {
            final scrolled = notification.metrics.pixels > 6;
            if (scrolled != _isScrolled) {
              setState(() => _isScrolled = scrolled);
            }
          }
          return false;
        },
        child: Padding(
          padding: EdgeInsets.only(top: topContentInset),
          child: Column(
        children: [
          // Search Bar & Filter Chips
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Column(
              children: [
                Container(
                  height: 43,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.warmBorder),
                  ),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _query = v),
                    style: const TextStyle(fontSize: 13, color: AppColors.ink),
                    decoration: InputDecoration(
                      hintText: AppLocale.tr(
                        'Cari judul berita, jalur, atau kabupaten...',
                        'Search headline, route, or regency...',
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
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: _filters.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 7),
                    itemBuilder: (_, idx) {
                      final label = _filters[idx];
                      final active = _selectedFilter == label;
                      return GestureDetector(
                        onTap: () => setState(() => _selectedFilter = label),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: active ? AppColors.forest : Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: active
                                  ? AppColors.forest
                                  : AppColors.warmBorder,
                            ),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: active ? Colors.white : AppColors.ink,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // Daftar Berita
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.article_outlined,
                            size: 44,
                            color: AppColors.muted,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Berita tidak ditemukan',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Coba ubah kata kunci pencarian atau pilih kategori Semua.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {
                                _query = '';
                                _selectedFilter = 'Semua';
                              });
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.forest,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Tampilkan Semua Berita'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    color: AppColors.forest,
                    onRefresh: () => _loadLiveNews(refresh: true),
                    child: ListView(
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      children: [
                        if (featured != null) ...[
                          _buildFeaturedNewsCard(featured),
                          const SizedBox(height: 14),
                        ],
                        ...remaining.map(_buildStandardNewsCard),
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

  Widget _buildFeaturedNewsCard(SumbarNewsModel article) {
    final severityColor = _severityColor(article.severity);
    final portalColor = _portalColor(article.portalDomain);
    final portalLabel = _portalLabel(article.portalDomain);
    final imageSrc = resolveSumbarNewsImage(
      imageUrl: article.imageUrl,
      title: article.title,
      region: article.region,
    );

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _openDetail(article),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.warmBorder),
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 175,
                    child: WisgoDestinationImage(
                      source: imageSrc,
                      destinationTitle: article.title,
                      fit: BoxFit.cover,
                      cacheWidth: 900,
                      fallback: const ColoredBox(color: AppColors.sage),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: portalColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'TERKINI • $portalLabel',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: severityColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              '${article.category} • ${article.severity}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: severityColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatTime(article.publishedAt),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      article.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      article.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        height: 1.42,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 13.5,
                          color: AppColors.forest,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            article.region,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                        ),
                        const Text(
                          'Baca selengkapnya →',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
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

  Widget _buildStandardNewsCard(SumbarNewsModel article) {
    final severityColor = _severityColor(article.severity);
    final portalLabel = _portalLabel(article.portalDomain);
    final imageSrc = resolveSumbarNewsImage(
      imageUrl: article.imageUrl,
      title: article.title,
      region: article.region,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openDetail(article),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: SizedBox(
                    width: 86,
                    height: 82,
                    child: WisgoDestinationImage(
                      source: imageSrc,
                      destinationTitle: article.title,
                      fit: BoxFit.cover,
                      cacheWidth: 300,
                      fallback: const ColoredBox(color: AppColors.sage),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: severityColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              article.severity,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: severityColor,
                              ),
                            ),
                          ),
                          Text(
                            '$portalLabel • ${_formatTime(article.publishedAt)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        article.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          height: 1.28,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 12.5,
                            color: AppColors.forest,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              article.region,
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
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
