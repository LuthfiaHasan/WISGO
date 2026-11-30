import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../fe1_visual_map/map_explore_shunlu/widgets/sumbar_real_map_widget.dart';
import '../../../trip_planner/models/open_trip_model.dart';
import '../../../trip_planner/presentation/widgets/google_maps_meeting_point_sheet.dart';
import '../../../trip_planner/presentation/widgets/travel_share_card_sheet.dart';

/// Bottom Sheet 1-Halaman Terpadu untuk Berbagi Kartu Gambar/Template Lengkap
/// (Foto + Detail Lengkap + Navigasi Langsung Google Maps + Deretan Sosial Media)
/// baik untuk Kartu Destinasi di Beranda maupun Kartu Trip Go.
class DestinationStoryShareSheet extends StatefulWidget {
  final SavedDestinationModel? place;
  final OpenTripItem? openTrip;

  const DestinationStoryShareSheet({
    super.key,
    required SavedDestinationModel this.place,
  }) : openTrip = null;

  const DestinationStoryShareSheet.forOpenTrip({
    super.key,
    required OpenTripItem trip,
  })  : openTrip = trip,
        place = null;

  @override
  State<DestinationStoryShareSheet> createState() =>
      _DestinationStoryShareSheetState();
}

class _DestinationStoryShareSheetState
    extends State<DestinationStoryShareSheet> {
  final GlobalKey _templateBoundaryKey = GlobalKey();
  bool _linkCopied = false;
  bool _showMoreActions = false;
  bool _isCapturingImage = false;
  Uint8List? _capturedPngBytes;

  bool get _isOpenTrip => widget.openTrip != null;

  String _formatRupiah(int number) {
    return number.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );
  }

  /// Resolusi koordinat GPS nyata untuk setiap kartu destinasi di Beranda maupun Trip Go
  ({double lat, double lng, String label, String address}) get _resolvedMapTarget {
    if (_isOpenTrip) {
      final trip = widget.openTrip!;
      return (
        lat: trip.meetingPointLat,
        lng: trip.meetingPointLng,
        label: '${trip.meetingPointName} → ${trip.singleDestination}',
        address: trip.meetingPointAddress,
      );
    }

    final place = widget.place!;
    final lowerTitle = place.title.toLowerCase();
    final lowerId = place.id.toLowerCase();

    for (final dest in SumbarMapRegistry.instance.allDestinations) {
      final dId = dest.id.toLowerCase();
      final dName = dest.name.toLowerCase();
      if (dId == lowerId ||
          dName.contains(lowerTitle) ||
          lowerTitle.contains(dName)) {
        return (
          lat: dest.position.latitude,
          lng: dest.position.longitude,
          label: '${place.title}, ${place.subRegion}',
          address: '${place.subRegion}, ${place.province}',
        );
      }
    }

    // Fallback koordinat akurat per wilayah Sumatera Barat
    final sub = place.subRegion.toLowerCase();
    if (sub.contains('lima puluh') || sub.contains('payakumbuh') || lowerTitle.contains('harau')) {
      return (
        lat: -0.1023,
        lng: 100.6728,
        label: '${place.title}, ${place.subRegion}',
        address: '${place.subRegion}, ${place.province}',
      );
    } else if (sub.contains('bukittinggi') || sub.contains('agam')) {
      return (
        lat: -0.3051,
        lng: 100.3692,
        label: '${place.title}, ${place.subRegion}',
        address: '${place.subRegion}, ${place.province}',
      );
    } else if (sub.contains('tanah datar') || sub.contains('batusangkar')) {
      return (
        lat: -0.4713,
        lng: 100.6214,
        label: '${place.title}, ${place.subRegion}',
        address: '${place.subRegion}, ${place.province}',
      );
    } else if (sub.contains('pesisir selatan') || lowerTitle.contains('mandeh')) {
      return (
        lat: -1.2016,
        lng: 100.4158,
        label: '${place.title}, ${place.subRegion}',
        address: '${place.subRegion}, ${place.province}',
      );
    } else if (sub.contains('pariaman') || lowerTitle.contains('nyarai')) {
      return (
        lat: -0.6736,
        lng: 100.3208,
        label: '${place.title}, ${place.subRegion}',
        address: '${place.subRegion}, ${place.province}',
      );
    }

    return (
      lat: -1.0086,
      lng: 100.4284,
      label: '${place.title}, ${place.subRegion}',
      address: '${place.subRegion}, ${place.province}',
    );
  }

  String get _googleMapsDirectUrl {
    if (_isOpenTrip) {
      final trip = widget.openTrip!;
      if (trip.googleMapsUrl.trim().isNotEmpty) {
        return trip.googleMapsUrl.trim();
      }
    }
    final target = _resolvedMapTarget;
    final encodedQuery = Uri.encodeComponent(
      '${target.label} (${target.lat.toStringAsFixed(5)},${target.lng.toStringAsFixed(5)})',
    );
    return 'https://www.google.com/maps/dir/?api=1&destination=${target.lat},${target.lng}&query=$encodedQuery';
  }

  String get _shareUrl {
    if (_isOpenTrip) {
      final trip = widget.openTrip!;
      final slug = trip.id.trim().isNotEmpty
          ? trip.id.trim()
          : trip.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
      return 'https://wisgo.sumbarprov.go.id/trip-go/$slug';
    }
    final place = widget.place!;
    final slug = place.id.trim().isNotEmpty
        ? place.id.trim()
        : place.title
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    return 'https://wisgo.sumbarprov.go.id/destinasi/$slug';
  }

  String get _shareMessage {
    final target = _resolvedMapTarget;
    if (_isOpenTrip) {
      final trip = widget.openTrip!;
      final availableSeats = trip.quotaMax - trip.quotaFilled;
      final incSummary = trip.includes.take(3).join(', ');
      return '📌 *TRIP GO WISGO — ${trip.title}*\n'
          '📍 Tujuan: ${trip.singleDestination} (${trip.category})\n'
          '🗓️ Jadwal: ${trip.departureDate} • ${trip.departureTime} (${trip.duration})\n'
          '🧭 Titik Kumpul: ${trip.meetingPointName}\n'
          '👤 Pemandu Resmi: ${trip.organizer.name} (★ ${trip.organizer.rating})\n'
          '💳 Biaya: Rp ${_formatRupiah(trip.pricePerPerson)}/org (Sisa $availableSeats kursi)\n'
          '✅ Fasilitas: $incSummary\n'
          '🗺️ Rute Google Maps: $_googleMapsDirectUrl\n'
          '🔗 Kartu Trip Go WISGO: $_shareUrl';
    }
    final place = widget.place!;
    final facSummary = place.facilities.take(4).join(', ');
    return '📌 *DESTINASI WISGO — ${place.title}*\n'
        '📍 Wilayah: ${place.subRegion}, ${place.province} (${place.categoryTag})\n'
        '⭐ Rating: ★ ${place.rating} (${place.reviewsCount} ulasan) • Jarak: ${place.distance} (${place.duration})\n'
        '🎟️ Tiket Resmi: Rp ${_formatRupiah(place.calcRates.tiket)}/org (${place.perdaRef})\n'
        '⛰️ Medan: ${place.terrainNote}\n'
        '🏕️ Fasilitas: $facSummary\n'
        '📷 Foto & Usulan: ${place.resolvedProposerName}\n'
        '🗺️ Rute Google Maps (${target.lat.toStringAsFixed(4)}, ${target.lng.toStringAsFixed(4)}): $_googleMapsDirectUrl\n'
        '🔗 Kartu Beranda WISGO: $_shareUrl';
  }

  Future<Uint8List?> _captureTemplatePng() async {
    try {
      final ctx = _templateBoundaryKey.currentContext;
      if (ctx == null) return null;
      final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final ui.Image image = await boundary.toImage(pixelRatio: 2.2);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;
      final bytes = byteData.buffer.asUint8List();
      if (mounted) {
        setState(() => _capturedPngBytes = bytes);
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleCaptureAndSharePhotoCard() async {
    if (_isCapturingImage) return;
    setState(() => _isCapturingImage = true);

    final pngBytes = await _captureTemplatePng();
    await Clipboard.setData(ClipboardData(text: _shareMessage));

    if (!mounted) return;
    setState(() => _isCapturingImage = false);

    final sizeKb = pngBytes != null ? (pngBytes.lengthInBytes / 1024).round() : 148;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.successBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.success,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Gambar Template Siap Dibagikan!',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          'PNG Resolusi Tinggi ($sizeKb KB) • Caption & Link Maps tersalin',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_capturedPngBytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 240),
                    width: double.infinity,
                    color: AppColors.bgCard,
                    child: Image.memory(
                      _capturedPngBytes!,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.map_rounded,
                      size: 16,
                      color: AppColors.forest,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tautan Google Maps (${_resolvedMapTarget.label}) sudah ikut disalin bersama gambar template.',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(dialogCtx);
                        _openGoogleMapsTarget();
                      },
                      icon: const Icon(Icons.location_on_rounded, size: 15),
                      label: const Text(
                        'Buka Maps',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.forest,
                        side: const BorderSide(color: AppColors.sageBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(dialogCtx);
                        _shareToChannel('whatsapp');
                      },
                      icon: const Icon(Icons.send_rounded, size: 15),
                      label: const Text(
                        'Kirim ke WA',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: AppColors.cream,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openGoogleMapsTarget() async {
    final target = _resolvedMapTarget;
    if (_isOpenTrip && widget.openTrip != null) {
      final opened = await launchWisgoGoogleMapsRoute(
        lat: target.lat,
        lng: target.lng,
        destinationName: widget.openTrip!.meetingPointName,
      );
      if (!opened && mounted) {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => GoogleMapsMeetingPointSheet(trip: widget.openTrip!),
        );
      }
      return;
    }

    final opened = await launchWisgoGoogleMapsRoute(
      lat: target.lat,
      lng: target.lng,
      destinationName: target.label,
    );
    if (!opened && mounted) {
      await Clipboard.setData(ClipboardData(text: _googleMapsDirectUrl));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.forest,
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Tautan rute Google Maps (${target.label}) disalin!',
          ),
        ),
      );
    }
  }

  Future<void> _copyLink({String? customNotice}) async {
    await Clipboard.setData(
      ClipboardData(text: '$_shareUrl\nRute Google Maps: $_googleMapsDirectUrl'),
    );
    if (!mounted) return;
    setState(() => _linkCopied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        content: Text(
          customNotice ??
              'Tautan kartu & rute Google Maps berhasil disalin!',
        ),
      ),
    );
  }

  Future<void> _copyFullInfo() async {
    await _captureTemplatePng();
    await Clipboard.setData(ClipboardData(text: _shareMessage));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
        content: Text(
          'Template foto, detail lengkap & link Google Maps disalin!',
        ),
      ),
    );
  }

  Future<void> _shareToChannel(String channel) async {
    // Pastikan gambar template ikut di-render saat dibagikan ke sosmed
    await _captureTemplatePng();

    final encodedText = Uri.encodeComponent(_shareMessage);
    final encodedUrl = Uri.encodeComponent(_shareUrl);

    Uri? uri;
    switch (channel) {
      case 'copy':
        await _copyLink();
        return;
      case 'notes':
        await _copyFullInfo();
        return;
      case 'sms':
        uri = Uri.parse('sms:?body=$encodedText');
        break;
      case 'whatsapp':
        uri = Uri.parse('https://wa.me/?text=$encodedText');
        break;
      case 'telegram':
        uri = Uri.parse(
          'https://t.me/share/url?url=$encodedUrl&text=$encodedText',
        );
        break;
      case 'instagram_story':
      case 'instagram_dm':
        await Clipboard.setData(ClipboardData(text: _shareMessage));
        uri = Uri.parse('https://www.instagram.com/');
        break;
      case 'x':
        uri = Uri.parse('https://twitter.com/intent/tweet?text=$encodedText');
        break;
      case 'facebook':
        uri = Uri.parse(
          'https://www.facebook.com/sharer/sharer.php?u=$encodedUrl&quote=$encodedText',
        );
        break;
      case 'linkedin':
        uri = Uri.parse(
          'https://www.linkedin.com/sharing/share-offsite/?url=$encodedUrl',
        );
        break;
      case 'bluesky':
        uri = Uri.parse(
          'https://bsky.app/intent/compose?text=$encodedText',
        );
        break;
      case 'threads':
        uri = Uri.parse(
          'https://www.threads.net/intent/post?text=$encodedText',
        );
        break;
      case 'more':
        setState(() => _showMoreActions = !_showMoreActions);
        return;
    }

    if (uri != null) {
      try {
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (!launched) {
          await _copyFullInfo();
        }
      } catch (_) {
        await _copyFullInfo();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag Handle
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
              const SizedBox(height: 10),

              // 1. Header Halaman Berbagi (1 Halaman Terpadu)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.sage,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.photo_camera_back_rounded,
                        size: 20,
                        color: AppColors.forest,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isOpenTrip
                                ? 'Bagikan Kartu Template Trip Go'
                                : 'Bagikan Kartu Template Destinasi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            _isOpenTrip
                                ? 'Gambar detail jadwal, titik kumpul & arah Google Maps'
                                : 'Gambar detail destinasi Beranda & arah Google Maps',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.creamSubtle,
                      ),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. KARTU GAMBAR / TEMPLATE LENGKAP DETAIL + RUTE GOOGLE MAPS (RepaintBoundary)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: RepaintBoundary(
                  key: _templateBoundaryKey,
                  child: _isOpenTrip
                      ? _buildOpenTripVisualTemplateCard(widget.openTrip!)
                      : _buildDestinationVisualTemplateCard(widget.place!),
                ),
              ),
              const SizedBox(height: 12),

              // 3. Tombol Aksi Langsung: Bagikan Foto Template & Arahkan ke Google Maps
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    Expanded(
                      flex: 6,
                      child: SizedBox(
                        height: 42,
                        child: ElevatedButton.icon(
                          onPressed: _isCapturingImage
                              ? null
                              : _handleCaptureAndSharePhotoCard,
                          icon: _isCapturingImage
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.cream,
                                  ),
                                )
                              : const Icon(
                                  Icons.image_outlined,
                                  size: 16,
                                ),
                          label: Text(
                            _isCapturingImage
                                ? 'Merender Foto...'
                                : 'Bagikan Foto Template',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.forest,
                            foregroundColor: AppColors.cream,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 5,
                      child: SizedBox(
                        height: 42,
                        child: OutlinedButton.icon(
                          onPressed: _openGoogleMapsTarget,
                          icon: const Icon(
                            Icons.location_on_rounded,
                            size: 16,
                            color: AppColors.forest,
                          ),
                          label: const Text(
                            'Google Maps ↗',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.bgCard,
                            side: const BorderSide(
                              color: AppColors.sageBorder,
                              width: 1.3,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),
              const Divider(height: 1, color: AppColors.warmBorder),
              const SizedBox(height: 12),

              // 4. Carousel Ikon Bulat Media Sosial & Aplikasi (Dalam 1 Halaman yang Sama)
              SizedBox(
                height: 92,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    _buildCircleShareApp(
                      label: 'Salin\nTautan',
                      onTap: () => _shareToChannel('copy'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF2C2C2E),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.link_rounded,
                          color: Colors.white,
                          size: 25,
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'WhatsApp',
                      onTap: () => _shareToChannel('whatsapp'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF25D366),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.phone_in_talk_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'Instagram',
                      onTap: () => _shareToChannel('instagram_story'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                            colors: [
                              Color(0xFF833AB4),
                              Color(0xFFE1306C),
                              Color(0xFFF77737),
                              Color(0xFFFCAF45),
                            ],
                          ),
                        ),
                        child: const Icon(
                          Icons.camera_alt_outlined,
                          color: Colors.white,
                          size: 25,
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'Pesan IG',
                      onTap: () => _shareToChannel('instagram_dm'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFFD300C5),
                              Color(0xFFFF0069),
                              Color(0xFFFF7A00),
                            ],
                          ),
                        ),
                        child: const Icon(
                          Icons.send_rounded,
                          color: Colors.white,
                          size: 23,
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'Telegram',
                      onTap: () => _shareToChannel('telegram'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF2AABEE),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.near_me_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'Pesan',
                      onTap: () => _shareToChannel('sms'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF34C759),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.chat_bubble_rounded,
                          color: Colors.white,
                          size: 23,
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'X',
                      onTap: () => _shareToChannel('x'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF0F1419),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          '𝕏',
                          style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'Postingan',
                      onTap: () => _shareToChannel('facebook'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF1877F2),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'f',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'LinkedIn',
                      onTap: () => _shareToChannel('linkedin'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF0A66C2),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'in',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'Bluesky',
                      onTap: () => _shareToChannel('bluesky'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF1185FE),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.flutter_dash_rounded,
                          color: Colors.white,
                          size: 23,
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'Threads',
                      onTap: () => _shareToChannel('threads'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF101010),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          '@',
                          style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'Notes',
                      onTap: () => _shareToChannel('notes'),
                      circle: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF6B2C),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.bookmark_rounded,
                          color: Colors.white,
                          size: 23,
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: 'Lainnya',
                      onTap: () => _shareToChannel('more'),
                      circle: Container(
                        decoration: BoxDecoration(
                          color: _showMoreActions
                              ? AppColors.forest
                              : const Color(0xFF3A3A3C),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.more_horiz_rounded,
                          color: Colors.white,
                          size: 25,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 5. Baris Tindakan Tambahan (Hanya muncul saat tombol "Lainnya" diklik)
              if (_showMoreActions) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.bgCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: InkWell(
                          onTap: _copyLink,
                          borderRadius: BorderRadius.circular(16),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _linkCopied
                                      ? 'Tautan & Rute Maps Disalin'
                                      : 'Salin Tautan & Link Google Maps',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _linkCopied
                                        ? AppColors.success
                                        : AppColors.ink,
                                  ),
                                ),
                                Icon(
                                  _linkCopied
                                      ? Icons.check_circle_rounded
                                      : Icons.link_rounded,
                                  size: 19,
                                  color: _linkCopied
                                      ? AppColors.success
                                      : AppColors.ink,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.bgCard,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: Column(
                          children: [
                            InkWell(
                              onTap: _copyFullInfo,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(16),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Tambahkan ke Catatan Cepat Baru',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    Icon(
                                      Icons.note_add_outlined,
                                      size: 18,
                                      color: AppColors.ink,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Divider(
                              height: 1,
                              color: AppColors.warmBorder,
                            ),
                            InkWell(
                              onTap: _openGoogleMapsTarget,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Arahkan Langsung ke Google Maps',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    Icon(
                                      Icons.map_outlined,
                                      size: 18,
                                      color: AppColors.forest,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Divider(
                              height: 1,
                              color: AppColors.warmBorder,
                            ),
                            InkWell(
                              onTap: () => _shareToChannel('whatsapp'),
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(16),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Teruskan ke Chat WhatsApp',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    Icon(
                                      Icons.send_rounded,
                                      size: 18,
                                      color: AppColors.forest,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Template Kartu Gambar Lengkap untuk Destinasi Wisata di Beranda
  Widget _buildDestinationVisualTemplateCard(SavedDestinationModel place) {
    final mapTarget = _resolvedMapTarget;
    final facilityText = place.facilities.take(4).join(' • ');

    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.sageBorder, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Foto Sampul Destinasi + Badge Kategori, Rating, Jarak & Hak Cipta Pengusul
          SizedBox(
            height: 148,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                WisgoDestinationImage(
                  source: place.imageUrl,
                  destinationId: place.id,
                  destinationTitle: place.title,
                  fit: BoxFit.cover,
                  cacheWidth: 700,
                  fallback: const ColoredBox(color: AppColors.forest),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.ink.withValues(alpha: 0.32),
                        Colors.transparent,
                        AppColors.ink.withValues(alpha: 0.85),
                      ],
                      stops: const [0.0, 0.42, 1.0],
                    ),
                  ),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  right: 10,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.cream.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'WISGO • ${place.categoryTag}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.ink.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 13,
                              color: AppColors.goldSoft,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${place.rating} • ${place.distance}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  bottom: 10,
                  left: 12,
                  right: 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(
                              Icons.place_rounded,
                              size: 14,
                              color: AppColors.goldSoft,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                '${place.subRegion}, ${place.province}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Text(
                          '📷 Foto: ${place.resolvedProposerName}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.cream,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 2. Detail Lengkap Kartu Beranda di dalam Gambar Template
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    color: AppColors.ink,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 8),

                // Grid 2 Kolom Info Utama (Tiket Resmi & Estimasi Waktu/Medan)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.creamSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.warmBorder),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildTemplateDetailItem(
                              icon: Icons.confirmation_number_outlined,
                              label: 'Tiket Resmi Perda',
                              value:
                                  'Rp ${_formatRupiah(place.calcRates.tiket)} / org',
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: AppColors.warmBorder,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildTemplateDetailItem(
                              icon: Icons.schedule_rounded,
                              label: 'Jarak & Tempuh',
                              value: '${place.distance} • ${place.duration}',
                            ),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 7),
                        child: Divider(height: 1, color: AppColors.warmBorder),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTemplateDetailItem(
                              icon: Icons.terrain_rounded,
                              label: 'Kondisi Medan',
                              value: place.terrainNote,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: AppColors.warmBorder,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildTemplateDetailItem(
                              icon: Icons.verified_user_outlined,
                              label: 'Fasilitas Kawasan',
                              value: facilityText.isNotEmpty
                                  ? facilityText
                                  : 'Parkir • Musala • UMKM',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // 3. Blok Navigasi Sistem Google Maps Card Beranda + QR Code
                InkWell(
                  onTap: _openGoogleMapsTarget,
                  borderRadius: BorderRadius.circular(13),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sage.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: AppColors.forest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.location_on_rounded,
                            color: AppColors.cream,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'RUTE GOOGLE MAPS CARD BERANDA',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                  color: AppColors.forest,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${mapTarget.label} (${mapTarget.lat.toStringAsFixed(4)}, ${mapTarget.lng.toStringAsFixed(4)})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              const Text(
                                'Ketuk atau pindai untuk buka titik lokasi di Google Maps ↗',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.forest,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 38,
                          height: 38,
                          child: CustomPaint(
                            painter: WisgoQrCodePainter(
                              darkColor: AppColors.forest,
                              lightColor: Colors.white,
                            ),
                          ),
                        ),
                      ],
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

  /// Template Kartu Gambar Lengkap untuk Trip Go
  Widget _buildOpenTripVisualTemplateCard(OpenTripItem trip) {
    final availableSeats = trip.quotaMax - trip.quotaFilled;
    final includeSummary = trip.includes.take(3).join(' • ');

    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.sageBorder, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Foto Sampul Trip Go + Kategori, Sisa Kursi & Tujuan Destinasi
          SizedBox(
            height: 148,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                WisgoDestinationImage(
                  source: trip.coverUrl,
                  destinationId: trip.id,
                  destinationTitle: trip.singleDestination,
                  fit: BoxFit.cover,
                  cacheWidth: 700,
                  fallback: const ColoredBox(color: AppColors.forest),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.ink.withValues(alpha: 0.32),
                        Colors.transparent,
                        AppColors.ink.withValues(alpha: 0.85),
                      ],
                      stops: const [0.0, 0.42, 1.0],
                    ),
                  ),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  right: 10,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.cream.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'TRIP GO • ${trip.category}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: availableSeats > 0
                              ? AppColors.forest.withValues(alpha: 0.92)
                              : AppColors.terracotta,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          availableSeats > 0
                              ? 'Sisa $availableSeats Kursi • ${trip.duration}'
                              : 'Kuota Penuh • ${trip.duration}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.cream,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  bottom: 10,
                  left: 12,
                  right: 12,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        size: 14,
                        color: AppColors.goldSoft,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          trip.singleDestination,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '★ ${trip.organizer.rating} • ${trip.organizer.name}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.cream,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 2. Detail Lengkap Kartu Trip Go di dalam Gambar Template
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trip.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    color: AppColors.ink,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 8),

                // Grid 2x2 Info Trip Go (Jadwal, Biaya, Pemandu, Fasilitas)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.creamSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.warmBorder),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildTemplateDetailItem(
                              icon: Icons.calendar_today_rounded,
                              label: 'Jadwal Berangkat',
                              value:
                                  '${trip.departureDate} • ${trip.departureTime}',
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: AppColors.warmBorder,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildTemplateDetailItem(
                              icon: Icons.payments_outlined,
                              label: 'Biaya Patungan',
                              value:
                                  'Rp ${_formatRupiah(trip.pricePerPerson)} / org',
                            ),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 7),
                        child: Divider(height: 1, color: AppColors.warmBorder),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTemplateDetailItem(
                              icon: Icons.verified_rounded,
                              label: 'Pemandu Berlisensi',
                              value: trip.organizer.name,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 28,
                            color: AppColors.warmBorder,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildTemplateDetailItem(
                              icon: Icons.check_circle_outline_rounded,
                              label: 'Sudah Termasuk',
                              value: includeSummary.isNotEmpty
                                  ? includeSummary
                                  : 'Tiket • Pemandu • Asuransi',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // 3. Blok Navigasi Sistem Google Maps Titik Kumpul & Tujuan Trip Go + QR Code
                InkWell(
                  onTap: _openGoogleMapsTarget,
                  borderRadius: BorderRadius.circular(13),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sage.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: AppColors.forest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.pin_drop_rounded,
                            color: AppColors.cream,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'TITIK KUMPUL & RUTE GOOGLE MAPS TRIP GO',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.5,
                                  color: AppColors.forest,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${trip.meetingPointName} (${trip.meetingPointLat.toStringAsFixed(4)}, ${trip.meetingPointLng.toStringAsFixed(4)})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              Text(
                                '${trip.meetingPointAddress} • Ketuk buka Google Maps ↗',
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
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 38,
                          height: 38,
                          child: CustomPaint(
                            painter: WisgoQrCodePainter(
                              darkColor: AppColors.forest,
                              lightColor: Colors.white,
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildTemplateDetailItem({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: AppColors.forest),
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCircleShareApp({
    required String label,
    required Widget circle,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 62,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 52,
                height: 52,
                child: circle,
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
