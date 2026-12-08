import 'package:flutter/material.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../auth/services/auth_session.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../services/destination_closure_report_service.dart';
import '../../utils/report_media_helper.dart';

/// Modal Bottom Sheet Formulir Pelaporan Lokasi Wisata Hilang / Tutup Permanen
/// (Misal: Tertimbun Galodo lahar dingin Marapi, tersapu banjir bandang, tebing longsor, atau ditutup adat/otoritas)
class DestinationClosureReportSheet extends StatefulWidget {
  final SavedDestinationModel? destination;
  final VoidCallback? onReportProcessed;

  const DestinationClosureReportSheet({
    super.key,
    this.destination,
    this.onReportProcessed,
  });

  @override
  State<DestinationClosureReportSheet> createState() =>
      _DestinationClosureReportSheetState();
}

class _DestinationClosureReportSheetState
    extends State<DestinationClosureReportSheet> {
  late SavedDestinationModel _selectedDestination;
  final _reasonController = TextEditingController();
  final _descController = TextEditingController();
  final _nameController = TextEditingController();
  final _contactController = TextEditingController();
  DateTime _incidentDate = DateTime.now();
  PickedReportMedia? _uploadedPhoto;
  PickedReportMedia? _uploadedVideo;
  bool _isSubmitting = false;
  String? _validationError;

  static const List<String> _indonesianMonths = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static const List<({String label, IconData icon})> _quickReasons = [
    (label: 'Galodo Lahar Dingin', icon: Icons.landslide_rounded),
    (label: 'Banjir Bandang', icon: Icons.flood_rounded),
    (label: 'Longsor / Akses Putus', icon: Icons.terrain_rounded),
    (label: 'Ditutup Adat / Otoritas', icon: Icons.gavel_rounded),
  ];

  static const List<String> _quickChronologyChips = [
    'Tertimbun material galodo',
    'Akses jalan putus total',
    'Taman hilang tersapu banjir bandang',
    'Dilarang masuk oleh kerapatan adat',
  ];

  @override
  void initState() {
    super.initState();
    _selectedDestination = widget.destination ?? kAllSumbarDestinations.first;
    DestinationClosureReportService.instance.syncFromBackend();

    final user = ApiConfig.currentUser;
    final sessionName = AuthSession.instance.userName.trim();
    final apiName = user?.fullName.trim() ?? '';
    final candidateName = apiName.isNotEmpty ? apiName : sessionName;
    final lowerName = candidateName.toLowerCase();
    final isGenericDefault = lowerName.isEmpty ||
        lowerName == 'wisatawan wisgo' ||
        lowerName == 'wisatawan ranah minang' ||
        lowerName == 'wisatawan peduli sumbar';
    if (!isGenericDefault && !AuthSession.instance.isGuest) {
      _nameController.text = candidateName;
    }

    final sessionPhone = AuthSession.instance.userPhone.trim();
    if (user != null && user.phoneNumber.trim().isNotEmpty) {
      _contactController.text = user.phoneNumber.trim();
    } else if (sessionPhone.isNotEmpty && sessionPhone != '-') {
      _contactController.text = sessionPhone;
    }
  }

  @override
  void didUpdateWidget(covariant DestinationClosureReportSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.destination != null &&
        widget.destination?.id != oldWidget.destination?.id) {
      _selectedDestination = widget.destination!;
    }
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _descController.dispose();
    _nameController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = _indonesianMonths[dt.month - 1];
    return '$day $month ${dt.year}';
  }

  void _showErrorSnack(String message) {
    setState(() => _validationError = message);
  }

  Future<void> _pickPhoto() async {
    final result = await pickReportEvidencePhoto();
    if (!mounted || result.cancelled) return;
    if (result.errorMessage != null) {
      _showErrorSnack(result.errorMessage!);
      return;
    }
    setState(() {
      _uploadedPhoto = result;
      _validationError = null;
    });
  }

  Future<void> _pickVideo() async {
    final result = await pickReportEvidenceVideo();
    if (!mounted || result.cancelled) return;
    if (result.errorMessage != null) {
      _showErrorSnack(result.errorMessage!);
      return;
    }
    setState(() {
      _uploadedVideo = result;
      _validationError = null;
    });
  }

  Future<void> _pickIncidentDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _incidentDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.forest,
              onPrimary: Colors.white,
              surface: AppColors.cream,
              onSurface: AppColors.ink,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _incidentDate = picked);
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final reason = _reasonController.text.trim();
    if (reason.isEmpty) {
      _showErrorSnack('Silakan ketik penyebab lokasi tidak aktif / hilang.');
      return;
    }

    if (_uploadedPhoto == null || !_uploadedPhoto!.isValid) {
      _showErrorSnack('Wajib mengunggah bukti foto kondisi lapangan.');
      return;
    }

    if (_uploadedVideo == null || !_uploadedVideo!.isValid) {
      _showErrorSnack('Wajib mengunggah bukti video kondisi lapangan.');
      return;
    }

    final desc = _descController.text.trim();
    if (desc.isEmpty) {
      _showErrorSnack('Silakan tuliskan kronologi kejadian.');
      return;
    }

    final reporterName = _nameController.text.trim();
    if (reporterName.isEmpty) {
      _showErrorSnack('Silakan masukkan nama pelapor.');
      return;
    }

    final reporterContact = _contactController.text.trim();
    if (reporterContact.isEmpty) {
      _showErrorSnack('Silakan masukkan nomor WhatsApp / kontak aktif.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _validationError = null;
    });

    try {
      final result =
          await DestinationClosureReportService.instance.submitReportToBackend(
        destinationId: _selectedDestination.id,
        destinationTitle: _selectedDestination.title,
        region: _selectedDestination.subRegion,
        category: reason,
        description: desc,
        evidencePhoto: _uploadedPhoto!.name!,
        evidencePhotoBytes: _uploadedPhoto!.bytes,
        evidenceVideo: _uploadedVideo!.name!,
        evidenceVideoBytes: _uploadedVideo!.bytes,
        incidentDate: _incidentDate,
        reporterName: reporterName,
        reporterContact: reporterContact,
        userId: ApiConfig.currentUser?.id,
      );

      if (!mounted) return;
      widget.onReportProcessed?.call();
      _showReportConfirmationDialog(
        result.report,
        syncedToServer: result.syncedToServer,
        statusMessage: result.statusMessage,
      );
    } catch (e) {
      if (mounted) {
        _showErrorSnack('Gagal mengirim laporan: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _showReportConfirmationDialog(
    ClosureReport report, {
    bool syncedToServer = true,
    String? statusMessage,
  }) {
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: AppColors.success,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Laporan Kamu Sudah Dikirim',
                style: AppTypography.h2,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.bgCard,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nomor Tiket: ${report.id}',
                    style: AppTypography.withTabularFigures(
                      AppTypography.bodySmall.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Destinasi: "${report.destinationTitle}"',
                    style: AppTypography.title.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Penyebab: ${report.category}',
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.terracotta,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tanggal: ${_formatDate(report.incidentDate)}',
                    style: AppTypography.withTabularFigures(
                      AppTypography.bodySmall.copyWith(color: AppColors.ink),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Pelapor: ${report.reporterName} (${report.reporterContact})',
                    style: AppTypography.bodySmall.copyWith(color: AppColors.ink),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Bukti: ${report.evidencePhoto}${report.evidenceVideo != null ? ' & ${report.evidenceVideo}' : ''}',
                    style: AppTypography.caption.copyWith(
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (syncedToServer ? AppColors.sage : AppColors.warningBg)
                    .withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: syncedToServer
                      ? AppColors.sageBorder
                      : AppColors.warning,
                ),
              ),
              child: Text(
                statusMessage ??
                    (syncedToServer
                        ? 'Tersinkron ke Server WISGO: Laporan beserta bukti foto & video telah masuk ke antrean Tim Mitigasi Dispar & BPBD Sumatera Barat.'
                        : 'Mode Offline: Laporan disimpan di perangkat dan siap disinkronkan saat koneksi kembali.'),
                style: AppTypography.bodySmall.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.forest,
                ),
              ),
            ),
          ],
        ),
        actions: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 44,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    // Aksi Admin: Setujui & tutup destinasi sekaligus sinkronkan ke Backend WISGO
                    final synced = await DestinationClosureReportService.instance
                        .approveAndCloseDestinationAsync(
                      reportId: report.id,
                      customAdminNote:
                          'Diverifikasi Dispar & BPBD Sumbar: Lokasi telah terdampak bencana/tertutup. Destinasi resmi dinonaktifkan di WISGO demi keselamatan wisatawan.',
                    );
                    widget.onReportProcessed?.call();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: AppColors.terracotta,
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            synced
                                ? 'Destinasi "${report.destinationTitle}" resmi DITUTUP & tersinkron ke server WISGO.'
                                : 'Destinasi "${report.destinationTitle}" resmi DITUTUP di WISGO (mode offline).',
                            style: AppTypography.body.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      );
                      Navigator.pop(context);
                    }
                  },
                  icon: const Icon(Icons.gavel_rounded, size: 16),
                  label: Text(
                    'Setujui & Tutup Lokasi (Admin)',
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.terracotta,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 42,
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (mounted) Navigator.pop(context);
                    widget.onReportProcessed?.call();
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.warmBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                  ),
                  child: Text(
                    'Tutup',
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentReason = _reasonController.text.trim();

    return Container(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.md,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag Handle
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.warmBorder,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Header Judul
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.coralTint,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                      color: AppColors.terracotta.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Icon(
                    Icons.report_problem_rounded,
                    color: AppColors.terracotta,
                    size: 22,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'LAPOR LOKASI TUTUP / BENCANA',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(
                          letterSpacing: 0.8,
                          color: AppColors.terracotta,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Laporkan Kondisi Destinasi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.h2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                SizedBox(
                  width: 40,
                  height: 40,
                  child: Material(
                    color: AppColors.bgCard,
                    shape: CircleBorder(
                      side: BorderSide(color: AppColors.warmBorder),
                    ),
                    child: InkWell(
                      onTap: () => Navigator.pop(context),
                      customBorder: const CircleBorder(),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Banner Edukasi Ringkas
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.coralTint.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: AppColors.terracotta.withValues(alpha: 0.22),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.shield_outlined,
                      size: 16,
                      color: AppColors.terracotta,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Laporkan destinasi terdampak galodo, banjir bandang, longsor, atau ditutup permanen agar tim segera meninjau demi keselamatan wisatawan.',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.ink,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 1. Kartu Destinasi yang Dilaporkan
            _buildSectionCard(
              stepNumber: '1',
              title: 'Destinasi yang Dilaporkan',
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: SizedBox(
                      width: 56,
                      height: 56,
                      child: _selectedDestination.imageUrl.startsWith('assets/')
                          ? Image.asset(
                              _selectedDestination.imageUrl,
                              fit: BoxFit.cover,
                            )
                          : Image.network(
                              _selectedDestination.imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                color: AppColors.creamSubtle,
                                child: const Icon(
                                  Icons.landscape_rounded,
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.destination == null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.cream,
                              borderRadius: BorderRadius.circular(AppRadius.xs),
                              border: Border.all(color: AppColors.warmBorder),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _selectedDestination.id,
                                isExpanded: true,
                                isDense: true,
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 20,
                                  color: AppColors.forest,
                                ),
                                style: AppTypography.title,
                                items: kAllSumbarDestinations
                                    .map(
                                      (dest) => DropdownMenuItem<String>(
                                        value: dest.id,
                                        child: Text(
                                          dest.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.title,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (newId) {
                                  if (newId == null) return;
                                  final found =
                                      kAllSumbarDestinations.firstWhere(
                                    (d) => d.id == newId,
                                    orElse: () => _selectedDestination,
                                  );
                                  setState(() => _selectedDestination = found);
                                },
                              ),
                            ),
                          )
                        else
                          Text(
                            _selectedDestination.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.title,
                          ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 13,
                              color: AppColors.forest,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                _selectedDestination.subRegion,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodySmall,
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
            const SizedBox(height: AppSpacing.md),

            // 2. Penyebab & Tanggal Kejadian
            _buildSectionCard(
              stepNumber: '2',
              title: 'Penyebab & Waktu Kejadian',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Penyebab Lokasi Tidak Aktif / Hilang *',
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _quickReasons.map((item) {
                      final selected = currentReason.toLowerCase() ==
                          item.label.toLowerCase();
                      return Material(
                        color: selected
                            ? AppColors.terracotta
                            : AppColors.creamSubtle,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              _reasonController.text = item.label;
                              _validationError = null;
                            });
                          },
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                              border: Border.all(
                                color: selected
                                    ? AppColors.terracotta
                                    : AppColors.warmBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  item.icon,
                                  size: 13,
                                  color: selected
                                      ? Colors.white
                                      : AppColors.terracotta,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  item.label,
                                  style: AppTypography.caption.copyWith(
                                    color: selected
                                        ? Colors.white
                                        : AppColors.ink,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _reasonController,
                    onChanged: (_) => setState(() {}),
                    style: AppTypography.body,
                    decoration: _fieldDecoration(
                      hintText:
                          'Atau ketik penyebab lain (misal: Tertimbun galodo, longsor)',
                      prefixIcon: Icons.warning_amber_rounded,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Tanggal Kejadian *',
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Material(
                    color: AppColors.cream,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: InkWell(
                      onTap: _pickIncidentDate,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.calendar_today_rounded,
                              size: 16,
                              color: AppColors.forest,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _formatDate(_incidentDate),
                                style: AppTypography.withTabularFigures(
                                  AppTypography.body.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.sage,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                              child: Text(
                                'Ubah',
                                style: AppTypography.caption.copyWith(
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // 3. Bukti Lapangan (Foto & Video Wajib)
            _buildSectionCard(
              stepNumber: '3',
              title: 'Bukti Lapangan (Wajib Foto & Video)',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildUploadEvidenceBox(
                    title: 'Upload Foto Lapangan (Wajib)',
                    subtitle: _uploadedPhoto != null
                        ? '${_uploadedPhoto!.name} • ${_uploadedPhoto!.formattedSize}'
                        : 'Unggah foto kondisi lokasi terkini (maks. 5 MB)',
                    icon: _uploadedPhoto != null
                        ? Icons.check_circle_rounded
                        : Icons.add_a_photo_rounded,
                    isUploaded: _uploadedPhoto != null,
                    buttonLabel:
                        _uploadedPhoto != null ? 'Ganti Foto' : 'Upload Foto',
                    onPressed: _pickPhoto,
                    previewBytes: _uploadedPhoto?.bytes,
                  ),
                  const SizedBox(height: 10),
                  _buildUploadEvidenceBox(
                    title: 'Upload Video Lapangan (Wajib)',
                    subtitle: _uploadedVideo != null
                        ? '${_uploadedVideo!.name} • ${_uploadedVideo!.formattedSize}'
                        : 'Unggah video kondisi nyata di lapangan (maks. 25 MB)',
                    icon: _uploadedVideo != null
                        ? Icons.check_circle_rounded
                        : Icons.videocam_rounded,
                    isUploaded: _uploadedVideo != null,
                    buttonLabel:
                        _uploadedVideo != null ? 'Ganti Video' : 'Upload Video',
                    onPressed: _pickVideo,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // 4. Kronologi Kejadian & Data Pelapor
            _buildSectionCard(
              stepNumber: '4',
              title: 'Kronologi & Kontak Pelapor',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kronologi Kejadian *',
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _descController,
                    maxLines: 3,
                    style: AppTypography.body,
                    decoration: _fieldDecoration(
                      hintText:
                          'Jelaskan kronologi & kondisi lokasi saat ini (misal: akses jalan putus total, area tertimbun galodo).',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _quickChronologyChips.map((chip) {
                      return Material(
                        color: AppColors.sage.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                        child: InkWell(
                          onTap: () {
                            final cur = _descController.text.trim();
                            _descController.text =
                                cur.isEmpty ? chip : '$cur. $chip';
                            setState(() => _validationError = null);
                          },
                          borderRadius: BorderRadius.circular(AppRadius.xs),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(AppRadius.xs),
                              border: Border.all(
                                color: AppColors.sageBorder.withValues(alpha: 0.7),
                              ),
                            ),
                            child: Text(
                              '+ $chip',
                              style: AppTypography.caption.copyWith(
                                color: AppColors.forest,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Nama Pelapor *',
                              style: AppTypography.bodySmall.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _nameController,
                              style: AppTypography.body,
                              decoration: _fieldDecoration(
                                hintText: 'Nama lengkap',
                                prefixIcon: Icons.person_outline_rounded,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'No. WhatsApp *',
                              style: AppTypography.bodySmall.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _contactController,
                              keyboardType: TextInputType.phone,
                              style: AppTypography.withTabularFigures(
                                AppTypography.body,
                              ),
                              decoration: _fieldDecoration(
                                hintText: '08xxxxxxxxxx',
                                prefixIcon: Icons.phone_outlined,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            if (_validationError != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppColors.dangerBg,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: AppColors.terracotta.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: AppColors.terracotta,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _validationError!,
                        style: AppTypography.bodySmall.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.terracotta,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            // Tombol CTA Utama (52 px sesuai desain.md 05)
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _isSubmitting
                      ? 'Mengirim Laporan Validasi...'
                      : 'Kirim Laporan Validasi Lapangan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.terracotta,
                  disabledBackgroundColor:
                      AppColors.terracotta.withValues(alpha: 0.55),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String stepNumber,
    required String title,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.warmBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.forest,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  stepNumber,
                  style: AppTypography.caption.copyWith(
                    color: Colors.white,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String hintText,
    IconData? prefixIcon,
    double radius = AppRadius.sm,
    EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 12,
    ),
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: AppTypography.bodySmall.copyWith(color: AppColors.muted),
      prefixIcon: prefixIcon == null
          ? null
          : Icon(prefixIcon, size: 17, color: AppColors.muted),
      prefixIconConstraints: prefixIcon == null
          ? null
          : const BoxConstraints(minWidth: 38, minHeight: 38),
      filled: true,
      fillColor: AppColors.cream,
      contentPadding: contentPadding,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: const BorderSide(color: AppColors.warmBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: const BorderSide(color: AppColors.warmBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: const BorderSide(color: AppColors.terracotta, width: 1.5),
      ),
    );
  }

  Widget _buildUploadEvidenceBox({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isUploaded,
    required String buttonLabel,
    required VoidCallback onPressed,
    dynamic previewBytes,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isUploaded
            ? AppColors.successBg.withValues(alpha: 0.45)
            : AppColors.cream,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: isUploaded ? AppColors.successBorder : AppColors.warmBorder,
          width: isUploaded ? 1.3 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isUploaded ? AppColors.successBg : AppColors.bgCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isUploaded
                        ? AppColors.successBorder
                        : AppColors.warmBorder,
                  ),
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: isUploaded ? AppColors.success : AppColors.forest,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                        color: isUploaded ? AppColors.success : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 38,
                child: isUploaded
                    ? OutlinedButton(
                        onPressed: onPressed,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.forest,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: AppColors.sageBorder),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          buttonLabel,
                          style: AppTypography.caption.copyWith(
                            color: AppColors.forest,
                            letterSpacing: 0,
                          ),
                        ),
                      )
                    : ElevatedButton(
                        onPressed: onPressed,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          buttonLabel,
                          style: AppTypography.caption.copyWith(
                            color: Colors.white,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
              ),
            ],
          ),
          if (isUploaded && previewBytes != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                previewBytes,
                height: 120,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
