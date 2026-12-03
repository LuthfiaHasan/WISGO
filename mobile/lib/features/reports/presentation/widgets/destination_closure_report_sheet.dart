import 'package:flutter/material.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/theme/app_colors.dart';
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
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
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Laporan Kamu Sudah Dikirim',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Nomor Tiket: ${report.id}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.forest,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Destinasi: "${report.destinationTitle}"',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Penyebab: ${report.category}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.terracotta,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Tanggal: ${_formatDate(report.incidentDate)}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Pelapor: ${report.reporterName} (${report.reporterContact})',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Bukti: ${report.evidencePhoto}${report.evidenceVideo != null ? ' & ${report.evidenceVideo}' : ''}',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (syncedToServer ? AppColors.sage : AppColors.warningBg)
                    .withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(10),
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
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: AppColors.forest,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (mounted) Navigator.pop(context);
              widget.onReportProcessed?.call();
            },
            child: const Text(
              'Tutup',
              style: TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ElevatedButton.icon(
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
                    ),
                  ),
                );
                Navigator.pop(context);
              }
            },
            icon: const Icon(Icons.gavel_rounded, size: 15),
            label: const Text(
              'Setujui & Tutup Lokasi (Admin)',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.terracotta,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: 14),

            // Header Judul
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.terracotta.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.report_problem_rounded,
                    color: AppColors.terracotta,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'LAPOR LOKASI TUTUP / BENCANA',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: AppColors.terracotta,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Laporkan Kondisi Destinasi',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.creamSubtle,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 17,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Jika destinasi wisata tertimbun galodo lahar dingin, hilang tersapu banjir, longsor, atau ditutup permanen, laporkan agar tim meninjau dan menutup lokasinya dari WISGO demi keselamatan wisatawan.',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 14),

            // Info Destinasi yang Dilaporkan
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 50,
                      height: 50,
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
                                child: const Icon(Icons.landscape_rounded),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.destination == null)
                          DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedDestination.id,
                              isExpanded: true,
                              isDense: true,
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: AppColors.forest,
                              ),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                              items: kAllSumbarDestinations
                                  .map(
                                    (dest) => DropdownMenuItem<String>(
                                      value: dest.id,
                                      child: Text(
                                        dest.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (newId) {
                                if (newId == null) return;
                                final found = kAllSumbarDestinations.firstWhere(
                                  (d) => d.id == newId,
                                  orElse: () => _selectedDestination,
                                );
                                setState(() => _selectedDestination = found);
                              },
                            ),
                          )
                        else
                          Text(
                            _selectedDestination.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        const SizedBox(height: 2),
                        Text(
                          _selectedDestination.subRegion,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 1. Penyebab Lokasi Tidak Aktif / Hilang (Ketik Sendiri)
            const Text(
              'Penyebab Lokasi Tidak Aktif / Hilang *',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _reasonController,
              style: const TextStyle(fontSize: 12.5, color: AppColors.ink),
              decoration: _fieldDecoration(
                hintText:
                    'Ketik penyebab (misal: Tertimbun galodo, banjir bandang, longsor, atau ditutup adat)',
              ),
            ),
            const SizedBox(height: 14),

            // 2. Bukti Lapangan / Kondisi Saat Ini (Wajib Upload Foto & Video)
            const Text(
              'Bukti Lapangan / Kondisi Saat Ini (Wajib Foto & Video) *',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            _buildUploadEvidenceBox(
              title: 'Upload Foto Lapangan (Wajib)',
              subtitle: _uploadedPhoto != null
                  ? '${_uploadedPhoto!.name} • ${_uploadedPhoto!.formattedSize}'
                  : 'Unggah foto kondisi lokasi terkini (maks. 5 MB)',
              icon: _uploadedPhoto != null
                  ? Icons.check_circle_rounded
                  : Icons.add_a_photo_rounded,
              isUploaded: _uploadedPhoto != null,
              buttonLabel: _uploadedPhoto != null ? 'Ganti Foto' : 'Upload Foto',
              onPressed: _pickPhoto,
              previewBytes: _uploadedPhoto?.bytes,
            ),
            const SizedBox(height: 8),
            _buildUploadEvidenceBox(
              title: 'Upload Video Lapangan (Wajib)',
              subtitle: _uploadedVideo != null
                  ? '${_uploadedVideo!.name} • ${_uploadedVideo!.formattedSize}'
                  : 'Unggah video kondisi nyata di lapangan (maks. 25 MB)',
              icon: _uploadedVideo != null
                  ? Icons.check_circle_rounded
                  : Icons.videocam_rounded,
              isUploaded: _uploadedVideo != null,
              buttonLabel: _uploadedVideo != null ? 'Ganti Video' : 'Upload Video',
              onPressed: _pickVideo,
            ),
            const SizedBox(height: 14),

            // 3. Kronologi Kejadian
            const Text(
              'Kronologi Kejadian *',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _descController,
              maxLines: 3,
              style: const TextStyle(fontSize: 12.5, color: AppColors.ink),
              decoration: _fieldDecoration(
                hintText:
                    'Jelaskan kronologi kejadian & kondisi lokasi saat ini (misal: "Air terjun tertimbun endapan galodo lahar dingin Marapi setinggi 3 meter, jembatan akses putus total").',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                'Tertimbun material galodo',
                'Akses jalan putus total',
                'Taman hilang tersapu banjir bandang',
                'Dilarang masuk oleh kerapatan adat',
              ].map((chip) {
                return GestureDetector(
                  onTap: () {
                    final cur = _descController.text.trim();
                    _descController.text = cur.isEmpty ? chip : '$cur. $chip';
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.sage.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '+ $chip',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            // 4. Tanggal Kejadian
            const Text(
              'Tanggal Kejadian *',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            InkWell(
              onTap: _pickIncidentDate,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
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
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const Text(
                      'Ubah',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 5. Data Pelapor (Tanpa Tulisan Wisatawan WISGO)
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Nama Pelapor *',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextField(
                        controller: _nameController,
                        style: const TextStyle(fontSize: 12),
                        decoration: _fieldDecoration(
                          hintText: 'Masukkan nama pelapor',
                          radius: 10,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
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
                      const Text(
                        'No. WhatsApp / Kontak *',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextField(
                        controller: _contactController,
                        keyboardType: TextInputType.phone,
                        style: const TextStyle(fontSize: 12),
                        decoration: _fieldDecoration(
                          hintText: '08xxxxxxxxxx',
                          radius: 10,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (_validationError != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.dangerBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.terracotta.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 16,
                      color: AppColors.terracotta,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _validationError!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.terracotta,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 6. Tombol Kirim Laporan Validasi Lapangan
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 16),
                label: Text(
                  _isSubmitting
                      ? 'Mengirim Laporan Validasi...'
                      : 'Kirim Laporan Validasi Lapangan',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.terracotta,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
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

  InputDecoration _fieldDecoration({
    required String hintText,
    double radius = 12,
    EdgeInsetsGeometry contentPadding = const EdgeInsets.all(12),
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(fontSize: 11.5, color: AppColors.muted),
      filled: true,
      fillColor: Colors.white,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isUploaded ? AppColors.successBorder : AppColors.warmBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: isUploaded ? AppColors.successBg : AppColors.creamSubtle,
                  borderRadius: BorderRadius.circular(10),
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
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: isUploaded ? AppColors.success : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onPressed,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.forest,
                  side: const BorderSide(color: AppColors.sageBorder),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  buttonLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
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
                height: 110,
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
