import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../../core/widgets/wisgo_facility_icon.dart';
import '../../../../core/widgets/wisgo_logo.dart';
import '../../../auth/services/auth_session.dart';
import '../../../trip_planner/models/open_trip_model.dart';
import '../../../trip_planner/presentation/widgets/travel_share_card_sheet.dart'
    show WisgoQrCodePainter;
import '../../models/destination_model.dart';
import '../utils/poster_share_helper.dart';
import 'poster_png_preview_dialog.dart';

/// Bottom sheet fitur "Bagikan Lokasi Wisata via Foto Poster" (tanpa link),
/// mengikuti desain kartu poster foto full-bleed khas WISGO (foto penuh,
/// lencana kategori, Nama Lokasi, Lokasi, Rating & Aktivitas, Pengusul,
/// serta footer "Jelajahi tanpa sinyal di WISGO" + QR Code).
Future<void> showDestinationSharePosterSheet(
  BuildContext context, {
  required DestinationModel destination,
  String? provinceName,
  double rating = 0.0,
  int visitorCount = 0,
  String? proposerName,
  List<String> facilities = const [],
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _DestinationSharePosterSheet(
      destination: destination,
      provinceName: provinceName ?? destination.province,
      rating: rating,
      visitorCount: visitorCount,
      proposerName: proposerName ?? 'Kontributor WISGO',
      facilities: facilities,
    ),
  );
}

String _formatRupiahSimple(int amount) {
  final str = amount.toString();
  final buffer = StringBuffer();
  for (int i = 0; i < str.length; i++) {
    if (i > 0 && (str.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(str[i]);
  }
  return 'Rp $buffer';
}

/// Bottom sheet berbagi Trip Go memakai tampilan Poster Foto Wisata
/// (Poster Lokasi & Emas Minang) agar seragam dengan kartu Beranda.
Future<void> showOpenTripSharePosterSheet(
  BuildContext context, {
  required OpenTripItem trip,
}) {
  final dest = DestinationModel(
    id: trip.destinationId.isNotEmpty ? trip.destinationId : trip.id,
    name: trip.title,
    category: trip.category,
    cityRegency: '${trip.singleDestination} • ${trip.meetingPointName}',
    description: trip.destinationDescription,
    latitude: trip.meetingPointLat,
    longitude: trip.meetingPointLng,
    coverImage: trip.coverUrl,
    crowdLevel: trip.difficultyLevel,
    distanceKm: trip.duration,
    travelTime: trip.departureDate,
    entryFee: _formatRupiahSimple(trip.pricePerPerson),
  );

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _DestinationSharePosterSheet(
      destination: dest,
      provinceName: 'Sumatera Barat',
      rating: trip.organizer.rating,
      visitorCount: trip.quotaFilled,
      proposerName: trip.organizer.name,
      facilities: trip.includes,
      openTrip: trip,
    ),
  );
}

enum _PosterThemeStyle {
  fullBleed('Poster Lokasi', 'Location Poster'),
  darkGold('Emas Minang', 'Minang Gold');

  const _PosterThemeStyle(this.labelId, this.labelEn);
  final String labelId;
  final String labelEn;
  String get label => AppLocale.isEn ? labelEn : labelId;
}

class _DestinationSharePosterSheet extends StatefulWidget {
  final DestinationModel destination;
  final String provinceName;
  final double rating;
  final int visitorCount;
  final String proposerName;
  final List<String> facilities;
  final OpenTripItem? openTrip;

  const _DestinationSharePosterSheet({
    required this.destination,
    required this.provinceName,
    required this.rating,
    required this.visitorCount,
    required this.proposerName,
    required this.facilities,
    this.openTrip,
  });

  @override
  State<_DestinationSharePosterSheet> createState() =>
      _DestinationSharePosterSheetState();
}

class _DestinationSharePosterSheetState
    extends State<_DestinationSharePosterSheet> {
  final GlobalKey _posterBoundaryKey = GlobalKey();
  _PosterThemeStyle _selectedStyle = _PosterThemeStyle.fullBleed;
  bool _isExporting = false;

  bool get _isOpenTrip => widget.openTrip != null;

  String get _safeFileName {
    final slug = widget.destination.name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final prefix = _isOpenTrip ? 'wisgo_trip_go_' : 'wisgo_poster_';
    return '$prefix${slug.isEmpty ? 'wisata' : slug}.png';
  }

  /// Tautan halaman destinasi / Trip Go untuk disertakan di teks deskripsi saat berbagi foto.
  String get _destinationShareUrl {
    if (_isOpenTrip) {
      final tripId = widget.openTrip!.resolvedCanonicalTripId;
      return 'https://wisgo.id/trip-go/$tripId';
    }
    final rawId = widget.destination.id.trim().isNotEmpty
        ? widget.destination.id.trim()
        : widget.destination.name.trim();
    final slug = rawId
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return 'https://wisgo.id/destinasi/${slug.isEmpty ? 'sumbar' : slug}';
  }

  List<String> get _displayFacilities {
    return widget.facilities
        .map((f) => f.trim())
        .where((f) => f.isNotEmpty)
        .take(4)
        .toList();
  }

  String _shortFacilityLabel(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('parkir')) return 'Parkir';
    if (lower.contains('musholla') || lower.contains('masjid')) return 'Musholla';
    if (lower.contains('toilet') || lower.contains('wc')) return 'Toilet';
    if (lower.contains('foto') || lower.contains('gazebo') || lower.contains('dokumentasi')) {
      return 'Spot Foto';
    }
    if (lower.contains('warung') || lower.contains('kuliner') || lower.contains('kafe') || lower.contains('makan')) {
      return 'Kuliner';
    }
    if (lower.contains('pemandu') || lower.contains('guide')) return 'Pemandu';
    if (lower.contains('tiket')) return 'Tiket';
    if (lower.contains('p3k') || lower.contains('air mineral')) return 'P3K & Air';
    if (lower.contains('transport')) return 'Transport';
    final words = raw.trim().split(RegExp(r'\s+'));
    return words.isEmpty ? raw : words.first;
  }

  String get _shortCategoryBadge {
    if (_isOpenTrip) {
      return 'Trip Go • ${widget.openTrip!.difficultyLevel}';
    }
    final lower = widget.destination.category.toLowerCase();
    if (lower.contains('alam') ||
        lower.contains('geopark') ||
        lower.contains('air terjun') ||
        lower.contains('gunung') ||
        lower.contains('pantai') ||
        lower.contains('hidden')) {
      return 'Wisata Alam';
    }
    if (lower.contains('budaya') || lower.contains('nagari')) {
      return 'Wisata Budaya';
    }
    if (lower.contains('religi')) return 'Wisata Religi';
    if (lower.contains('kuliner')) return 'Wisata Kuliner';
    return widget.destination.category;
  }

  Future<Uint8List?> _capturePosterPng() async {
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _posterBoundaryKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  String _buildShareCaption() {
    final d = widget.destination;
    final facilitiesText = _displayFacilities.join(', ');
    return _isOpenTrip
        ? 'Trip Go WISGO: ${widget.openTrip!.title}\n'
          'Destinasi: ${widget.openTrip!.singleDestination} • ${widget.openTrip!.departureDate}\n'
          'Biaya: ${_formatRupiahSimple(widget.openTrip!.pricePerPerson)}/org • Sisa ${widget.openTrip!.availableSeats} kuota\n'
          'Termasuk: $facilitiesText\n'
          'Gabung trip resmi di WISGO: $_destinationShareUrl'
        : '${d.name} (${d.cityRegency}, ${widget.provinceName}) • ★ ${widget.rating.toStringAsFixed(1)}\n'
          'Fasilitas: $facilitiesText\n'
          'Jelajahi detail & peta offline di WISGO: $_destinationShareUrl';
  }

  Future<void> _shareRenderedBytes(Uint8List pngBytes) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final msg = await shareDestinationPosterPng(
        pngBytes: pngBytes,
        fileName: _safeFileName,
        caption: _buildShareCaption(),
      );
      if (mounted) _showSnack(msg, false);
    } catch (e) {
      if (mounted) {
        _showSnack('Tidak dapat membuka menu berbagi foto: $e', true);
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _handleSharePhoto() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final pngBytes = await _capturePosterPng();
      if (pngBytes == null) {
        _showSnack('Gagal merender gambar poster. Silakan coba lagi.', true);
        return;
      }
      final msg = await shareDestinationPosterPng(
        pngBytes: pngBytes,
        fileName: _safeFileName,
        caption: _buildShareCaption(),
      );
      if (mounted) _showSnack(msg, false);
    } catch (e) {
      if (mounted) {
        _showSnack('Tidak dapat membuka menu berbagi foto: $e', true);
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _handleSavePng() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    Uint8List? savedBytes;
    String? savedMsg;
    try {
      final pngBytes = await _capturePosterPng();
      if (pngBytes == null) {
        _showSnack('Gagal merender gambar poster. Silakan coba lagi.', true);
        return;
      }
      savedMsg = await saveDestinationPosterPng(
        pngBytes: pngBytes,
        fileName: _safeFileName,
      );
      savedBytes = pngBytes;
    } catch (e) {
      if (mounted) _showSnack('Gagal menyimpan poster PNG: $e', true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }

    // Dialog dibuka setelah `_isExporting` direset agar tombol "Bagikan Foto Ini" tidak terblokir.
    if (savedBytes != null && savedMsg != null && mounted) {
      final bytesToShare = savedBytes;
      await showRenderedPosterPreviewDialog(
        context,
        pngBytes: bytesToShare,
        fileName: _safeFileName,
        statusMessage: savedMsg,
        onSharePressed: () => _shareRenderedBytes(bytesToShare),
      );
    }
  }

  void _showSnack(String message, bool isError) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: isError ? AppColors.danger : AppColors.forest,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(
          message,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.92;
    final dest = widget.destination;
    final sharerName = AuthSession.instance.isGuest
        ? 'Penjelajah WISGO'
        : AuthSession.instance.userName;

    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.warmBorder,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          // Header Sheet
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.photo_camera_back_rounded,
                    color: AppColors.forest,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isOpenTrip
                            ? AppLocale.tr(
                                'Bagikan Poster Trip Go',
                                'Share Trip Go Poster',
                              )
                            : AppLocale.tr(
                                'Bagikan Poster Foto Wisata',
                                'Share Destination Photo Card',
                              ),
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _isOpenTrip
                            ? AppLocale.tr(
                                'Foto PNG HD dengan jadwal, kuota & link trip',
                                'HD PNG photo card with schedule, seats & trip link',
                              )
                            : AppLocale.tr(
                                'Foto PNG HD dengan ikon fasilitas + link di deskripsi',
                                'HD PNG photo card with facility icons + link in caption',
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
                  icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                ),
              ],
            ),
          ),

          // Pilihan Gaya Poster
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: _PosterThemeStyle.values.map((style) {
                final selected = _selectedStyle == style;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: style == _PosterThemeStyle.fullBleed ? 6 : 0,
                      left: style == _PosterThemeStyle.darkGold ? 6 : 0,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _selectedStyle = style),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: selected ? AppColors.forest : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? AppColors.forest
                                : AppColors.warmBorder,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          style.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          // Pratinjau Poster Foto yang akan di-capture menjadi PNG HD
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Center(
                child: RepaintBoundary(
                  key: _posterBoundaryKey,
                  child: _selectedStyle == _PosterThemeStyle.fullBleed
                      ? _buildWisgoFullBleedPosterCard(dest)
                      : _buildDarkGoldPosterCard(dest, sharerName),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Tombol Aksi: Bagikan Foto PNG + Simpan PNG
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Row(
                children: [
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: _isExporting ? null : _handleSavePng,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: Text(
                        AppLocale.tr('Simpan', 'Save'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.forest,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppColors.sageBorder),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _isExporting ? null : _handleSharePhoto,
                        icon: _isExporting
                            ? const SizedBox(
                                width: 17,
                                height: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.share_rounded, size: 18),
                        label: Text(
                          _isExporting
                              ? AppLocale.tr(
                                  'Menyiapkan Foto...',
                                  'Rendering Photo...',
                                )
                              : AppLocale.tr(
                                  'Bagikan sebagai Foto',
                                  'Share as Photo',
                                ),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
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

  /// Template Utama (Persis Gambar Kiri):
  /// Foto HD Full-Bleed + Logo WISGO + Pill Kategori + Detail Berlabel + Footer Hijau Tua & QR Code
  Widget _buildWisgoFullBleedPosterCard(DestinationModel dest) {
    final proposer = widget.proposerName.trim().isEmpty
        ? 'Tim WISGO'
        : widget.proposerName;

    return Container(
      width: 316,
      decoration: BoxDecoration(
        color: const Color(0xFF0E291C),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Area Foto Full-Bleed + Overlay Editorial
          SizedBox(
            height: 468,
            child: Stack(
              fit: StackFit.expand,
              children: [
                WisgoDestinationImage(
                  source: dest.coverImage,
                  destinationId: dest.id,
                  destinationTitle: dest.name,
                  fit: BoxFit.cover,
                ),
                // Gradasi lembut atas & gelap pekat bawah agar tipografi terbaca sangat tajam
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.42),
                        Colors.transparent,
                        const Color(0xFF0B140E).withValues(alpha: 0.55),
                        const Color(0xFF0A130D).withValues(alpha: 0.94),
                        const Color(0xFF0A130D),
                      ],
                      stops: const [0.0, 0.28, 0.54, 0.78, 1.0],
                    ),
                  ),
                ),

                // Baris Atas: Logo WISGO + Badge Kategori Transparan
                Positioned(
                  top: 16,
                  left: 16,
                  right: 16,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.22),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const WisgoLogo(width: 66),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.26),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.42),
                              width: 1.0,
                            ),
                          ),
                          child: Text(
                            _shortCategoryBadge,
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

                // Blok Informasi Lokasi Bawah (Sesuai Hierarki Gambar Kiri)
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isOpenTrip ? 'Nama Trip Go' : 'Nama Lokasi',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.68),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dest.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          height: 1.12,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 8),

                      Text(
                        _isOpenTrip ? 'Destinasi & Titik Kumpul' : 'Lokasi',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            color: Colors.white,
                            size: 13,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              _isOpenTrip
                                  ? '${widget.openTrip!.singleDestination} • ${widget.openTrip!.meetingPointName}'
                                  : '${dest.cityRegency}, ${widget.provinceName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      Text(
                        _isOpenTrip ? 'Jadwal, Biaya & Kuota' : 'Rating & Aktivitas',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(
                            (_isOpenTrip || widget.rating > 0)
                                ? Icons.star_rounded
                                : Icons.verified_rounded,
                            color: const Color(0xFFFBBF24),
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              _isOpenTrip
                                  ? '${widget.openTrip!.departureDate} • ${_formatRupiahSimple(widget.openTrip!.pricePerPerson)} • Sisa ${widget.openTrip!.availableSeats} kuota'
                                  : (widget.rating > 0
                                      ? '${widget.rating.toStringAsFixed(1)} • $_shortCategoryBadge'
                                      : AppLocale.tr(
                                          'Destinasi Baru Terverifikasi',
                                          'Newly Verified Destination',
                                        )),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.8,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_displayFacilities.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          _isOpenTrip ? 'Fasilitas Termasuk' : 'Fasilitas Tersedia',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.62),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          children: _displayFacilities.map((fac) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.24),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    alignment: Alignment.center,
                                    child: WisgoFacilityIcon(
                                      facilityName: fac,
                                      size: 13,
                                      fallbackIcon: Icons.check_circle_outline_rounded,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _shortFacilityLabel(fac),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 10),

                      Text(
                        _isOpenTrip ? 'Penyelenggara' : 'Pengusul',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Container(
                            width: 17,
                            height: 17,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.22),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.person_rounded,
                              size: 11,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _isOpenTrip
                                  ? 'Penyelenggara: $proposer'
                                  : 'Diusulkan oleh: $proposer',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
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

          // Footer Hijau Hutan + QR Code (Persis Gambar Kiri)
          Container(
            color: const Color(0xFF103424),
            padding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _isOpenTrip
                        ? 'Gabung & jelajahi bersama di WISGO'
                        : 'Jelajahi tanpa sinyal di WISGO',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.1,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 56,
                  height: 56,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: CustomPaint(
                    painter: WisgoQrCodePainter(
                      data: WisgoQrCodePainter.buildDestinationShareUrl(dest.id),
                      darkColor: const Color(0xFF0E291C),
                      lightColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Template Alternatif 2: Poster Gelap Emas Minang
  Widget _buildDarkGoldPosterCard(DestinationModel dest, String sharerName) {
    return Container(
      width: 316,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF13281E),
            Color(0xFF1F4030),
            Color(0xFF0E1D16),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.goldSoft.withValues(alpha: 0.55),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                color: AppColors.goldSoft,
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                _isOpenTrip ? 'WISGO TRIP GO' : 'WISGO SPOTLIGHT',
                style: const TextStyle(
                  color: AppColors.goldSoft,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.goldSoft.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AppColors.goldSoft.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  '★ ${widget.rating.toStringAsFixed(1)}',
                  style: const TextStyle(
                    color: AppColors.goldSoft,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 205,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  WisgoDestinationImage(
                    source: dest.coverImage,
                    destinationId: dest.id,
                    destinationTitle: dest.name,
                    fit: BoxFit.cover,
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.65),
                        ],
                        stops: const [0.55, 1.0],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 10,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          color: AppColors.goldSoft,
                          size: 14,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${dest.cityRegency} • ${widget.provinceName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            dest.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              height: 1.15,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            dest.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: _isOpenTrip
                ? [
                    _buildDarkStatBox('Biaya / Org', dest.entryFee),
                    const SizedBox(width: 7),
                    _buildDarkStatBox(
                      'Kuota',
                      '${widget.openTrip!.quotaFilled}/${widget.openTrip!.quotaMax} kuota',
                    ),
                    const SizedBox(width: 7),
                    _buildDarkStatBox('Jadwal', widget.openTrip!.departureDate),
                  ]
                : [
                    _buildDarkStatBox(
                      'Sinyal',
                      dest.medanIndicator?.cellularSignal.trim().isNotEmpty == true
                          ? dest.medanIndicator!.cellularSignal.trim()
                          : '-',
                    ),
                    const SizedBox(width: 7),
                    _buildDarkStatBox('Jarak', dest.distanceKm),
                    const SizedBox(width: 7),
                    _buildDarkStatBox('Kategori', _shortCategoryBadge),
                  ],
          ),
          const SizedBox(height: 12),
          Divider(color: AppColors.goldSoft.withValues(alpha: 0.28), height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  _isOpenTrip
                      ? 'Dipandu oleh ${widget.openTrip!.organizer.name}'
                      : 'Direkomendasikan oleh $sharerName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'WISGO APP',
                style: TextStyle(
                  color: AppColors.goldSoft,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDarkStatBox(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.goldSoft.withValues(alpha: 0.9),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
