import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import 'package:rancakin_mobile/core/security/input_security.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
import '../models/destination_model.dart';
import 'widgets/sumbar_news_section.dart';

class _FetchedFullArticle {
  final List<String> paragraphs;
  final String? photoCaption;

  const _FetchedFullArticle({
    required this.paragraphs,
    this.photoCaption,
  });
}

/// Halaman Penuh **Detail Berita & Info Sumatera Barat** (Editorial News Reader).
///
/// - Otomatis menarik **isi berita lengkap** dari URL portal sumber (`ANTARA Sumbar`,
///   `sumbarkita.id`, dll.) agar artikel tampil utuh tanpa terpotong `...` seperti RSS.
/// - Menyediakan tombol **Buka Link / Buka Artikel Asli** langsung via `url_launcher`
///   + tombol **Bagikan** agar mudah dibuka pengguna tanpa harus salin-tempel manual.
/// - Tata letak editorial bersih seperti aplikasi berita modern (tanpa kartu imbauan
///   berlebihan dan tanpa teks pengisi buatan).
class SumbarNewsDetailScreen extends StatefulWidget {
  final SumbarNewsModel article;
  final List<SumbarNewsModel> relatedArticles;

  const SumbarNewsDetailScreen({
    super.key,
    required this.article,
    this.relatedArticles = const [],
  });

  @override
  State<SumbarNewsDetailScreen> createState() => _SumbarNewsDetailScreenState();
}

class _SumbarNewsDetailScreenState extends State<SumbarNewsDetailScreen> {
  static final Map<String, _FetchedFullArticle> _articleCache = {};

  List<String>? _fullParagraphs;
  String? _fetchedCaption;
  bool _isLoadingFullArticle = false;
  bool _isScrolled = false;

  bool get _isAutomatedWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    final url = widget.article.sourceUrl.trim();
    final cached = _articleCache[url];
    if (cached != null) {
      _fullParagraphs = cached.paragraphs;
      _fetchedCaption = cached.photoCaption;
    } else if (!_isAutomatedWidgetTest && !kIsWeb && _isHttpUrl(url)) {
      _loadFullArticleFromSource(url);
    }
  }

  bool _isHttpUrl(String url) {
    final low = url.toLowerCase();
    return low.startsWith('http://') || low.startsWith('https://');
  }

  Future<void> _loadFullArticleFromSource(String url) async {
    if (mounted) setState(() => _isLoadingFullArticle = true);
    try {
      final resp = await http
          .get(
            Uri.parse(url),
            headers: const {
              'User-Agent':
                  'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 WISGO-NewsReader/1.0',
              'Accept': 'text/html,application/xhtml+xml',
            },
          )
          .timeout(const Duration(seconds: 7));

      if (resp.statusCode == 200) {
        final html = utf8.decode(resp.bodyBytes, allowMalformed: true);
        final parsed = _extractArticleFromHtml(html);
        if (parsed != null && parsed.paragraphs.isNotEmpty) {
          _articleCache[url] = parsed;
          if (mounted) {
            setState(() {
              _fullParagraphs = parsed.paragraphs;
              _fetchedCaption = parsed.photoCaption;
            });
          }
        }
      }
    } catch (_) {
      // Fallback bersih ke teks ringkasan yang sudah ada bila offline/diblokir
    } finally {
      if (mounted) setState(() => _isLoadingFullArticle = false);
    }
  }

  String _decodeHtmlEntities(String input) {
    return input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#34;', '"')
        .replaceAll('&ldquo;', '“')
        .replaceAll('&rdquo;', '”')
        .replaceAll('&lsquo;', '‘')
        .replaceAll('&rsquo;', '’')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&ndash;', '–')
        .replaceAll('&mdash;', '—')
        .replaceAll('&hellip;', '…')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
  }

  String _stripTags(String htmlFragment) {
    final noScripts = htmlFragment
        .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    final stripped = noScripts.replaceAll(RegExp(r'<[^>]+>'), ' ');
    return _decodeHtmlEntities(stripped)
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n\s+'), '\n')
        .trim();
  }

  _FetchedFullArticle? _extractArticleFromHtml(String html) {
    // 1. Cari caption foto bila tersedia (ANTARA / figcaption umum)
    String? caption;
    final capMatch = RegExp(
      r'class="[^"]*fig-caption[^"]*"[^>]*>([\s\S]*?)</div>|<figcaption[^>]*>([\s\S]*?)</figcaption>',
      caseSensitive: false,
    ).firstMatch(html);
    if (capMatch != null) {
      final rawCap = _stripTags(capMatch.group(1) ?? capMatch.group(2) ?? '');
      if (rawCap.length >= 12 && rawCap.length <= 240) {
        caption = rawCap;
      }
    }

    // 2. Cari blok isi berita utama (ANTARA: id="newsPost_content", portal umum: entry-content / post-content / article)
    String contentBlock = '';
    final containerPatterns = [
      RegExp(
        r'<div[^>]*id="newsPost_content"[^>]*>([\s\S]*?)</div>',
        caseSensitive: false,
      ),
      RegExp(
        r'<div[^>]*class="[^"]*(?:entry-content|article-content|read__content|detail-text|post-content)[^"]*"[^>]*>([\s\S]*?)</div>',
        caseSensitive: false,
      ),
      RegExp(r'<article[^>]*>([\s\S]*?)</article>', caseSensitive: false),
    ];

    for (final pattern in containerPatterns) {
      final m = pattern.firstMatch(html);
      if (m != null && (m.group(1)?.length ?? 0) > 200) {
        contentBlock = m.group(1)!;
        break;
      }
    }

    final targetHtml = contentBlock.isNotEmpty ? contentBlock : html;
    final pMatches = RegExp(
      r'<p[^>]*>([\s\S]*?)</p>',
      caseSensitive: false,
    ).allMatches(targetHtml);

    final paragraphs = <String>[];
    for (final m in pMatches) {
      final text = _stripTags(m.group(1) ?? '');
      if (text.length < 35) continue;
      final low = text.toLowerCase();
      if (low.startsWith('baca juga') ||
          low.startsWith('pewarta:') ||
          low.startsWith('editor:') ||
          low.startsWith('copyright') ||
          low.contains('dilarang keras mengambil konten') ||
          low.contains('antaranews.com')) {
        continue;
      }
      if (!paragraphs.contains(text)) {
        paragraphs.add(text);
      }
      if (paragraphs.length >= 14) break;
    }

    if (paragraphs.isEmpty) return null;
    return _FetchedFullArticle(
      paragraphs: paragraphs,
      photoCaption: caption,
    );
  }

  /// Bersihkan akhiran potongan RSS (`...`) saat masih menampilkan pratinjau awal
  /// atau saat perangkat sedang offline.
  List<String> _fallbackParagraphs() {
    var raw = widget.article.summary.trim();
    if (raw.isEmpty) return const [];

    // Jika pratinjau RSS terpotong di tengah kalimat ("..."), rapikan agar tidak tampak rusak
    if (raw.endsWith('...') || raw.endsWith('…')) {
      final cleaned = raw.replaceFirst(RegExp(r'(\.\.\.|…)+\s*$'), '').trim();
      final lastPeriod = cleaned.lastIndexOf('.');
      if (lastPeriod > 40) {
        raw = cleaned.substring(0, lastPeriod + 1);
      } else {
        raw = cleaned;
      }
    }

    if (raw.contains('\n\n')) {
      return raw
          .split('\n\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return [raw];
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
    if (low.contains('antara')) return 'ANTARA Sumbar';
    return AppLocale.tr('Info Admin WISGO', 'WISGO Admin Info');
  }

  String _translateNewsCategory(String raw) {
    final trimmed = raw.trim();
    if (!AppLocale.isEn || trimmed.isEmpty) return trimmed;
    switch (trimmed.toLowerCase()) {
      case 'info wisata':
        return 'Travel Info';
      case 'jalur & bencana':
      case 'jalur dan bencana':
        return 'Routes & Disasters';
      case 'info jalur':
        return 'Route Info';
      case 'peringatan cuaca':
        return 'Weather Alert';
      case 'bencana':
        return 'Disaster';
      case 'berita wisata':
        return 'Tourism News';
      case 'pariwisata':
        return 'Tourism';
      default:
        return AppLocale.translateCategory(trimmed);
    }
  }

  Color _portalColor(String portalDomain) {
    final low = portalDomain.toLowerCase();
    if (low.contains('antara')) return const Color(0xFF991B1B);
    return AppColors.forest;
  }

  String _formatPublishedTime(String publishedAt) {
    final cleaned = publishedAt.split('•').first.trim();
    if (cleaned.isEmpty) return AppLocale.tr('Hari ini', 'Today');
    if (cleaned.contains('lalu') ||
        cleaned.toLowerCase().contains('hari ini') ||
        cleaned.toLowerCase().contains('baru')) {
      if (!AppLocale.isEn) return cleaned;
      final low = cleaned.toLowerCase();
      if (low == 'hari ini') return 'Today';
      if (low == 'baru saja') return 'Just now';
      final hourMatch = RegExp(r'^(\d+)\s*jam\s*lalu$').firstMatch(low);
      if (hourMatch != null) return '${hourMatch.group(1)}h ago';
      final minMatch = RegExp(r'^(\d+)\s*menit\s*lalu$').firstMatch(low);
      if (minMatch != null) return '${minMatch.group(1)}m ago';
      final dayMatch = RegExp(r'^(\d+)\s*hari\s*lalu$').firstMatch(low);
      if (dayMatch != null) return '${dayMatch.group(1)}d ago';
      return cleaned;
    }
    final parsed = DateTime.tryParse(publishedAt);
    if (parsed != null) {
      final diff = DateTime.now().toUtc().difference(parsed.toUtc());
      if (diff.inHours <= 0) return AppLocale.tr('Baru saja', 'Just now');
      if (diff.inHours < 24) {
        return AppLocale.tr('${diff.inHours} jam lalu', '${diff.inHours}h ago');
      }
      final months = AppLocale.isEn
          ? const [
              'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
              'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
            ]
          : const [
              'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
              'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
            ];
      return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
    }
    return cleaned;
  }

  Future<void> _openOriginalArticle() async {
    final rawUrl = widget.article.sourceUrl.trim().isNotEmpty
        ? widget.article.sourceUrl.trim()
        : 'https://sumbar.antaranews.com/';
    final safeUri = InputSecurity.parseSafeExternalUri(
      rawUrl,
      allowedSchemes: const {'https', 'http'},
    );
    if (safeUri == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.tr(
              'Tautan berita tidak valid atau diblokir demi keamanan.',
              'News link is invalid or blocked for security.',
            ),
          ),
          backgroundColor: AppColors.terracotta,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      return;
    }

    final launched = await InputSecurity.safeLaunchExternalUri(
      safeUri,
      mode: LaunchMode.externalApplication,
      allowedSchemes: const {'https', 'http'},
    );
    if (!launched) {
      final fallbackLaunched = await InputSecurity.safeLaunchExternalUri(
        safeUri,
        mode: LaunchMode.platformDefault,
        allowedSchemes: const {'https', 'http'},
      );
      if (!fallbackLaunched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocale.tr(
                'Tidak dapat membuka tautan berita saat ini.',
                'Unable to open the news link right now.',
              ),
            ),
            backgroundColor: AppColors.terracotta,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    }
  }

  Future<void> _shareArticle() async {
    final url = widget.article.sourceUrl.trim();
    final text = url.isNotEmpty
        ? AppLocale.tr(
            '${widget.article.title}\n\nBaca selengkapnya:\n$url',
            '${widget.article.title}\n\nRead more:\n$url',
          )
        : widget.article.title;
    try {
      await Share.share(text, subject: widget.article.title);
    } catch (_) {
      // Aman di lingkungan test tanpa platform channel share
    }
  }

  @override
  Widget build(BuildContext context) {
    final article = widget.article;
    final severityColor = _severityColor(article.severity);
    final portalLabel = _portalLabel(article.portalDomain);
    final portalColor = _portalColor(article.portalDomain);
    final timeLabel = _formatPublishedTime(article.publishedAt);
    final regionLabel = article.region.trim().isNotEmpty
        ? article.region.trim()
        : 'Sumatera Barat';
    final imageSrc = resolveSumbarNewsImage(
      imageUrl: article.imageUrl,
      title: article.title,
      region: article.region,
    );
    final paragraphs = _fullParagraphs ?? _fallbackParagraphs();
    final wordCount = paragraphs.join(' ').split(RegExp(r'\s+')).length;
    final readMinutes = (wordCount / 180).ceil().clamp(1, 10);
    final related = widget.relatedArticles
        .where((a) => a.id != article.id && a.title != article.title)
        .take(3)
        .toList();

    final topContentInset = MediaQuery.paddingOf(context).top + kToolbarHeight;

    return Scaffold(
      backgroundColor: Colors.white,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        flexibleSpace: ClipRect(
          child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              decoration: BoxDecoration(
                color: _isScrolled
                    ? Colors.white.withValues(alpha: 0.76)
                    : Colors.white,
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
        titleSpacing: 0,
        title: Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: portalColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.public_rounded,
                  size: 12,
                  color: Colors.white,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    portalLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: AppLocale.tr('Bagikan Berita', 'Share Article'),
            onPressed: _shareArticle,
            icon: const Icon(
              Icons.share_outlined,
              size: 20,
              color: AppColors.ink,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: TextButton.icon(
                onPressed: _openOriginalArticle,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: AppColors.forest,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 13.5),
                label: Text(
                  AppLocale.tr('Buka Link', 'Open Link'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          final scrolled = notification.metrics.pixels > 8;
          if (scrolled != _isScrolled) {
            setState(() => _isScrolled = scrolled);
          }
          return false;
        },
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.only(top: topContentInset),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. HEADER EDITORIAL (Kategori, Judul, Redaksi, Waktu & Lokasi)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: severityColor.withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _translateNewsCategory(article.category).toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: severityColor,
                          ),
                        ),
                      ),
                      Text(
                        AppLocale.tr(
                          '$timeLabel • $readMinutes mnt baca',
                          '$timeLabel • $readMinutes min read',
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  Text(
                    article.title,
                    style: const TextStyle(
                      fontSize: 21.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      height: 1.26,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 11),
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.newspaper_rounded,
                          size: 15,
                          color: AppColors.forest,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              article.source.isNotEmpty
                                  ? article.source
                                  : portalLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            Row(
                              children: [
                                const Icon(
                                  Icons.location_on_outlined,
                                  size: 12,
                                  color: AppColors.forest,
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    regionLabel,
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
                ],
              ),
            ),

            // 2. FOTO UTAMA BERITA + CAPTION EDITORIAL
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: double.infinity,
                  height: 210,
                  child: WisgoDestinationImage(
                    source: imageSrc,
                    destinationTitle: article.title,
                    fit: BoxFit.cover,
                    cacheWidth: 1080,
                    fallback: const ColoredBox(color: AppColors.sage),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 7, 18, 0),
              child: Text(
                _fetchedCaption ??
                    AppLocale.tr(
                      'Dokumentasi kawasan $regionLabel • Sumber: $portalLabel',
                      'Documentation of $regionLabel • Source: $portalLabel',
                    ),
                style: const TextStyle(
                  fontSize: 11.5,
                  fontStyle: FontStyle.italic,
                  color: AppColors.muted,
                  height: 1.38,
                ),
              ),
            ),

            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Divider(height: 1, color: AppColors.warmBorder),
            ),

            // 3. ISI ARTIKEL BERITA LENGKAP (BERSIH SEPERTI PORTAL BERITA)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_isLoadingFullArticle) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.creamSubtle,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.forest,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              AppLocale.tr(
                                'Memuat isi berita lengkap dari portal sumber...',
                                'Loading full article from source portal...',
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  ...List.generate(paragraphs.length, (i) {
                    final isLead = i == 0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(
                        paragraphs[i],
                        style: TextStyle(
                          fontSize: isLead ? 15.2 : 14.8,
                          fontWeight:
                              isLead ? FontWeight.w600 : FontWeight.w400,
                          height: 1.72,
                          color: AppColors.ink,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),

            // 4. TOMBOL LANGSUNG BUKA ARTIKEL ASLI DI PORTAL SUMBER
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.verified_outlined,
                          size: 16,
                          color: AppColors.forest,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            AppLocale.tr(
                              'Sumber Resmi: $portalLabel',
                              'Official Source: $portalLabel',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: ElevatedButton.icon(
                        onPressed: _openOriginalArticle,
                        icon: const Icon(Icons.open_in_new_rounded, size: 17),
                        label: Text(
                          AppLocale.tr(
                            'Baca Artikel Lengkap di Portal Asli',
                            'Read Full Article on Original Portal',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 5. BERITA TERKAIT LAINNYA
            if (related.isNotEmpty)
              Container(
                width: double.infinity,
                color: AppColors.cream,
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr('Berita Terkait Lainnya', 'Related News'),
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...related.map((item) {
                      final thumb = resolveSumbarNewsImage(
                        imageUrl: item.imageUrl,
                        title: item.title,
                        region: item.region,
                      );
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(15),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(15),
                            onTap: () {
                              Navigator.pushReplacement(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => SumbarNewsDetailScreen(
                                    article: item,
                                    relatedArticles: widget.relatedArticles,
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(color: AppColors.warmBorder),
                              ),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(11),
                                    child: SizedBox(
                                      width: 72,
                                      height: 64,
                                      child: WisgoDestinationImage(
                                        source: thumb,
                                        destinationTitle: item.title,
                                        fit: BoxFit.cover,
                                        cacheWidth: 260,
                                        fallback: const ColoredBox(
                                          color: AppColors.sage,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${_portalLabel(item.portalDomain)} • ${_formatPublishedTime(item.publishedAt)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.forest,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          item.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.ink,
                                            height: 1.28,
                                          ),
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
                    }),
                  ],
                ),
              ),
          ],
        ),
        ),
      ),
    );
  }
}
