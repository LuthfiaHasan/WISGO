import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../trip_planner/utils/organizer_media_helper.dart';

/// Modal Berbagi Lokasi Wisata ke WhatsApp, Instagram, Telegram, X, Facebook, atau Salin Link
/// lengkap dengan pratinjau kartu destinasi dan kredit pengusul/hak cipta foto.
class DestinationStoryShareSheet extends StatefulWidget {
  final SavedDestinationModel place;

  const DestinationStoryShareSheet({
    super.key,
    required this.place,
  });

  @override
  State<DestinationStoryShareSheet> createState() =>
      _DestinationStoryShareSheetState();
}

class _DestinationStoryShareSheetState
    extends State<DestinationStoryShareSheet> {
  final GlobalKey _repaintKey = GlobalKey();
  late final TextEditingController _noteCtrl;
  bool _isSavingPhoto = false;
  bool _linkCopied = false;

  String get _shareUrl {
    final slug = widget.place.id.trim().isNotEmpty
        ? widget.place.id.trim()
        : widget.place.title
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    return 'https://wisgo.sumbarprov.go.id/destinasi/$slug';
  }

  String get _shareMessage {
    final customNote = _noteCtrl.text.trim();
    return '${customNote.isNotEmpty ? '$customNote\n\n' : ''}'
        '📍 ${widget.place.title} (${widget.place.subRegion})\n'
        '⭐ Rating ${widget.place.rating} • ${widget.place.natureType}\n'
        '📷 Foto & Usulan: ${widget.place.resolvedProposerName}\n'
        '🔗 $_shareUrl';
  }

  @override
  void initState() {
    super.initState();
    _noteCtrl = TextEditingController(
      text: 'Yuk liburan bareng ke ${widget.place.title} di Sumatera Barat!',
    );
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<Uint8List?> _captureStoryPng() async {
    try {
      final boundary = _repaintKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final ui.Image image = await boundary.toImage(pixelRatio: 2.2);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleDownloadPhoto() async {
    setState(() => _isSavingPhoto = true);
    final pngBytes = await _captureStoryPng();
    if (!mounted) return;

    final slug = widget.place.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final fileName = 'wisgo_$slug.png';

    if (pngBytes != null && pngBytes.isNotEmpty) {
      await downloadStoryPngFile(pngBytes: pngBytes, fileName: fileName);
    }

    if (!mounted) return;
    setState(() => _isSavingPhoto = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        content: Text('Kartu foto "$fileName" berhasil disimpan.'),
      ),
    );
  }

  Future<void> _copyShareLink() async {
    await Clipboard.setData(ClipboardData(text: _shareMessage));
    if (!mounted) return;
    setState(() => _linkCopied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        content: Text('Link & info lokasi berhasil disalin!'),
      ),
    );
  }

  Future<void> _shareToSocial(String platform) async {
    final encodedText = Uri.encodeComponent(_shareMessage);
    final encodedUrl = Uri.encodeComponent(_shareUrl);

    Uri? targetUri;
    switch (platform) {
      case 'whatsapp':
        targetUri = Uri.parse('https://wa.me/?text=$encodedText');
        break;
      case 'instagram':
        await Clipboard.setData(ClipboardData(text: _shareMessage));
        final pngBytes = await _captureStoryPng();
        if (pngBytes != null && pngBytes.isNotEmpty) {
          final slug = widget.place.id.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
          await downloadStoryPngFile(
            pngBytes: pngBytes,
            fileName: 'wisgo_ig_$slug.png',
          );
        }
        targetUri = Uri.parse('https://www.instagram.com/');
        break;
      case 'telegram':
        targetUri = Uri.parse(
          'https://t.me/share/url?url=$encodedUrl&text=$encodedText',
        );
        break;
      case 'facebook':
        targetUri = Uri.parse(
          'https://www.facebook.com/sharer/sharer.php?u=$encodedUrl&quote=$encodedText',
        );
        break;
      case 'x':
        targetUri = Uri.parse(
          'https://twitter.com/intent/tweet?text=$encodedText',
        );
        break;
    }

    if (targetUri != null) {
      try {
        await launchUrl(targetUri, mode: LaunchMode.externalApplication);
      } catch (_) {
        await Clipboard.setData(ClipboardData(text: _shareMessage));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.90),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
              child: Column(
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.forest.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.share_rounded,
                          color: AppColors.forest,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bagikan Lokasi Wisata',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: AppColors.ink,
                              ),
                            ),
                            Text(
                              'Bagikan ke WhatsApp, Instagram, atau media sosial lainnya',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.warmBorder),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Kartu Pratinjau Destinasi
                    RepaintBoundary(
                      key: _repaintKey,
                      child: Container(
                        width: double.infinity,
                        height: 220,
                        decoration: BoxDecoration(
                          color: AppColors.forest,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.ink.withValues(alpha: 0.14),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            WisgoDestinationImage(
                              source: widget.place.imageUrl,
                              destinationId: widget.place.id,
                              destinationTitle: widget.place.title,
                              fit: BoxFit.cover,
                              cacheWidth: 800,
                              fallback:
                                  const ColoredBox(color: AppColors.forest),
                            ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black.withValues(alpha: 0.38),
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.82),
                                  ],
                                  stops: const [0.0, 0.4, 1.0],
                                ),
                              ),
                            ),
                            Positioned(
                              top: 12,
                              left: 12,
                              right: 12,
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.forest,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      'WISGO • ${widget.place.province}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.48),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.star_rounded,
                                          size: 13,
                                          color: Colors.amber,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          '${widget.place.rating} • ${widget.place.natureType}',
                                          style: const TextStyle(
                                            fontSize: 10.5,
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
                            Positioned(
                              left: 14,
                              right: 14,
                              bottom: 12,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.place.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.place.subRegion,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.white70,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Flexible(
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.camera_alt_rounded,
                                              size: 12,
                                              color: AppColors.goldSoft,
                                            ),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                'Foto & Usulan: ${widget.place.resolvedProposerName}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.goldSoft,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      InkWell(
                                        onTap: _isSavingPhoto
                                            ? null
                                            : _handleDownloadPhoto,
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white
                                                .withValues(alpha: 0.18),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.download_rounded,
                                                size: 12,
                                                color: Colors.white,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _isSavingPhoto
                                                    ? 'Menyimpan...'
                                                    : 'Simpan Foto',
                                                style: const TextStyle(
                                                  fontSize: 10.5,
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
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Link Lokasi + Tombol Salin Link
                    const Text(
                      'Link Lokasi Wisata',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                      decoration: BoxDecoration(
                        color: AppColors.bgCard,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.link_rounded,
                            size: 18,
                            color: AppColors.forest,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _shareUrl,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: _copyShareLink,
                            icon: Icon(
                              _linkCopied
                                  ? Icons.check_rounded
                                  : Icons.copy_rounded,
                              size: 14,
                            ),
                            label: Text(
                              _linkCopied ? 'Tersalin' : 'Salin Link',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.forest,
                              foregroundColor: AppColors.cream,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Pesan Ajakan
                    const Text(
                      'Pesan Saat Dibagikan',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _noteCtrl,
                      decoration: InputDecoration(
                        hintText: 'Tulis ajakan singkat ke teman...',
                        filled: true,
                        fillColor: AppColors.bgCard,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: AppColors.warmBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppColors.forest,
                            width: 1.4,
                          ),
                        ),
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 16),

                    // Pilihan Bagikan ke Media Sosial
                    const Text(
                      'Bagikan Langsung ke Media Sosial',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildSocialTile(
                          label: 'WhatsApp',
                          icon: Icons.chat_rounded,
                          bgColor: const Color(0xFF16A34A),
                          onTap: () => _shareToSocial('whatsapp'),
                        ),
                        _buildSocialTile(
                          label: 'Instagram',
                          icon: Icons.camera_alt_rounded,
                          bgColor: const Color(0xFFE11D48),
                          onTap: () => _shareToSocial('instagram'),
                        ),
                        _buildSocialTile(
                          label: 'Telegram',
                          icon: Icons.send_rounded,
                          bgColor: const Color(0xFF0284C7),
                          onTap: () => _shareToSocial('telegram'),
                        ),
                        _buildSocialTile(
                          label: 'Facebook',
                          icon: Icons.facebook_rounded,
                          bgColor: const Color(0xFF1D4ED8),
                          onTap: () => _shareToSocial('facebook'),
                        ),
                        _buildSocialTile(
                          label: 'X / Twitter',
                          icon: Icons.alternate_email_rounded,
                          bgColor: AppColors.ink,
                          onTap: () => _shareToSocial('x'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSocialTile({
    required String label,
    required IconData icon,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            decoration: BoxDecoration(
              color: AppColors.bgCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: bgColor,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: Colors.white, size: 19),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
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
