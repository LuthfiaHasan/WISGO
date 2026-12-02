import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';

/// Dialog Potong Foto Profil 1:1 Lintas Platform (Android, iOS & Web).
///
/// Pengguna dapat menggeser & memperbesar (pinch-to-zoom) foto agar pas di dalam
/// bingkai persegi 1:1, lalu hasil crop langsung diekspor sebagai gambar ringan
/// (~150-350 KB) siap simpan lokal maupun unggah multipart ke Backend.
class ProfilePhotoCropDialog extends StatefulWidget {
  const ProfilePhotoCropDialog({
    super.key,
    required this.rawImageBytes,
  });

  final Uint8List rawImageBytes;

  static Future<Uint8List?> show(
    BuildContext context, {
    required Uint8List rawImageBytes,
  }) {
    return showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ProfilePhotoCropDialog(rawImageBytes: rawImageBytes),
    );
  }

  @override
  State<ProfilePhotoCropDialog> createState() => _ProfilePhotoCropDialogState();
}

class _ProfilePhotoCropDialogState extends State<ProfilePhotoCropDialog> {
  final GlobalKey _cropBoundaryKey = GlobalKey();
  final TransformationController _transformCtrl = TransformationController();
  bool _isExporting = false;
  double _currentScale = 1.0;

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  void _setZoom(double scale) {
    setState(() {
      _currentScale = scale.clamp(1.0, 3.0);
      _transformCtrl.value = Matrix4.diagonal3Values(
        _currentScale,
        _currentScale,
        1.0,
      );
    });
  }

  Future<void> _confirmCrop() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final boundary = _cropBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.pop(context, widget.rawImageBytes);
        return;
      }
      // Ekspor ukuran ideal ~520x520 (ringan < 400 KB, tajam untuk avatar)
      final ui.Image rendered = await boundary.toImage(pixelRatio: 2.0);
      final byteData =
          await rendered.toByteData(format: ui.ImageByteFormat.png);
      rendered.dispose();
      final bytes = byteData?.buffer.asUint8List();
      if (mounted) {
        Navigator.pop(context, bytes ?? widget.rawImageBytes);
      }
    } catch (_) {
      if (mounted) Navigator.pop(context, widget.rawImageBytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sizeKb = (widget.rawImageBytes.lengthInBytes / 1024).round();
    return Dialog(
      backgroundColor: AppColors.cream,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: const BorderSide(color: AppColors.warmBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.crop_rounded,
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
                        AppLocale.tr('Sesuaikan Foto (1:1)', 'Crop Photo (1:1)'),
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        AppLocale.tr(
                          'Geser atau perbesar agar wajah di tengah • $sizeKb KB',
                          'Drag or zoom to center your face • $sizeKb KB',
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Area Crop Interaktif 1:1
            Center(
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.forest, width: 2),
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
                    RepaintBoundary(
                      key: _cropBoundaryKey,
                      child: InteractiveViewer(
                        transformationController: _transformCtrl,
                        minScale: 1.0,
                        maxScale: 3.0,
                        boundaryMargin: const EdgeInsets.all(80),
                        onInteractionEnd: (_) {
                          final scale = _transformCtrl.value.getMaxScaleOnAxis();
                          if ((scale - _currentScale).abs() > 0.02) {
                            setState(() => _currentScale = scale.clamp(1.0, 3.0));
                          }
                        },
                        child: Image.memory(
                          widget.rawImageBytes,
                          width: 260,
                          height: 260,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                    ),
                    // Panduan grid tipis (tidak ikut ter-capture karena di luar RepaintBoundary)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _CropGuidePainter(),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Slider Zoom Halus (memudahkan di Web/Desktop maupun HP 1 tangan)
            Row(
              children: [
                const Icon(Icons.zoom_out_rounded, size: 18, color: AppColors.muted),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: AppColors.forest,
                      inactiveTrackColor: AppColors.sageBorder,
                      thumbColor: AppColors.forest,
                      overlayColor: AppColors.forest.withValues(alpha: 0.12),
                      trackHeight: 3,
                    ),
                    child: Slider(
                      value: _currentScale,
                      min: 1.0,
                      max: 3.0,
                      onChanged: _setZoom,
                    ),
                  ),
                ),
                const Icon(Icons.zoom_in_rounded, size: 18, color: AppColors.forest),
              ],
            ),

            const SizedBox(height: 8),

            // Tombol Aksi
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton(
                      onPressed: _isExporting ? null : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.forest,
                        backgroundColor: AppColors.bgCard,
                        side: const BorderSide(color: AppColors.sageBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        AppLocale.tr('Batal', 'Cancel'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: ElevatedButton.icon(
                      onPressed: _isExporting ? null : _confirmCrop,
                      icon: _isExporting
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_rounded, size: 17),
                      label: Text(
                        AppLocale.tr('Gunakan Foto', 'Use Photo'),
                        style: const TextStyle(
                          fontSize: 13,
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
          ],
        ),
      ),
    );
  }
}

class _CropGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    // Rule-of-thirds subtle lines
    final dx = size.width / 3;
    final dy = size.height / 3;
    canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), paint);
    canvas.drawLine(Offset(dx * 2, 0), Offset(dx * 2, size.height), paint);
    canvas.drawLine(Offset(0, dy), Offset(size.width, dy), paint);
    canvas.drawLine(Offset(0, dy * 2), Offset(size.width, dy * 2), paint);

    // Inner circular avatar preview guide
    final circlePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      size.width * 0.46,
      circlePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
