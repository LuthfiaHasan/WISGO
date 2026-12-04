import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../data/destination_repository.dart';
import '../../models/destination_model.dart';
import '../all_sumbar_news_screen.dart';
import '../sumbar_news_detail_screen.dart';

/// Memilih gambar berita dari URL/asset artikel jika tersedia, atau otomatis
/// mencocokkan foto asli Sumatera Barat (`gambar_asli/`) sesuai topik/wilayah berita
/// agar setiap kartu & detail berita selalu tampil visual dan tetap bekerja saat offline.
String resolveSumbarNewsImage({
  required String imageUrl,
  required String title,
  required String region,
}) {
  final trimmed = imageUrl.trim();
  if (trimmed.isNotEmpty) return trimmed;
  final text = '$title $region'.toLowerCase();
  if (text.contains('sitinjau') || text.contains('solok') || text.contains('kelok')) {
    return 'assets/images/gambar_asli/10_danau_maninjau_kelok_44.jpg';
  }
  if (text.contains('anai') || text.contains('nyarai') || text.contains('air terjun')) {
    return 'assets/images/gambar_asli/06_air_terjun_nyarai.jpg';
  }
  if (text.contains('harau') || text.contains('lima puluh')) {
    return 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg';
  }
  if (text.contains('mandeh') || text.contains('pantai') || text.contains('pesisir') || text.contains('pulau')) {
    return 'assets/images/gambar_asli/08_kawasan_mandeh.jpg';
  }
  if (text.contains('pacu jawi') || text.contains('pagaruyung') || text.contains('budaya') || text.contains('tanah datar')) {
    return 'assets/images/gambar_asli/09_istano_basa_pagaruyung.jpg';
  }
  if (text.contains('bukittinggi') || text.contains('sianok') || text.contains('jam gadang') || text.contains('marapi')) {
    return 'assets/images/gambar_asli/05_jam_gadang_ngarai_sianok.jpg';
  }
  if (text.contains('silokek') || text.contains('sijunjung')) {
    return 'assets/images/gambar_asli/11_geopark_silokek.jpg';
  }
  if (text.contains('padang')) {
    return 'assets/images/gambar_asli/02_gunung_padang_siti_nurbaya.jpg';
  }
  return 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg';
}

/// Daftar artikel kurasi awal Sumatera Barat (digunakan bersama di Beranda,
/// halaman Semua Berita, dan fallback luring).
const List<SumbarNewsModel> kDefaultSumbarNewsArticles = [
  SumbarNewsModel(
    id: 'beranda-news-1',
    title:
        'Kabut Tebal dan Hujan Guyur Tanjakan Ekstrem Sitinjau Lauik Padang–Solok, Pengendara Diminta Jaga Jarak',
    summary:
        'Pantauan Sumbarkita.id di koridor Panorama 1 dan Panorama 2 Sitinjau Lauik menunjukkan jarak pandang berkurang hingga 30 meter saat hujan sore. Posko PKJR bersama TRC BPBD tetap bersiaga mengatur kelancaran kendaraan wisata menuju Danau Kembar dan Alahan Panjang.',
    category: 'Info Jalur & Bencana',
    severity: 'WASPADA',
    region: 'Kota Padang & Kab. Solok',
    source: 'Sumbarkita.id • Info Lintas Sumbar',
    portalDomain: 'sumbarkita.id',
    sourceUrl: 'https://sumbarkita.id/tag/sitinjau-lauik/',
    publishedAt: '3 jam lalu',
    advice:
        'Pastikan pengereman kendaraan prima, nyalakan lampu kabut, dan jaga jarak aman minimal 25 meter di belakang truk bermuatan.',
  ),
  SumbarNewsModel(
    id: 'beranda-news-2',
    title:
        'Lembah Anai Lancar Terkendali, Petugas Siaga Pantau Debit Air Terjun Saat Hujan Pegunungan',
    summary:
        'Arus wisata Padang–Bukittinggi melalui koridor cagar alam Lembah Anai terpantau lancar. Pengendara dan wisatawan diimbau tidak memarkirkan kendaraan tepat di bawah tebing curam saat hujan deras mengguyur wilayah Padang Panjang.',
    category: 'Info Jalur & Bencana',
    severity: 'SIAGA',
    region: 'Kab. Tanah Datar & Padang Pariaman',
    source: 'ANTARA Sumbar',
    portalDomain: 'sumbar.antaranews.com',
    sourceUrl: 'https://sumbar.antaranews.com/',
    publishedAt: '5 jam lalu',
    advice:
        'Gunakan jalur alternatif Malalak bila terjadi kepadatan atau hujan lebat berkepanjangan di kawasan Lembah Anai.',
  ),
  SumbarNewsModel(
    id: 'beranda-news-3',
    title:
        'Kunjungan Wisata Geopark Lembah Harau & Kawasan Mandeh Meningkat Jelang Akhir Pekan',
    summary:
        'Pengelola destinasi unggulan Sumatera Barat memastikan kesiapan fasilitas parkir resmi, papan tarif transparan sesuai Perda, serta layanan pemandu lokal bersertifikat untuk kenyamanan wisatawan nusantara dan mancanegara.',
    category: 'Info Wisata',
    severity: 'NORMAL',
    region: 'Lima Puluh Kota & Pesisir Selatan',
    source: 'Sumbarkita.id • Pariwisata',
    portalDomain: 'sumbarkita.id',
    sourceUrl: 'https://sumbarkita.id/kategori/wisata/',
    publishedAt: 'Hari ini',
    advice:
        'Unduh peta offline area tujuan di WISGO sebelum berangkat agar navigasi tetap akurat meski melewati area blank spot.',
  ),
  SumbarNewsModel(
    id: 'beranda-news-4',
    title:
        'Festival Budaya Minangkabau & Pacu Jawi Tanah Datar Siap Sambut Wisatawan Akhir Tahun',
    summary:
        'Agenda budaya nagari di Luhak Nan Tuo kembali digelar dengan sajian kuliner otentik, atraksi tradisi Pacu Jawi, serta pasar kreatif UMKM nagari.',
    category: 'Info Wisata',
    severity: 'INFO WISATA',
    region: 'Kab. Tanah Datar',
    source: 'ANTARA Sumbar',
    portalDomain: 'sumbar.antaranews.com',
    sourceUrl: 'https://sumbar.antaranews.com/wisata',
    publishedAt: '1 hari lalu',
    advice:
        'Datang lebih awal untuk mendapatkan posisi pandang terbaik dan ikuti arahan petugas nagari setempat.',
  ),
];

/// Seksi **Berita & Info Terkini Sumbar** yang dipasang di bagian bawah Beranda
/// (tepat di bawah Destinasi Wisata Pilihan) dan terhubung ke data berita lokal
/// `sumbarkita.id` & `sumbar.antaranews.com` dari [DestinationRepository].
///
/// Menampilkan 2–3 berita terkini ringkas; tombol **Lihat Semua** membuka
/// halaman khusus [AllSumbarNewsScreen] dan ketuk artikel membuka halaman penuh
/// [SumbarNewsDetailScreen].
class SumbarNewsSection extends StatefulWidget {
  final VoidCallback? onOpenHazardSos;

  const SumbarNewsSection({
    super.key,
    this.onOpenHazardSos,
  });

  @override
  State<SumbarNewsSection> createState() => _SumbarNewsSectionState();
}

class _SumbarNewsSectionState extends State<SumbarNewsSection> {
  final DestinationRepository _repository = DestinationRepository();
  List<SumbarNewsModel> _articles = kDefaultSumbarNewsArticles;
  String _selectedPortal = 'Semua';
  bool _isSyncing = false;

  bool get _isAutomatedWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    if (!_isAutomatedWidgetTest) {
      _loadNews();
    }
  }

  Future<void> _loadNews({bool refresh = false}) async {
    if (refresh && mounted) {
      setState(() => _isSyncing = true);
    }
    try {
      final fetched = await _repository.getSumbarDisasterNews(refresh: refresh);
      if (mounted && fetched.isNotEmpty) {
        setState(() {
          _articles = fetched;
        });
      }
    } catch (_) {
      // Gunakan fallback lokal agar tetap tampil cepat meski offline
    } finally {
      if (mounted && _isSyncing) {
        setState(() => _isSyncing = false);
      }
    }
  }

  List<SumbarNewsModel> get _filteredArticles {
    if (_selectedPortal == 'sumbarkita.id') {
      return _articles
          .where((a) => a.portalDomain.toLowerCase().contains('sumbarkita'))
          .toList();
    }
    if (_selectedPortal == 'Antara Sumbar') {
      return _articles
          .where((a) => a.portalDomain.toLowerCase().contains('antara'))
          .toList();
    }
    if (_selectedPortal == 'Info Wisata') {
      return _articles
          .where((a) => a.category.toLowerCase().contains('wisata'))
          .toList();
    }
    return _articles;
  }

  Color _severityColor(String severity) {
    switch (severity.toUpperCase()) {
      case 'DARURAT':
      case 'AWAS TUTUP TOTAL':
      case 'AWAS':
        return Colors.red.shade700;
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

  String _formatNewsTime(String publishedAt, String domain) {
    if (publishedAt.contains('lalu') ||
        publishedAt.contains('•') ||
        publishedAt.toLowerCase().contains('hari ini')) {
      return publishedAt;
    }
    final parsed = DateTime.tryParse(publishedAt);
    if (parsed != null) {
      final diff = DateTime.now().toUtc().difference(parsed.toUtc());
      if (diff.inHours <= 0) return 'Baru saja';
      if (diff.inHours < 24) return '${diff.inHours} jam lalu';
      return '${parsed.day}/${parsed.month}/${parsed.year}';
    }
    return domain;
  }

  void _openAllNewsScreen(BuildContext context) {
    final mappedFilter = _selectedPortal == 'Antara Sumbar'
        ? 'ANTARA Sumbar'
        : _selectedPortal;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AllSumbarNewsScreen(
          initialArticles: _articles,
          initialFilter: mappedFilter,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredArticles;
    final visible = filtered.take(3).toList();
    const filters = ['Semua', 'sumbarkita.id', 'Antara Sumbar', 'Info Wisata'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Seksi Berita
        Row(
          children: [
            Container(
              width: 4,
              height: 18,
              decoration: BoxDecoration(
                color: AppColors.forest,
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
                      'Berita Wisata & Info Jalur Sumbar',
                      'West Sumatra Travel & Road News',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.25,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    AppLocale.tr(
                      'Pembaruan resmi sumbarkita.id & ANTARA Sumbar',
                      'Latest updates from sumbarkita.id & ANTARA Sumbar',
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
            const SizedBox(width: 6),
            InkWell(
              onTap: () => _openAllNewsScreen(context),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.sageBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppLocale.tr('Lihat Semua', 'See All'),
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 12,
                      color: AppColors.forest,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: 30,
              height: 30,
              child: IconButton(
                padding: EdgeInsets.zero,
                tooltip: 'Perbarui Berita',
                onPressed: _isSyncing ? null : () => _loadNews(refresh: true),
                icon: _isSyncing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.forest,
                        ),
                      )
                    : const Icon(
                        Icons.refresh_rounded,
                        size: 17,
                        color: AppColors.forest,
                      ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Chip Filter Portal / Kategori Berita (1 baris geser)
        SizedBox(
          height: 32,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: filters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 7),
            itemBuilder: (_, idx) {
              final label = filters[idx];
              final active = _selectedPortal == label;
              return GestureDetector(
                onTap: () => setState(() => _selectedPortal = label),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active ? AppColors.forest : AppColors.bgCard,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: active ? AppColors.forest : AppColors.warmBorder,
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : AppColors.ink,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),

        // Daftar Kartu Berita
        if (visible.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.bgCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: const Text(
              'Belum ada berita untuk filter ini.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          )
        else
          ...visible.map((article) => _buildNewsCard(context, article)),

        if (filtered.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Center(
              child: OutlinedButton.icon(
                onPressed: () => _openAllNewsScreen(context),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.forest,
                  side: const BorderSide(color: AppColors.sageBorder),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                icon: const Icon(Icons.newspaper_rounded, size: 15),
                label: Text(
                  AppLocale.tr(
                    'Lihat Semua Berita (${_articles.length})',
                    'View All News (${_articles.length})',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPortalBadge(String portalDomain) {
    final isSumbarkita = portalDomain.toLowerCase().contains('sumbarkita');
    final isAntara = portalDomain.toLowerCase().contains('antara');
    final Color bg = isSumbarkita
        ? const Color(0xFF064E3B)
        : isAntara
            ? const Color(0xFF991B1B)
            : AppColors.forest;
    final String label = isSumbarkita
        ? 'sumbarkita.id'
        : isAntara
            ? 'sumbar.antaranews.com'
            : 'BPBD Sumbar';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.public_rounded, size: 11, color: Colors.white),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewsCard(BuildContext context, SumbarNewsModel article) {
    final color = _severityColor(article.severity);
    final timeText = _formatNewsTime(article.publishedAt, article.portalDomain);
    final imageSrc = resolveSumbarNewsImage(
      imageUrl: article.imageUrl,
      title: article.title,
      region: article.region,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.035),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => SumbarNewsDetailScreen(
                article: article,
                relatedArticles: _articles,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Baris atas: Thumbnail gambar + judul & ringkasan
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(13),
                      child: SizedBox(
                        width: 92,
                        height: 92,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            WisgoDestinationImage(
                              source: imageSrc,
                              destinationTitle: article.title,
                              fit: BoxFit.cover,
                            ),
                            Positioned(
                              left: 5,
                              bottom: 5,
                              right: 5,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.90),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  article.severity,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: _buildPortalBadge(article.portalDomain),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                timeText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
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
                              fontSize: 13.2,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              height: 1.26,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            article.summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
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
                const SizedBox(height: 9),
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
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                          color: AppColors.forest,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Baca detail →',
                      style: TextStyle(
                        fontSize: 11.5,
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
      ),
    );
  }
}

/// Membuka halaman penuh detail berita Sumatera Barat ([SumbarNewsDetailScreen]).
void showSumbarNewsDetailSheet(
  BuildContext context,
  SumbarNewsModel article, {
  List<SumbarNewsModel> relatedArticles = const [],
}) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => SumbarNewsDetailScreen(
        article: article,
        relatedArticles: relatedArticles,
      ),
    ),
  );
}
