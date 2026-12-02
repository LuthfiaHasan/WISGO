import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/network/auth_guard.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../../core/widgets/wisgo_facility_icon.dart';
import '../../../../core/widgets/wisgo_logo.dart';
import '../../../auth/services/auth_session.dart';
import '../../../fe1_visual_map/destination_detail/utils/poster_share_helper.dart';
import '../../../fe1_visual_map/destination_detail/widgets/jejak_petualang_map_view.dart';
import '../../../fe1_visual_map/destination_detail/widgets/poster_png_preview_dialog.dart';
import '../../../gamification/models/gamification_model.dart';
import '../../../gamification/services/gamification_service.dart';
import '../../models/travel_experience_model.dart';

/// Painter untuk Merender QR Code Asli Standar ISO/IEC 18004 (100% Bisa Di-Scan Kamera HP, Online & Offline)
class WisgoQrCodePainter extends CustomPainter {
  final Color darkColor;
  final Color lightColor;
  final String data;
  String get qrData => data;

  WisgoQrCodePainter({
    this.darkColor = AppColors.forest,
    this.lightColor = Colors.white,
    String? data,
    String? qrData,
  }) : data = ((data ?? qrData) != null && (data ?? qrData)!.trim().isNotEmpty)
            ? (data ?? qrData)!.trim()
            : buildDestinationShareUrl('dest-001');

  /// Menghasilkan base origin publik yang sinkron dengan server backend WISGO
  static String resolvePublicShareOrigin() {
    final raw = ApiConfig.baseUrl.trim();
    if (raw.isNotEmpty) {
      final clean = raw
          .replaceFirst(RegExp(r'/api/v1/?$'), '')
          .replaceFirst(RegExp(r'/$'), '');
      final lower = clean.toLowerCase();
      // Jika sudah menggunakan IP LAN, tunnel Cloudflare, atau domain produksi -> pakai langsung
      if (!lower.contains('localhost') &&
          !lower.contains('127.0.0.1') &&
          !lower.contains('10.0.2.2')) {
        return clean;
      }
    }
    return 'https://wisgo.sumbarprov.go.id';
  }

  /// URL halaman preview destinasi WISGO untuk isi QR Code (sinkron dengan GET /share/:id di Backend)
  static String buildDestinationShareUrl(String destinationId) {
    final id = destinationId.trim().isEmpty ? 'dest-001' : destinationId.trim();
    return '${resolvePublicShareOrigin()}/share/$id';
  }

  /// URL halaman preview Jejak Petualanganku untuk isi QR Code (sinkron dengan GET /share/explorer/:userId)
  static String buildExplorerShareUrl([String? userId]) {
    final resolvedUid = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : (ApiConfig.currentUser?.id.trim().isNotEmpty == true
            ? ApiConfig.currentUser!.id.trim()
            : 'usr-001');
    return '${resolvePublicShareOrigin()}/share/explorer/$resolvedUid';
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = lightColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      bgPaint,
    );

    // Quiet zone putih standar ISO di sekeliling matriks QR agar kamera HP langsung mengunci fokus
    final double quietZone = (size.shortestSide * 0.08).clamp(3.0, 8.0);
    final double qrSide = size.shortestSide - (quietZone * 2);
    if (qrSide <= 0) return;

    final qrPainter = QrPainter(
      data: data,
      version: QrVersions.auto,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      gapless: true,
      eyeStyle: QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: darkColor,
      ),
      dataModuleStyle: QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: darkColor,
      ),
    );

    canvas.save();
    canvas.translate(
      (size.width - qrSide) / 2,
      (size.height - qrSide) / 2,
    );
    qrPainter.paint(canvas, Size(qrSide, qrSide));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant WisgoQrCodePainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.darkColor != darkColor ||
      oldDelegate.lightColor != lightColor;
}

/// Modal Lembar Template Posting Berbagi Sosial Media: Jejak WISGO
/// Mendukung 2 Mode:
/// 1. Mode Stiker Transparan (PNG Overlay untuk IG Story / TikTok / WA Status)
/// 2. Mode Kartu Penuh
class TravelShareCardSheet extends StatefulWidget {
  final TravelExperience experience;
  final ValueChanged<VisitedSumbarPin>? onOpenVisitedDestination;

  const TravelShareCardSheet({
    super.key,
    required this.experience,
    this.onOpenVisitedDestination,
  });

  @override
  State<TravelShareCardSheet> createState() => _TravelShareCardSheetState();
}

class _TravelShareCardSheetState extends State<TravelShareCardSheet>
    with SingleTickerProviderStateMixin {
  final GlobalKey _cardCaptureKey = GlobalKey();
  late TabController _tabController;
  late String _selectedPhotoUrl;
  late String _captionText;
  bool _isTransparentSticker = false; // false = Poster Lokasi Penuh (Desain Baru), true = Stiker Transparan PNG
  bool _showQrCode = true;
  bool _isDownloading = false;
  bool _isSavingCloud = false;

  // Preset foto tempat wisata resmi katalog WISGO
  final List<Map<String, String>> _availableAdventurePhotos = [
    {
      'title': 'Tebing Granit Lembah Harau',
      'url':
          'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=1200&q=80',
    },
    {
      'title': 'Air Terjun Sarasah Murai',
      'url':
          'https://images.unsplash.com/photo-1432405972618-c60b0225b8f9?auto=format&fit=crop&w=1200&q=80',
    },
    {
      'title': 'Teluk Mandeh & Pulau Sirandah',
      'url':
          'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=1200&q=80',
    },
    {
      'title': 'Istano Basa Pagaruyung',
      'url':
          'https://images.unsplash.com/photo-1544644181-1484b3fdfc62?auto=format&fit=crop&w=1200&q=80',
    },
    {
      'title': 'Danau Maninjau Kelok 44',
      'url':
          'https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?auto=format&fit=crop&w=1200&q=80',
    },
    {
      'title': 'Ngarai Sianok & Jam Gadang',
      'url':
          'https://images.unsplash.com/photo-1469854523086-cc02fe5d8800?auto=format&fit=crop&w=1200&q=80',
    },
  ];

  void _onGamificationUpdated() {
    if (mounted) setState(() {});
  }

  PostingShareTemplate get _activeTemplate {
    final service = GamificationService.instance;
    final targetMode =
        _isTransparentSticker ? 'transparent_sticker' : 'full_card';
    for (final tpl in service.shareTemplates) {
      if (tpl.previewMode == targetMode) return tpl;
    }
    return service.primaryShareTemplate;
  }

  String get _destinationShareUrl {
    final slug = widget.experience.destinationName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return 'https://wisgo.id/destinasi/${slug.isEmpty ? 'sumbar' : slug}';
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _selectedPhotoUrl = widget.experience.activePhotoUrl;
    _captionText =
        'Jelajah ${widget.experience.destinationName} bareng WISGO! Stempel #${widget.experience.stampNumber} (${widget.experience.visitedCount}/${widget.experience.totalDestinations} destinasi). Gelar: ${widget.experience.levelTitle}. Dijelajahi bersama WISGO 🏔️✨\n\nInfo lokasi & peta offline: $_destinationShareUrl\n\n#JejakWISGO #WisataSumbar #Minangkabau #WonderfulIndonesia';
    GamificationService.instance.addListener(_onGamificationUpdated);
    GamificationService.instance.syncShareTemplatesFromBackend();
  }

  @override
  void dispose() {
    GamificationService.instance.removeListener(_onGamificationUpdated);
    _tabController.dispose();
    super.dispose();
  }

  void _showImageUploadModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) {
        final customUrlController = TextEditingController();
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Row(
                children: [
                  Icon(Icons.add_photo_alternate_rounded,
                      color: AppColors.forest, size: 22),
                  SizedBox(width: 8),
                  Text(
                    'Ganti Foto Sendiri',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Gunakan foto jepretan Anda sendiri dari galeri atau pilih dari katalog resmi destinasi WISGO.',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 16),

              // Tombol Unggah Galeri & Kamera
              Row(
                children: [
                  Expanded(
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(modalCtx);
                          _pickFromGallerySimulation();
                        },
                        icon: const Icon(Icons.photo_library_rounded,
                            size: 18, color: AppColors.forest),
                        label: const Text(
                          'Pilih dari Galeri',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: const BorderSide(color: AppColors.sageBorder),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(modalCtx);
                          _pickFromCameraSimulation();
                        },
                        icon: const Icon(Icons.camera_alt_rounded,
                            size: 18, color: AppColors.terracotta),
                        label: const Text(
                          'Ambil Kamera',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.terracotta),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: const BorderSide(color: AppColors.sageBorder),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              const Text(
                'PILIHAN FOTO RESMI KATALOG DESTINASI',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.muted,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 100,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _availableAdventurePhotos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, index) {
                    final item = _availableAdventurePhotos[index];
                    final isSelected = item['url'] == _selectedPhotoUrl;
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedPhotoUrl = item['url']!;
                        });
                        Navigator.pop(modalCtx);
                      },
                      child: Container(
                        width: 95,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.forest
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.network(
                                item['url']!,
                                fit: BoxFit.cover,
                              ),
                              Positioned(
                                bottom: 0,
                                left: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 2),
                                  color: Colors.black.withValues(alpha: 0.6),
                                  child: Text(
                                    item['title']!,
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
                              if (isSelected)
                                const Center(
                                  child: Icon(Icons.check_circle_rounded,
                                      color: Colors.white, size: 24),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),

              // Input URL Kustom
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: customUrlController,
                      decoration: InputDecoration(
                        hintText: 'Tempel URL foto pribadi...',
                        hintStyle:
                            const TextStyle(fontSize: 11, color: AppColors.muted),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.cream,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              const BorderSide(color: AppColors.warmBorder),
                        ),
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: ElevatedButton(
                      onPressed: () {
                        final url = customUrlController.text.trim();
                        if (url.isNotEmpty) {
                          setState(() => _selectedPhotoUrl = url);
                          Navigator.pop(modalCtx);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                      ),
                      child: const Text('Pasang',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _pickFromGallerySimulation() {
    setState(() {
      _selectedPhotoUrl =
          'https://images.unsplash.com/photo-1432405972618-c60b0225b8f9?auto=format&fit=crop&w=1200&q=80';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        content: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Text('Foto pribadi dari galeri berhasil dipasang pada Jejak WISGO!'),
          ],
        ),
      ),
    );
  }

  void _pickFromCameraSimulation() {
    setState(() {
      _selectedPhotoUrl =
          'https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?auto=format&fit=crop&w=1200&q=80';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppColors.terracotta,
        behavior: SnackBarBehavior.floating,
        content: Row(
          children: [
            Icon(Icons.camera_alt_rounded, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Text('Foto jepretan kamera berhasil dipasang pada Jejak WISGO!'),
          ],
        ),
      ),
    );
  }

  void _showEditCaptionModal() {
    final captionController = TextEditingController(text: _captionText);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) {
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(modalCtx).viewInsets.bottom),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const Row(
                  children: [
                    Icon(Icons.edit_note_rounded,
                        color: AppColors.forest, size: 22),
                    SizedBox(width: 8),
                    Text(
                      'Tulis Caption Kampanye Jejak WISGO',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: captionController,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: 'Tuliskan kesan atau ajakan berwisata ke Ranah Minang...',
                    filled: true,
                    fillColor: AppColors.cream,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.warmBorder),
                    ),
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(modalCtx),
                      child: const Text('Batal',
                          style: TextStyle(color: AppColors.muted)),
                    ),
                    const SizedBox(width: 8),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: ElevatedButton(
                        onPressed: () {
                          final newCaption = captionController.text.trim();
                          if (newCaption.isNotEmpty) {
                            setState(() => _captionText = newCaption);
                          }
                          Navigator.pop(modalCtx);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Simpan Caption',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // --- Aksi Simpan / Catat Share Card ke Cloud (BE-2) ---
  Future<void> _handleSaveShareCardToCloud() async {
    final allowed = AuthGuard.check(context);
    if (!allowed) return;

    setState(() => _isSavingCloud = true);
    try {
      final mode = _isTransparentSticker ? 'transparent_sticker' : 'full_card';
      final res = await ApiService.createShareCard(
        tripId: widget.experience.id,
        mode: mode,
        caption: _captionText,
      );

      if (!mounted) return;
      if (res.isSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.forest,
            behavior: SnackBarBehavior.floating,
            content: Row(
              children: [
                Icon(Icons.cloud_done_rounded, color: Colors.white, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Kartu Jejak WISGO berhasil dicatat dan disimpan ke akun Anda!',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.terracotta,
            content: Text(res.message.isNotEmpty ? res.message : 'Gagal menyimpan kartu'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.terracotta,
          content: Text('Terjadi kendala: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSavingCloud = false);
    }
  }

  Future<Uint8List?> _captureCardPng() async {
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _cardCaptureKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  // --- Aksi Unduh Gambar / Stiker PNG Nyata + Langsung Tampilkan Pratinjau Hasil PNG ---
  Future<void> _handleDownloadImage() async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);
    try {
      final pngBytes = await _captureCardPng();
      if (pngBytes != null) {
        final slug = widget.experience.destinationName
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '_');
        final fileName = _isTransparentSticker
            ? 'wisgo_stiker_transparan_$slug.png'
            : 'wisgo_poster_$slug.png';
        final msg = await saveDestinationPosterPng(
          pngBytes: pngBytes,
          fileName: fileName,
        );
        if (mounted) {
          await showRenderedPosterPreviewDialog(
            context,
            pngBytes: pngBytes,
            fileName: fileName,
            statusMessage: msg,
            isTransparentSticker: _isTransparentSticker,
            onSharePressed: () => _shareToSocial('WhatsApp / Story'),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.forest,
            content: Text('Poster foto WISGO siap dibagikan!'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Future<void> _shareToSocial(String platform) async {
    try {
      final pngBytes = await _captureCardPng();
      if (pngBytes != null) {
        final slug = widget.experience.destinationName
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '_');
        final msg = await shareDestinationPosterPng(
          pngBytes: pngBytes,
          fileName:
              'wisgo_${platform.toLowerCase().replaceAll(' ', '_')}_$slug.png',
          caption:
              '${widget.experience.destinationName} (${widget.experience.cityRegency}) — Jelajahi tanpa sinyal di WISGO!',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppColors.forest,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              content: Text(
                '$platform: $msg',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          );
        }
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Poster foto WISGO siap dibagikan ke $platform!',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.94,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 44,
              height: 4.5,
              decoration: BoxDecoration(
                color: AppColors.warmBorder,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),

          // Header Kampanye Jejak WISGO
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 12, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.campaign_rounded, size: 18, color: AppColors.forest),
                          SizedBox(width: 6),
                          Text(
                            'Jejak WISGO',
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 1),
                      Text(
                        'Kampanye Wisata & Bagikan ke IG Story, TikTok, atau WA Status',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Tab Navigation: [Stiker & Kartu] | [Jejak Petualanganku]
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.sageBorder),
            ),
            child: TabBar(
              controller: _tabController,
              labelColor: AppColors.forest,
              unselectedLabelColor: AppColors.muted,
              indicator: BoxDecoration(
                color: AppColors.forest.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              tabs: const [
                Tab(
                  iconMargin: EdgeInsets.only(bottom: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 16),
                      SizedBox(width: 6),
                      Text('Stiker & Kartu',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                Tab(
                  iconMargin: EdgeInsets.only(bottom: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.map_rounded, size: 16),
                      SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Jejak Petualanganku',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Isi Tab View
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildJejakWisgoCardCreatorTab(),
                JejakPetualangMapView(
                  onOpenDestination: widget.onOpenVisitedDestination,
                  fallbackLevelLabel: 'Penjelajah Lv. ${widget.experience.stampNumber}',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ================= TAB 1: KARTU & STIKER JEJAK WISGO CREATOR =================
  Widget _buildJejakWisgoCardCreatorTab() {
    final exp = widget.experience;
    final activeTemplate = _activeTemplate;
    final watermarkText = activeTemplate.watermarkText.isNotEmpty
        ? activeTemplate.watermarkText
        : 'Dijelajahi bersama WISGO';
    final qrDownloadUrl = activeTemplate.qrDownloadUrl.isNotEmpty
        ? activeTemplate.qrDownloadUrl
        : 'https://wisgo.sumbarprov.go.id/download';

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Selector 2 Mode Tampilan: [Stiker Transparan (PNG)] | [Kartu Penuh]
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.sageBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => setState(() => _isTransparentSticker = true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: _isTransparentSticker
                              ? AppColors.forest
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.layers_outlined,
                              size: 15,
                              color: _isTransparentSticker
                                  ? Colors.white
                                  : AppColors.muted,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'Stiker Transparan (PNG)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: _isTransparentSticker
                                      ? Colors.white
                                      : AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => setState(() => _isTransparentSticker = false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: !_isTransparentSticker
                              ? AppColors.forest
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.crop_portrait_rounded,
                              size: 15,
                              color: !_isTransparentSticker
                                  ? Colors.white
                                  : AppColors.muted,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'Kartu Penuh',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: !_isTransparentSticker
                                      ? Colors.white
                                      : AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Toolbar Kontrol Cepat: Ganti Foto Sendiri & Toggle QR Code
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: OutlinedButton.icon(
                      onPressed: _showImageUploadModal,
                      icon: const Icon(Icons.add_a_photo_rounded,
                          size: 14, color: AppColors.forest),
                      label: const Text(
                        'Ganti Foto Sendiri',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        side: const BorderSide(color: AppColors.sageBorder),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() => _showQrCode = !_showQrCode),
                      icon: Icon(
                        _showQrCode ? Icons.qr_code_2_rounded : Icons.qr_code_scanner_rounded,
                        size: 15,
                        color: _showQrCode ? AppColors.success : AppColors.muted,
                      ),
                      label: Text(
                        _showQrCode ? 'QR Kode: Aktif' : 'QR Kode: Mati',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _showQrCode ? AppColors.success : AppColors.muted,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        side: BorderSide(
                          color: _showQrCode ? AppColors.successBorder : AppColors.warmBorder,
                        ),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  onPressed: _showEditCaptionModal,
                  tooltip: 'Tulis Caption',
                  icon: const Icon(Icons.edit_note_rounded,
                      size: 20, color: AppColors.forest),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.forest.withValues(alpha: 0.1),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.all(8),
                    minimumSize: const Size(36, 36),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ================= PREVIEW AREA KARTU / STIKER JEJAK WISGO =================
          // Mode Kartu Penuh (default): Poster Lokasi full-bleed (Gambar Kiri)
          // Mode Stiker Transparan: Pola catur DI LUAR RepaintBoundary, dan isi DI DALAM
          // RepaintBoundary benar-benar transparan (Colors.transparent) sehingga file PNG
          // yang disimpan / dibagikan 100% transparan nyata!
          if (!_isTransparentSticker)
            RepaintBoundary(
              key: _cardCaptureKey,
              child: _buildFullBleedLocationPosterPreview(exp),
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: [
                  // Latar papan catur transparan (DI LUAR RepaintBoundary, tidak ikut tersimpan)
                  const Positioned.fill(
                    child: CustomPaint(
                      painter: TransparencyCheckerboardPainter(
                        tileSize: 11,
                        lightColor: Color(0xFF333A36),
                        darkColor: Color(0xFF232926),
                      ),
                    ),
                  ),
                  // Badge petunjuk di preview (DI LUAR RepaintBoundary)
                  Positioned(
                    top: 8,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.layers_rounded,
                              size: 10, color: AppColors.success),
                          SizedBox(width: 4),
                          Text(
                            'PNG Transparan',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Area Stiker Nyata yang di-capture dengan background 100% transparan!
                  RepaintBoundary(
                    key: _cardCaptureKey,
                    child: Container(
                      color: Colors.transparent,
                      padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 4,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'DESTINASI',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.8,
                                          color: Color(0xFFD1D5DB),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        exp.destinationName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                        ),
                                      ),
                                      Text(
                                        exp.cityRegency,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.warmBorder,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 32,
                                  color: Colors.white24,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      const Text(
                                        'JEJAK SUMBAR',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.8,
                                          color: Color(0xFFD1D5DB),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Stempel #${exp.stampNumber}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF4ADE80),
                                        ),
                                      ),
                                      Text(
                                        '${exp.visitedCount} / ${exp.totalDestinations} Destinasi',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.warmBorder,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 32,
                                  color: Colors.white24,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      const Text(
                                        'GELAR',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.8,
                                          color: Color(0xFFD1D5DB),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        exp.levelTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.goldSoft,
                                        ),
                                      ),
                                      Text(
                                        exp.tripDate,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.warmBorder,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.5),
                                width: 1.5,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(15),
                              child: AspectRatio(
                                aspectRatio: 1.25,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    WisgoDestinationImage(
                                      source: _selectedPhotoUrl,
                                      destinationTitle: exp.destinationName,
                                      fit: BoxFit.cover,
                                    ),
                                    Positioned(
                                      bottom: 10,
                                      left: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.65),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border:
                                              Border.all(color: Colors.white24),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.verified_rounded,
                                                size: 11,
                                                color: AppColors.success),
                                            const SizedBox(width: 4),
                                            Text(
                                              exp.badgeTitle,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                              ),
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
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.95),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const WisgoLogo(width: 46),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'WISGO',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(
                                        watermarkText,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.successBorder,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_showQrCode) ...[
                                  const SizedBox(width: 8),
                                  CustomPaint(
                                    key: const Key('qr_share_code_paint'),
                                    size: const Size(54, 54),
                                    painter: WisgoQrCodePainter(
                                      data: qrDownloadUrl,
                                      darkColor: AppColors.forest,
                                      lightColor: Colors.white,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),

          // Action Toolbar: Unduh Stiker/Kartu & Simpan ke Cloud
          Row(
            children: [
              Expanded(
                flex: 3,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: ElevatedButton.icon(
                    onPressed: _isDownloading ? null : _handleDownloadImage,
                    icon: _isDownloading
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.download_rounded, size: 16),
                    label: Text(
                      _isTransparentSticker
                          ? 'Unduh Stiker Transparan'
                          : 'Unduh Kartu Penuh',
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: Colors.white,
                      elevation: 1,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: OutlinedButton.icon(
                    onPressed: _isSavingCloud ? null : _handleSaveShareCardToCloud,
                    icon: _isSavingCloud
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: AppColors.forest),
                          )
                        : const Icon(Icons.cloud_upload_rounded,
                            size: 16, color: AppColors.forest),
                    label: const Text(
                      'Simpan Cloud',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: AppColors.forest, width: 1.3),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Pintasan Bagikan ke Media Sosial Organik
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'BAGIKAN LANGSUNG KE MEDIA SOSIAL',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildSocialShareButton(
                      label: 'IG Story',
                      icon: Icons.camera_alt_outlined,
                      color: AppColors.terracotta,
                      onTap: () => _shareToSocial('Instagram Story'),
                    ),
                    _buildSocialShareButton(
                      label: 'TikTok',
                      icon: Icons.music_note_rounded,
                      color: Colors.black,
                      onTap: () => _shareToSocial('TikTok'),
                    ),
                    _buildSocialShareButton(
                      label: 'WhatsApp Status',
                      icon: Icons.chat_rounded,
                      color: AppColors.success,
                      onTap: () => _shareToSocial('WhatsApp Status'),
                    ),
                    _buildSocialShareButton(
                      label: 'Peta Jejak',
                      icon: Icons.map_rounded,
                      color: AppColors.forest,
                      onTap: () => _tabController.animateTo(1),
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

  Widget _buildSocialShareButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Icon(icon, color: color, size: 22),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Kartu Penuh desain baru (Persis Gambar Kiri):
  /// Foto HD Full-Bleed + Logo WISGO + Pill Kategori + Nama Lokasi + Lokasi +
  /// Rating & Aktivitas + Pengusul + Footer "Jelajahi tanpa sinyal di WISGO" + QR Code
  Widget _buildFullBleedLocationPosterPreview(TravelExperience exp) {
    final proposer = AuthSession.instance.isGuest
        ? 'Budi'
        : AuthSession.instance.userName;
    final locationLine = exp.cityRegency.toLowerCase().contains('sumatera barat')
        ? exp.cityRegency
        : '${exp.cityRegency}, Sumatera Barat';

    return Center(
      child: Container(
        width: 316,
        decoration: BoxDecoration(
          color: const Color(0xFF0E291C),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 455,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  WisgoDestinationImage(
                    source: _selectedPhotoUrl,
                    destinationTitle: exp.destinationName,
                    fit: BoxFit.cover,
                  ),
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

                  // Baris Atas: Logo WISGO + Pill Kategori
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
                              color: Colors.black.withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.42),
                              ),
                            ),
                            child: const Text(
                              'Wisata Alam',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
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

                  // Detail Informasi Bawah
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 18,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nama Lokasi',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.68),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          exp.destinationName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            height: 1.12,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Lokasi',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.62),
                            fontSize: 10,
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
                                locationLine,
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
                          'Rating & Aktivitas',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.62),
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Row(
                          children: [
                            Icon(
                              Icons.star_rounded,
                              color: Color(0xFFFBBF24),
                              size: 14,
                            ),
                            SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                '4.9 • 240+ Penjelajah Telah Berkunjung',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Fasilitas Tersedia',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.62),
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          children: const [
                            ('Area Parkir', 'Parkir'),
                            ('Musholla', 'Musholla'),
                            ('Toilet Bersih', 'Toilet'),
                            ('Spot Foto', 'Spot Foto'),
                          ].map((entry) {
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
                                      facilityName: entry.$1,
                                      size: 13,
                                      fallbackIcon:
                                          Icons.check_circle_outline_rounded,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    entry.$2,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Pengusul',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.62),
                            fontSize: 10,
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
                                'Diusulkan oleh: $proposer',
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

            // Footer Hijau Hutan + QR Code
            Container(
              color: const Color(0xFF103424),
              padding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _activeTemplate.watermarkText.isNotEmpty &&
                              _activeTemplate.watermarkText !=
                                  'Dijelajahi bersama WISGO'
                          ? _activeTemplate.watermarkText
                          : 'Jelajahi tanpa sinyal di WISGO',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_showQrCode) ...[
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
                        key: const Key('qr_share_code_paint'),
                        painter: WisgoQrCodePainter(
                          data: _activeTemplate.qrDownloadUrl.isNotEmpty
                              ? _activeTemplate.qrDownloadUrl
                              : WisgoQrCodePainter.buildDestinationShareUrl(exp.id),
                          darkColor: const Color(0xFF0E291C),
                          lightColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
