import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';

/// Painter pola papan catur (checkerboard) standar untuk memperlihatkan
/// area transparan (alpha channel) pada file PNG secara nyata.
class TransparencyCheckerboardPainter extends CustomPainter {
  final double tileSize;
  final Color lightColor;
  final Color darkColor;

  const TransparencyCheckerboardPainter({
    this.tileSize = 10.0,
    this.lightColor = const Color(0xFFF3F4F6),
    this.darkColor = const Color(0xFFD1D5DB),
  });

  @override
  void paint(Canvas canvas, Size size) {
    final lightPaint = Paint()..color = lightColor;
    final darkPaint = Paint()..color = darkColor;

    canvas.drawRect(Offset.zero & size, lightPaint);
    for (double y = 0; y < size.height; y += tileSize) {
      final int row = (y / tileSize).floor();
      for (double x = 0; x < size.width; x += tileSize) {
        final int col = (x / tileSize).floor();
        if ((row + col).isOdd) {
          canvas.drawRect(
            Rect.fromLTWH(x, y, tileSize, tileSize),
            darkPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant TransparencyCheckerboardPainter oldDelegate) =>
      oldDelegate.tileSize != tileSize ||
      oldDelegate.lightColor != lightColor ||
      oldDelegate.darkColor != darkColor;
}

/// Dialog Pratinjau Hasil File PNG Nyata (bisa langsung melihat bentuk hasil
/// gambar setelah dirender, termasuk area transparan di atas pola catur
/// maupun simulasi saat ditempel di atas foto IG Story / WA Status).
Future<void> showRenderedPosterPreviewDialog(
  BuildContext context, {
  required Uint8List pngBytes,
  required String fileName,
  required String statusMessage,
  bool isTransparentSticker = false,
  VoidCallback? onSharePressed,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _RenderedPosterPreviewDialog(
      pngBytes: pngBytes,
      fileName: fileName,
      statusMessage: statusMessage,
      isTransparentSticker: isTransparentSticker,
      onSharePressed: onSharePressed,
    ),
  );
}

class _RenderedPosterPreviewDialog extends StatefulWidget {
  final Uint8List pngBytes;
  final String fileName;
  final String statusMessage;
  final bool isTransparentSticker;
  final VoidCallback? onSharePressed;

  const _RenderedPosterPreviewDialog({
    required this.pngBytes,
    required this.fileName,
    required this.statusMessage,
    required this.isTransparentSticker,
    this.onSharePressed,
  });

  @override
  State<_RenderedPosterPreviewDialog> createState() =>
      _RenderedPosterPreviewDialogState();
}

class _RenderedPosterPreviewDialogState
    extends State<_RenderedPosterPreviewDialog> {
  /// false = Pola Catur Transparan (bukti PNG alpha transparan)
  /// true  = Simulasi Ditempel di Atas Foto Story (seperti IG Story / WA Status)
  bool _previewOnStoryPhoto = false;

  String get _sizeKbLabel {
    final kb = (widget.pngBytes.lengthInBytes / 1024).toStringAsFixed(0);
    return '$kb KB';
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 380,
          maxHeight: MediaQuery.of(context).size.height * 0.86,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.sage,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.forest,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocale.tr(
                            'Hasil Gambar PNG Siap!',
                            'PNG Image Ready!',
                          ),
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          '${widget.fileName} • $_sizeKbLabel',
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
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.muted,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),

            // Toggle Uji Latar: Pola Transparan vs Tempel di Foto Story
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.creamSubtle,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () =>
                            setState(() => _previewOnStoryPhoto = false),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          decoration: BoxDecoration(
                            color: !_previewOnStoryPhoto
                                ? AppColors.forest
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            AppLocale.tr(
                              'Pola Transparan (PNG)',
                              'Transparent Grid (PNG)',
                            ),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: !_previewOnStoryPhoto
                                  ? Colors.white
                                  : AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () =>
                            setState(() => _previewOnStoryPhoto = true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          decoration: BoxDecoration(
                            color: _previewOnStoryPhoto
                                ? AppColors.forest
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            AppLocale.tr(
                              'Simulasi di Foto Story',
                              'Story Photo Preview',
                            ),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _previewOnStoryPhoto
                                  ? Colors.white
                                  : AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Pratinjau File PNG Nyata (Image.memory) di atas Checkerboard / Foto Story
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Latar Belakang Uji Transparansi
                      Positioned.fill(
                        child: _previewOnStoryPhoto
                            ? Image.asset(
                                'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg',
                                fit: BoxFit.cover, cacheWidth: 800)
                            : const CustomPaint(
                                painter: TransparencyCheckerboardPainter(
                                  tileSize: 12,
                                ),
                              ),
                      ),
                      if (_previewOnStoryPhoto)
                        Positioned.fill(
                          child: ColoredBox(
                            color: Colors.black.withValues(alpha: 0.25),
                          ),
                        ),
                      // Gambar PNG ASLI hasil render (memperlihatkan area transparan nyata!)
                      SingleChildScrollView(
                        padding: const EdgeInsets.all(14),
                        child: Image.memory(
                          widget.pngBytes,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Status tersimpan + tombol Bagikan / Tutup
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.statusMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.forest,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 42,
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.ink,
                              side: const BorderSide(color: AppColors.warmBorder),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              AppLocale.tr('Tutup', 'Close'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (widget.onSharePressed != null) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 42,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                Navigator.pop(context);
                                widget.onSharePressed!();
                              },
                              icon: const Icon(Icons.share_rounded, size: 16),
                              label: Text(
                                AppLocale.tr(
                                  'Bagikan Foto Ini',
                                  'Share This Photo',
                                ),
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
                        ),
                      ],
                    ],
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
