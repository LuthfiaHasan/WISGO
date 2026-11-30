import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../trip_planner/utils/organizer_media_helper.dart';

/// Modal Berbagi Destinasi Wisata Berupa Foto / Template Story (9:16 Vertical Story Card).
/// Pengguna membagikan kartu foto berdesain story (bukan sekadar link) lengkap dengan
/// foto destinasi, lokasi, rating, fasilitas, dan kredit hak cipta pengusul/fotografer.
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
  int _selectedThemeIndex = 0;
  bool _isRendering = false;

  static const List<Map<String, dynamic>> _storyThemes = [
    {
      'name': 'Rimbo Hijau',
      'badgeBg': AppColors.forest,
      'cardBg': Color(0xEA12261A),
      'accent': AppColors.goldSoft,
      'textColor': Colors.white,
    },
    {
      'name': 'Senja Minang',
      'badgeBg': Color(0xFF9A3412),
      'cardBg': Color(0xEA27130B),
      'accent': Color(0xFFFDE68A),
      'textColor': Colors.white,
    },
    {
      'name': 'Krem Klasik',
      'badgeBg': AppColors.forest,
      'cardBg': Color(0xF4FFFDF9),
      'accent': AppColors.forest,
      'textColor': AppColors.ink,
    },
  ];

  @override
  void initState() {
    super.initState();
    _noteCtrl = TextEditingController(
      text: 'Yuk jelajahi keindahan ${widget.place.title} di Sumatera Barat!',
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
      final ui.Image image = await boundary.toImage(pixelRatio: 2.4);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleShareOrDownload({required bool isDirectShare}) async {
    setState(() => _isRendering = true);
    final pngBytes = await _captureStoryPng();
    if (!mounted) return;

    final slug = widget.place.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final fileName = 'wisgo_story_$slug.png';

    if (pngBytes != null && pngBytes.isNotEmpty) {
      await downloadStoryPngFile(pngBytes: pngBytes, fileName: fileName);
    }

    if (!mounted) return;
    setState(() => _isRendering = false);

    if (isDirectShare) {
      await _showStoryReadyToForwardDialog(fileName, pngBytes);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.forest,
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Foto template story "$fileName" berhasil disimpan & siap dibagikan!',
          ),
        ),
      );
    }
  }

  Future<void> _showStoryReadyToForwardDialog(
    String fileName,
    Uint8List? pngBytes,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.successBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.success,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Foto Story Siap Diteruskan',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          'Tersimpan sebagai gambar PNG (bukan link teks)',
                          style: TextStyle(fontSize: 11, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (pngBytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    height: 250,
                    child: Image.memory(
                      pngBytes,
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
                      Icons.image_rounded,
                      size: 18,
                      color: AppColors.forest,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$fileName • Foto oleh ${widget.place.resolvedProposerName}',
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
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: AppColors.cream,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Selesai',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final theme = _storyThemes[_selectedThemeIndex];
    final isLightCard = _selectedThemeIndex == 2;
    final textColor = theme['textColor'] as Color;
    final accentColor = theme['accent'] as Color;
    final cardBg = theme['cardBg'] as Color;
    final badgeBg = theme['badgeBg'] as Color;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.92),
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
                          Icons.auto_awesome_motion_rounded,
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
                              'Bagikan Template Story Foto',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: AppColors.ink,
                              ),
                            ),
                            Text(
                              'Teruskan lokasi wisata ke teman berupa kartu foto story',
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

            // Body: Pratinjau Kanvas Story 9:16 + Kustomisasi Tema & Pesan
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: Column(
                  children: [
                    // KANVAS FOTO STORY 9:16 YANG DIRENDER MENJADI PNG
                    Center(
                      child: RepaintBoundary(
                        key: _repaintKey,
                        child: Container(
                          width: 270,
                          height: 440,
                          decoration: BoxDecoration(
                            color: AppColors.forest,
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.ink.withValues(alpha: 0.18),
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // Foto Destinasi Full-Bleed
                              WisgoDestinationImage(
                                source: widget.place.imageUrl,
                                destinationId: widget.place.id,
                                destinationTitle: widget.place.title,
                                fit: BoxFit.cover,
                                cacheWidth: 900,
                                fallback: const ColoredBox(color: AppColors.forest),
                              ),
                              // Gradasi Sinematik Atas & Bawah
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.45),
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.72),
                                    ],
                                    stops: const [0.0, 0.42, 1.0],
                                  ),
                                ),
                              ),

                              // Header Story (Brand WISGO + Lokasi Provinsi)
                              Positioned(
                                top: 14,
                                left: 14,
                                right: 14,
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: badgeBg,
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.explore_rounded,
                                            size: 12,
                                            color: AppColors.goldSoft,
                                          ),
                                          SizedBox(width: 4),
                                          Text(
                                            'WISGO STORY',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                        ],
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
                                            Icons.place_rounded,
                                            size: 11,
                                            color: AppColors.goldSoft,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            widget.place.province,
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

                              // Kartu Informasi Destinasi di Bawah Story
                              Positioned(
                                left: 12,
                                right: 12,
                                bottom: 12,
                                child: Container(
                                  padding: const EdgeInsets.all(13),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: isLightCard
                                          ? AppColors.warmBorder
                                          : Colors.white.withValues(alpha: 0.22),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Kategori + Rating
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isLightCard
                                                  ? AppColors.sage
                                                  : Colors.white
                                                      .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              widget.place.natureType,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: accentColor,
                                              ),
                                            ),
                                          ),
                                          Row(
                                            children: [
                                              const Icon(
                                                Icons.star_rounded,
                                                size: 13,
                                                color: Colors.amber,
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                '${widget.place.rating} • ${widget.place.distanceKm.toStringAsFixed(0)} km',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: textColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 7),
                                      Text(
                                        widget.place.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w900,
                                          color: textColor,
                                          height: 1.2,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        widget.place.subRegion,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: textColor.withValues(alpha: 0.78),
                                        ),
                                      ),
                                      if (_noteCtrl.text.trim().isNotEmpty) ...[
                                        const SizedBox(height: 7),
                                        Text(
                                          '"${_noteCtrl.text.trim()}"',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontStyle: FontStyle.italic,
                                            color: accentColor,
                                            height: 1.3,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Divider(
                                        height: 1,
                                        color: isLightCard
                                            ? AppColors.warmBorder
                                            : Colors.white24,
                                      ),
                                      const SizedBox(height: 7),
                                      // Kredit Hak Cipta Foto & Pengusul
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.camera_alt_rounded,
                                            size: 12,
                                            color: accentColor,
                                          ),
                                          const SizedBox(width: 5),
                                          Expanded(
                                            child: Text(
                                              'Foto & Usulan: ${widget.place.resolvedProposerName}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: textColor,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            '© WISGO',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                              color: accentColor,
                                            ),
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
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Pilihan Tema Template Story
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_storyThemes.length, (i) {
                        final selected = _selectedThemeIndex == i;
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            selected: selected,
                            label: Text(
                              _storyThemes[i]['name'] as String,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color:
                                    selected ? Colors.white : AppColors.forest,
                              ),
                            ),
                            selectedColor: AppColors.forest,
                            backgroundColor: AppColors.bgCard,
                            showCheckmark: false,
                            side: BorderSide(
                              color: selected
                                  ? AppColors.forest
                                  : AppColors.sageBorder,
                            ),
                            onSelected: (_) =>
                                setState(() => _selectedThemeIndex = i),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 10),

                    // Input Pesan Singkat pada Foto Story
                    TextField(
                      controller: _noteCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Pesan ajakan pada foto story',
                        labelStyle: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                        ),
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
                  ],
                ),
              ),
            ),

            // Sticky Bottom Bar: Unduh Foto & Teruskan Foto Story
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: const BoxDecoration(
                color: AppColors.bgCard,
                border: Border(top: BorderSide(color: AppColors.warmBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isRendering
                          ? null
                          : () => _handleShareOrDownload(isDirectShare: false),
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text(
                        'Simpan Foto',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.forest,
                        side: const BorderSide(color: AppColors.forest),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isRendering
                          ? null
                          : () => _handleShareOrDownload(isDirectShare: true),
                      icon: _isRendering
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.ios_share_rounded, size: 17),
                      label: Text(
                        _isRendering
                            ? 'Merender Foto...'
                            : 'Bagikan Foto Story',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: AppColors.cream,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
