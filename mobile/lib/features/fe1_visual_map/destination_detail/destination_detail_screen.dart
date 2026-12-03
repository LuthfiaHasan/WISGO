import 'package:flutter/material.dart';
import '../../../core/network/api_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/auth_guard_dialog.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
import '../../../core/widgets/wisgo_facility_icon.dart';
import '../../auth/presentation/screens/login_screen.dart';
import '../../auth/services/auth_session.dart';
import '../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../reports/presentation/widgets/destination_closure_report_sheet.dart';
import '../../reports/presentation/widgets/lapor_pungli_sheet.dart';
import '../../reports/services/destination_closure_report_service.dart';
import '../../saved/services/destination_review_store.dart';
import '../models/destination_model.dart';
import '../offline_pocket/services/offline_map_tile_service.dart';
import '../offline_pocket/widgets/save_offline_map_sheet.dart';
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
  int _extraReviewsCount = 0;

  @override
  void initState() {
    super.initState();
    DestinationClosureReportService.instance.closedDestinations
        .addListener(_onClosureChanged);
    _selectedSection = widget.initialSection >= 1 ? 1 : 0;
    _isBookmarked = widget.initialBookmarked;
    _matchedPlace = widget.fullData ??
        kAllSumbarDestinations.firstWhere(
          (d) => d.title.toLowerCase().contains(
                widget.destination.name.toLowerCase().split(' ').first,
              ),
          orElse: () => kAllSumbarDestinations[1],
        );
    _reviews = DestinationReviewStore.instance
        .reviewsForDestination(_matchedPlace);
    _extraReviewsCount = DestinationReviewStore.instance
        .extraCountFor(_matchedPlace.id);
    _isSavedOffline = OfflineMapTileService.instance.isAreaDownloaded(
      widget.destination.id,
      areaName: widget.destination.name,
    );
    OfflineMapTileService.instance.addListener(_onOfflineMapChanged);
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
      destination: widget.destination,
      provinceName: _matchedPlace.province,
      rating: _matchedPlace.rating,
      proposerName: _matchedPlace.resolvedProposerName,
      facilities: _matchedPlace.facilities,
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
    final dest = widget.destination;
    final medan = dest.medanIndicator ??
        const MedanIndicatorModel(
          vehicleAccess: 'Mobil OK',
          trekkingLevel: 'Mudah (Datar)',
          cellularSignal: '4G Kuat',
          facilities: 'Ada Toilet & Musala',
          guideNeed: 'Bisa Mandiri',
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
                  tooltip: 'Kembali',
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
                    tooltip: 'Bagikan Poster Foto',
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
                      tooltip: _isBookmarked ? 'Tersimpan' : 'Simpan',
                      isActive: _isBookmarked,
                      onTap: () {
                        _runWithAuthGuard(
                          title: 'Masuk untuk Simpan Destinasi',
                          description:
                              'Masuk ke akun WISGO agar destinasi favorit Anda tersimpan aman dan tersinkron di akun Anda.',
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
                        ? 'Tersimpan Offline'
                        : 'Simpan Offline',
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
                  child: _buildHeroCircleAction(
                    icon: Icons.flag_outlined,
                    tooltip: 'Lapor Lokasi Tutup / Bencana',
                    onTap: _openClosureReportSheet,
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
              // Kredit Foto Pengusul di atas judul destinasi
              Container(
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
                        'Foto: ${_matchedPlace.resolvedProposerName}',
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
                        const Icon(
                          Icons.star_rounded,
                          color: Colors.amber,
                          size: 14,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${_matchedPlace.rating}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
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
      'Panduan',
      'Ulasan (${_reviews.length})',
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
                      'Diusulkan & Foto oleh ${_matchedPlace.resolvedProposerName}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '© Hak Cipta Foto Terlindungi • Lokasi ${_matchedPlace.province}',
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
        const Text(
          'Ringkasan Perjalanan',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Jarak tempuh, akses kendaraan, dan estimasi waktu per moda',
          style: TextStyle(
            fontSize: 11.5,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 10),
        _buildTravelSummaryCard(dest, medan),
        const SizedBox(height: 18),

        // 3 Indikator Kesiapan Medan Lapangan (Simetris 3 Kolom, tanpa duplikasi Akses Kendaraan)
        const Text(
          'Kesiapan Medan Lapangan',
          style: TextStyle(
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

  String _resolveBestVisitTime(DestinationModel dest) {
    final text =
        '${dest.name} ${dest.category} ${_matchedPlace.natureType}'.toLowerCase();
    if (text.contains('air terjun') ||
        text.contains('nyarai') ||
        text.contains('lubuk')) {
      return '07:30 – 16:30 WIB • Pagi–Siang (debit air jernih)';
    }
    if (text.contains('pantai') ||
        text.contains('mandeh') ||
        text.contains('bahari') ||
        text.contains('pulau')) {
      return '07:00 – 17:30 WIB • Pagi & Sore (cuaca cerah)';
    }
    if (text.contains('gunung') ||
        text.contains('danau') ||
        text.contains('ngarai') ||
        text.contains('lembah')) {
      return '06:30 – 17:30 WIB • Pagi cerah & pemandangan terbuka';
    }
    if (text.contains('budaya') ||
        text.contains('istano') ||
        text.contains('jam gadang') ||
        text.contains('nagari') ||
        text.contains('religi')) {
      return '08:00 – 18:00 WIB • Nyaman dikunjungi sepanjang hari';
    }
    return '07:00 – 17:30 WIB • Disarankan pagi hingga sore';
  }

  Widget _buildAboutDestinationCard(DestinationModel dest) {
    final categoryLabel = dest.category.trim().isNotEmpty
        ? dest.category.trim()
        : _matchedPlace.natureType;
    final locationLabel = _matchedPlace.subRegion.trim().isNotEmpty
        ? '${_matchedPlace.subRegion}, ${_matchedPlace.province}'
        : '${dest.cityRegency}, ${_matchedPlace.province}';
    final isLongDescription = dest.description.trim().length > 175;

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
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tentang Destinasi',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        'Gambaran lokasi & panduan kunjungan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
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
                      categoryLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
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
                  dest.description,
                  maxLines: _isDescriptionExpanded ? null : 4,
                  overflow: _isDescriptionExpanded
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    color: AppColors.ink,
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
                              ? 'Ringkas deskripsi'
                              : 'Baca selengkapnya',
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

                // Kotak Info Kunci Terstruktur (Lokasi, Waktu Kunjungan, Catatan Rute)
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
                        label: 'Lokasi Administratif',
                        value: locationLabel,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Divider(
                          height: 1,
                          color: AppColors.warmBorder.withValues(alpha: 0.85),
                        ),
                      ),
                      _buildAboutInfoRow(
                        icon: Icons.wb_sunny_outlined,
                        label: 'Jam & Waktu Terbaik',
                        value: _resolveBestVisitTime(dest),
                      ),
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
                          label: 'Catatan Rute Lapangan',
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
                  fontSize: 10.5,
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
    return _matchedPlace.distanceKm > 0 ? _matchedPlace.distanceKm : 25.0;
  }

  String _formatEstimatedMinutes(int totalMinutes) {
    final clamped = totalMinutes.clamp(5, 720);
    final hours = clamped ~/ 60;
    final mins = clamped % 60;
    if (hours == 0) return '± $mins mnt';
    if (mins == 0) return '± $hours jam';
    return '± ${hours}j ${mins}m';
  }

  List<_VehicleTravelEstimate> _resolveVehicleEstimates(
    DestinationModel dest,
    MedanIndicatorModel medan,
  ) {
    final distKm = _parseDistanceKm(dest);
    final raw = medan.vehicleAccess.toLowerCase();
    final contextText =
        '${dest.name} ${dest.category} ${_matchedPlace.natureType} ${_matchedPlace.terrainNote} ${medan.trekkingLevel}'
            .toLowerCase();

    final hasExplicitList = raw.contains(',') || raw.contains('/');
    bool allowMotor = raw.contains('motor');
    bool allowMobil = raw.contains('mobil');
    bool allowMinibus = raw.contains('minibus') || raw.contains('hiace');
    bool allowBus = raw.contains('bus');
    bool allowWalk = raw.contains('jalan kaki') || raw.contains('trekking');
    bool allowBoat =
        raw.contains('perahu') || raw.contains('boat') || raw.contains('kapal');

    // Jika data lama hanya menulis "Mobil OK" atau kosong, aktifkan kombinasi realistis
    if (!hasExplicitList) {
      if (allowMobil || (!allowMotor && !allowWalk && !allowBoat)) {
        allowMotor = true;
        allowMobil = true;
      }
      if (contextText.contains('bus') ||
          contextText.contains('istano') ||
          contextText.contains('jam gadang') ||
          contextText.contains('harau') ||
          contextText.contains('maninjau')) {
        allowBus = true;
      }
      if (contextText.contains('air terjun') ||
          contextText.contains('nyarai') ||
          contextText.contains('lubuk hitam') ||
          contextText.contains('trekking') ||
          contextText.contains('gunung padang')) {
        allowWalk = true;
      }
      if (contextText.contains('mandeh') ||
          contextText.contains('pulau') ||
          contextText.contains('dermaga')) {
        allowBoat = true;
      }
    }

    final list = <_VehicleTravelEstimate>[];

    if (allowMotor) {
      final mins = (distKm / 46.0 * 60).round().clamp(10, 600);
      list.add(
        _VehicleTravelEstimate(
          mode: 'Motor',
          durationLabel: _formatEstimatedMinutes(mins),
          note: allowWalk
              ? 'Sampai posko parkir motor terdekat'
              : 'Rute lancar sampai area parkir wisata',
          icon: Icons.two_wheeler_rounded,
          accent: AppColors.forest,
        ),
      );
    }

    if (allowMobil) {
      final mins = (distKm / 40.0 * 60).round().clamp(12, 660);
      list.add(
        _VehicleTravelEstimate(
          mode: 'Mobil Pribadi',
          durationLabel: _formatEstimatedMinutes(mins),
          note: allowBoat
              ? 'Sampai dermaga penyeberangan wisata'
              : (allowWalk
                  ? 'Sampai gerbang / posko utama'
                  : 'Akses jalan aspal hingga lokasi'),
          icon: Icons.directions_car_rounded,
          accent: AppColors.info,
        ),
      );
    }

    if (allowMinibus) {
      final mins = (distKm / 36.0 * 60).round().clamp(15, 700);
      list.add(
        _VehicleTravelEstimate(
          mode: 'Minibus / HiAce',
          durationLabel: _formatEstimatedMinutes(mins),
          note: 'Cocok untuk rombongan keluarga & wisata',
          icon: Icons.airport_shuttle_rounded,
          accent: AppColors.brush,
        ),
      );
    }

    if (allowBus) {
      final mins = (distKm / 32.0 * 60).round().clamp(18, 720);
      list.add(
        _VehicleTravelEstimate(
          mode: 'Bus Pariwisata',
          durationLabel: _formatEstimatedMinutes(mins),
          note: 'Tersedia kantong parkir bus di kawasan',
          icon: Icons.directions_bus_rounded,
          accent: AppColors.brush,
        ),
      );
    }

    if (allowBoat) {
      list.add(
        const _VehicleTravelEstimate(
          mode: 'Perahu / Boat',
          durationLabel: '+ 20–30 mnt',
          note: 'Penyeberangan lanjutan dari dermaga',
          icon: Icons.directions_boat_rounded,
          accent: AppColors.info,
          isFinalLeg: true,
        ),
      );
    }

    if (allowWalk) {
      final isDirectWalk = !allowMotor && !allowMobil && distKm <= 4.0;
      final isLongTrek = contextText.contains('nyarai') ||
          contextText.contains('ekstrem') ||
          contextText.contains('hutan lindung');
      final walkLabel = isDirectWalk
          ? _formatEstimatedMinutes((distKm / 4.0 * 60).round())
          : (isLongTrek ? '+ 45–60 mnt' : '+ 15–30 mnt');
      list.add(
        _VehicleTravelEstimate(
          mode: 'Jalan Kaki',
          durationLabel: walkLabel,
          note: isDirectWalk
              ? 'Dapat ditempuh langsung berjalan kaki'
              : 'Trekking lanjutan dari titik parkir ke spot utama',
          icon: Icons.directions_walk_rounded,
          accent: AppColors.terracotta,
          isFinalLeg: !isDirectWalk,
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
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Jarak Tempuh',
                        style: TextStyle(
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
                          fontWeight: FontWeight.w900,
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
                        '${modes.length} Moda Akses',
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
                const Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: AppColors.forest,
                    ),
                    SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        'Akses Kendaraan & Estimasi Waktu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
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

  Widget _buildThreeMedanRow(MedanIndicatorModel medan) {
    final items = [
      (
        asset: 'assets/images/ikon-fasilitas/fac_trekking.png',
        icon: Icons.nordic_walking_outlined,
        title: 'Level Jalur',
        value: medan.trekkingLevel,
        color: medan.trekkingLevel.contains('Ekstrem')
            ? AppColors.terracotta
            : AppColors.forest,
      ),
      (
        asset: 'assets/images/ikon-detail/det_sinyal.png',
        icon: Icons.cell_tower_rounded,
        title: 'Sinyal Seluler',
        value: medan.cellularSignal,
        color: medan.cellularSignal.contains('Blank')
            ? AppColors.terracotta
            : AppColors.success,
      ),
      (
        asset: 'assets/images/ikon-fasilitas/fac_pemandu.png',
        icon: Icons.person_pin_circle_outlined,
        title: 'Pemandu',
        value: medan.guideNeed,
        color: medan.guideNeed.contains('Wajib')
            ? AppColors.warningDark
            : AppColors.forest,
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
              height: 108,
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
                          Icon(item.icon, size: 17, color: item.color),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 10.5,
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
    final displayTips = tips.isEmpty
        ? [
            LocalTipModel(
              id: 'default-1',
              destinationId: widget.destination.id,
              content: 'Bawa kembali sampah Anda dan jaga kebersihan alam sekitar.',
              isImportant: true,
            ),
            LocalTipModel(
              id: 'default-2',
              destinationId: widget.destination.id,
              content: 'Hormati adat istiadat dan tata krama Nagari setempat.',
              isImportant: false,
            ),
          ]
        : tips;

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
          const Row(
            children: [
              Icon(Icons.eco_rounded, color: AppColors.forest, size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tips Menjaga Tempat Ini',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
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
              const Expanded(
                child: Text(
                  'DESTINASI RESMI DITUTUP PERMANEN',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFCF1322),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Penyebab: ${closure.reason}',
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
                  'Diverifikasi: ${closure.verifiedBy}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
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
                    const SnackBar(
                      content: Text('Status destinasi dinormalisasi kembali.'),
                      backgroundColor: AppColors.forest,
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Buka Kembali (Admin)',
                  style: TextStyle(
                    fontSize: 10.5,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warmBorder),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.terracotta.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.report_problem_rounded,
              color: AppColors.terracotta,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Lapor Lokasi Hilang / Tutup Permanen',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Tertimbun galodo, banjir, longsor, atau ditutup adat? Laporkan agar diverifikasi dan ditutup dari WISGO.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          OutlinedButton(
            onPressed: _openClosureReportSheet,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.terracotta,
              side: const BorderSide(color: AppColors.terracotta),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Lapor',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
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
  // TAB 2: TARIF RESMI, FASILITAS & LAPORAN LANGSUNG (TANPA BAROMETER)
  // ===========================================================================
  void _openDirectReportSheet({String initialTab = 'pungli'}) {
    _runWithAuthGuard(
      title: 'Masuk untuk Kirim Laporan',
      description:
          'Masuk ke akun WISGO agar laporan pungli, ketidaksesuaian tarif, atau fasilitas rusak Anda tercatat resmi oleh Satgas Dispar Sumbar.',
      onAllowed: () {
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => LaporPungliSheet(
            initialTab: initialTab,
            onSubmitSuccess: (ticket) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: AppColors.forest,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  content: Text(
                    'Laporan Resmi #$ticket berhasil diteruskan ke Satgas!',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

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
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Fasilitas di Kawasan Wisata',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        'Sarana pendukung yang tersedia di lokasi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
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
                    '${facilities.length} Tersedia',
                    style: const TextStyle(
                      fontSize: 10.5,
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
            const Padding(
              padding: EdgeInsets.all(15),
              child: Text(
                'Informasi fasilitas belum dilengkapi untuk lokasi ini.',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 10, 15, 12),
              child: Column(
                children: List.generate(facilities.length, (index) {
                  final rawFac = facilities[index];
                  final label = _cleanFacilityLabel(rawFac);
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

  /// Kartu Laporan Hal Negatif di Tempat Wisata (dipindahkan ke Tab Panduan)
  Widget _buildNegativeReportCard() {
    if (widget.fe2FairPriceSlot != null) {
      return widget.fe2FairPriceSlot!;
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.coralTint.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.terracotta.withValues(alpha: 0.28),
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
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.terracotta.withValues(alpha: 0.22),
                  ),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.campaign_rounded,
                  size: 20,
                  color: AppColors.terracotta,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Suara Wisatawan • Lapor Kendala Lapangan',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Menemui hal negatif, pungli, atau fasilitas rusak di tempat wisata? Laporkan langsung agar segera ditindak.',
                      style: TextStyle(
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
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: ElevatedButton.icon(
                    onPressed: () => _openDirectReportSheet(
                      initialTab: 'pungli',
                    ),
                    icon: const Icon(
                      Icons.report_gmailerrorred_rounded,
                      size: 15,
                    ),
                    label: const Text(
                      'Lapor Hal Negatif',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.terracotta,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: () => _openDirectReportSheet(
                      initialTab: 'fasilitas',
                    ),
                    icon: const Icon(
                      Icons.build_circle_outlined,
                      size: 15,
                      color: AppColors.forest,
                    ),
                    label: const Text(
                      'Fasilitas Rusak',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.8,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      side: const BorderSide(
                        color: AppColors.sageBorder,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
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
    final wantsLogin = await AuthGuard.check(
      context: context,
      actionTitle: title,
      actionDescription: description,
      isAuthenticated: false,
    );
    if (!mounted) return;
    if (wantsLogin) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }
  }

  // ===========================================================================
  // TAB 3: ULASAN WISATAWAN TERVERIFIKASI (+ TAMBAH ULASAN)
  // ===========================================================================
  void _openAddReviewSheet() {
    _runWithAuthGuard(
      title: 'Masuk untuk Tulis Ulasan',
      description:
          'Masuk ke akun WISGO untuk membagikan ulasan terverifikasi beserta foto kunjungan Anda.',
      onAllowed: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => _AddDestinationReviewModal(
            destination: _matchedPlace,
            onReviewSubmitted: (newReview) {
              DestinationReviewStore.instance
                  .addReview(_matchedPlace.id, newReview);
              setState(() {
                _reviews = DestinationReviewStore.instance
                    .reviewsForDestination(_matchedPlace);
                _extraReviewsCount = DestinationReviewStore.instance
                    .extraCountFor(_matchedPlace.id);
              });
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: AppColors.forest,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  content: const Row(
                    children: [
                      Icon(Icons.verified_rounded, color: AppColors.goldSoft, size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Ulasan terverifikasi berhasil ditambahkan!',
                          style: TextStyle(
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

  void _showFullPhotoPreview(String photoPath) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: photoPath.startsWith('assets/')
                  ? Image.asset(photoPath, fit: BoxFit.contain)
                  : Image.network(
                      photoPath,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Container(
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

  void _toggleHelpfulReview(UserReview rev) {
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          rev.isHelpfulByMe
              ? 'Batal menandai ulasan bermanfaat'
              : 'Terima kasih! Anda menandai ulasan ini bermanfaat.',
        ),
        duration: const Duration(seconds: 1),
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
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
        content: Text('Membagikan ulasan dari ${rev.author}…'),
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
              // Avatar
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
              // Nama & Badge Terverifikasi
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
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 13,
                          color: Color(0xFF2E7D32),
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            rev.isGpsVerified
                                ? 'Verified Purchase'
                                : 'Kunjungan Terverifikasi',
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
              // Star rating + Angka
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
            rev.comment,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: Color(0xFF374151),
            ),
          ),

          // Lokasi GPS jika ada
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

          // 4. Unggahan Foto Pengunjung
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
                        child: photoUrl.startsWith('assets/')
                            ? Image.asset(photoUrl, fit: BoxFit.cover)
                            : Image.network(
                                photoUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Center(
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

          // 5. Footer Aksi: Helpful · Comment · Share
          Row(
            children: [
              // Helpful
              Expanded(
                child: InkWell(
                  onTap: () => _toggleHelpfulReview(rev),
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
                            'Helpful (${rev.helpfulCount})',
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
              // Comment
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
              // Share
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
                      color: AppColors.warningBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded, size: 18, color: Colors.amber),
                            const SizedBox(width: 3),
                            Text(
                              '${_matchedPlace.rating}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${_matchedPlace.reviewsCount + _extraReviewsCount} Ulasan',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ulasan Terverifikasi GPS',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Ditulis oleh pengunjung yang benar-benar check-in di lokasi wisata.',
                          style: TextStyle(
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
                        onPressed: _openAddReviewSheet,
                        icon: const Icon(Icons.add_a_photo_rounded, size: 16),
                        label: const Text(
                          'Tambah Ulasan',
                          style: TextStyle(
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
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 18,
                          color: AppColors.muted,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Ulasan Terkunci — Selesaikan kunjungan (Check-In GPS) atau selesaikan Open Trip di destinasi ini terlebih dahulu untuk membuka akses tambah ulasan.',
                            style: TextStyle(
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

        // Daftar Ulasan Pelanggan (Customer Reviews Sesuai Desain Referensi)
        ..._reviews.map((rev) => _buildCustomerReviewCard(rev)),
      ],
    );
  }
}

/// Modal Bottom Sheet Tambah Ulasan Terverifikasi GPS
class _AddDestinationReviewModal extends StatefulWidget {
  final SavedDestinationModel destination;
  final ValueChanged<UserReview> onReviewSubmitted;

  const _AddDestinationReviewModal({
    required this.destination,
    required this.onReviewSubmitted,
  });

  @override
  State<_AddDestinationReviewModal> createState() =>
      _AddDestinationReviewModalState();
}

class _AddDestinationReviewModalState
    extends State<_AddDestinationReviewModal> {
  int _rating = 5;
  late String _photoPath;
  final _titleController = TextEditingController();
  final _commentController = TextEditingController();
  late final List<Map<String, String>> _samplePhotos;
  final Set<String> _selectedExtraPhotos = {};

  @override
  void initState() {
    super.initState();
    _photoPath = widget.destination.imageUrl;
    _selectedExtraPhotos.add(widget.destination.imageUrl);
    _samplePhotos = [
      {'label': 'Spot Utama', 'path': widget.destination.imageUrl},
      {'label': 'Lembah & Air Terjun', 'path': 'assets/images/activity_lembah_anai.jpg'},
      {'label': 'Panorama Nagari', 'path': 'assets/images/activity_pariangan.jpg'},
    ];
  }

  @override
  void dispose() {
    _titleController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  String _getRatingLabel(int stars) {
    switch (stars) {
      case 5:
        return '5 Bintang • Sangat Memuaskan';
      case 4:
        return '4 Bintang • Bagus & Nyaman';
      case 3:
        return '3 Bintang • Cukup Baik';
      case 2:
        return '2 Bintang • Kurang Memuaskan';
      default:
        return '1 Bintang • Perlu Perbaikan';
    }
  }

  void _submit() {
    final comment = _commentController.text.trim();
    if (comment.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan tulis ulasan pengalaman Anda terlebih dahulu.'),
          backgroundColor: AppColors.terracotta,
        ),
      );
      return;
    }

    final authorName =
        ApiConfig.currentUser?.fullName.trim().isNotEmpty == true
            ? ApiConfig.currentUser!.fullName
            : 'Penjelajah Ranah Minang';

    final photosList = _selectedExtraPhotos.isNotEmpty
        ? _selectedExtraPhotos.toList()
        : [_photoPath];

    final newReview = UserReview(
      author: authorName,
      rating: _rating.toDouble(),
      date: 'Baru saja',
      title: _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : null,
      comment: comment,
      photoUrl: photosList.first,
      photos: photosList,
      realLocation: 'GPS Terverifikasi (${widget.destination.subRegion})',
      isGpsVerified: true,
      helpfulCount: 0,
    );

    Navigator.pop(context);
    widget.onReviewSubmitted(newReview);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.warmBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TAMBAH ULASAN',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                          color: AppColors.brush,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Bagikan Pengalaman Anda',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.creamSubtle,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: const Icon(Icons.close_rounded, size: 17, color: AppColors.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // GPS Verified Badge
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AppColors.sage,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.sageBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.gps_fixed_rounded, size: 18, color: AppColors.forest),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Lokasi GPS Terverifikasi • ${widget.destination.subRegion}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Rating Bintang
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (index) {
                      final star = index + 1;
                      return GestureDetector(
                        onTap: () => setState(() => _rating = star),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Icon(
                            star <= _rating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 32,
                            color: star <= _rating
                                ? Colors.amber
                                : AppColors.warmBorder,
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _getRatingLabel(_rating),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.forest,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Foto Kunjungan
            const Text(
              'Lampirkan Foto Kunjungan',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: _photoPath.startsWith('assets/')
                  ? Image.asset(
                      _photoPath,
                      height: 112,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    )
                  : Image.network(
                      _photoPath,
                      height: 112,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        height: 112,
                        color: AppColors.creamSubtle,
                        alignment: Alignment.center,
                        child: const Icon(Icons.image_outlined, color: AppColors.muted),
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _samplePhotos.map((sample) {
                final isSelected = _selectedExtraPhotos.contains(sample['path']);
                return FilterChip(
                  label: Text(sample['label']!),
                  selected: isSelected,
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _selectedExtraPhotos.add(sample['path']!);
                        _photoPath = sample['path']!;
                      } else {
                        _selectedExtraPhotos.remove(sample['path']!);
                        if (_photoPath == sample['path'] && _selectedExtraPhotos.isNotEmpty) {
                          _photoPath = _selectedExtraPhotos.first;
                        }
                      }
                    });
                  },
                  selectedColor: AppColors.forest,
                  backgroundColor: Colors.white,
                  checkmarkColor: AppColors.cream,
                  labelStyle: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? AppColors.cream : AppColors.ink,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: isSelected ? AppColors.forest : AppColors.warmBorder,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            // Judul Ulasan
            const Text(
              'Judul Ulasan',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _titleController,
              style: const TextStyle(fontSize: 13, color: AppColors.ink, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                hintText: 'Contoh: Amazing Quality! / Pemandangan Sangat Memukau!',
                hintStyle: const TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.normal),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.warmBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.warmBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.forest, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Input Ulasan
            const Text(
              'Deskripsi Pengalaman Anda',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _commentController,
              maxLines: 3,
              style: const TextStyle(fontSize: 13, color: AppColors.ink),
              decoration: InputDecoration(
                hintText:
                    'Ceritakan kondisi destinasi, kebersihan fasilitas, atau kesesuaian tarif resmi…',
                hintStyle: const TextStyle(fontSize: 12, color: AppColors.muted),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.all(12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.warmBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.warmBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.forest, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                'Tarif resmi sesuai Perda',
                'Fasilitas bersih & rapi',
                'Pemandangan sangat indah',
                'Parkir aman & tertib',
              ].map((tag) {
                return GestureDetector(
                  onTap: () {
                    final cur = _commentController.text.trim();
                    _commentController.text = cur.isEmpty ? tag : '$cur. $tag';
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.sage,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '+ $tag',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.send_rounded, size: 16),
                label: const Text(
                  'Kirim Ulasan',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.forest,
                  foregroundColor: AppColors.cream,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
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
        'author': 'Anda',
        'time': 'Baru saja',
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
                'Komentar Ulasan (${_sampleComments.length})',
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
            'Menanggapi ulasan dari ${widget.review.author}',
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
                              fontSize: 10.5,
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
                    hintText: 'Tulis komentar balasan…',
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
