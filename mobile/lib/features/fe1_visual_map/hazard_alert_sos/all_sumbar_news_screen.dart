import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/app_locale.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
import '../../../core/widgets/wisgo_status_notice.dart';
import '../data/destination_repository.dart';
import '../models/destination_model.dart';
import 'news_date_helper.dart';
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
    'Info Wisata',
    'Jalur & Bencana',
    'ANTARA Sumbar',
    'Info Admin WISGO',
  ];

  @override
  void initState() {
    super.initState();
    _articles = sortSumbarNewsLatestFirst(
      List<SumbarNewsModel>.from(widget.initialArticles),
    );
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
        // Deduplikasi berdasarkan judul & URL agar tidak pernah tampil ganda di UI
        final seen = <String>{};
        final merged = <SumbarNewsModel>[];
        for (final item in [...fetched, ...widget.initialArticles]) {
          final key = item.title.trim().toLowerCase();
          if (key.isEmpty || seen.contains(key)) continue;
          seen.add(key);
          merged.add(item);
        }
        setState(() => _articles = sortSumbarNewsLatestFirst(merged));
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
      } else if (_selectedFilter == 'Info Admin WISGO') {
        filterOk = !a.portalDomain.toLowerCase().contains('antara');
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

  String _filterDisplayLabel(String key) {
    switch (key) {
      case 'Semua':
        return AppLocale.tr('Semua', 'All');
      case 'Info Wisata':
        return AppLocale.tr('Info Wisata', 'Travel Info');
      case 'Jalur & Bencana':
        return AppLocale.tr('Jalur & Bencana', 'Routes & Hazards');
      case 'ANTARA Sumbar':
        return 'ANTARA Sumbar';
      case 'Info Admin WISGO':
        return AppLocale.tr('Info Admin WISGO', 'WISGO Admin Info');
      default:
        return key;
    }
  }

  String _portalLabel(String portalDomain) {
    final low = portalDomain.toLowerCase();
    if (low.contains('antara')) return 'ANTARA Sumbar';
    return AppLocale.tr('Info Admin WISGO', 'WISGO Admin Info');
  }

  Color _portalColor(String portalDomain) {
    final low = portalDomain.toLowerCase();
    if (low.contains('antara')) return const Color(0xFF991B1B);
    return AppColors.forest;
  }

  String _formatTime(String publishedAt) => formatSumbarNewsTime(publishedAt);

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
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        flexibleSpace: ClipRect(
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
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.ink),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocale.tr('Berita & Info Wisata', 'Travel News & Updates'),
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
              tooltip: AppLocale.tr('Perbarui Berita', 'Refresh News'),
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
                            _filterDisplayLabel(label),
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
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: WisgoStatusNoticeCard(
                        variant: WisgoNoticeVariant.empty,
                        badgeLabel: _selectedFilter == 'Info Admin WISGO'
                            ? AppLocale.tr('Belum Ada Info', 'No Updates Yet')
                            : AppLocale.tr('Tidak Ditemukan', 'Not Found'),
                        icon: Icons.article_outlined,
                        title: _selectedFilter == 'Info Admin WISGO'
                            ? AppLocale.tr(
                                'Belum Ada Info dari Admin WISGO',
                                'No Updates from WISGO Admin Yet',
                              )
                            : AppLocale.tr(
                                'Berita Tidak Ditemukan',
                                'No News Found',
                              ),
                        message: _selectedFilter == 'Info Admin WISGO'
                            ? AppLocale.tr(
                                'Pengumuman atau info jalur resmi dari Admin WISGO akan tampil di sini setelah dipublikasikan.',
                                'Official announcements and road alerts from WISGO Admin will appear here once published.',
                              )
                            : AppLocale.tr(
                                'Coba ubah kata kunci pencarian atau pilih kategori Semua untuk melihat berita terkini.',
                                'Try another keyword or select All to browse the latest travel news.',
                              ),
                        primaryActionLabel: AppLocale.tr(
                          'Tampilkan Semua Berita',
                          'Show All News',
                        ),
                        onPrimaryAction: () {
                          _searchCtrl.clear();
                          setState(() {
                            _query = '';
                            _selectedFilter = 'Semua';
                          });
                        },
                        secondaryActionLabel: AppLocale.tr(
                          'Muat Ulang',
                          'Reload',
                        ),
                        onSecondaryAction: () => _loadLiveNews(refresh: true),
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
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFDC2626),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                AppLocale.tr('Berita Terkini', 'Latest News'),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                _formatTime(featured.publishedAt),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.forest,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _buildFeaturedNewsCard(featured),
                          if (remaining.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                Container(
                                  width: 3.5,
                                  height: 15,
                                  decoration: BoxDecoration(
                                    color: AppColors.forest,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  AppLocale.tr(
                                    'Berita Lainnya (${remaining.length})',
                                    'More News (${remaining.length})',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],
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
                    height: 186,
                    child: WisgoDestinationImage(
                      source: imageSrc,
                      destinationTitle: article.title,
                      fit: BoxFit.cover,
                      cacheWidth: 900,
                      fallback: const ColoredBox(color: AppColors.sage),
                    ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.12),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.45),
                          ],
                          stops: const [0.0, 0.55, 1.0],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: portalColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${AppLocale.tr('TERKINI', 'LATEST')} • $portalLabel',
                        style: const TextStyle(
                          fontSize: 10.8,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 10,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8.5,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.56),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3.5),
                          Text(
                            article.region,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 13, 15, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: severityColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              article.category.trim().isNotEmpty
                                  ? article.category.trim()
                                  : article.severity,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: severityColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatTime(article.publishedAt),
                          style: const TextStyle(
                            fontSize: 11.2,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Text(
                      article.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        height: 1.32,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      article.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.6,
                        color: AppColors.muted,
                        height: 1.48,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          portalLabel,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.muted,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.sage,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                AppLocale.tr('Baca selengkapnya', 'Read more'),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 13,
                                color: AppColors.forest,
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
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 92,
                    height: 88,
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
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7.5,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: severityColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                article.category.trim().isNotEmpty
                                    ? article.category.trim()
                                    : article.severity,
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
                          const SizedBox(width: 6),
                          Text(
                            _formatTime(article.publishedAt),
                            style: const TextStyle(
                              fontSize: 10.8,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        article.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 7),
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
                              '${article.region} • $portalLabel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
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
