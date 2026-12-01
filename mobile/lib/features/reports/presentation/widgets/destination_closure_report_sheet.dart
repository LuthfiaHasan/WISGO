import 'package:flutter/material.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../services/destination_closure_report_service.dart';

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
  late String _selectedCategory;
  final _descController = TextEditingController();
  final _nameController = TextEditingController();
  final _contactController = TextEditingController();
  late String _selectedPhoto;

  final List<String> _categories = [
    'Bencana Galodo & Lahar Dingin',
    'Banjir Bandang & Taman Hanyut',
    'Longsor & Akses Putus Total',
    'Ditutup Permanen Otoritas / Adat',
    'Lokasi Fiktif / Tidak Ditemukan',
  ];

  late final List<Map<String, String>> _sampleEvidencePhotos;

  @override
  void initState() {
    super.initState();
    _selectedDestination = widget.destination ?? kAllSumbarDestinations.first;
    _selectedCategory = _categories.first;
    _selectedPhoto = 'assets/images/activity_lembah_anai.jpg';

    _sampleEvidencePhotos = [
      {
        'label': 'Endapan Galodo & Batu',
        'path': 'assets/images/activity_lembah_anai.jpg',
      },
      {
        'label': 'Tanah Longsor & Tebing',
        'path': 'assets/images/activity_pariangan.jpg',
      },
      {
        'label': 'Kondisi Foto Destinasi',
        'path': _selectedDestination.imageUrl,
      },
    ];

    final user = ApiConfig.currentUser;
    if (user != null) {
      _nameController.text = user.fullName;
      _contactController.text = user.phoneNumber;
    } else {
      _nameController.text = 'Wisatawan Peduli Sumbar';
      _contactController.text = '+62 812-7000-8899';
    }
  }

  @override
  void dispose() {
    _descController.dispose();
    _nameController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  void _submit() {
    final desc = _descController.text.trim();
    if (desc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan tuliskan deskripsi kondisi lokasi terkini.'),
          backgroundColor: AppColors.terracotta,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final reporterName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : 'Wisatawan Peduli Sumbar';
    final reporterContact = _contactController.text.trim().isNotEmpty
        ? _contactController.text.trim()
        : '+62 812-0000-0000';

    final report = DestinationClosureReportService.instance.submitReport(
      destinationId: _selectedDestination.id,
      destinationTitle: _selectedDestination.title,
      region: _selectedDestination.subRegion,
      category: _selectedCategory,
      description: desc,
      evidencePhoto: _selectedPhoto,
      reporterName: reporterName,
      reporterContact: reporterContact,
    );

    _showReportConfirmationDialog(report);
  }

  void _showReportConfirmationDialog(ClosureReport report) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.terracotta.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.assignment_turned_in_rounded,
                color: AppColors.terracotta,
                size: 24,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Laporan Diterima',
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
              'Kategori: ${report.category}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.terracotta,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.sage.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.sageBorder),
              ),
              child: const Text(
                '📢 Prosedur Verifikasi: Laporan telah masuk ke antrean Tim Mitigasi Dispar & BPBD Sumatera Barat. Jika tervalidasi di lapangan, destinasi akan resmi ditutup di aplikasi demi keselamatan wisatawan.',
                style: TextStyle(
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
            onPressed: () {
              Navigator.pop(ctx);
              // Simulasi aksi Admin: Langsung setujui dan tutup destinasi
              DestinationClosureReportService.instance.approveAndCloseDestination(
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
                      '⚠️ Destinasi "${report.destinationTitle}" resmi DITUTUP di WISGO.',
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

            // Kategori Alasan
            const Text(
              'Penyebab Lokasi Tidak Aktif / Hilang',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _categories.map((cat) {
                final selected = _selectedCategory == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: selected,
                  onSelected: (val) {
                    if (val) setState(() => _selectedCategory = cat);
                  },
                  selectedColor: AppColors.terracotta,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.ink,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: selected
                          ? AppColors.terracotta
                          : AppColors.warmBorder,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            // Bukti Foto Lapangan
            const Text(
              'Bukti Foto Lapangan / Kondisi Saat Ini',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 100,
                width: double.infinity,
                child: _selectedPhoto.startsWith('assets/')
                    ? Image.asset(
                        _selectedPhoto,
                        fit: BoxFit.cover,
                      )
                    : Image.network(
                        _selectedPhoto,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: AppColors.creamSubtle,
                          child: const Icon(Icons.image_not_supported_rounded),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _sampleEvidencePhotos.map((sample) {
                final isSelected = _selectedPhoto == sample['path'];
                return ChoiceChip(
                  label: Text(sample['label']!),
                  selected: isSelected,
                  onSelected: (val) {
                    if (val) setState(() => _selectedPhoto = sample['path']!);
                  },
                  selectedColor: AppColors.forest,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : AppColors.ink,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: isSelected
                          ? AppColors.forest
                          : AppColors.warmBorder,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),

            // Penjelasan Kondisi Terkini
            const Text(
              'Kronologi / Penjelasan Kondisi Terkini',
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
              decoration: InputDecoration(
                hintText:
                    'Jelaskan kondisi lokasi saat ini (misal: "Air terjun tertimbun endapan galodo lahar dingin Marapi setinggi 3 meter, jembatan akses putus total dan tidak ada warga lagi di lokasi").',
                hintStyle: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.all(12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.warmBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.warmBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      const BorderSide(color: AppColors.terracotta, width: 1.5),
                ),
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

            // Data Pelapor
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Nama Pelapor',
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
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                const BorderSide(color: AppColors.warmBorder),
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
                        'No. WhatsApp / Kontak',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextField(
                        controller: _contactController,
                        style: const TextStyle(fontSize: 12),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide:
                                const BorderSide(color: AppColors.warmBorder),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Tombol Kirim
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.send_rounded, size: 16),
                label: const Text(
                  'Kirim Laporan Validasi Lapangan',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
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
}
