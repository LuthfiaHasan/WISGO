import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../trip_planner/models/open_trip_model.dart';

/// Bottom Sheet Berbagi Lokasi Wisata & Trip Go bergaya Native Modern Share Sheet
/// (Horizontal Carousel: Salin Tautan, WhatsApp, Instagram, Telegram, Pesan, X,
/// Facebook, LinkedIn, Threads, Lainnya + Baris Tindakan Cepat).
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
  bool _linkCopied = false;
  bool _showMoreActions = false;

  bool get _isOpenTrip => widget.openTrip != null;

  String get _displayTitle =>
      _isOpenTrip ? widget.openTrip!.title : widget.place!.title;

  String get _displaySubtitle => _isOpenTrip
      ? 'wisgo.sumbarprov.go.id • ${widget.openTrip!.singleDestination} • ${widget.openTrip!.organizer.name}'
      : 'wisgo.sumbarprov.go.id • Foto: ${widget.place!.resolvedProposerName}';

  String get _displayImageUrl =>
      _isOpenTrip ? widget.openTrip!.coverUrl : widget.place!.imageUrl;

  String get _displayId =>
      _isOpenTrip ? widget.openTrip!.id : widget.place!.id;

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
    if (_isOpenTrip) {
      final trip = widget.openTrip!;
      return 'Yuk gabung Trip Go "${trip.title}" (${trip.singleDestination}) di WISGO!\n'
          'Jadwal: ${trip.departureDate} • ${trip.departureTime} • Pemandu: ${trip.organizer.name} (★ ${trip.organizer.rating})\n'
          '$_shareUrl';
    }
    final place = widget.place!;
    return 'Jelajahi ${place.title} (${place.subRegion}) di WISGO!\n'
        'Rating ★ ${place.rating} • Foto & Usulan: ${place.resolvedProposerName}\n'
        '$_shareUrl';
  }

  Future<void> _copyLink({String? customNotice}) async {
    await Clipboard.setData(ClipboardData(text: _shareUrl));
    if (!mounted) return;
    setState(() => _linkCopied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        content: Text(customNotice ?? 'Tautan lokasi wisata berhasil disalin!'),
      ),
    );
  }

  Future<void> _copyFullInfo() async {
    await Clipboard.setData(ClipboardData(text: _shareMessage));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
        content: Text('Info lengkap & tautan destinasi disalin ke catatan!'),
      ),
    );
  }

  Future<void> _shareToChannel(String channel) async {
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
        await Clipboard.setData(ClipboardData(text: _shareUrl));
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
          await _copyLink(
            customNotice: 'Tautan disalin untuk dibagikan ke aplikasi.',
          );
        }
      } catch (_) {
        await _copyLink(
          customNotice: 'Tautan disalin untuk dibagikan ke aplikasi.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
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
              const SizedBox(height: 12),

              // 1. Header Ringkas Destinasi / Trip Go yang Dibagikan
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: WisgoDestinationImage(
                          source: _displayImageUrl,
                          destinationId: _displayId,
                          destinationTitle: _displayTitle,
                          fit: BoxFit.cover,
                          cacheWidth: 200,
                          fallback: const ColoredBox(color: AppColors.forest),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _displaySubtitle,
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
                    const SizedBox(width: 8),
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
              const SizedBox(height: 14),
              const Divider(height: 1, color: AppColors.warmBorder),
              const SizedBox(height: 16),

              // 2. Carousel Ikon Bulat Media Sosial & Aplikasi (Persis Referensi Gambar)
              SizedBox(
                height: 96,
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
                          size: 26,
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
                          size: 25,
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
                          size: 26,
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
                          size: 24,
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
                          size: 25,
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
                          size: 24,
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
                            fontSize: 24,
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
                            fontSize: 30,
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
                            fontSize: 21,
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
                          size: 24,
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
                            fontSize: 24,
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
                          size: 24,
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
                          size: 26,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 3. Baris Tindakan Cepat (Hanya muncul saat tombol "Lainnya" diklik)
              if (_showMoreActions) ...[
                const SizedBox(height: 12),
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
                              vertical: 14,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _linkCopied
                                      ? 'Tautan Berhasil Disalin'
                                      : 'Salin Tautan',
                                  style: TextStyle(
                                    fontSize: 13.5,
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
                                  size: 20,
                                  color: _linkCopied
                                      ? AppColors.success
                                      : AppColors.ink,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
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
                                  vertical: 13,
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
                                      size: 19,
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
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 13,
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
                width: 54,
                height: 54,
                child: circle,
              ),
              const SizedBox(height: 6),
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
