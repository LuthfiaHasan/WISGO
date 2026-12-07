import 'package:flutter/foundation.dart' show kDebugMode;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../gamification/models/gamification_model.dart';
import '../../../gamification/services/gamification_service.dart';
import '../../../gamification/widgets/level_up_dialog.dart';
import '../../../passport/presentation/widgets/digital_passport_sheet.dart';

/// Layar Scan QR Plakat Fisik Destinasi untuk Check-In Paspor Digital Minang.
/// - Memindai QR plakat secara langsung menggunakan `MobileScanner` (Android, iOS, Web).
/// - Jika kamera tidak tersedia / izin ditolak / QR fisik buram, pengguna dapat
///   mengetik kode plakat yang tertera di bawah QR (mis. `QR-SMBR-LPK-001`).
/// - Setelah kode dikenali, sistem otomatis membaca GPS perangkat dan memvalidasi
///   radius ≤ 200m ke backend; bila GPS gagal atau > 200m, tersedia tombol
///   fallback `Buka Mode Simulasi GPS` yang terkunci ke destinasi hasil scan.
class QrScannerSheet extends StatefulWidget {
  final VoidCallback? onOpenSiteMap;
  final VoidCallback? onNavigateToProfile;
  final bool enableLiveCamera;
  final Future<({double? latitude, double? longitude, String? error})> Function()?
      onFetchDeviceGps;
  final bool embedded;

  const QrScannerSheet({
    super.key,
    this.onOpenSiteMap,
    this.onNavigateToProfile,
    this.enableLiveCamera = true,
    this.onFetchDeviceGps,
    this.embedded = false,
  });

  @override
  State<QrScannerSheet> createState() => _QrScannerSheetState();
}

class _QrScannerSheetState extends State<QrScannerSheet> {
  final GamificationService _gamification = GamificationService.instance;
  final TextEditingController _placardCodeCtrl = TextEditingController();
  MobileScannerController? _scannerController;

  bool _isFlashOn = false;
  bool _isProcessingScan = false;
  bool _showManualInput = false;
  bool _cameraFailed = false;
  bool _hasCheckedIn = false;
  bool _isStatusError = false;
  bool _needsHybridFallback = false;
  String? _statusMessage;
  PassportSpotItem? _detectedSpot;
  String? _lastScannedCode;
  DateTime? _lastScannedAt;

  void _onGamificationUpdated() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _gamification.addListener(_onGamificationUpdated);
    _gamification.syncPassportFromBackend();
    if (widget.enableLiveCamera) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        facing: CameraFacing.back,
      );
    } else {
      _showManualInput = true;
    }
  }

  @override
  void dispose() {
    _gamification.removeListener(_onGamificationUpdated);
    _placardCodeCtrl.dispose();
    _scannerController?.dispose();
    super.dispose();
  }

  Future<void> _toggleFlash() async {
    if (_scannerController == null) {
      setState(() => _isFlashOn = !_isFlashOn);
      return;
    }
    try {
      await _scannerController!.toggleTorch();
      if (mounted) {
        setState(() => _isFlashOn = !_isFlashOn);
      }
    } catch (_) {
      // Abaikan bila perangkat tidak memiliki flash/torch
    }
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    if (_isProcessingScan) return;
    final now = DateTime.now();
    for (final barcode in capture.barcodes) {
      final raw = (barcode.rawValue ?? '').trim();
      if (raw.isNotEmpty) {
        if (_lastScannedCode == raw &&
            _lastScannedAt != null &&
            now.difference(_lastScannedAt!) < const Duration(seconds: 4)) {
          return;
        }
        _lastScannedCode = raw;
        _lastScannedAt = now;
        _handleDetectedQrCode(raw);
        return;
      }
    }
  }

  void _resetScanState() {
    setState(() {
      _lastScannedCode = null;
      _lastScannedAt = null;
      _detectedSpot = null;
      _statusMessage = null;
      _isStatusError = false;
      _needsHybridFallback = false;
      _hasCheckedIn = false;
    });
  }

  void _handleManualSubmit() {
    final code = _placardCodeCtrl.text.trim();
    if (code.isEmpty) {
      setState(() {
        _statusMessage = 'Masukkan kode plakat yang tertera di bawah QR (cth: QR-SMBR-LPK-001).';
        _isStatusError = true;
        _needsHybridFallback = false;
      });
      return;
    }
    _handleDetectedQrCode(code);
  }

  void _handleDemoSimulateScan() {
    final spots = _gamification.passportSpots;
    if (spots.isEmpty) return;
    final target = spots.firstWhere(
      (s) => !s.isCompleted,
      orElse: () => spots.first,
    );
    final code = target.qrPlacardCode.isNotEmpty ? target.qrPlacardCode : target.id;
    _placardCodeCtrl.text = code;
    _handleDetectedQrCode(code);
  }

  void _handleDetectedQrCode(String rawCode) {
    if (_isProcessingScan) return;
    AuthGuard.check(
      context,
      featureName: 'Check-In QR Paspor Minang',
      onAuthenticated: () => _processQrCheckIn(rawCode),
    );
  }

  Future<void> _processQrCheckIn(String rawCode) async {
    final spot = _gamification.resolveSpotByQrOrCode(rawCode);
    if (spot == null) {
      if (!mounted) return;
      setState(() {
        _detectedSpot = null;
        _hasCheckedIn = false;
        _isStatusError = true;
        _needsHybridFallback = false;
        _statusMessage =
            'Kode plakat "$rawCode" tidak ditemukan dalam daftar 10 destinasi ikonik Paspor Digital.';
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _isProcessingScan = true;
      _detectedSpot = spot;
      _hasCheckedIn = spot.isCompleted;
      _isStatusError = false;
      _needsHybridFallback = false;
      _statusMessage = 'Plakat dikenali: ${spot.name}. Membaca GPS perangkat (≤ 200m)...';
    });

    final gps = widget.onFetchDeviceGps != null
        ? await widget.onFetchDeviceGps!()
        : await _gamification.fetchDeviceGpsPosition();
    if (!mounted) return;

    if (gps.latitude == null || gps.longitude == null) {
      setState(() {
        _isProcessingScan = false;
        _isStatusError = true;
        _needsHybridFallback = true;
        _statusMessage = gps.error ??
            'GPS perangkat tidak dapat dibaca. Gunakan Mode Simulasi GPS untuk melanjutkan pengujian.';
      });
      return;
    }

    final result = await _gamification.submitCheckInToBackend(
      spot: spot,
      latitude: gps.latitude!,
      longitude: gps.longitude!,
    );
    if (!mounted) return;

    _applyCheckInOutcome(result);
  }

  Future<void> _runDevSimulateAtDetectedSpot() async {
    final spot = _detectedSpot;
    if (spot == null || _isProcessingScan || !kDebugMode) return;
    setState(() {
      _isProcessingScan = true;
      _isStatusError = false;
      _statusMessage = 'Mode Dev: memvalidasi Check-In di ${spot.name} (≤ 200m)...';
    });
    final result = await _gamification.submitCheckInToBackend(
      spot: spot,
      latitude: spot.latitude,
      longitude: spot.longitude,
    );
    if (!mounted) return;
    _applyCheckInOutcome(result);
  }

  void _applyCheckInOutcome(CheckInResult result) {
    setState(() {
      _isProcessingScan = false;
      if (result.success) {
        _hasCheckedIn = true;
        _isStatusError = false;
        _needsHybridFallback = false;
        _statusMessage = result.message;
      } else {
        _hasCheckedIn = false;
        _isStatusError = true;
        _needsHybridFallback = true;
        _statusMessage = result.message;
      }
    });

    if (!result.success) return;

    if (result.leveledUp) {
      LevelUpDialog.show(
        context: context,
        oldGrade: result.oldGrade,
        newGrade: result.newGrade,
        totalXp: _gamification.currentXp,
        onGoToProfile: () {
          if (!widget.embedded) Navigator.pop(context);
          widget.onNavigateToProfile?.call();
        },
      );
    } else {
      final challenge = _gamification.primaryChallenge;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.alreadyCheckedIn
                ? 'ℹ️ ${result.message}'
                : '🎉 CHECK-POINT TERCAPAI! "${result.destinationTitle}" (+${result.xpEarned} XP, +${result.pointsEarned} GP).\nProgres: ${challenge.currentCheckpoints}/${challenge.targetCheckpoints} Check Point tertaklukkan!',
          ),
          backgroundColor:
              result.alreadyCheckedIn ? const Color(0xFFB45309) : AppColors.forest,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _openPassport() {
    if (!widget.embedded) Navigator.pop(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const DigitalPassportSheet(),
    );
  }

  void _goToProfile() {
    if (!widget.embedded) Navigator.pop(context);
    widget.onNavigateToProfile?.call();
  }

  Widget _buildManualPlacardCard({bool cameraUnavailable = false}) {
    return Container(
      key: const Key('panel_manual_placard_input'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                cameraUnavailable ? Icons.no_photography_rounded : Icons.keyboard_alt_outlined,
                size: 18,
                color: cameraUnavailable ? const Color(0xFFB45309) : AppColors.forest,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  cameraUnavailable
                      ? 'Kamera Tidak Tersedia — Masukkan Kode Plakat'
                      : 'Input Kode Plakat QR Manual',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Ketik kode yang tertera di bawah QR plakat fisik destinasi (contoh: QR-SMBR-LPK-001), lalu sistem akan memvalidasi lokasi GPS ≤ 200m.',
            style: TextStyle(fontSize: 10.5, color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('input_manual_placard_code'),
            controller: _placardCodeCtrl,
            textCapitalization: TextCapitalization.characters,
            onSubmitted: (_) => _handleManualSubmit(),
            decoration: InputDecoration(
              hintText: 'Cth: QR-SMBR-LPK-001',
              hintStyle: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              prefixIcon: const Icon(Icons.qr_code_2_rounded, size: 18, color: AppColors.forest),
              filled: true,
              fillColor: AppColors.cream,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('btn_submit_manual_placard'),
              onPressed: _isProcessingScan ? null : _handleManualSubmit,
              icon: _isProcessingScan
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.verified_outlined, size: 17),
              label: Text(
                _isProcessingScan
                    ? 'Memvalidasi Plakat & GPS...'
                    : 'Validasi Kode Plakat & Check-In GPS',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScannerArea() {
    if (!widget.enableLiveCamera || _scannerController == null || _cameraFailed) {
      return _buildManualPlacardCard(cameraUnavailable: true);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 240,
        width: double.infinity,
        color: const Color(0xFF0E1D13),
        child: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(
              controller: _scannerController!,
              onDetect: _onBarcodeDetected,
              errorBuilder: (context, error) {
                if (!_cameraFailed) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !_cameraFailed) {
                      setState(() => _cameraFailed = true);
                    }
                  });
                }
                return const SizedBox.shrink();
              },
            ),
            // Overlay Bingkai Bidik QR
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 164,
                  height: 164,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _isProcessingScan ? const Color(0xFFC89242) : AppColors.sage,
                      width: 2.5,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _isProcessingScan
                        ? 'QR terdeteksi — memvalidasi GPS ≤ 200m...'
                        : 'Arahkan kamera ke plakat QR resmi di lokasi destinasi',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFrostedCircleButton({
    required VoidCallback onTap,
    required Widget child,
    Color? fillColor,
    Color? borderColor,
  }) {
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: fillColor ?? Colors.white.withValues(alpha: 0.68),
                shape: BoxShape.circle,
                border: Border.all(
                  color: borderColor ?? AppColors.warmBorder.withValues(alpha: 0.85),
                ),
              ),
              alignment: Alignment.center,
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    if (widget.embedded) {
      // Header Halaman Tab Penuh (serasi dengan Beranda, Trip Go, Peta, Profil)
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CHECK-IN GPS & QR',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color: AppColors.brush,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Check-In Lokasi',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      letterSpacing: -0.4,
                    ),
                  ),
                ],
              ),
            ),
            // Pintasan Paspor Digital
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _openPassport,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.warmBorder.withValues(alpha: 0.9),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: AppColors.goldMinang,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'Paspor',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _buildFrostedCircleButton(
              onTap: _showCheckInGuideDialog,
              child: const Icon(
                Icons.help_outline_rounded,
                size: 18,
                color: AppColors.forest,
              ),
            ),
            const SizedBox(width: 8),
            _buildFrostedCircleButton(
              onTap: _toggleFlash,
              fillColor: _isFlashOn
                  ? AppColors.warningBg.withValues(alpha: 0.92)
                  : Colors.white.withValues(alpha: 0.72),
              borderColor: _isFlashOn
                  ? AppColors.goldMinang.withValues(alpha: 0.65)
                  : AppColors.warmBorder.withValues(alpha: 0.9),
              child: Icon(
                _isFlashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                size: 18,
                color: _isFlashOn ? AppColors.warningDark : AppColors.ink,
              ),
            ),
          ],
        ),
      );
    }

    // Header fallback jika suatu saat dipanggil sebagai modal
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 2),
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.warmBorder,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              _buildFrostedCircleButton(
                onTap: () => Navigator.pop(context),
                child: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppColors.ink,
                ),
              ),
              const Expanded(
                child: Text(
                  'Check-In Lokasi',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              _buildFrostedCircleButton(
                onTap: _showCheckInGuideDialog,
                child: const Icon(
                  Icons.help_outline_rounded,
                  size: 17,
                  color: AppColors.forest,
                ),
              ),
              const SizedBox(width: 6),
              _buildFrostedCircleButton(
                onTap: _toggleFlash,
                fillColor: _isFlashOn
                    ? AppColors.warningBg.withValues(alpha: 0.9)
                    : Colors.white.withValues(alpha: 0.65),
                borderColor: _isFlashOn
                    ? AppColors.goldMinang.withValues(alpha: 0.6)
                    : AppColors.warmBorder.withValues(alpha: 0.85),
                child: Icon(
                  _isFlashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                  size: 17,
                  color: _isFlashOn ? AppColors.warningDark : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Dialog Panduan Cara Check-In Lokasi (header terpisah bersih, 4 langkah ringkas).
  void _showCheckInGuideDialog() {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(18, 15, 12, 14),
                decoration: BoxDecoration(
                  color: AppColors.sage.withValues(alpha: 0.55),
                  border: const Border(
                    bottom: BorderSide(color: AppColors.sageBorder, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.forest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.where_to_vote_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 11),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cara Check-In Lokasi',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.2,
                            ),
                          ),
                          SizedBox(height: 1.5),
                          Text(
                            'Panduan singkat verifikasi QR & GPS WISGO',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.forest,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 19,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildGuideStepRow(
                      step: '1',
                      title: 'Pindai QR Plakat atau Ketik Kode',
                      desc:
                          'Arahkan kamera ke plakat QR resmi WISGO di lokasi wisata, atau ketik kode plakat secara manual.',
                    ),
                    const Divider(height: 18, color: AppColors.warmBorder),
                    _buildGuideStepRow(
                      step: '2',
                      title: 'Masuk Radius ≤ 100 Meter',
                      desc:
                          'Pastikan GPS aktif saat berada di lokasi wisata agar sistem memverifikasi jarak secara akurat.',
                    ),
                    const Divider(height: 18, color: AppColors.warmBorder),
                    _buildGuideStepRow(
                      step: '3',
                      title: 'Klaim +50 XP & Stempel Paspor',
                      desc:
                          'Setelah verifikasi berhasil, stempel resmi otomatis tercatat di Paspor Digital WISGO.',
                    ),
                    const Divider(height: 18, color: AppColors.warmBorder),
                    _buildGuideStepRow(
                      step: '4',
                      title: 'Beri Ulasan Terverifikasi',
                      desc:
                          'Bagikan pengalaman kunjungan Anda untuk membantu wisatawan lain di Ranah Minang.',
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 42,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Mengerti',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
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
      ),
    );
  }

  Widget _buildGuideStepRow({
    required String step,
    required String title,
    required String desc,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: AppColors.sage,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            step,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: AppColors.forest,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBodyContent() {
    return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Progres Challenge Gamifikasi
                AnimatedBuilder(
                  animation: _gamification,
                  builder: (context, _) {
                    final challenge = _gamification.primaryChallenge;
                    final grade = _gamification.currentGrade;
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFBF4E4),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2B755), width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${challenge.currentCheckpoints} dari ${challenge.targetCheckpoints} Check Point Tertaklukkan',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Lv.${grade.level} • ${_gamification.currentXp} XP',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF8C5C1E),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: challenge.progressRatio,
                              backgroundColor: Colors.black12,
                              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFC89242)),
                              minHeight: 7,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),

                // Live Camera QR Scanner (atau otomatis fallback form kode plakat jika kamera tak tersedia)
                _buildScannerArea(),
                const SizedBox(height: 12),

                // Baris tombol ringkas: Ketik Kode Plakat (jika QR fisik buram) & Simulasi Scan (khusus kDebugMode)
                if (widget.enableLiveCamera || kDebugMode)
                  Row(
                    children: [
                      if (widget.enableLiveCamera)
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('btn_toggle_manual_placard'),
                            onPressed: () {
                              setState(() => _showManualInput = !_showManualInput);
                            },
                            icon: const Icon(Icons.keyboard_alt_outlined, size: 15),
                            label: Text(
                              _showManualInput ? 'Sembunyikan Input' : 'Ketik Kode Plakat',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.forest,
                              side: const BorderSide(color: AppColors.forest),
                              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      if (widget.enableLiveCamera && kDebugMode) const SizedBox(width: 8),
                      if (kDebugMode)
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('btn_qr_demo_simulate'),
                            onPressed: _isProcessingScan ? null : _handleDemoSimulateScan,
                            icon: const Icon(Icons.bolt_rounded, size: 15),
                            label: const Text(
                              'Simulasi Scan (Dev)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFB45309),
                              side: const BorderSide(color: Color(0xFFF59E0B)),
                              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                    ],
                  ),

                // Form Input Kode Plakat (saat tombol Ketik Kode Plakat ditekan meski kamera aktif)
                if (widget.enableLiveCamera && _showManualInput) ...[
                  const SizedBox(height: 12),
                  _buildManualPlacardCard(cameraUnavailable: false),
                ],

                // Kartu Hasil Deteksi QR / Status GPS / Fallback Mode Simulasi GPS
                if (_statusMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    key: const Key('card_qr_checkin_status'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _isStatusError
                          ? const Color(0xFFFEF2F2)
                          : const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _isStatusError
                            ? const Color(0xFFFCA5A5)
                            : const Color(0xFF86EFAC),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_detectedSpot != null) ...[
                          Text(
                            '${_detectedSpot!.name} (${_detectedSpot!.qrPlacardCode.isNotEmpty ? _detectedSpot!.qrPlacardCode : _detectedSpot!.id})',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                        Text(
                          _statusMessage!,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _isStatusError
                                ? const Color(0xFFB91C1C)
                                : const Color(0xFF166534),
                            height: 1.35,
                          ),
                        ),
                        if (kDebugMode && _needsHybridFallback && _detectedSpot != null) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              key: const Key('btn_qr_open_hybrid_fallback'),
                              onPressed: _isProcessingScan ? null : _runDevSimulateAtDetectedSpot,
                              icon: const Icon(Icons.my_location_rounded, size: 15),
                              label: const Text(
                                'Simulasi Tiba di Lokasi (Dev)',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFB45309),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (_hasCheckedIn) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _openPassport,
                                  icon: const Icon(
                                    Icons.verified_rounded,
                                    size: 15,
                                    color: Color(0xFFC89242),
                                  ),
                                  label: const Text(
                                    'Paspor Digital',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFFC89242),
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Color(0xFFC89242)),
                                    padding: const EdgeInsets.symmetric(vertical: 9),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: _goToProfile,
                                  icon: const Icon(Icons.person_rounded, size: 15),
                                  label: const Text(
                                    'Lihat Profil',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.forest,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 9),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (_isStatusError || _hasCheckedIn) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              key: const Key('btn_qr_reset_scan'),
                              onPressed: _isProcessingScan ? null : _resetScanState,
                              icon: const Icon(Icons.refresh_rounded, size: 15),
                              label: const Text(
                                'Scan Ulang',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.forest,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
    );
  }
  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      // Mode Halaman Tab Penuh (menyatu langsung di Tab Check-In, bukan pop-up)
      return ColoredBox(
        color: AppColors.cream,
        child: Column(
          children: [
            _buildHeader(),
            Expanded(child: _buildBodyContent()),
          ],
        ),
      );
    }

    final screenHeight = MediaQuery.of(context).size.height;
    return Container(
      height: screenHeight * 0.96,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            _buildHeader(),
            Expanded(child: _buildBodyContent()),
          ],
        ),
      ),
    );
  }
}

