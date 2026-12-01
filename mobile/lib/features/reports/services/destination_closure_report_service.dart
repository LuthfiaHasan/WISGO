import 'package:flutter/foundation.dart';

/// Model Laporan Destinasi Hilang / Tutup Permanen (Terdampak Galodo, Banjir, Longsor, dll)
class ClosureReport {
  final String id;
  final String destinationId;
  final String destinationTitle;
  final String region;
  final String category; // 'Galodo / Lahar Dingin', 'Banjir Bandang', 'Longsor', 'Tutup Otoritas/Adat', 'Lokasi Fiktif'
  final String description;
  final String evidencePhoto;
  final String? evidenceVideo;
  final String reporterName;
  final String reporterContact;
  final DateTime incidentDate;
  final DateTime reportedAt;
  final String status; // 'pending' | 'approved_closed' | 'rejected'
  final String? adminNote;

  ClosureReport({
    required this.id,
    required this.destinationId,
    required this.destinationTitle,
    required this.region,
    required this.category,
    required this.description,
    required this.evidencePhoto,
    this.evidenceVideo,
    required this.reporterName,
    required this.reporterContact,
    DateTime? incidentDate,
    required this.reportedAt,
    this.status = 'pending',
    this.adminNote,
  }) : incidentDate = incidentDate ?? reportedAt;

  ClosureReport copyWith({
    String? status,
    String? adminNote,
  }) {
    return ClosureReport(
      id: id,
      destinationId: destinationId,
      destinationTitle: destinationTitle,
      region: region,
      category: category,
      description: description,
      evidencePhoto: evidencePhoto,
      evidenceVideo: evidenceVideo,
      reporterName: reporterName,
      reporterContact: reporterContact,
      incidentDate: incidentDate,
      reportedAt: reportedAt,
      status: status ?? this.status,
      adminNote: adminNote ?? this.adminNote,
    );
  }
}

/// Status Resmi Penutupan Destinasi di WISGO
class DestinationClosureStatus {
  final String destinationId;
  final String destinationTitle;
  final String reason;
  final DateTime closedAt;
  final String verifiedBy;
  final String description;
  final String? evidencePhoto;

  const DestinationClosureStatus({
    required this.destinationId,
    required this.destinationTitle,
    required this.reason,
    required this.closedAt,
    required this.verifiedBy,
    required this.description,
    this.evidencePhoto,
  });
}

/// Service Terpusat Manajemen Pelaporan & Penutupan Lokasi Wisata di WISGO
class DestinationClosureReportService {
  DestinationClosureReportService._();
  static final DestinationClosureReportService instance =
      DestinationClosureReportService._();

  final ValueNotifier<List<ClosureReport>> reports =
      ValueNotifier<List<ClosureReport>>([
    // Sample laporan yang sudah terverifikasi sebelumnya demi konteks nyata Sumbar
    ClosureReport(
      id: 'REP-2026-001',
      destinationId: 'dest_lembah_anai_lama',
      destinationTitle: 'Pemandian Alami Pinggir Sungai Lembah Anai',
      region: 'Kab. Tanah Datar',
      category: 'Bencana Galodo & Banjir Lahar Dingin',
      description:
          'Kawasan pemandian alami dan warung pinggir sungai tersapu galodo lahar dingin Gunung Marapi. Akses jalan dan sempadan sungai tertutup batu besar dan endapan lumpur pekat.',
      evidencePhoto: 'assets/images/activity_lembah_anai.jpg',
      reporterName: 'Mak Katik (Warga Silaing)',
      reporterContact: '+62 813-7422-9900',
      reportedAt: DateTime.now().subtract(const Duration(days: 3)),
      status: 'approved_closed',
      adminNote:
          'Diverifikasi Dispar & BPBD Sumbar: Titik pemandian resmi ditutup permanen demi mitigasi keselamatan jiwa wisatawan.',
    ),
  ]);

  final ValueNotifier<Map<String, DestinationClosureStatus>> closedDestinations =
      ValueNotifier<Map<String, DestinationClosureStatus>>({
    'dest_lembah_anai_lama': DestinationClosureStatus(
      destinationId: 'dest_lembah_anai_lama',
      destinationTitle: 'Pemandian Alami Pinggir Sungai Lembah Anai',
      reason: 'Bencana Galodo & Banjir Lahar Dingin',
      closedAt: DateTime.now().subtract(const Duration(days: 2)),
      verifiedBy: 'BPBD Sumbar & Dispar Prov. Sumbar',
      description:
          'Lokasi telah rata dengan material galodo marapi dan dinyatakan zona merah berbahaya. Kunjungan resmi ditutup.',
      evidencePhoto: 'assets/images/activity_lembah_anai.jpg',
    ),
    'nyarai-terpencil': DestinationClosureStatus(
      destinationId: 'nyarai-terpencil',
      destinationTitle: 'Ekowisata Air Terjun Nyarai & Lubuk Salero',
      reason: 'Bencana Galodo & Banjir Bandang Hulu Sungai',
      closedAt: DateTime.now().subtract(const Duration(days: 1)),
      verifiedBy: 'BPBD Kab. Padang Pariaman & Dispar Sumbar',
      description:
          'Debit air bah dan material gelondongan kayu galodo merusak jembatan penyeberangan serta jalur trekking utama. Lokasi ditutup total demi keselamatan wisatawan.',
      evidencePhoto: 'assets/images/activity_lembah_anai.jpg',
    ),
  });

  /// Mengajukan laporan baru dari masyarakat / pelapor lapangan
  ClosureReport submitReport({
    required String destinationId,
    required String destinationTitle,
    required String region,
    required String category,
    required String description,
    required String evidencePhoto,
    String? evidenceVideo,
    DateTime? incidentDate,
    required String reporterName,
    required String reporterContact,
  }) {
    final now = DateTime.now();
    final report = ClosureReport(
      id: 'REP-${now.millisecondsSinceEpoch}',
      destinationId: destinationId,
      destinationTitle: destinationTitle,
      region: region,
      category: category,
      description: description,
      evidencePhoto: evidencePhoto,
      evidenceVideo: evidenceVideo,
      reporterName: reporterName,
      reporterContact: reporterContact,
      incidentDate: incidentDate ?? now,
      reportedAt: now,
      status: 'pending',
    );

    final updated = List<ClosureReport>.from(reports.value)..insert(0, report);
    reports.value = updated;
    return report;
  }

  /// Admin mereview dan menyetujui penutupan lokasi dari WISGO
  void approveAndCloseDestination({
    required String reportId,
    String? customAdminNote,
    String verifiedBy = 'Tim Verifikasi Dispar & BPBD Sumbar',
  }) {
    final list = List<ClosureReport>.from(reports.value);
    final idx = list.indexWhere((r) => r.id == reportId);
    if (idx == -1) return;

    final report = list[idx];
    final note = customAdminNote ??
        'Laporan telah diverifikasi lapangan oleh $verifiedBy. Destinasi resmi dinonaktifkan dari katalog aktif WISGO demi keselamatan wisatawan.';

    list[idx] = report.copyWith(
      status: 'approved_closed',
      adminNote: note,
    );
    reports.value = list;

    // Tambahkan ke map destinasi yang ditutup
    final currentClosed =
        Map<String, DestinationClosureStatus>.from(closedDestinations.value);
    currentClosed[report.destinationId] = DestinationClosureStatus(
      destinationId: report.destinationId,
      destinationTitle: report.destinationTitle,
      reason: report.category,
      closedAt: DateTime.now(),
      verifiedBy: verifiedBy,
      description: report.description,
      evidencePhoto: report.evidencePhoto,
    );
    closedDestinations.value = currentClosed;
  }

  /// Tutup destinasi secara langsung (admin shortcut / simulasi instan)
  void closeDestinationDirectly({
    required String destinationId,
    required String destinationTitle,
    required String reason,
    required String description,
    String? evidencePhoto,
    String verifiedBy = 'Tim Verifikasi Dispar & BPBD Sumbar',
  }) {
    final currentClosed =
        Map<String, DestinationClosureStatus>.from(closedDestinations.value);
    currentClosed[destinationId] = DestinationClosureStatus(
      destinationId: destinationId,
      destinationTitle: destinationTitle,
      reason: reason,
      closedAt: DateTime.now(),
      verifiedBy: verifiedBy,
      description: description,
      evidencePhoto: evidencePhoto,
    );
    closedDestinations.value = currentClosed;
  }

  /// Membuka kembali destinasi jika telah selesai direvitalisasi & dinyatakan aman
  void reopenDestination(String destinationId) {
    final currentClosed =
        Map<String, DestinationClosureStatus>.from(closedDestinations.value);
    currentClosed.remove(destinationId);
    closedDestinations.value = currentClosed;
  }

  /// Mengecek apakah suatu destinasi ditutup permanen
  bool isDestinationClosed(String destinationId) {
    return closedDestinations.value.containsKey(destinationId);
  }

  /// Mengambil data status penutupan
  DestinationClosureStatus? getClosureStatus(String destinationId) {
    return closedDestinations.value[destinationId];
  }

  /// Mencocokkan status penutupan lokasi dengan paket Open Trip (berdasarkan ID atau nama destinasi)
  DestinationClosureStatus? findClosureForTrip({
    required String destinationId,
    required String destinationTitle,
  }) {
    final map = closedDestinations.value;
    if (map.containsKey(destinationId)) return map[destinationId];

    final targetLower = destinationTitle.toLowerCase();
    for (final status in map.values) {
      final closedLower = status.destinationTitle.toLowerCase();
      final closedIdWords = status.destinationId.split('-').where((w) => w.length >= 4);
      if (targetLower.contains(closedLower) || closedLower.contains(targetLower)) {
        return status;
      }
      for (final kw in closedIdWords) {
        if (kw != 'terpencil' && kw != 'padang' && targetLower.contains(kw)) {
          return status;
        }
      }
    }
    return null;
  }
}
