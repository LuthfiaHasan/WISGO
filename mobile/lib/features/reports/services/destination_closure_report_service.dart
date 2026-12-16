import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../core/network/api_config.dart';
import '../../../core/security/input_security.dart';
import '../../../core/security/safe_logger.dart';

/// Hasil pengiriman laporan penutupan destinasi ke Backend (atau fallback lokal saat offline)
class ClosureReportSubmissionResult {
  final ClosureReport report;
  final bool syncedToServer;
  final String statusMessage;

  const ClosureReportSubmissionResult({
    required this.report,
    required this.syncedToServer,
    required this.statusMessage,
  });
}

/// Model Laporan Destinasi Hilang / Tutup Permanen (Terdampak Galodo, Banjir, Longsor, dll)
class ClosureReport {
  final String id;
  final String destinationId;
  final String destinationTitle;
  final String region;
  final String category; // 'Galodo / Lahar Dingin', 'Banjir Bandang', 'Longsor', 'Tutup Otoritas/Adat', 'Lokasi Fiktif'
  final String description;
  final String evidencePhoto;
  final String reporterUserId;
  final String reporterName;
  final String reporterContact;
  final DateTime incidentDate;
  final DateTime reportedAt;
  final String status; // 'pending' | 'approved_closed' | 'rejected' | 'reopened'
  final String? adminNote;
  final bool syncedToServer;

  ClosureReport({
    required this.id,
    required this.destinationId,
    required this.destinationTitle,
    required this.region,
    required this.category,
    required this.description,
    required this.evidencePhoto,
    this.reporterUserId = '',
    required this.reporterName,
    required this.reporterContact,
    DateTime? incidentDate,
    required this.reportedAt,
    this.status = 'pending',
    this.adminNote,
    this.syncedToServer = false,
  }) : incidentDate = incidentDate ?? reportedAt;

  ClosureReport copyWith({
    String? status,
    String? adminNote,
    bool? syncedToServer,
    String? reporterUserId,
  }) {
    return ClosureReport(
      id: id,
      destinationId: destinationId,
      destinationTitle: destinationTitle,
      region: region,
      category: category,
      description: description,
      evidencePhoto: evidencePhoto,
      reporterUserId: reporterUserId ?? this.reporterUserId,
      reporterName: reporterName,
      reporterContact: reporterContact,
      incidentDate: incidentDate,
      reportedAt: reportedAt,
      status: status ?? this.status,
      adminNote: adminNote ?? this.adminNote,
      syncedToServer: syncedToServer ?? this.syncedToServer,
    );
  }

  /// Konversi respons JSON dari Backend (`destination_closure_reports`) menjadi ClosureReport Mobile
  factory ClosureReport.fromBackendJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] ?? 'PENDING_REVIEW').toString().toUpperCase();
    String uiStatus;
    switch (rawStatus) {
      case 'APPROVED_CLOSED':
        uiStatus = 'approved_closed';
        break;
      case 'REJECTED':
        uiStatus = 'rejected';
        break;
      case 'REOPENED':
        uiStatus = 'reopened';
        break;
      default:
        uiStatus = 'pending';
        break;
    }

    final createdAt = DateTime.tryParse((json['created_at'] ?? '').toString()) ?? DateTime.now();
    final incidentDate = DateTime.tryParse((json['incident_date'] ?? '').toString()) ?? createdAt;

    final rawReason = (json['closure_reason'] ?? 'GALODO').toString().toUpperCase();
    final reasonLabel = switch (rawReason) {
      'GALODO' => 'Bencana Galodo & Banjir Lahar Dingin',
      'BANJIR' => 'Banjir Bandang',
      'LONGSOR' => 'Tanah Longsor',
      'TUTUP_PERMANEN' => 'Ditutup Permanen / Lokasi Sudah Hilang',
      'RUSAK_BERAT' => 'Akses / Kawasan Rusak Berat',
      _ => rawReason,
    };

    return ClosureReport(
      id: (json['id'] ?? '').toString(),
      destinationId: (json['destination_id'] ?? '').toString(),
      destinationTitle: (json['destination_name'] ?? json['destination_id'] ?? '').toString(),
      region: (json['city_regency'] ?? 'Sumatera Barat').toString(),
      category: reasonLabel,
      description: (json['description'] ?? '').toString(),
      evidencePhoto: (json['photo_evidence_url'] ?? '').toString(),
      reporterUserId: (json['user_id'] ?? '').toString().trim(),
      reporterName: (json['reporter_name'] ?? 'Wisatawan Pelapor').toString(),
      reporterContact: (json['reporter_phone'] ?? '').toString(),
      incidentDate: incidentDate,
      reportedAt: createdAt,
      status: uiStatus,
      adminNote: (json['admin_notes'] ?? '').toString().trim().isEmpty
          ? null
          : (json['admin_notes'] ?? '').toString(),
      syncedToServer: true,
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

/// Service Terpusat Manajemen Pelaporan & Penutupan Lokasi Wisata di WISGO (Terhubung Live ke Backend API + Offline Fallback)
class DestinationClosureReportService {
  DestinationClosureReportService._();
  static final DestinationClosureReportService instance =
      DestinationClosureReportService._();

  bool _isSyncing = false;
  DateTime? _lastSyncedAt;

  final ValueNotifier<List<ClosureReport>> reports =
      ValueNotifier<List<ClosureReport>>([
    // Sample laporan awal sebagai cadangan offline sebelum sinkronisasi pertama dari Backend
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

  /// Tarik daftar laporan & status penutupan destinasi terbaru dari Backend (`GET /api/v1/destinations/closure-reports`)
  /// sehingga persetujuan tutup / buka kembali oleh Admin di Web Admin otomatis tercermin di Mobile.
  Future<bool> syncFromBackend({bool force = false}) async {
    if (_isSyncing) return false;
    if (!force &&
        _lastSyncedAt != null &&
        DateTime.now().difference(_lastSyncedAt!) < const Duration(seconds: 20)) {
      return true;
    }

    _isSyncing = true;
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/destinations/closure-reports');
      final response = await http.get(
        uri,
        headers: const {'Accept': 'application/json'},
      ).timeout(ApiConfig.timeout);

      if (response.statusCode != 200) {
        return false;
      }

      final decoded = jsonDecode(response.body);
      final rawList = decoded is Map<String, dynamic>
          ? (decoded['closure_reports'] as List<dynamic>? ?? const [])
          : const <dynamic>[];

      final serverReports = rawList
          .whereType<Map<String, dynamic>>()
          .map(ClosureReport.fromBackendJson)
          .toList();

      // Gabungkan laporan offline lokal (yang belum tersinkron) dengan data resmi dari server
      final localUnsynced = reports.value
          .where((r) => !r.syncedToServer && !r.id.startsWith('REP-2026-'))
          .toList();

      final mergedReports = <ClosureReport>[
        ...localUnsynced,
        ...serverReports,
      ];
      if (mergedReports.isNotEmpty) {
        reports.value = mergedReports;
      }

      // Sinkronkan map closedDestinations berdasarkan laporan APPROVED_CLOSED dari Backend
      final updatedClosed =
          Map<String, DestinationClosureStatus>.from(closedDestinations.value);

      for (final rep in serverReports) {
        if (rep.status == 'approved_closed') {
          updatedClosed[rep.destinationId] = DestinationClosureStatus(
            destinationId: rep.destinationId,
            destinationTitle: rep.destinationTitle,
            reason: rep.category,
            closedAt: rep.reportedAt,
            verifiedBy: 'Tim Verifikasi Dispar & BPBD Sumbar',
            description: rep.adminNote ?? rep.description,
            evidencePhoto: rep.evidencePhoto.isEmpty ? null : rep.evidencePhoto,
          );
        } else if (rep.status == 'reopened') {
          // Hapus status tutup jika Admin membuka kembali lokasi (REOPENED)
          updatedClosed.remove(rep.destinationId);
          updatedClosed.removeWhere((_, v) =>
              v.destinationTitle.toLowerCase() ==
              rep.destinationTitle.toLowerCase());
        }
      }

      closedDestinations.value = updatedClosed;
      _lastSyncedAt = DateTime.now();
      return true;
    } catch (e) {
      SafeLogger.recordError(
        'ClosureReportService',
        e,
        contextNote: 'syncFromBackend offline fallback',
      );
      return false;
    } finally {
      _isSyncing = false;
    }
  }

  /// Mengirim laporan destinasi hilang/ditutup ke Backend via multipart/form-data (bukti foto asli)
  /// dengan fallback simpan lokal otomatis bila HP sedang offline tanpa sinyal.
  Future<ClosureReportSubmissionResult> submitReportToBackend({
    required String destinationId,
    required String destinationTitle,
    required String region,
    required String category,
    required String description,
    required String evidencePhoto,
    Uint8List? evidencePhotoBytes,
    DateTime? incidentDate,
    required String reporterName,
    required String reporterContact,
    String? userId,
  }) async {
    final now = DateTime.now();
    final incident = incidentDate ?? now;

    try {
      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/destinations/${Uri.encodeComponent(destinationId)}/report-closed',
      );
      final request = http.MultipartRequest('POST', uri);
      request.headers['Accept'] = 'application/json';
      if (ApiConfig.authToken != null && ApiConfig.authToken!.trim().isNotEmpty) {
        request.headers['Authorization'] = 'Bearer ${ApiConfig.authToken!.trim()}';
      }

      final safeDestTitle =
          InputSecurity.sanitizePlainText(destinationTitle, maxLength: 140);
      final safeRegion =
          InputSecurity.sanitizePlainText(region, maxLength: 100);
      final safeCategory =
          InputSecurity.sanitizePlainText(category, maxLength: 80);
      final safeDescription =
          InputSecurity.sanitizeMultilineText(description, maxLength: 1500);
      final safeReporterName =
          InputSecurity.sanitizePlainText(reporterName, maxLength: 100);
      final safeReporterContact = InputSecurity.sanitizePhone(reporterContact);

      request.fields['destination_id'] = destinationId;
      request.fields['destination_name'] = safeDestTitle;
      request.fields['city_regency'] = safeRegion;
      request.fields['user_id'] = (userId != null && userId.trim().isNotEmpty)
          ? userId.trim()
          : ApiConfig.currentUserId;
      request.fields['reporter_name'] = safeReporterName;
      request.fields['reporter_phone'] = safeReporterContact;
      request.fields['closure_reason'] = safeCategory;
      request.fields['description'] = safeDescription;
      request.fields['incident_date'] = incident.toIso8601String().split('T').first;
      request.fields['photo_evidence_url'] = evidencePhoto;
      request.fields['is_permanent'] = 'true';

      if (evidencePhotoBytes != null && evidencePhotoBytes.isNotEmpty) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'photo',
            evidencePhotoBytes,
            filename: evidencePhoto.trim().isEmpty ? 'bukti-foto.jpg' : evidencePhoto.trim(),
          ),
        );
      }

      final streamed = await request.send().timeout(const Duration(seconds: 25));
      final bodyStr = await streamed.stream.bytesToString();

      if (streamed.statusCode == 200 || streamed.statusCode == 201) {
        final decoded = jsonDecode(bodyStr);
        if (decoded is Map<String, dynamic> &&
            decoded['closure_report'] is Map<String, dynamic>) {
          final serverReport = ClosureReport.fromBackendJson(
            decoded['closure_report'] as Map<String, dynamic>,
          );
          final updated = List<ClosureReport>.from(reports.value)
            ..removeWhere((r) => r.id == serverReport.id)
            ..insert(0, serverReport);
          reports.value = updated;
          return ClosureReportSubmissionResult(
            report: serverReport,
            syncedToServer: true,
            statusMessage:
                (decoded['message'] ?? 'Laporan berhasil terkirim ke server WISGO & masuk antrean review Admin.')
                    .toString(),
          );
        }
      }
    } catch (e) {
      SafeLogger.recordError(
        'ClosureReportService',
        e,
        contextNote: 'submitReportToBackend offline fallback',
      );
    }

    // Fallback offline aman: simpan di perangkat lokal agar laporan pelapor tidak hilang
    final localReport = submitReport(
      destinationId: destinationId,
      destinationTitle: destinationTitle,
      region: region,
      category: category,
      description: description,
      evidencePhoto: evidencePhoto,
      incidentDate: incident,
      reporterName: reporterName,
      reporterContact: reporterContact,
    );
    return ClosureReportSubmissionResult(
      report: localReport,
      syncedToServer: false,
      statusMessage:
          'Server tidak terjangkau (mode offline). Laporan disimpan di perangkat dan siap disinkronkan saat koneksi kembali.',
    );
  }

  /// Mengajukan laporan baru secara lokal (sinkron / offline fallback)
  ClosureReport submitReport({
    required String destinationId,
    required String destinationTitle,
    required String region,
    required String category,
    required String description,
    required String evidencePhoto,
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
      reporterUserId: ApiConfig.currentUserId,
      reporterName: reporterName,
      reporterContact: reporterContact,
      incidentDate: incidentDate ?? now,
      reportedAt: now,
      status: 'pending',
      syncedToServer: false,
    );

    final updated = List<ClosureReport>.from(reports.value)..insert(0, report);
    reports.value = updated;
    return report;
  }

  /// Normalisasi digit nomor HP Indonesia agar `0812...`, `62812...`, `+62 812-...` setara.
  static String _normalizePhoneDigits(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('62')) return '0${digits.substring(2)}';
    return digits;
  }

  /// Hitung hanya laporan penutupan bencana milik akun aktif (tidak menghitung laporan pengguna lain).
  int countReportsForUser({
    required String userId,
    String phone = '',
  }) {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty) return 0;
    final normUserPhone = _normalizePhoneDigits(phone);

    int count = 0;
    for (final r in reports.value) {
      final reportUid = r.reporterUserId.trim();
      if (reportUid.isNotEmpty) {
        if (reportUid == cleanUid) count++;
        continue;
      }
      if (normUserPhone.length >= 8) {
        final reportPhone = _normalizePhoneDigits(r.reporterContact);
        if (reportPhone.isNotEmpty && reportPhone == normUserPhone) {
          count++;
        }
      }
    }
    return count;
  }

  /// Admin menyetujui dan menutup destinasi (memperbarui state lokal instan + sinkron ke Backend API `/admin/closure-reports/:id/approve`)
  Future<bool> approveAndCloseDestinationAsync({
    required String reportId,
    String? customAdminNote,
    String verifiedBy = 'Tim Verifikasi Dispar & BPBD Sumbar',
  }) async {
    approveAndCloseDestination(
      reportId: reportId,
      customAdminNote: customAdminNote,
      verifiedBy: verifiedBy,
    );

    try {
      final token = ApiConfig.isAuthenticated ? ApiConfig.authToken : null;
      final role = ApiConfig.currentUserRole.toLowerCase();
      final isAdminSession =
          token != null && (role == 'admin_dispar' || role == 'admin');
      if (!isAdminSession) {
        return false;
      }

      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/admin/closure-reports/${Uri.encodeComponent(reportId)}/approve',
      );
      final safeAdminNote = InputSecurity.sanitizeMultilineText(
        customAdminNote ??
            'Laporan telah diverifikasi lapangan oleh $verifiedBy. Destinasi resmi ditutup di WISGO.',
        maxLength: 500,
      );

      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'admin_id': ApiConfig.currentUserId,
              'admin_notes': safeAdminNote,
            }),
          )
          .timeout(ApiConfig.timeout);

      if (response.statusCode == 200 || response.statusCode == 201) {
        await syncFromBackend(force: true);
        return true;
      }
    } catch (e) {
      SafeLogger.recordError(
        'ClosureReportService',
        e,
        contextNote: 'approveAndCloseDestinationAsync offline fallback',
      );
    }
    return false;
  }

  /// Admin mereview dan menyetujui penutupan lokasi dari WISGO (update state lokal langsung)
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

  /// Membuka kembali destinasi di lokal + sinkron ke Backend API (`/admin/closure-reports/:id/reopen`)
  Future<bool> reopenDestinationAsync(String reportOrDestId) async {
    reopenDestination(reportOrDestId);
    try {
      final token = ApiConfig.isAuthenticated ? ApiConfig.authToken : null;
      final role = ApiConfig.currentUserRole.toLowerCase();
      final isAdminSession =
          token != null && (role == 'admin_dispar' || role == 'admin');
      if (!isAdminSession) {
        return false;
      }

      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/admin/closure-reports/${Uri.encodeComponent(reportOrDestId)}/reopen',
      );

      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'admin_id': ApiConfig.currentUserId,
              'admin_notes':
                  'Lokasi wisata telah selesai direvitalisasi dan dibuka kembali di WISGO.',
            }),
          )
          .timeout(ApiConfig.timeout);

      if (response.statusCode == 200 || response.statusCode == 201) {
        await syncFromBackend(force: true);
        return true;
      }
    } catch (e) {
      SafeLogger.recordError(
        'ClosureReportService',
        e,
        contextNote: 'reopenDestinationAsync offline fallback',
      );
    }
    return false;
  }

  /// Membuka kembali destinasi jika telah selesai direvitalisasi & dinyatakan aman
  void reopenDestination(String destinationId) {
    final currentClosed =
        Map<String, DestinationClosureStatus>.from(closedDestinations.value);
    currentClosed.remove(destinationId);
    closedDestinations.value = currentClosed;
  }

  /// Mengecek apakah suatu destinasi ditutup permanen (cocokkan ID persis maupun slug/nama)
  bool isDestinationClosed(String destinationId, {String? destinationTitle}) {
    return getClosureStatus(destinationId, destinationTitle: destinationTitle) !=
        null;
  }

  /// Mengambil data status penutupan (mendukung ID backend `dest-001` maupun slug Mobile `lembah-harau`)
  DestinationClosureStatus? getClosureStatus(
    String destinationId, {
    String? destinationTitle,
  }) {
    final map = closedDestinations.value;
    if (map.containsKey(destinationId)) return map[destinationId];

    final idNorm = destinationId.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final titleNorm = (destinationTitle ?? '').toLowerCase().trim();

    for (final status in map.values) {
      final sIdNorm =
          status.destinationId.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      final sTitleLow = status.destinationTitle.toLowerCase().trim();
      final sTitleNorm = sTitleLow.replaceAll(RegExp(r'[^a-z0-9]'), '');
      if (idNorm.isNotEmpty &&
          (sIdNorm == idNorm || (idNorm.length >= 5 && sTitleNorm.contains(idNorm)))) {
        return status;
      }
      if (titleNorm.isNotEmpty &&
          (sTitleLow.contains(titleNorm) || titleNorm.contains(sTitleLow))) {
        return status;
      }
    }
    return null;
  }

  /// Mencocokkan status penutupan lokasi dengan paket Open Trip (berdasarkan ID atau nama destinasi)
  DestinationClosureStatus? findClosureForTrip({
    required String destinationId,
    required String destinationTitle,
  }) {
    final direct = getClosureStatus(
      destinationId,
      destinationTitle: destinationTitle,
    );
    if (direct != null) return direct;

    final map = closedDestinations.value;
    final targetLower = destinationTitle.toLowerCase();
    for (final status in map.values) {
      final closedIdWords =
          status.destinationId.split('-').where((w) => w.length >= 4);
      for (final kw in closedIdWords) {
        if (kw != 'terpencil' && kw != 'padang' && targetLower.contains(kw)) {
          return status;
        }
      }
    }
    return null;
  }
}
