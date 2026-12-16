import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:rancakin_mobile/core/security/input_security.dart';

import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../../core/widgets/wisgo_facility_icon.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../fe1_visual_map/map_explore_shunlu/widgets/sumbar_real_map_widget.dart';
import '../../../fe1_visual_map/models/destination_model.dart';
import '../../../fe1_visual_map/virtual_tour_360/virtual_tour_360_screen.dart';
import '../../../trip_planner/models/open_trip_model.dart';
import '../../../trip_planner/presentation/widgets/destination_panorama_sheet.dart';
import '../../../trip_planner/presentation/widgets/google_maps_meeting_point_sheet.dart';

/// Bottom Sheet Berbagi (1 Halaman Bersih):
/// Menampilkan Kartu persis tampilan Beranda (Gambar Kedua) / Kartu Trip Go
/// lengkap dengan tombol Panorama 360°, arah Google Maps, dan kredit Foto Pengusul,
/// diikuti deretan ikon bulat sosial media.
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
  final GlobalKey _cardBoundaryKey = GlobalKey();
  bool _linkCopied = false;
  bool _showMoreActions = false;
  bool _isCapturing = false;

  bool get _isOpenTrip => widget.openTrip != null;

  String _formatRupiah(int number) {
    return number.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );
  }

  ({double lat, double lng, String label}) get _resolvedMapTarget {
    if (_isOpenTrip) {
      final trip = widget.openTrip!;
      return (
        lat: trip.meetingPointLat,
        lng: trip.meetingPointLng,
        label: '${trip.meetingPointName} (${trip.singleDestination})',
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
        );
      }
    }

    final sub = place.subRegion.toLowerCase();
    if (sub.contains('lima puluh') ||
        sub.contains('payakumbuh') ||
        lowerTitle.contains('harau')) {
      return (
        lat: -0.1023,
        lng: 100.6728,
        label: '${place.title}, ${place.subRegion}',
      );
    } else if (sub.contains('bukittinggi') || sub.contains('agam')) {
      return (
        lat: -0.3051,
        lng: 100.3692,
        label: '${place.title}, ${place.subRegion}',
      );
    } else if (sub.contains('tanah datar') || sub.contains('batusangkar')) {
      return (
        lat: -0.4713,
        lng: 100.6214,
        label: '${place.title}, ${place.subRegion}',
      );
    } else if (sub.contains('pesisir selatan') ||
        lowerTitle.contains('mandeh')) {
      return (
        lat: -1.2016,
        lng: 100.4158,
        label: '${place.title}, ${place.subRegion}',
      );
    } else if (sub.contains('pariaman') || lowerTitle.contains('nyarai')) {
      return (
        lat: -0.6736,
        lng: 100.3208,
        label: '${place.title}, ${place.subRegion}',
      );
    }

    return (
      lat: -1.0086,
      lng: 100.4284,
      label: '${place.title}, ${place.subRegion}',
    );
  }

  String get _googleMapsDirectUrl {
    if (_isOpenTrip && widget.openTrip!.googleMapsUrl.trim().isNotEmpty) {
      return widget.openTrip!.googleMapsUrl.trim();
    }
    final target = _resolvedMapTarget;
    return 'https://www.google.com/maps/dir/?api=1&destination=${target.lat},${target.lng}';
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
        : place.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    return 'https://wisgo.sumbarprov.go.id/destinasi/$slug';
  }

  String get _shareMessage {
    if (_isOpenTrip) {
      final trip = widget.openTrip!;
      return '${trip.title} (${trip.singleDestination})\n'
          'Jadwal: ${trip.departureDate} • ${trip.departureTime}\n'
          'Titik Kumpul: ${trip.meetingPointName}\n'
          'Pemandu: ${trip.organizer.name} (★ ${trip.organizer.rating}) • Rp ${_formatRupiah(trip.pricePerPerson)}/org\n'
          'Google Maps: $_googleMapsDirectUrl\n'
          '$_shareUrl';
    }
    final place = widget.place!;
    return '${place.title} (${place.subRegion})\n'
        'Rating ★ ${place.rating} • Foto: ${place.resolvedProposerName}\n'
        'Google Maps: $_googleMapsDirectUrl\n'
        '$_shareUrl';
  }

  Future<Uint8List?> _captureCardPng() async {
    try {
      final ctx = _cardBoundaryKey.currentContext;
      if (ctx == null) return null;
      final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final ui.Image image = await boundary.toImage(pixelRatio: 2.2);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleSaveCardImage() async {
    if (_isCapturing) return;
    setState(() => _isCapturing = true);
    await _captureCardPng();
    await Clipboard.setData(ClipboardData(text: _shareMessage));
    if (!mounted) return;
    setState(() => _isCapturing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        content: Text(
          AppLocale.tr(
            'Gambar kartu & tautan Google Maps siap dibagikan!',
            'Card image & Google Maps link are ready to share!',
          ),
        ),
      ),
    );
  }

  Future<void> _openGoogleMaps() async {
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
            AppLocale.tr(
              'Tautan Google Maps berhasil disalin!',
              'Google Maps link copied!',
            ),
          ),
        ),
      );
    }
  }

  void _open360Preview() {
    if (_isOpenTrip && widget.openTrip != null) {
      final trip = widget.openTrip!;
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => DestinationPanoramaSheet(
          destinationName: trip.singleDestination,
          panoramaImageUrl: trip.coverUrl,
        ),
      );
      return;
    }
    final place = widget.place!;
    final target = _resolvedMapTarget;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VirtualTour360Screen(
          destination: DestinationModel(
            id: place.id,
            name: place.title,
            category: place.natureType == 'ALL' ? 'Alam' : place.natureType,
            cityRegency: place.subRegion,
            proposerName: place.resolvedProposerName,
            province: place.province,
            description: place.terrainNote,
            latitude: target.lat,
            longitude: target.lng,
            coverImage: place.imageUrl,
            crowdLevel: 'Sedang',
          ),
        ),
      ),
    );
  }

  Future<void> _copyLink({String? customNotice}) async {
    await Clipboard.setData(
      ClipboardData(text: '$_shareUrl\nGoogle Maps: $_googleMapsDirectUrl'),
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
              AppLocale.tr(
                'Tautan & rute Google Maps berhasil disalin!',
                'Link & Google Maps route copied!',
              ),
        ),
      ),
    );
  }

  Future<void> _copyFullInfo() async {
    await _captureCardPng();
    await Clipboard.setData(ClipboardData(text: _shareMessage));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        content: Text(
          AppLocale.tr(
            'Info lengkap & tautan Google Maps disalin ke catatan!',
            'Full details & Google Maps link copied to clipboard!',
          ),
        ),
      ),
    );
  }

  Future<void> _shareToChannel(String channel) async {
    await _captureCardPng();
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
      final launched = await InputSecurity.safeLaunchExternalUri(
        uri,
        mode: LaunchMode.externalApplication,
        allowedSchemes: const {'https', 'http'},
      );
      if (!launched) {
        await _copyLink(
          customNotice: AppLocale.tr(
            'Tautan disalin untuk dibagikan ke aplikasi.',
            'Link copied to share with other apps.',
          ),
        );
      }
    }
  }

  IconData _facilityFallbackIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('parkir')) return Icons.local_parking_rounded;
    if (lower.contains('toilet') || lower.contains('bilas')) {
      return Icons.wc_rounded;
    }
    if (lower.contains('kuliner') ||
        lower.contains('warung') ||
        lower.contains('makan')) {
      return Icons.restaurant_rounded;
    }
    if (lower.contains('musholla') || lower.contains('masjid')) {
      return Icons.mosque_rounded;
    }
    if (lower.contains('trekking') || lower.contains('jalur')) {
      return Icons.hiking_rounded;
    }
    return Icons.check_circle_outline_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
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

              // Header Ringkas
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _isOpenTrip
                          ? AppLocale.tr('Bagikan Trip Go', 'Share Trip Go')
                          : AppLocale.tr('Bagikan Destinasi', 'Share Destination'),
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          onPressed:
                              _isCapturing ? null : _handleSaveCardImage,
                          icon: const Icon(
                            Icons.download_rounded,
                            size: 15,
                            color: AppColors.forest,
                          ),
                          label: Text(
                            AppLocale.tr('Simpan Gambar', 'Save Image'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            backgroundColor: AppColors.sage,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.creamSubtle,
                            minimumSize: const Size(32, 32),
                            padding: EdgeInsets.zero,
                          ),
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Pratinjau Kartu Persis Tampilan Kedua (Beranda Card / Trip Go Card)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: RepaintBoundary(
                  key: _cardBoundaryKey,
                  child: _isOpenTrip
                      ? _buildTripGoShareCard(widget.openTrip!)
                      : _buildBerandaStyleShareCard(widget.place!),
                ),
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: AppColors.warmBorder),
              const SizedBox(height: 14),

              // Carousel Ikon Bulat Media Sosial
              SizedBox(
                height: 92,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    _buildCircleShareApp(
                      label: AppLocale.tr('Salin\nTautan', 'Copy\nLink'),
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
                      label: AppLocale.tr('Pesan IG', 'IG DM'),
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
                      label: AppLocale.tr('Pesan', 'Message'),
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
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    _buildCircleShareApp(
                      label: AppLocale.tr('Postingan', 'Post'),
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
                            fontWeight: FontWeight.w800,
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
                            fontWeight: FontWeight.w800,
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
                            fontWeight: FontWeight.w800,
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
                      label: AppLocale.tr('Lainnya', 'More'),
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

              // Baris Tindakan Cepat (Hanya muncul saat tombol "Lainnya" diklik)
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
                                      ? AppLocale.tr('Tautan Berhasil Disalin', 'Link Copied')
                                      : AppLocale.tr('Salin Tautan', 'Copy Link'),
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
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      AppLocale.tr(
                                        'Tambahkan ke Catatan Cepat Baru',
                                        'Copy to Quick Notes',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    const Icon(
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
                              onTap: () => _shareToChannel('whatsapp'),
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(16),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      AppLocale.tr(
                                        'Teruskan ke Chat WhatsApp',
                                        'Forward to WhatsApp Chat',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    const Icon(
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

  /// Kartu Destinasi persis gaya Gambar Kedua (Beranda Card):
  /// Foto + Rating/Jarak + Judul + Lokasi + Foto Pengusul + 5 Ikon Fasilitas + Tombol Panorama 360° & Google Maps
  Widget _buildBerandaStyleShareCard(SavedDestinationModel place) {
    final distText =
        '${place.distanceKm.toStringAsFixed(place.distanceKm.truncateToDouble() == place.distanceKm ? 0 : 1)} km';
    const cardBg = Color(0xFFFFFCF7);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder.withValues(alpha: 0.9)),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                  cacheWidth: 640,
                  fallback: const ColoredBox(color: AppColors.sage),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.ink.withValues(alpha: 0.24),
                          Colors.transparent,
                          cardBg.withValues(alpha: 0.85),
                          cardBg,
                        ],
                        stops: const [0.0, 0.42, 0.84, 1.0],
                      ),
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
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.ink.withValues(alpha: 0.58),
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
                              '${place.rating} • $distText',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.ink.withValues(alpha: 0.58),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.camera_alt_outlined,
                              size: 12,
                              color: AppColors.goldSoft,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              AppLocale.tr(
                                'Foto: ${place.resolvedProposerName}',
                                'Photo: ${place.resolvedProposerName}',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    height: 1.22,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_rounded,
                      size: 13,
                      color: AppColors.brush,
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        place.subRegion,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                SizedBox(
                  height: 30,
                  child: Row(
                    children: List.generate(
                      place.facilities.take(5).length,
                      (fIdx) {
                        final fac = place.facilities[fIdx];
                        final totalFac = place.facilities.take(5).length;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: fIdx == totalFac - 1 ? 0 : 5,
                            ),
                            child: Container(
                              height: 30,
                              decoration: BoxDecoration(
                                color: AppColors.creamSubtle,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: AppColors.warmBorder,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: WisgoFacilityIcon(
                                facilityName: fac,
                                size: 18,
                                fallbackIcon: _facilityFallbackIcon(fac),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: OutlinedButton(
                          onPressed: _open360Preview,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.creamSubtle,
                            foregroundColor: AppColors.forest,
                            side: const BorderSide(color: AppColors.sageBorder),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'Panorama 360°',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: ElevatedButton.icon(
                          onPressed: _openGoogleMaps,
                          icon: const Icon(
                            Icons.location_on_rounded,
                            size: 14,
                          ),
                          label: const Text(
                            'Google Maps ↗',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.forest,
                            foregroundColor: AppColors.cream,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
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
    );
  }

  /// Kartu Trip Go bersih sesuai tampilan asli Kartu Trip Go + tombol 360° & Google Maps
  Widget _buildTripGoShareCard(OpenTripItem trip) {
    final availableSeats = trip.quotaMax - trip.quotaFilled;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 142,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                WisgoDestinationImage(
                  source: trip.coverUrl,
                  destinationId: trip.id,
                  destinationTitle: trip.singleDestination,
                  fit: BoxFit.cover,
                  cacheWidth: 640,
                  fallback: const ColoredBox(color: AppColors.forest),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.ink.withValues(alpha: 0.22),
                        Colors.transparent,
                        AppColors.ink.withValues(alpha: 0.78),
                      ],
                      stops: const [0.0, 0.45, 1.0],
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
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.cream.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          AppLocale.translateCategory(trip.category),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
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
                              ? AppLocale.tr(
                                  'Sisa $availableSeats Kuota',
                                  '$availableSeats Spots Left',
                                )
                              : AppLocale.tr('Penuh', 'Full'),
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
                Positioned(
                  bottom: 10,
                  left: 12,
                  right: 12,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        size: 14,
                        color: AppColors.sage,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          trip.singleDestination,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          trip.duration,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trip.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_rounded,
                      size: 13,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${trip.departureDate} • ${trip.departureTime}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.pin_drop_outlined,
                      size: 14,
                      color: AppColors.brush,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        AppLocale.tr(
                          'Titik Kumpul: ${trip.meetingPointName}',
                          'Meeting Point: ${trip.meetingPointName}',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.verified_rounded,
                            size: 14,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '${trip.organizer.name} • ★ ${trip.organizer.rating}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      AppLocale.tr(
                        'Rp ${_formatRupiah(trip.pricePerPerson)} / org',
                        'Rp ${_formatRupiah(trip.pricePerPerson)} / pax',
                      ),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: OutlinedButton(
                          onPressed: _open360Preview,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.creamSubtle,
                            foregroundColor: AppColors.forest,
                            side: const BorderSide(color: AppColors.sageBorder),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'Panorama 360°',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: ElevatedButton.icon(
                          onPressed: _openGoogleMaps,
                          icon: const Icon(
                            Icons.location_on_rounded,
                            size: 14,
                          ),
                          label: const Text(
                            'Google Maps ↗',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.forest,
                            foregroundColor: AppColors.cream,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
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
