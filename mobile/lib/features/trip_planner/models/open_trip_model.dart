import 'package:flutter/material.dart';
import '../../../core/network/api_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../fair_price/data/models/fair_price_tariff_model.dart';

/// Peran pengguna aktif pada fitur Trip Go (Wisatawan/Peserta vs Penyelenggara/Host)
enum TripGoRole {
  participant,
  organizer,
}

/// Status verifikasi admin untuk pengajuan Open Trip baru oleh penyelenggara
enum TripVerificationStatus {
  pendingAdmin,
  approved,
  rejected,
}

/// Bridge notifikasi status verifikasi Admin (Disetujui / Ditolak) ke Pusat Notifikasi
class OrganizerNotificationBridge {
  OrganizerNotificationBridge._();
  static final ValueNotifier<Map<String, dynamic>?> latestNotif =
      ValueNotifier<Map<String, dynamic>?>(null);

  static void emit({
    required String tripId,
    required String tripTitle,
    required bool approved,
    String reason = '',
  }) {
    latestNotif.value = {
      'id': 'notif_admin_${tripId}_${DateTime.now().millisecondsSinceEpoch}',
      'title': approved
          ? 'Open Trip Disetujui Admin ✓'
          : 'Pengajuan Open Trip Ditolak',
      'message': approved
          ? 'Selamat! "$tripTitle" telah diverifikasi Admin WISGO. Menu Manajemen Penyelenggara kini aktif.'
          : 'Pengajuan "$tripTitle" ditolak Admin: ${reason.isEmpty ? 'Dokumen KTP/Lisensi perlu diperbaiki.' : reason}',
      'time': 'Baru saja',
      'isRead': false,
      'type': approved ? 'opentrip' : 'admin_rejected',
      'tripId': tripId,
    };
  }
}

/// Model Penyelenggara Terverifikasi (Item 2 Spesifikasi Trip Go)
class VerifiedOrganizer {
  final String id;
  final String name;
  final bool isVerified;
  final String verificationBadge;
  final String ktpStatus;
  final String ktpUploadStatus;
  final String licenseNumber;
  final String specialCompetency;
  final double rating;
  final int completedTrips;
  final String phone;
  final String socialMedia;
  final String experienceYears;
  final String organizationName;
  final String escrowProtectionNote;

  const VerifiedOrganizer({
    required this.id,
    required this.name,
    this.isVerified = true,
    this.verificationBadge = 'Penyelenggara Terverifikasi WISGO',
    this.ktpStatus = 'Terverifikasi e-KTP Dukcapil RI',
    this.ktpUploadStatus = 'Dokumen e-KTP Terunggah & Valid',
    required this.licenseNumber,
    this.specialCompetency = '',
    this.rating = 0.0,
    this.completedTrips = 0,
    required this.phone,
    this.socialMedia = '-',
    this.experienceYears = '',
    required this.organizationName,
    this.escrowProtectionNote =
        'Dana peserta ditahan di Rekening Penampung (Escrow) WISGO dan baru diteruskan ke penyelenggara setelah trip selesai dan terkonfirmasi.',
  });
}

/// Model Kategori Master Dinamis (sinkron dengan tabel master `categories` BE-2 / Admin)
class MasterCategoryOption {
  final String id;
  final String slug;
  final String name;
  final String moduleType;
  final String description;
  final String colorHex;
  final int sortOrder;

  const MasterCategoryOption({
    required this.id,
    this.slug = '',
    required this.name,
    required this.moduleType,
    this.description = '',
    this.colorHex = '',
    this.sortOrder = 0,
  });

  factory MasterCategoryOption.fromJson(Map<String, dynamic> json) {
    final rawSort = json['sort_order'];
    final parsedSort = rawSort is num
        ? rawSort.toInt()
        : (int.tryParse('${rawSort ?? ''}') ?? 0);
    return MasterCategoryOption(
      id: (json['id'] ?? '').toString().trim(),
      slug: (json['slug'] ?? '').toString().trim(),
      name: (json['name'] ?? '').toString().trim(),
      moduleType: (json['module_type'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString().trim(),
      colorHex: (json['color_hex'] ?? '').toString().trim(),
      sortOrder: parsedSort,
    );
  }
}

/// Daftar nama kategori default Kesiapan Trip (backward-compatible constant)
const List<String> kReadinessCategories = [
  'Transportasi',
  'Perizinan',
  'Akomodasi',
  'Logistik',
  'Keamanan',
];

/// Fallback lokal 5 kategori Kesiapan Trip saat offline (sinkron dengan seeder DB `trip_readiness`)
const List<MasterCategoryOption> kDefaultReadinessCategories = [
  MasterCategoryOption(id: 'cat_rdy_transportasi', slug: 'transportasi', name: 'Transportasi', moduleType: 'trip_readiness', sortOrder: 1),
  MasterCategoryOption(id: 'cat_rdy_perizinan', slug: 'perizinan', name: 'Perizinan', moduleType: 'trip_readiness', sortOrder: 2),
  MasterCategoryOption(id: 'cat_rdy_akomodasi', slug: 'akomodasi', name: 'Akomodasi', moduleType: 'trip_readiness', sortOrder: 3),
  MasterCategoryOption(id: 'cat_rdy_logistik', slug: 'logistik', name: 'Logistik', moduleType: 'trip_readiness', sortOrder: 4),
  MasterCategoryOption(id: 'cat_rdy_keamanan', slug: 'keamanan', name: 'Keamanan', moduleType: 'trip_readiness', sortOrder: 5),
];

/// Fallback lokal 5 kategori Barang Bawaan saat offline (sinkron dengan seeder DB `trip_packing`)
const List<MasterCategoryOption> kDefaultPackingCategories = [
  MasterCategoryOption(id: 'cat_pck_pakaian', slug: 'pakaian-alas-kaki', name: 'Pakaian & Alas Kaki', moduleType: 'trip_packing', sortOrder: 1),
  MasterCategoryOption(id: 'cat_pck_kesehatan', slug: 'kesehatan-p3k', name: 'Kesehatan & P3K', moduleType: 'trip_packing', sortOrder: 2),
  MasterCategoryOption(id: 'cat_pck_elektronik', slug: 'elektronik-gadget', name: 'Elektronik & Gadget', moduleType: 'trip_packing', sortOrder: 3),
  MasterCategoryOption(id: 'cat_pck_dokumen', slug: 'dokumen-ibadah', name: 'Dokumen & Ibadah', moduleType: 'trip_packing', sortOrder: 4),
  MasterCategoryOption(id: 'cat_pck_lainnya', slug: 'lainnya', name: 'Lainnya', moduleType: 'trip_packing', sortOrder: 5),
];

/// Model Kesiapan Operasional Perjalanan (Item 1 Trip Planner — Host-Only)
class TripReadinessItem {
  final String id;
  final String title;
  final String description;
  bool isDone;
  final String categoryId;
  final String category; // Dinamis dari tabel master categories (module_type: trip_readiness)

  TripReadinessItem({
    required this.id,
    required this.title,
    required this.description,
    this.isDone = false,
    this.categoryId = '',
    required this.category,
  });

  factory TripReadinessItem.fromBackendJson(Map<String, dynamic> json) {
    final rawCatId = (json['category_id'] ?? '').toString().trim();
    final rawCat = (json['category'] ?? '').toString().trim();
    final isKnownLocal = kReadinessCategories.any(
      (c) => c.toLowerCase() == rawCat.toLowerCase(),
    );
    final resolvedCat = rawCat.isEmpty
        ? 'Logistik'
        : (rawCatId.isNotEmpty || isKnownLocal ? rawCat : 'Logistik');
    final rawDone = json['is_done'];
    final parsedDone = rawDone is bool ? rawDone : false;
    return TripReadinessItem(
      id: (json['id'] ?? '').toString().trim(),
      title: (json['title'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString().trim(),
      categoryId: rawCatId,
      category: resolvedCat,
      isDone: parsedDone,
    );
  }

  Map<String, dynamic> toBackendJson({int? sortOrder}) {
    return {
      if (id.isNotEmpty) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      'title': title,
      'description': description,
      if (categoryId.isNotEmpty) 'category_id': categoryId,
      'category': category,
      'is_done': isDone,
    };
  }
}

/// Model Pembagian Jobdesk Tim (Item 2 Trip Planner)
class TripJobdeskItem {
  final String id;
  final String roleTitle;
  final String picName;
  final String picRole; // 'Penyelenggara' atau 'Peserta'
  final List<String> tasks;
  String status; // 'Siap', 'Sedang Berjalan', 'Selesai'
  final IconData icon;

  TripJobdeskItem({
    required this.id,
    required this.roleTitle,
    required this.picName,
    this.picRole = 'Peserta',
    required this.tasks,
    this.status = 'Siap',
    required this.icon,
  });
}

/// Model Checklist Barang Bawaan Peserta (Daftar Host + Bukti Konfirmasi Peserta)
class TripPackingItem {
  final String id;
  final String categoryId;
  final String category; // Dinamis dari tabel master categories (module_type: trip_packing)
  final String itemName;
  final String notes;
  final bool isRequired;
  bool isPacked;
  String? checkedAt;

  TripPackingItem({
    required this.id,
    this.categoryId = '',
    required this.category,
    required this.itemName,
    this.notes = '',
    this.isRequired = true,
    this.isPacked = false,
    this.checkedAt,
  });

  factory TripPackingItem.fromBackendJson(
    Map<String, dynamic> json, {
    bool isPacked = false,
    String? checkedAt,
  }) {
    final rawCat = (json['category'] ?? '').toString().trim();
    final rawReq = json['is_required'];
    final parsedReq = rawReq == null
        ? true
        : (rawReq is bool ? rawReq : rawReq.toString().toLowerCase() == 'true');
    return TripPackingItem(
      id: (json['id'] ?? '').toString().trim(),
      categoryId: (json['category_id'] ?? '').toString().trim(),
      category: rawCat.isNotEmpty ? rawCat : 'Lainnya',
      itemName: (json['item_name'] ?? '').toString().trim(),
      notes: (json['notes'] ?? '').toString().trim(),
      isRequired: parsedReq,
      isPacked: isPacked,
      checkedAt: checkedAt,
    );
  }

  Map<String, dynamic> toBackendJson({int? sortOrder}) {
    return {
      if (id.isNotEmpty) 'id': id,
      if (sortOrder != null) 'sort_order': sortOrder,
      'item_name': itemName,
      if (categoryId.isNotEmpty) 'category_id': categoryId,
      'category': category,
      'notes': notes,
      'is_required': isRequired,
    };
  }
}

/// Model Bukti Resmi Konfirmasi Kelengkapan Barang Bawaan Peserta
class PackingConfirmationProof {
  final String tripId;
  final String userId;
  final String fullName;
  String status; // 'CONFIRMED' | 'NEEDS_RECONFIRM'
  final String disclaimerText;
  final String? confirmedAt;

  PackingConfirmationProof({
    required this.tripId,
    required this.userId,
    this.fullName = '',
    required this.status,
    this.disclaimerText = '',
    this.confirmedAt,
  });

  factory PackingConfirmationProof.fromJson(Map<String, dynamic> json) {
    return PackingConfirmationProof(
      tripId: (json['trip_id'] ?? '').toString().trim(),
      userId: (json['user_id'] ?? '').toString().trim(),
      fullName: (json['full_name'] ?? '').toString().trim(),
      status: (json['status'] ?? '').toString().trim().toUpperCase(),
      disclaimerText: (json['disclaimer_text'] ?? '').toString().trim(),
      confirmedAt: json['confirmed_at']?.toString(),
    );
  }
}

/// Model Rekap Kepatuhan Barang Bawaan Per Peserta (khusus tampilan Host)
class ParticipantPackingSummary {
  final String userId;
  final String fullName;
  final int checkedRequired;
  final int totalRequired;
  final int checkedOptional;
  final int totalOptional;
  final String status; // 'CONFIRMED' | 'NEEDS_RECONFIRM' | 'BELUM_LENGKAP'
  final String? confirmedAt;

  const ParticipantPackingSummary({
    required this.userId,
    required this.fullName,
    required this.checkedRequired,
    required this.totalRequired,
    required this.checkedOptional,
    required this.totalOptional,
    required this.status,
    this.confirmedAt,
  });

  static int _parseInt(dynamic raw) {
    if (raw is num) return raw.toInt();
    return int.tryParse('${raw ?? ''}') ?? 0;
  }

  factory ParticipantPackingSummary.fromJson(Map<String, dynamic> json) {
    return ParticipantPackingSummary(
      userId: (json['user_id'] ?? '').toString().trim(),
      fullName: (json['full_name'] ?? '').toString().trim(),
      checkedRequired: _parseInt(json['checked_required']),
      totalRequired: _parseInt(json['total_required']),
      checkedOptional: _parseInt(json['checked_optional']),
      totalOptional: _parseInt(json['total_optional']),
      status: (json['status'] ?? 'BELUM_LENGKAP').toString().trim().toUpperCase(),
      confirmedAt: json['confirmed_at']?.toString(),
    );
  }
}

/// Model Itinerary Jam-per-Jam (Item 4 Trip Planner)
class TripItineraryStep {
  final String id;
  final String time;
  final String activity;
  final String location;
  final String notes;
  String status; // 'Selesai', 'Sedang Berlangsung', 'Akan Datang'
  final IconData icon;

  TripItineraryStep({
    this.id = '',
    required this.time,
    required this.activity,
    required this.location,
    required this.notes,
    this.status = 'Akan Datang',
    required this.icon,
  });

  static IconData inferIconForActivity(String activityText) {
    final lower = activityText.toLowerCase();
    if (lower.contains('kumpul') || lower.contains('meeting') || lower.contains('briefing')) {
      return Icons.flag_rounded;
    }
    if (lower.contains('makan') || lower.contains('sholat') || lower.contains('kuliner')) {
      return Icons.restaurant_rounded;
    }
    if (lower.contains('foto') || lower.contains('dokumentasi')) {
      return Icons.camera_alt_rounded;
    }
    if (lower.contains('perjalanan') || lower.contains('berangkat') || lower.contains('bus')) {
      return Icons.directions_bus_rounded;
    }
    return Icons.landscape_rounded;
  }

  Map<String, dynamic> toBackendJson({int? sortOrder}) {
    return {
      if (id.isNotEmpty) 'id': id,
      'time': time,
      'activity': activity,
      'location': location,
      'notes': notes,
      'status': status,
      if (sortOrder != null) 'sort_order': sortOrder,
    };
  }

  factory TripItineraryStep.fromBackendJson(Map<String, dynamic> json) {
    final activityText = (json['activity'] ?? '').toString().trim();
    final rawStatus = (json['status'] ?? '').toString().trim();
    return TripItineraryStep(
      id: (json['id'] ?? '').toString().trim(),
      time: (json['time'] ?? json['time_slot'] ?? '').toString().trim(),
      activity: activityText,
      location: (json['location'] ?? '').toString().trim(),
      notes: (json['notes'] ?? '').toString().trim(),
      status: rawStatus.isNotEmpty ? rawStatus : 'Akan Datang',
      icon: inferIconForActivity(activityText),
    );
  }
}

/// Model Usulan Rundown dari Peserta Terdaftar (disetujui/ditolak oleh Host)
class RundownProposal {
  final String id;
  final String tripId;
  final String proposerId;
  final String proposerName;
  final String time;
  final String activity;
  final String location;
  final String notes;
  String status; // 'PENDING', 'APPROVED', 'REJECTED'

  RundownProposal({
    required this.id,
    required this.tripId,
    required this.proposerId,
    required this.proposerName,
    required this.time,
    required this.activity,
    this.location = '',
    this.notes = '',
    this.status = 'PENDING',
  });

  factory RundownProposal.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] ?? '').toString().trim().toUpperCase();
    return RundownProposal(
      id: (json['id'] ?? '').toString().trim(),
      tripId: (json['trip_id'] ?? '').toString().trim(),
      proposerId: (json['proposer_id'] ?? '').toString().trim(),
      proposerName: (json['proposer_name'] ?? '').toString().trim(),
      time: (json['time'] ?? json['time_slot'] ?? '').toString().trim(),
      activity: (json['activity'] ?? '').toString().trim(),
      location: (json['location'] ?? '').toString().trim(),
      notes: (json['notes'] ?? '').toString().trim(),
      status: rawStatus.isNotEmpty ? rawStatus : 'PENDING',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'trip_id': tripId,
      'proposer_id': proposerId,
      'proposer_name': proposerName,
      'time': time,
      'activity': activity,
      'location': location,
      'notes': notes,
      'status': status,
    };
  }
}

/// Model Transaksi Pembayaran & Ledger Escrow Open Trip (Selaras 1:1 dengan BE-2)
class OpenTripPaymentItem {
  final String id;
  final String bookingCode;
  final String tripId;
  final String userId;
  final String fullName;
  final String phoneNumber;
  final int seats;
  final int amount;
  final String paymentMethod;
  String status; // 'PENDING_PAYMENT', 'ESCROW_LOCKED', 'RELEASED', 'REFUNDED'
  final String qrTicketCode;
  final DateTime? paidAt;

  OpenTripPaymentItem({
    required this.id,
    required this.bookingCode,
    required this.tripId,
    required this.userId,
    this.fullName = '',
    this.phoneNumber = '',
    this.seats = 1,
    required this.amount,
    this.paymentMethod = 'QRIS',
    this.status = 'PENDING_PAYMENT',
    this.qrTicketCode = '',
    this.paidAt,
  });

  factory OpenTripPaymentItem.fromJson(Map<String, dynamic> json) {
    final rawSeats = json['seats'];
    final parsedSeats = rawSeats is num
        ? rawSeats.toInt()
        : (int.tryParse('${rawSeats ?? ''}') ?? 1);
    final rawAmount = json['amount'];
    final parsedAmount = rawAmount is num
        ? rawAmount.round()
        : (double.tryParse('${rawAmount ?? ''}')?.round() ?? 0);
    final rawStatus = (json['status'] ?? '').toString().trim().toUpperCase();
    final rawMethod = (json['payment_method'] ?? '').toString().trim().toUpperCase();
    final rawPaidAt = (json['paid_at'] ?? json['created_at'] ?? '').toString().trim();

    return OpenTripPaymentItem(
      id: (json['id'] ?? '').toString().trim(),
      bookingCode: (json['booking_code'] ?? '').toString().trim(),
      tripId: (json['trip_id'] ?? '').toString().trim(),
      userId: (json['user_id'] ?? '').toString().trim(),
      fullName: (json['full_name'] ?? '').toString().trim(),
      phoneNumber: (json['phone_number'] ?? '').toString().trim(),
      seats: parsedSeats >= 1 ? parsedSeats : 1,
      amount: parsedAmount >= 0 ? parsedAmount : 0,
      paymentMethod: rawMethod.isNotEmpty ? rawMethod : 'QRIS',
      status: rawStatus.isNotEmpty ? rawStatus : 'PENDING_PAYMENT',
      qrTicketCode: (json['qr_ticket_code'] ?? '').toString().trim(),
      paidAt: rawPaidAt.isNotEmpty ? DateTime.tryParse(rawPaidAt)?.toLocal() : null,
    );
  }
}

/// Model Laporan Kedatangan Host di Lokasi Wisata & Pencairan 100% Escrow (BE-2)
class OpenTripArrivalReport {
  final String tripId;
  final String hostUserId;
  final double latitude;
  final double longitude;
  final double distanceMeters;
  final String notes;
  final String photoUrl;
  String status; // 'PENDING_PARTICIPANT_CONFIRM' | 'RELEASED'
  String confirmedByUserId;
  String confirmedByName;
  double releasedAmount;
  int releasedCount;

  OpenTripArrivalReport({
    required this.tripId,
    required this.hostUserId,
    required this.latitude,
    required this.longitude,
    this.distanceMeters = 0,
    required this.notes,
    this.photoUrl = '',
    this.status = 'PENDING_PARTICIPANT_CONFIRM',
    this.confirmedByUserId = '',
    this.confirmedByName = '',
    this.releasedAmount = 0,
    this.releasedCount = 0,
  });

  static double _parseDouble(dynamic raw) {
    if (raw is num) return raw.toDouble();
    return double.tryParse('${raw ?? ''}') ?? 0.0;
  }

  static int _parseInt(dynamic raw) {
    if (raw is num) return raw.toInt();
    return int.tryParse('${raw ?? ''}') ?? 0;
  }

  factory OpenTripArrivalReport.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] ?? '').toString().trim().toUpperCase();
    return OpenTripArrivalReport(
      tripId: (json['trip_id'] ?? '').toString().trim(),
      hostUserId: (json['host_user_id'] ?? '').toString().trim(),
      latitude: _parseDouble(json['latitude']),
      longitude: _parseDouble(json['longitude']),
      distanceMeters: _parseDouble(json['distance_meters']),
      notes: (json['notes'] ?? '').toString().trim(),
      photoUrl: (json['photo_url'] ?? '').toString().trim(),
      status: rawStatus.isNotEmpty ? rawStatus : 'PENDING_PARTICIPANT_CONFIRM',
      confirmedByUserId: (json['confirmed_by_user_id'] ?? '').toString().trim(),
      confirmedByName: (json['confirmed_by_name'] ?? '').toString().trim(),
      releasedAmount: _parseDouble(json['released_amount']),
      releasedCount: _parseInt(json['released_count']),
    );
  }
}

/// Model Komunikasi & Obrolan Tim (Item 5 Trip Planner)
class TripChatMessage {
  final String id;
  final String senderName;
  final String senderRole; // 'Host' atau 'Peserta'
  final String message;
  final String timestamp;
  final bool isPinnedNotice;

  TripChatMessage({
    required this.id,
    required this.senderName,
    required this.senderRole,
    required this.message,
    required this.timestamp,
    this.isPinnedNotice = false,
  });
}

/// Model Ketentuan & SOP Aktivitas Luar Aplikasi (Item 7 Open Trip)
class OfflineTripRule {
  final String title;
  final String ruleDescription;
  final String iconCode;

  const OfflineTripRule({
    required this.title,
    required this.ruleDescription,
    required this.iconCode,
  });
}

/// Model Struktur Pengelompokan Kategori Perjalanan Resmi WISGO
class TravelCategoryGroup {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final Color primaryColor;
  final Color badgeBgColor;
  final List<String> popularKeywords;

  const TravelCategoryGroup({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.primaryColor,
    required this.badgeBgColor,
    required this.popularKeywords,
  });
}

/// 5 Kluster Struktur Kategori Perjalanan Resmi (Poin 6: Master Categories)
const List<TravelCategoryGroup> kStandardTravelCategories = [
  TravelCategoryGroup(
    id: 'cat-alam-geopark',
    name: 'Alam & Geopark',
    description: 'Eksplorasi puncak gunung api, tebing granit purba, air terjun alami, ngarai, dan geopark Sumatera Barat.',
    icon: Icons.terrain_rounded,
    primaryColor: AppColors.forest,
    badgeBgColor: AppColors.sage,
    popularKeywords: [
      'harau', 'sarasah', 'tebing', 'gunung', 'marapi', 'singgalang',
      'talang', 'tandikat', 'ngarai', 'sianok', 'anai', 'lawang', 'maninjau',
      'mandeh', 'pasumpahan', 'pagang', 'gandoriah', 'danau', 'geopark'
    ],
  ),
  TravelCategoryGroup(
    id: 'cat-budaya-nagari',
    name: 'Budaya & Nagari',
    description: 'Warisan sejarah Minangkabau, istano basa, rumah gadang, desa adat tertua, dan seni tradisi.',
    icon: Icons.account_balance_rounded,
    primaryColor: AppColors.terracotta,
    badgeBgColor: AppColors.dangerBg,
    popularKeywords: [
      'pagaruyung', 'istano', 'rumah gadang', 'jam gadang', 'pariangan',
      'pandai sikek', 'desa adat', 'nagari', 'tenun', 'ukiran', 'cagar budaya'
    ],
  ),
  TravelCategoryGroup(
    id: 'cat-hidden-gem',
    name: 'Hidden Gem',
    description: 'Destinasi alami tersembunyi yang asri, minim keramaian, dan membutuhkan edukasi kelestarian tinggi.',
    icon: Icons.diamond_outlined,
    primaryColor: AppColors.success,
    badgeBgColor: AppColors.successBg,
    popularKeywords: [
      'nyarai', 'lubuk gamaran', 'batu kapal', 'jembatan akar', 'bayang',
      'silokek', 'ngalau basurek', 'madobag', 'mentawai', 'hidden gem'
    ],
  ),
  TravelCategoryGroup(
    id: 'cat-religi',
    name: 'Religi',
    description: 'Wisata masjid bersejarah berarsitektur Minang, surau tarekat, dan jejak peradaban Islam Minangkabau.',
    icon: Icons.mosque_rounded,
    primaryColor: AppColors.success,
    badgeBgColor: AppColors.successBg,
    popularKeywords: [
      'masjid raya', 'masjid', 'surau', 'religi', 'islam', 'tarusan'
    ],
  ),
  TravelCategoryGroup(
    id: 'cat-kuliner',
    name: 'Kuliner',
    description: 'Sentra kuliner Minangkabau otentik, los lambuang pasar tradisional, rumah makan legendaris, dan sentra rendang.',
    icon: Icons.restaurant_rounded,
    primaryColor: AppColors.terracotta,
    badgeBgColor: AppColors.coralTint,
    popularKeywords: [
      'kapau', 'rendang', 'payakumbuh', 'los lambuang', 'sate', 'ikan bilih',
      'singkarak', 'kopi kawa', 'kuliner', 'pasar ateh'
    ],
  ),
];

/// Fungsi Penentuan Kategori Otomatis Berdasarkan Destinasi Tunggal (Item 2 Open Trip & Kategori Perjalanan)
String determineCategoryForDestination(String destinationName) {
  final lower = destinationName.toLowerCase();

  for (final cat in kStandardTravelCategories) {
    for (final kw in cat.popularKeywords) {
      if (lower.contains(kw)) {
        return cat.name;
      }
    }
  }

  // Fallback default kategori resmi
  return 'Alam & Geopark';
}

/// Mencocokkan nama destinasi Open Trip ke katalog destinasi live terlebih dahulu
/// sebelum fallback ke katalog lokal statis secara aman (tanpa StateError).
SavedDestinationModel resolveTripDestination(
  String destName,
  List<SavedDestinationModel> liveCatalog,
) {
  final lower = destName.trim().toLowerCase();
  final candidates = <SavedDestinationModel>[
    ...liveCatalog,
    ...kAllSumbarDestinations,
  ].where((d) => d.title.trim().isNotEmpty).toList();
  if (lower.isNotEmpty && candidates.isNotEmpty) {
    // Pass 1: kecocokan nama penuh / substring langsung
    for (final d in candidates) {
      final dLower = d.title.trim().toLowerCase();
      if (dLower == lower || dLower.contains(lower) || lower.contains(dLower)) {
        return d;
      }
    }
    // Pass 2: kecocokan keyword (>= 4 huruf) dengan skor tertinggi
    final keywords = lower
        .split(RegExp(r'[\s&,()]+'))
        .where((w) => w.length >= 4)
        .toSet();
    if (keywords.isNotEmpty) {
      SavedDestinationModel? bestMatch;
      var bestScore = 0;
      for (final d in candidates) {
        final dLower = d.title.trim().toLowerCase();
        var score = 0;
        for (final kw in keywords) {
          if (dLower.contains(kw)) score++;
        }
        if (score > bestScore) {
          bestScore = score;
          bestMatch = d;
        }
      }
      if (bestMatch != null) return bestMatch;
    }
  }
  return liveCatalog.isNotEmpty
      ? liveCatalog.first
      : kAllSumbarDestinations.first;
}

/// Model Peserta Terdaftar beserta Kelengkapan Data & Persiapan untuk Penyelenggara
class OpenTripParticipant {
  final String userId;
  final String paymentId;
  String paymentStatus; // 'ESCROW_LOCKED' | 'RELEASED' | ''
  final String bookingCode;
  final String fullName;
  final String phoneNumber;
  final String emergencyContact;
  final int seatCount;
  final String paymentMethod;
  final int totalPaid;
  final String specialNotes;
  final String joinedAt;
  bool isScheduleReady;
  int readinessDone;
  int readinessTotal;
  int packingDone;
  int packingTotal;
  bool isFinalized;
  bool isCheckedInAtMeetingPoint;

  OpenTripParticipant({
    required this.userId,
    this.paymentId = '',
    this.paymentStatus = '',
    this.bookingCode = 'TRIP-RESMI',
    required this.fullName,
    required this.phoneNumber,
    this.emergencyContact = '-',
    this.seatCount = 1,
    this.paymentMethod = 'WISGO_PAY',
    this.totalPaid = 135000,
    this.specialNotes = '',
    required this.joinedAt,
    this.isScheduleReady = false,
    this.readinessDone = 0,
    this.readinessTotal = 6,
    this.packingDone = 0,
    this.packingTotal = 10,
    this.isFinalized = false,
    this.isCheckedInAtMeetingPoint = false,
  });

  factory OpenTripParticipant.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic raw, int fallback) {
      if (raw is num) return raw.toInt();
      return int.tryParse('${raw ?? ''}') ?? fallback;
    }

    final parsedSeats = parseInt(json['seat_count'] ?? json['seats'], 1);
    final rawPaid = json['total_paid'] ?? json['amount'];
    final parsedPaid = rawPaid is num
        ? rawPaid.round()
        : (double.tryParse('${rawPaid ?? ''}')?.round() ?? 0);
    return OpenTripParticipant(
      userId: json['user_id']?.toString().trim() ?? '',
      paymentId: json['payment_id']?.toString().trim() ?? '',
      paymentStatus:
          (json['payment_status']?.toString().trim() ?? '').toUpperCase(),
      bookingCode: json['booking_code']?.toString().trim() ?? '',
      fullName: json['full_name']?.toString().trim() ?? 'Peserta',
      phoneNumber: json['phone_number']?.toString().trim() ?? '',
      emergencyContact: (json['emergency_contact']?.toString().trim().isNotEmpty ?? false)
          ? json['emergency_contact'].toString().trim()
          : '-',
      seatCount: parsedSeats >= 1 ? parsedSeats : 1,
      paymentMethod: json['payment_method']?.toString().trim() ?? '',
      totalPaid: parsedPaid >= 0 ? parsedPaid : 0,
      specialNotes: json['special_notes']?.toString().trim() ?? '',
      joinedAt: json['joined_at']?.toString() ?? '',
      isScheduleReady: json['is_schedule_ready'] == true,
      readinessDone: parseInt(json['readiness_done'], 0),
      readinessTotal: parseInt(json['readiness_total'], 0),
      packingDone: parseInt(json['packing_done'], 0),
      packingTotal: parseInt(json['packing_total'], 0),
      isFinalized: json['is_finalized'] == true,
    );
  }
}

/// Model Ulasan & Rating untuk Penyelenggara setelah Open Trip selesai
class OrganizerReview {
  final String id;
  final String organizerId;
  final String organizerName;
  final String tripTitle;
  final String reviewerName;
  final int rating;
  final String comment;
  final List<String> tags;
  final DateTime createdAt;

  const OrganizerReview({
    required this.id,
    required this.organizerId,
    required this.organizerName,
    required this.tripTitle,
    required this.reviewerName,
    required this.rating,
    required this.comment,
    this.tags = const [],
    required this.createdAt,
  });
}

/// Store terpusat untuk Rating, Ulasan & Pencapaian Akun Penyelenggara
class OrganizerRatingStore extends ChangeNotifier {
  OrganizerRatingStore._();
  static final OrganizerRatingStore instance = OrganizerRatingStore._();

  final List<OrganizerReview> _reviews = <OrganizerReview>[];

  int _completedTripsAsOrganizer = 0;

  List<OrganizerReview> get allReviews => List.unmodifiable(_reviews);
  int get completedTripsAsOrganizer => _completedTripsAsOrganizer;

  List<OrganizerReview> reviewsForOrganizer(String organizerId) =>
      _reviews.where((r) => r.organizerId == organizerId).toList();

  double averageRatingForOrganizer(String organizerId, double fallback) {
    final list = reviewsForOrganizer(organizerId);
    if (list.isEmpty) return fallback;
    final sum = list.fold<int>(0, (acc, r) => acc + r.rating);
    return double.parse((sum / list.length).toStringAsFixed(2));
  }

  double get overallAccountRating {
    if (_reviews.isEmpty) return 0.0;
    final sum = _reviews.fold<int>(0, (acc, r) => acc + r.rating);
    return double.parse((sum / _reviews.length).toStringAsFixed(2));
  }

  void markOrganizerTripCompleted() {
    _completedTripsAsOrganizer++;
    notifyListeners();
  }

  void addReview(OrganizerReview review) {
    _reviews.insert(0, review);
    notifyListeners();
  }

  void clear() {
    if (_reviews.isEmpty && _completedTripsAsOrganizer == 0) return;
    _reviews.clear();
    _completedTripsAsOrganizer = 0;
    notifyListeners();
  }
}

/// Model Data Trip Go Lengkap (Item 1-10 Spesifikasi Trip Go)
class OpenTripItem {
  final String id;
  final String hostUserId;
  String get userId => hostUserId;

  bool get isCurrentUserHost =>
      isCreatedByCurrentUser ||
      (ApiConfig.isAuthenticated &&
          hostUserId.isNotEmpty &&
          hostUserId == ApiConfig.currentUserId);
  final String destinationId;
  final String contactWa;
  final bool isLive;
  final String title;

  /// ATURAN UTAMA 1: Trip Go HANYA memiliki 1 tujuan/destinasi dalam satu perjalanan
  final String singleDestination;

  /// Deskripsi Destinasi Informatif & Kondisi Sebenarnya (Item 5 Trip Go)
  final String destinationDescription;

  /// ATURAN UTAMA 2: Kategori perjalanan ditentukan secara OTOMATIS berdasarkan destinasi
  final String category;

  final String coverUrl;
  final String departureDate;
  final String returnDate;
  final String departureTime;
  final String duration;

  /// ATURAN UTAMA 5: Titik kumpul terintegrasi dengan Google Maps
  final String meetingPointName;
  final String meetingPointAddress;
  final double meetingPointLat;
  final double meetingPointLng;
  final String googleMapsUrl;

  /// ATURAN UTAMA 3: Transaksi dilakukan langsung melalui sistem WISGO
  final int pricePerPerson;

  /// Rincian Fasilitas & Layanan Include & Exclude (Item 1 Trip Go)
  final List<String> includes;
  final List<String> excludes;

  final String paymentGatewayInfo;
  final bool isDirectWisgoEscrow;

  int quotaMax;
  int quotaFilled;
  int participantCount;
  bool isRegisteredAndPaid;
  String paidBookingCode;

  /// ATURAN UTAMA 6: Verifikasi penyelenggara terjamin (7 Poin)
  final VerifiedOrganizer organizer;

  /// ATURAN UTAMA 7: Ketentuan aktivitas di luar aplikasi jelas bagi peserta
  final List<OfflineTripRule> offlineRules;

  // FITUR SMART TRIP PLANNER & KOMUNIKASI IN-APP (Item 6 Trip Go)
  final List<TripItineraryStep> itinerary;
  final List<RundownProposal> rundownProposals;
  final List<OpenTripPaymentItem> escrowPayments;
  OpenTripArrivalReport? arrivalReport;
  final List<TripReadinessItem> readinessChecklist;
  final List<TripJobdeskItem> jobdeskList;
  final List<TripPackingItem> packingList;
  final List<TripChatMessage> messages;
  final String communicationChannel;
  final String whatsappGroupLink;

  // ROLE & VERIFICATION LIFECYCLE STATE
  TripVerificationStatus verificationStatus;
  String difficultyLevel; // 'Easy' | 'Medium' | 'Hard'
  String? adminRejectionReason;
  final bool isCreatedByCurrentUser;
  bool isCurrentUserJoined;
  bool isScheduleReviewed;
  bool isReadinessFinalized;
  bool isTripCompleted;
  bool hasReviewedOrganizer;
  final List<OpenTripParticipant> participants;

  OpenTripItem({
    required this.id,
    String? hostUserId,
    String? userId,
    this.destinationId = 'dest-001',
    this.contactWa = '0812-7578-953',
    this.isLive = false,
    required this.title,
    required this.singleDestination,
    String? destinationDescription,
    String? category,
    required this.coverUrl,
    required this.departureDate,
    required this.returnDate,
    required this.departureTime,
    required this.duration,
    required this.meetingPointName,
    required this.meetingPointAddress,
    required this.meetingPointLat,
    required this.meetingPointLng,
    required this.googleMapsUrl,
    required this.pricePerPerson,
    List<String>? includes,
    List<String>? excludes,
    this.paymentGatewayInfo =
        'Sistem Pembayaran Resmi WISGO (Payment Gateway / Rekening Penampung Escrow)',
    this.isDirectWisgoEscrow = true,
    required this.quotaMax,
    required this.quotaFilled,
    this.participantCount = 0,
    this.isRegisteredAndPaid = false,
    this.paidBookingCode = '',
    required this.organizer,
    required this.offlineRules,
    required this.itinerary,
    List<RundownProposal>? rundownProposals,
    List<OpenTripPaymentItem>? escrowPayments,
    this.arrivalReport,
    required this.readinessChecklist,
    required this.jobdeskList,
    required this.packingList,
    required this.messages,
    this.communicationChannel =
        'Forum Diskusi & Chat Komunikasi Smart Trip Planner (In-App)',
    this.whatsappGroupLink = '',
    this.verificationStatus = TripVerificationStatus.approved,
    this.difficultyLevel = 'Medium',
    this.adminRejectionReason,
    this.isCreatedByCurrentUser = false,
    this.isCurrentUserJoined = false,
    this.isScheduleReviewed = false,
    this.isReadinessFinalized = false,
    this.isTripCompleted = false,
    this.hasReviewedOrganizer = false,
    List<OpenTripParticipant>? participants,
  })  : hostUserId = hostUserId ?? userId ?? 'usr-host-01',
        participants = participants ?? <OpenTripParticipant>[],
        destinationDescription = destinationDescription ??
            'Kawasan cagar alam Lembah Harau dengan formasi tebing batuan vertikal 100-300 meter, akses jalan aspal datar yang mudah dijangkau, serta kolam alami air terjun Sarasah Bunta yang sejuk.',
        includes = includes ??
            const [
              'Tiket masuk wisata',
              'Pemandu perjalanan',
              'Air mineral & P3K',
            ],
        excludes = excludes ??
            const [
              'Pengeluaran pribadi',
              'Transportasi menuju titik kumpul',
            ],
        category = category ?? determineCategoryForDestination(singleDestination),
        rundownProposals = rundownProposals ?? <RundownProposal>[],
        escrowPayments = escrowPayments ?? <OpenTripPaymentItem>[];

  int get availableSeats => quotaMax - quotaFilled;

  int get effectiveParticipantCount =>
      participants.isNotEmpty ? participants.length : participantCount;

  bool get hasMeetingCoordinates =>
      meetingPointLat != 0.0 || meetingPointLng != 0.0;

  String get effectiveNavigationUrl => hasMeetingCoordinates
      ? 'https://www.google.com/maps/dir/?api=1&destination=$meetingPointLat,$meetingPointLng'
      : (googleMapsUrl.trim().isNotEmpty
          ? googleMapsUrl.trim()
          : 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(meetingPointName)}');

  static String _formatBackendTime(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return 'Sesuai jadwal';
    final local = parsed.toLocal();
    if (local.hour == 0 && local.minute == 0) return 'Sesuai jadwal';
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh.$mm WIB';
  }

  static String _formatBackendDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      return raw.trim().isNotEmpty ? raw.trim() : 'Jadwal Fleksibel';
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final local = parsed.toLocal();
    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }

  /// Konversi respons JSON live dari BE-2 (`GET /api/v1/community/shared-trips`)
  /// menjadi model `OpenTripItem` lengkap agar kompatibel dengan seluruh fitur FE-2.
  factory OpenTripItem.fromBackendJson(
    Map<String, dynamic> json, {
    List<SavedDestinationModel> destinations = const [],
    int fallbackIndex = 0,
    Set<String> joinedTripIds = const {},
    Set<String> finalizedTripIds = const {},
    Set<String> reviewedTripIds = const {},
    String? currentUserId,
    bool? isJoined,
    bool? isCreatedByCurrentUser,
  }) {
    final destId = (json['destination_id'] ?? '').toString().trim();
    final rawRoute = (json['destination_route'] ?? '').toString().trim();
    SavedDestinationModel? matchedDest;
    for (final d in destinations) {
      if (destId.isNotEmpty && d.id == destId) {
        matchedDest = d;
        break;
      }
      if (rawRoute.isNotEmpty &&
          d.title.toLowerCase() == rawRoute.toLowerCase()) {
        matchedDest = d;
        break;
      }
    }

    final singleDest = rawRoute.isNotEmpty
        ? rawRoute
        : (matchedDest?.title ?? 'Destinasi Wisata Sumbar');

    final rawCategory = (json['category'] ?? '').toString().trim();
    final resolvedCategory = rawCategory.isNotEmpty
        ? rawCategory
        : determineCategoryForDestination(singleDest);

    final rawSeats = json['available_seats'];
    final availableSeats = rawSeats is num
        ? rawSeats.toInt()
        : (int.tryParse('${rawSeats ?? ''}') ?? 6);
    final safeSeats = availableSeats < 0 ? 0 : availableSeats;

    final rawCost = json['cost_per_person'];
    final price = rawCost is num
        ? rawCost.round()
        : (double.tryParse('${rawCost ?? ''}')?.round() ?? 100000);

    final contactWa = (json['contact_wa'] ?? '').toString().trim();
    final depLabel = _formatBackendDate((json['departure_date'] ?? '').toString());
    final hostId = (json['user_id'] ?? '').toString().trim();
    final tripId = (json['id'] ?? 'live-trip-$fallbackIndex').toString();
    final effectiveJoined = isJoined ?? joinedTripIds.contains(tripId);
    final trimmedUid = (currentUserId ?? '').trim();
    final effectiveCreatedByMe = isCreatedByCurrentUser ??
        (trimmedUid.isNotEmpty && hostId.isNotEmpty && hostId == trimmedUid);
    final rawCover = (json['cover_url'] ?? '').toString().trim();
    final cover = rawCover.isNotEmpty
        ? rawCover
        : (matchedDest?.imageUrl ??
            'https://images.unsplash.com/photo-1506744038136-46273834b3fb?w=800');

    final rawMeetingName = (json['meeting_point_name'] ?? '').toString().trim();
    final rawMeetingAddr = (json['meeting_point_address'] ?? '').toString().trim();
    final rawLat = json['meeting_point_lat'];
    final parsedLat = rawLat is num
        ? rawLat.toDouble()
        : (double.tryParse('${rawLat ?? ''}') ?? 0.0);
    final rawLng = json['meeting_point_lng'];
    final parsedLng = rawLng is num
        ? rawLng.toDouble()
        : (double.tryParse('${rawLng ?? ''}') ?? 0.0);
    final rawMapsUrl = (json['google_maps_url'] ?? '').toString().trim();
    final rawDuration = (json['duration'] ?? '').toString().trim();
    final rawDifficulty = (json['difficulty_level'] ?? '').toString().trim();

    final rawVerification =
        (json['verification_status'] ?? '').toString().trim().toUpperCase();
    final TripVerificationStatus verificationStatus;
    switch (rawVerification) {
      case 'PENDING_ADMIN':
        verificationStatus = TripVerificationStatus.pendingAdmin;
        break;
      case 'REJECTED':
        verificationStatus = TripVerificationStatus.rejected;
        break;
      default:
        verificationStatus = TripVerificationStatus.approved;
    }
    final rawRejectionReason =
        (json['admin_rejection_reason'] ?? '').toString().trim();

    List<String>? parsedIncludes;
    if (json['includes'] is List) {
      final list = (json['includes'] as List)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (list.isNotEmpty) parsedIncludes = list;
    }

    List<String>? parsedExcludes;
    if (json['excludes'] is List) {
      final list = (json['excludes'] as List)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (list.isNotEmpty) parsedExcludes = list;
    }

    List<OfflineTripRule> parsedOfflineRules = const [
      OfflineTripRule(
        title: 'Toleransi Waktu Titik Kumpul 15 Menit',
        ruleDescription:
            'Peserta wajib hadir di meeting point tepat waktu sesuai kesepakatan rombongan.',
        iconCode: 'schedule',
      ),
      OfflineTripRule(
        title: 'Transparansi & Keselamatan Perjalanan',
        ruleDescription:
            'Ikuti arahan pemandu lokal dan patuhi tarif resmi sesuai Perda setempat.',
        iconCode: 'security',
      ),
    ];
    if (json['offline_rules'] is List) {
      final list = <OfflineTripRule>[];
      for (final item in (json['offline_rules'] as List)) {
        if (item is Map) {
          final m = Map<String, dynamic>.from(item);
          final title = (m['title'] ?? '').toString().trim();
          final desc = (m['rule_description'] ?? '').toString().trim();
          if (title.isNotEmpty || desc.isNotEmpty) {
            list.add(OfflineTripRule(
              title: title.isNotEmpty ? title : 'Aturan Perjalanan',
              ruleDescription: desc,
              iconCode: (m['icon_code'] ?? 'info').toString().trim(),
            ));
          }
        }
      }
      if (list.isNotEmpty) parsedOfflineRules = list;
    }

    final parsedItinerary = <TripItineraryStep>[];
    if (json['rundown'] is List) {
      for (final raw in (json['rundown'] as List)) {
        if (raw is Map) {
          parsedItinerary.add(
            TripItineraryStep.fromBackendJson(Map<String, dynamic>.from(raw)),
          );
        }
      }
    }

    final hostName = (json['host_name'] ?? '').toString().trim();
    final hostSocial = (json['host_social_media'] ?? '').toString().trim();
    final hostExperience = (json['host_experience'] ?? '').toString().trim();
    final hostLicense = (json['host_license_number'] ?? '').toString().trim();
    final rawHostRating = json['host_rating'];
    final parsedHostRating = rawHostRating is num
        ? rawHostRating.toDouble()
        : (double.tryParse('${rawHostRating ?? ''}') ?? 0.0);
    final rawHostCompleted = json['host_completed_trips'];
    final parsedHostCompleted = rawHostCompleted is num
        ? rawHostCompleted.toInt()
        : (int.tryParse('${rawHostCompleted ?? ''}') ?? 0);
    final isApprovedHost = verificationStatus == TripVerificationStatus.approved;
    final meetingName =
        rawMeetingName.isNotEmpty ? rawMeetingName : 'Titik Kumpul $singleDest';
    final depRaw = (json['departure_date'] ?? '').toString();
    final depTimeLabel = _formatBackendTime(depRaw);
    final resolvedDesc = (matchedDest?.terrainNote.trim().isNotEmpty ?? false)
        ? matchedDest!.terrainNote.trim()
        : 'Perjalanan wisata bersama menuju $singleDest, Sumatera Barat.';

    return OpenTripItem(
      id: tripId,
      hostUserId: hostId,
      destinationId: destId.isNotEmpty ? destId : (matchedDest?.id ?? ''),
      contactWa: contactWa,
      isLive: true,
      isCurrentUserJoined: effectiveJoined,
      isRegisteredAndPaid: effectiveJoined,
      isCreatedByCurrentUser: effectiveCreatedByMe,
      isReadinessFinalized: finalizedTripIds.contains(tripId),
      hasReviewedOrganizer: reviewedTripIds.contains(tripId),
      title: (json['title'] ?? 'Open Trip Sumbar').toString(),
      singleDestination: singleDest,
      destinationDescription: resolvedDesc,
      category: resolvedCategory,
      coverUrl: cover,
      departureDate: depLabel,
      returnDate: depLabel,
      departureTime: depTimeLabel,
      duration: rawDuration.isNotEmpty ? rawDuration : '1 Hari (Day Trip)',
      meetingPointName: meetingName,
      meetingPointAddress: rawMeetingAddr.isNotEmpty
          ? rawMeetingAddr
          : (matchedDest?.subRegion ?? 'Sumatera Barat'),
      meetingPointLat: parsedLat,
      meetingPointLng: parsedLng,
      googleMapsUrl: rawMapsUrl.isNotEmpty
          ? rawMapsUrl
          : 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(meetingName)}',
      pricePerPerson: price >= 0 ? price : 0,
      includes: parsedIncludes,
      excludes: parsedExcludes,
      quotaMax: () {
        final rawMax = json['quota_max'];
        final parsedMax = rawMax is num
            ? rawMax.toInt()
            : (int.tryParse('${rawMax ?? ''}') ?? 0);
        return parsedMax > 0 ? parsedMax : safeSeats;
      }(),
      quotaFilled: () {
        final rawFilled = json['quota_filled'];
        if (rawFilled is num) {
          return rawFilled.toInt() < 0 ? 0 : rawFilled.toInt();
        }
        final rawMax = json['quota_max'];
        final parsedMax = rawMax is num
            ? rawMax.toInt()
            : (int.tryParse('${rawMax ?? ''}') ?? 0);
        if (parsedMax > safeSeats) {
          return parsedMax - safeSeats;
        }
        return 0;
      }(),
      participantCount: () {
        final rawCount = json['participant_count'];
        if (rawCount is num) {
          return rawCount.toInt() < 0 ? 0 : rawCount.toInt();
        }
        return int.tryParse('${rawCount ?? ''}') ?? 0;
      }(),
      verificationStatus: verificationStatus,
      difficultyLevel: rawDifficulty.isNotEmpty ? rawDifficulty : 'Medium',
      adminRejectionReason:
          rawRejectionReason.isNotEmpty ? rawRejectionReason : null,
      organizer: VerifiedOrganizer(
        id: hostId.isNotEmpty ? hostId : 'ORG-LIVE',
        name: hostName.isNotEmpty ? hostName : 'Host Komunitas WISGO',
        isVerified: isApprovedHost,
        verificationBadge: isApprovedHost
            ? 'Penyelenggara Terverifikasi WISGO'
            : (verificationStatus == TripVerificationStatus.rejected
                ? 'Verifikasi Ditolak Admin'
                : 'Menunggu Verifikasi Admin'),
        licenseNumber: hostLicense.isNotEmpty
            ? hostLicense
            : (isApprovedHost
                ? 'Terverifikasi Admin WISGO'
                : 'Menunggu Verifikasi'),
        specialCompetency: '',
        ktpStatus: isApprovedHost
            ? 'Terverifikasi Akun WISGO'
            : (verificationStatus == TripVerificationStatus.rejected
                ? 'Perlu Perbaikan Dokumen KYC'
                : 'Menunggu Verifikasi Admin WISGO'),
        rating: parsedHostRating > 0 ? parsedHostRating : 0.0,
        completedTrips: parsedHostCompleted > 0 ? parsedHostCompleted : 0,
        phone: contactWa.isNotEmpty ? contactWa : '-',
        socialMedia: hostSocial.isNotEmpty ? hostSocial : '-',
        experienceYears: hostExperience.isNotEmpty
            ? hostExperience
            : 'Penyelenggara Komunitas WISGO',
        organizationName:
            hostName.isNotEmpty ? hostName : 'Penyelenggara Open Trip',
      ),
      offlineRules: parsedOfflineRules,
      itinerary: parsedItinerary,
      readinessChecklist: <TripReadinessItem>[],
      jobdeskList: <TripJobdeskItem>[],
      packingList: <TripPackingItem>[],
      messages: <TripChatMessage>[],
      whatsappGroupLink: contactWa.isNotEmpty
          ? 'https://wa.me/${contactWa.replaceAll(RegExp(r'\D'), '')}'
          : '',
    );
  }

  String get resolvedCanonicalTripId {
    final raw = id.trim();
    switch (raw.toUpperCase()) {
      case 'TRIP-HARAU-01':
      case 'TRP-001':
      case 'ST1':
        return 'st1';
      case 'TRIP-MANDEH-02':
      case 'TRP-002':
      case 'ST2':
        return 'st2';
      case 'TRIP-LAWANG-03':
      case 'TRP-003':
      case 'ST3':
        return 'st3';
      case 'TRIP-PAGARUYUNG-04':
      case 'TRP-004':
      case 'ST4':
        return 'st4';
      default:
        return raw.isEmpty ? 'st1' : raw;
    }
  }

  OpenTripItem copyWith({
    String? id,
    String? hostUserId,
    String? userId,
    String? destinationId,
    String? contactWa,
    bool? isLive,
    String? title,
    String? singleDestination,
    String? destinationDescription,
    String? category,
    String? coverUrl,
    String? departureDate,
    String? returnDate,
    String? departureTime,
    String? duration,
    String? meetingPointName,
    String? meetingPointAddress,
    double? meetingPointLat,
    double? meetingPointLng,
    String? googleMapsUrl,
    int? pricePerPerson,
    List<String>? includes,
    List<String>? excludes,
    String? paymentGatewayInfo,
    bool? isDirectWisgoEscrow,
    int? quotaMax,
    int? quotaFilled,
    int? participantCount,
    bool? isRegisteredAndPaid,
    String? paidBookingCode,
    VerifiedOrganizer? organizer,
    List<OfflineTripRule>? offlineRules,
    List<TripItineraryStep>? itinerary,
    List<RundownProposal>? rundownProposals,
    List<OpenTripPaymentItem>? escrowPayments,
    OpenTripArrivalReport? arrivalReport,
    List<TripReadinessItem>? readinessChecklist,
    List<TripJobdeskItem>? jobdeskList,
    List<TripPackingItem>? packingList,
    List<TripChatMessage>? messages,
    String? communicationChannel,
    String? whatsappGroupLink,
    TripVerificationStatus? verificationStatus,
    String? difficultyLevel,
    String? adminRejectionReason,
    bool? isCreatedByCurrentUser,
    bool? isCurrentUserJoined,
    bool? isScheduleReviewed,
    bool? isReadinessFinalized,
    bool? isTripCompleted,
    bool? hasReviewedOrganizer,
    List<OpenTripParticipant>? participants,
  }) {
    return OpenTripItem(
      id: id ?? this.id,
      hostUserId: hostUserId ?? userId ?? this.hostUserId,
      destinationId: destinationId ?? this.destinationId,
      contactWa: contactWa ?? this.contactWa,
      isLive: isLive ?? this.isLive,
      title: title ?? this.title,
      singleDestination: singleDestination ?? this.singleDestination,
      destinationDescription:
          destinationDescription ?? this.destinationDescription,
      category: category ?? this.category,
      coverUrl: coverUrl ?? this.coverUrl,
      departureDate: departureDate ?? this.departureDate,
      returnDate: returnDate ?? this.returnDate,
      departureTime: departureTime ?? this.departureTime,
      duration: duration ?? this.duration,
      meetingPointName: meetingPointName ?? this.meetingPointName,
      meetingPointAddress: meetingPointAddress ?? this.meetingPointAddress,
      meetingPointLat: meetingPointLat ?? this.meetingPointLat,
      meetingPointLng: meetingPointLng ?? this.meetingPointLng,
      googleMapsUrl: googleMapsUrl ?? this.googleMapsUrl,
      pricePerPerson: pricePerPerson ?? this.pricePerPerson,
      includes: includes ?? this.includes,
      excludes: excludes ?? this.excludes,
      paymentGatewayInfo: paymentGatewayInfo ?? this.paymentGatewayInfo,
      isDirectWisgoEscrow: isDirectWisgoEscrow ?? this.isDirectWisgoEscrow,
      quotaMax: quotaMax ?? this.quotaMax,
      quotaFilled: quotaFilled ?? this.quotaFilled,
      participantCount: participantCount ?? this.participantCount,
      isRegisteredAndPaid: isRegisteredAndPaid ?? this.isRegisteredAndPaid,
      paidBookingCode: paidBookingCode ?? this.paidBookingCode,
      organizer: organizer ?? this.organizer,
      offlineRules: offlineRules ?? this.offlineRules,
      itinerary: itinerary ?? this.itinerary,
      rundownProposals: rundownProposals ?? this.rundownProposals,
      escrowPayments: escrowPayments ?? this.escrowPayments,
      arrivalReport: arrivalReport ?? this.arrivalReport,
      readinessChecklist: readinessChecklist ?? this.readinessChecklist,
      jobdeskList: jobdeskList ?? this.jobdeskList,
      packingList: packingList ?? this.packingList,
      messages: messages ?? this.messages,
      communicationChannel: communicationChannel ?? this.communicationChannel,
      whatsappGroupLink: whatsappGroupLink ?? this.whatsappGroupLink,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      difficultyLevel: difficultyLevel ?? this.difficultyLevel,
      adminRejectionReason: adminRejectionReason ?? this.adminRejectionReason,
      isCreatedByCurrentUser:
          isCreatedByCurrentUser ?? this.isCreatedByCurrentUser,
      isCurrentUserJoined: isCurrentUserJoined ?? this.isCurrentUserJoined,
      isScheduleReviewed: isScheduleReviewed ?? this.isScheduleReviewed,
      isReadinessFinalized: isReadinessFinalized ?? this.isReadinessFinalized,
      isTripCompleted: isTripCompleted ?? this.isTripCompleted,
      hasReviewedOrganizer: hasReviewedOrganizer ?? this.hasReviewedOrganizer,
      participants: participants ?? this.participants,
    );
  }
}

/// Data Contoh Resmi Trip Go (Masing-masing 1 Destinasi Tunggal)
final List<OpenTripItem> kMockOpenTrips = [
  // TRIP 1: Lembah Harau (Alam & Geopark)
  OpenTripItem(
    id: 'TRIP-HARAU-01',
    title: 'Jelajah Lembah Harau & Air Terjun Sarasah Bunta',
    singleDestination: 'Lembah Harau & Sarasah Bunta',
    category: 'Alam & Geopark',
    destinationDescription:
        'Kawasan cagar alam Lembah Harau dengan tebing batuan vertikal setinggi 100-300 meter, akses jalan aspal datar yang mudah dijangkau kendaraan roda dua maupun empat, serta aliran air terjun Sarasah Bunta dengan kolam alami yang sejuk dan terawat.',
    coverUrl: 'https://images.unsplash.com/photo-1506744038136-46273834b3fb?w=800',
    departureDate: 'Sabtu, 28 Nov 2026',
    returnDate: 'Minggu, 29 Nov 2026',
    departureTime: '06.00 WIB',
    duration: '2 Hari 1 Malam',
    meetingPointName: 'Rest Area Simpang Harau',
    meetingPointAddress: 'Jl. Raya Payakumbuh-Harau KM 8, Kab. Lima Puluh Kota',
    meetingPointLat: -0.1132,
    meetingPointLng: 100.6721,
    googleMapsUrl: 'https://www.google.com/maps/search/?api=1&query=-0.1132,100.6721',
    pricePerPerson: 135000,
    quotaMax: 8,
    quotaFilled: 5,
    organizer: const VerifiedOrganizer(
      id: 'ORG-01',
      name: 'Rahmat Hidayat',
      licenseNumber: 'HPI-SB-2024-0412',
      specialCompetency: 'Sertifikasi P3K & Pemandu Wisata Alam',
      ktpStatus: 'KTP Terverifikasi',
      ktpUploadStatus: 'Foto KTP Tervalidasi',
      rating: 4.95,
      completedTrips: 38,
      phone: '0812-7578-953',
      socialMedia: '@rahmathidayat_guide',
      experienceYears: '4 Tahun Pengalaman Pemandu Wisata Alam',
      organizationName: 'Komunitas Pemandu Harau',
    ),
    offlineRules: const [
      OfflineTripRule(
        title: 'Toleransi Waktu Titik Kumpul 15 Menit',
        ruleDescription: 'Peserta wajib hadir 15 menit sebelum jam keberangkatan. Toleransi keterlambatan maksimal 15 menit sebelum kendaraan bergerak.',
        iconCode: 'schedule',
      ),
      OfflineTripRule(
        title: 'Asuransi Keselamatan Rekreasi Resmi',
        ruleDescription: 'Seluruh peserta terdaftar otomatis pada asuransi keselamatan wisata BKSDA & Jasa Raharja selama kegiatan luar ruang.',
        iconCode: 'security',
      ),
      OfflineTripRule(
        title: 'Protokol Cuaca Ekstrem BMKG',
        ruleDescription: 'Apabila BMKG merilis peringatan dini curah hujan tinggi atau debit air terjun meningkat, rute dialihkan ke spot tebing aman atau reschedule resmi.',
        iconCode: 'thunderstorm',
      ),
      OfflineTripRule(
        title: 'Kearifan Lokal Minangkabau & Zero Waste',
        ruleDescription: 'Menjaga sopan santun sesuai filosofi Adat Basandi Syarak, dilarang membuang sampah sembarangan (wajib bawa tumbler & kantong sampah sendiri).',
        iconCode: 'nature_people',
      ),
      OfflineTripRule(
        title: 'Kontak Darurat Satgas Wisata Sumbar',
        ruleDescription: 'Nomor darurat Satgas Pariwisata Limapuluh Kota: 0811-660-8899 / Call Center WISGO 24/7.',
        iconCode: 'phone_in_talk',
      ),
    ],
    readinessChecklist: [
      TripReadinessItem(
        id: 'readiness_1',
        title: 'Konfirmasi Transportasi Hiace Wisata',
        description: 'Unit armada ber-AC disewa dari vendor transportasi resmi nagari.',
        isDone: true,
        category: 'Transportasi',
      ),
      TripReadinessItem(
        id: 'readiness_2',
        title: 'Tiket Masuk Resmi Perda Telah Dibayar',
        description: 'Retribusi tiket masuk gerbang Lembah Harau via sistem WISGO.',
        isDone: true,
        category: 'Perizinan',
      ),
      TripReadinessItem(
        id: 'readiness_3',
        title: 'Pengecekan Prakiraan Cuaca BMKG',
        description: 'Pantauan radar cuaca Stasiun Meteorologi Minangkabau cerah berawan.',
        isDone: true,
        category: 'Keamanan',
      ),
      TripReadinessItem(
        id: 'readiness_4',
        title: 'Tenda Dome & Matras Camping Harau',
        description: '4 tenda kapasitas 2 orang telah disiapkan di basecamp sarasah.',
        isDone: true,
        category: 'Akomodasi',
      ),
      TripReadinessItem(
        id: 'readiness_5',
        title: 'Kotak P3K & Obat Khusus Luar Ruang',
        description: 'Antiseptik, perban, minyak angin, oksigen portabel, dan obat lambung.',
        isDone: false,
        category: 'Logistik',
      ),
      TripReadinessItem(
        id: 'readiness_6',
        title: 'Briefing Keberangkatan H-1 via Chat Tim',
        description: 'Penyampaian aturan pertemuan di rest area pukul 06.00 WIB tepat.',
        isDone: false,
        category: 'Keamanan',
      ),
    ],
    jobdeskList: [
      TripJobdeskItem(
        id: 'job_1',
        roleTitle: 'Tour Leader & Pemandu Utama',
        picName: 'Rahmat Hidayat (Penyelenggara)',
        picRole: 'Penyelenggara',
        tasks: [
          'Memimpin rombongan selama trekking tebing Harau',
          'Koordinasi jam keberangkatan & kepulangan',
          'Briefing keselamatan di tepi air terjun Sarasah',
        ],
        status: 'Sedang Berjalan',
        icon: Icons.person_pin_circle_rounded,
      ),
      TripJobdeskItem(
        id: 'job_2',
        roleTitle: 'Divisi Logistik & Konsumsi Minang',
        picName: 'Siti Rahma (Peserta 1)',
        picRole: 'Peserta',
        tasks: [
          'Memastikan katering sarapan & makan malam khas nagari siap',
          'Mengelola galon air isi ulang & snack lokal',
          'Memeriksa alat masak portable untuk teh talua malam hari',
        ],
        status: 'Siap',
        icon: Icons.restaurant_menu_rounded,
      ),
      TripJobdeskItem(
        id: 'job_3',
        roleTitle: 'Divisi Dokumentasi & Media',
        picName: 'Doni Pratama (Peserta 2)',
        picRole: 'Peserta',
        tasks: [
          'Pengambilan foto kelompok di bawah tebing vertikal Harau',
          'Menerbangkan drone untuk video lanskap panorama',
          'Mengunggah hasil jepretan ke Google Drive rombongan',
        ],
        status: 'Siap',
        icon: Icons.camera_alt_rounded,
      ),
      TripJobdeskItem(
        id: 'job_4',
        roleTitle: 'Divisi Medis & Kesehatan Peserta',
        picName: 'Fauzan Akbar (Peserta 3)',
        picRole: 'Peserta',
        tasks: [
          'Membawa tas P3K standar outdoor',
          'Memonitor fisik peserta saat mendaki jalur tebing',
          'Siap sedia balsem hangat & obat kram otot',
        ],
        status: 'Siap',
        icon: Icons.medical_services_rounded,
      ),
      TripJobdeskItem(
        id: 'job_5',
        roleTitle: 'Navigator & Parkir Armada',
        picName: 'Pak Anton (Driver Nagari)',
        picRole: 'Penyelenggara',
        tasks: [
          'Memastikan armada Hiace terparkir di zona resmi Perda',
          'Cek tekanan ban & bahan bakar armada sebelum jalan',
        ],
        status: 'Siap',
        icon: Icons.directions_bus_rounded,
      ),
    ],
    packingList: [
      TripPackingItem(
        id: 'pack_1',
        category: 'Pakaian & Alas Kaki',
        itemName: 'Jaket Windbreaker / Jaket Tebal',
        notes: 'Suhu malam hari di lembah tebing sekitar 18-20°C',
        isPacked: true,
      ),
      TripPackingItem(
        id: 'pack_2',
        category: 'Pakaian & Alas Kaki',
        itemName: 'Sepatu Trekking / Sandal Gunung Antiselip',
        notes: 'Jalur batu Sarasah lembab dan licin',
        isPacked: true,
      ),
      TripPackingItem(
        id: 'pack_3',
        category: 'Pakaian & Alas Kaki',
        itemName: 'Pakaian Ganti (2 Pasang)',
        notes: 'Untuk berenang di air terjun dan tidur malam',
        isPacked: false,
      ),
      TripPackingItem(
        id: 'pack_4',
        category: 'Kesehatan & P3K',
        itemName: 'Obat Pribadi & Minyak Kayu Putih',
        notes: 'Wajib bagi yang memiliki riwayat alergi dingin/asma',
        isPacked: true,
      ),
      TripPackingItem(
        id: 'pack_5',
        category: 'Kesehatan & P3K',
        itemName: 'Sunscreen SPF 50 & Lotion Anti-Nyamuk',
        notes: 'Melindungi kulit dari terik matahari dan serangga',
        isPacked: false,
      ),
      TripPackingItem(
        id: 'pack_6',
        category: 'Elektronik & Gadget',
        itemName: 'Powerbank 10.000 mAh & Kabel Charger',
        notes: 'Area camping minim stopkontak umum',
        isPacked: true,
      ),
      TripPackingItem(
        id: 'pack_7',
        category: 'Elektronik & Gadget',
        itemName: 'Headlamp / Senter Kecil',
        notes: 'Sangat berguna saat berjalan malam hari ke toilet',
        isPacked: false,
      ),
      TripPackingItem(
        id: 'pack_8',
        category: 'Dokumen & Ibadah',
        itemName: 'e-KTP Asli / Identitas Diri',
        notes: 'Diperlukan untuk registrasi tiket Perda & asuransi',
        isPacked: true,
      ),
      TripPackingItem(
        id: 'pack_9',
        category: 'Dokumen & Ibadah',
        itemName: 'Sajadah Travel Ringan',
        notes: 'Untuk sholat berjamaah di gazebo basecamp',
        isPacked: true,
      ),
      TripPackingItem(
        id: 'pack_10',
        category: 'Dokumen & Ibadah',
        itemName: 'Tumbler Air Minum & Trashbag Pribadi',
        notes: 'Mendukung gerakan Zero Waste bebas sampah plastik',
        isPacked: true,
      ),
    ],
    itinerary: [
      TripItineraryStep(
        time: '06.00 - 06.30 WIB',
        activity: 'Kumpul & Presensi di Titik Kumpul',
        location: 'Rest Area Simpang Harau',
        notes: 'Cek kehadiran peserta, pembagian name-tag & snack pagi.',
        status: 'Akan Datang',
        icon: Icons.place_rounded,
      ),
      TripItineraryStep(
        time: '06.30 - 07.45 WIB',
        activity: 'Perjalanan Menuju Gerbang Lembah Harau',
        location: 'Jl. Raya Harau',
        notes: 'Pemandu menyampaikan sejarah geologi tebing granit.',
        status: 'Akan Datang',
        icon: Icons.directions_bus_rounded,
      ),
      TripItineraryStep(
        time: '07.45 - 11.30 WIB',
        activity: 'Eksplorasi Tebing & Sarasah Bunta',
        location: 'Kawasan Lembah Harau & Sarasah Bunta',
        notes: 'Trekking santai, foto tebing vertikal, dan berenang air terjun.',
        status: 'Akan Datang',
        icon: Icons.landscape_rounded,
      ),
      TripItineraryStep(
        time: '11.30 - 13.30 WIB',
        activity: 'Makan Siang Bersama & Sholat Dzuhur',
        location: 'Gazebo Tradisional Lembah Harau',
        notes: 'Makan siang nasi kapau khas Luak Limopuluah.',
        status: 'Akan Datang',
        icon: Icons.restaurant_rounded,
      ),
      TripItineraryStep(
        time: '13.30 - 17.00 WIB',
        activity: 'Mendirikan Tenda Camp & Sesi Bebas',
        location: 'Camping Ground Sarasah Murai',
        notes: 'Didampingi pemandu nagari, istirahat dan foto panorama tebing.',
        status: 'Akan Datang',
        icon: Icons.nature_people_rounded,
      ),
      TripItineraryStep(
        time: '19.00 - 21.00 WIB',
        activity: 'Makan Malam & Api Unggun Teh Talua',
        location: 'Campfire Area Harau',
        notes: 'Diskusi budaya Minang dan keakraban antar peserta.',
        status: 'Akan Datang',
        icon: Icons.fireplace_rounded,
      ),
    ],
    messages: [
      TripChatMessage(
        id: 'msg_pin',
        senderName: 'Rahmat Hidayat (Host)',
        senderRole: 'Host',
        message:
            ' PENGUMUMAN PENTING: Mohon seluruh peserta tiba di Rest Area Simpang Harau maksimal pukul 06.15 WIB. Pastikan baterai ponsel terisi penuh untuk scan tiket masuk!',
        timestamp: 'Kemarin, 20.30 WIB',
        isPinnedNotice: true,
      ),
      TripChatMessage(
        id: 'msg_1',
        senderName: 'Rahmat Hidayat (Host)',
        senderRole: 'Host',
        message: 'Selamat datang teman-teman di grup trip Harau! Cuaca diprakirakan cerah berawan.',
        timestamp: '08.15 WIB',
      ),
      TripChatMessage(
        id: 'msg_2',
        senderName: 'Siti Rahma',
        senderRole: 'Peserta',
        message: 'Halo Pak Rahmat dan semuanya! Katering nasi kapau untuk siang besok sudah aman dikonfirmasi.',
        timestamp: '08.30 WIB',
      ),
      TripChatMessage(
        id: 'msg_3',
        senderName: 'Doni Pratama',
        senderRole: 'Peserta',
        message: 'Kamera dan drone sudah selesai dites, memori 128GB siap mengabadikan tebing Harau!',
        timestamp: '08.45 WIB',
      ),
    ],
    whatsappGroupLink: 'https://chat.whatsapp.com/WisgoHarauTrip2026',
  ),

  // TRIP 2: Kawasan Mandeh
  OpenTripItem(
    id: 'TRIP-MANDEH-02',
    title: 'Island Hopping & Snorkeling Kawasan Mandeh',
    singleDestination: 'Kawasan Bahari Mandeh',
    category: 'Alam & Geopark',
    coverUrl: 'https://images.unsplash.com/photo-1544551763-46a013bb70d5?w=800',
    departureDate: 'Minggu, 29 Nov 2026',
    returnDate: 'Minggu, 29 Nov 2026',
    departureTime: '07.00 WIB',
    duration: '1 Hari',
    meetingPointName: 'Dermaga TPI Tarusan',
    meetingPointAddress: 'Kec. Koto XI Tarusan, Kab. Pesisir Selatan',
    meetingPointLat: -1.2144,
    meetingPointLng: 100.4182,
    googleMapsUrl: 'https://www.google.com/maps/search/?api=1&query=-1.2144,100.4182',
    pricePerPerson: 185000,
    quotaMax: 10,
    quotaFilled: 7,
    organizer: const VerifiedOrganizer(
      id: 'ORG-02',
      name: 'Hendra Saputra',
      licenseNumber: 'SK-DISHUB-SB-0988',
      ktpStatus: 'KTP Terverifikasi',
      rating: 4.92,
      completedTrips: 52,
      phone: '0813-6622-4411',
      organizationName: 'Paguyuban Bahari Mandeh',
    ),
    offlineRules: const [
      OfflineTripRule(
        title: 'Wajib Menggunakan Pelampung',
        ruleDescription: 'Seluruh peserta wajib memakai pelampung keselamatan selama berada di atas kapal.',
        iconCode: 'life_jacket',
      ),
      OfflineTripRule(
        title: 'Larangan Menginjak Terumbu Karang',
        ruleDescription: 'Saat snorkeling di Pulau Sironjong, dilarang menyentuh atau menginjak terumbu karang hidup demi kelestarian ekosistem bahari.',
        iconCode: 'water',
      ),
      OfflineTripRule(
        title: 'Toleransi Waktu Pasang Surut Laut',
        ruleDescription: 'Keberangkatan boat mengikuti jadwal pasang laut Tarusan. Keterlambatan maksimal 15 menit.',
        iconCode: 'schedule',
      ),
      OfflineTripRule(
        title: 'Asuransi Penyeberangan Resmi Jasa Raharja',
        ruleDescription: 'Setiap penumpang terdaftar manifest asuransi laut resmi pelabuhan Tarusan.',
        iconCode: 'security',
      ),
      OfflineTripRule(
        title: 'Kontak Darurat Polairud & Satgas Mandeh',
        ruleDescription: 'Hotline Pos SAR Bahari Pesisir Selatan: 0812-7000-5544.',
        iconCode: 'phone_in_talk',
      ),
    ],
    readinessChecklist: [
      TripReadinessItem(
        id: 'mandeh_ready_1',
        title: 'Sewa Speedboat 2 Mesin Yamaha 200HP',
        description: 'Armada boat resmi dengan sertifikat kelaikan laut.',
        isDone: true,
        category: 'Transportasi',
      ),
      TripReadinessItem(
        id: 'mandeh_ready_2',
        title: 'Tiket Retribusi Perda & Donasi Terumbu Karang',
        description: 'Telah dilunasi via sistem pembayaran terintegrasi WISGO.',
        isDone: true,
        category: 'Perizinan',
      ),
      TripReadinessItem(
        id: 'mandeh_ready_3',
        title: 'Pelampung SNI & Alat Snorkeling (10 Set)',
        description: 'Masker, snorkel, dan fin kaki katak ukuran lengkap.',
        isDone: true,
        category: 'Logistik',
      ),
    ],
    jobdeskList: [
      TripJobdeskItem(
        id: 'm_job_1',
        roleTitle: 'Nahkoda & Pemandu Bahari',
        picName: 'Kapten Hendra Saputra',
        picRole: 'Penyelenggara',
        tasks: ['Mengemudikan speedboat', 'Cek keamanan arus laut'],
        status: 'Siap',
        icon: Icons.directions_boat_rounded,
      ),
    ],
    packingList: [
      TripPackingItem(
        id: 'm_pack_1',
        category: 'Pakaian & Alas Kaki',
        itemName: 'Baju Renang & Pakaian Kering Ganti',
        isPacked: true,
      ),
      TripPackingItem(
        id: 'm_pack_2',
        category: 'Elektronik & Gadget',
        itemName: 'Waterproof Pouch / Pelindung HP Anti Air',
        isPacked: true,
      ),
    ],
    itinerary: [
      TripItineraryStep(
        time: '07.00 - 07.30 WIB',
        activity: 'Kumpul di Dermaga Tarusan & Fitting Pelampung',
        location: 'Dermaga TPI Tarusan',
        notes: 'Briefing keselamatan laut dan pembagian alat snorkeling.',
        status: 'Akan Datang',
        icon: Icons.place_rounded,
      ),
      TripItineraryStep(
        time: '08.00 - 10.30 WIB',
        activity: 'Island Hopping Pulau Sironjong Gadang & Ketek',
        location: 'Kawasan Mandeh',
        notes: 'Snorkeling karang laut dan cliff jumping bagi yang berani.',
        status: 'Akan Datang',
        icon: Icons.scuba_diving_rounded,
      ),
    ],
    messages: [
      TripChatMessage(
        id: 'm_msg_1',
        senderName: 'Kapten Hendra (Host)',
        senderRole: 'Host',
        message: 'Kondisi ombak Mandeh hari ini sangat tenang (0.5 meter), sangat ideal untuk snorkeling!',
        timestamp: '06.00 WIB',
        isPinnedNotice: true,
      ),
    ],
    whatsappGroupLink: 'https://chat.whatsapp.com/WisgoMandehTrip2026',
  ),

  // TRIP 3: Puncak Lawang (Alam & Geopark)
  OpenTripItem(
    id: 'TRIP-LAWANG-03',
    title: 'Pesona Negeri di Atas Awan Puncak Lawang & Danau Maninjau',
    singleDestination: 'Puncak Lawang & Kebun Tebu Tradisional',
    category: 'Alam & Geopark',
    coverUrl: 'https://images.unsplash.com/photo-1519681393784-d120267933ba?w=800',
    departureDate: 'Sabtu, 5 Des 2026',
    returnDate: 'Sabtu, 5 Des 2026',
    departureTime: '06.30 WIB',
    duration: '1 Hari',
    meetingPointName: 'Pelataran Jam Gadang Bukittinggi',
    meetingPointAddress: 'Pusat Kota Bukittinggi, Sumatera Barat',
    meetingPointLat: -0.3051,
    meetingPointLng: 100.3694,
    googleMapsUrl: 'https://www.google.com/maps/search/?api=1&query=-0.3051,100.3694',
    pricePerPerson: 110000,
    quotaMax: 7,
    quotaFilled: 4,
    organizer: const VerifiedOrganizer(
      id: 'ORG-03',
      name: 'Fandi Kurniawan',
      licenseNumber: 'FASI-PL-2023-019',
      ktpStatus: 'KTP Terverifikasi',
      rating: 4.88,
      completedTrips: 29,
      phone: '0852-9988-1122',
      organizationName: 'Komunitas Pemandu Lawang',
    ),
    offlineRules: const [
      OfflineTripRule(
        title: 'Aturan Pakaian Hangat Dataran Tinggi',
        ruleDescription: 'Puncak Lawang berada pada ketinggian 1.210 mdpl, bawa jaket penahan angin.',
        iconCode: 'cloud',
      ),
      OfflineTripRule(
        title: 'Ketentuan Terbang Tandem Paralayang',
        ruleDescription: 'Peserta yang ingin tandem wajib mengikuti instruksi pilot FASI dan memiliki berat badan 40-85 kg.',
        iconCode: 'flight',
      ),
    ],
    readinessChecklist: [
      TripReadinessItem(
        id: 'l_ready_1',
        title: 'Armada Minibus Wisata Bukittinggi - Lawang',
        description: 'Transportasi pulang pergi titik kumpul Jam Gadang.',
        isDone: true,
        category: 'Transportasi',
      ),
    ],
    jobdeskList: [
      TripJobdeskItem(
        id: 'l_job_1',
        roleTitle: 'Pemandu Rute & Sejarah Maninjau',
        picName: 'Fandi Kurniawan',
        picRole: 'Penyelenggara',
        tasks: ['Menceritakan sejarah Kelok 44 dan Buya Hamka'],
        status: 'Siap',
        icon: Icons.history_edu_rounded,
      ),
    ],
    packingList: [
      TripPackingItem(
        id: 'l_pack_1',
        category: 'Pakaian & Alas Kaki',
        itemName: 'Jaket Windbreaker & Topi Kupluk',
        isPacked: true,
      ),
    ],
    itinerary: [
      TripItineraryStep(
        time: '06.30 - 07.00 WIB',
        activity: 'Kumpul di Jam Gadang & Berangkat Bersama',
        location: 'Jam Gadang Bukittinggi',
        notes: 'Perjalanan sekitar 45 menit menuju Puncak Lawang.',
        status: 'Akan Datang',
        icon: Icons.place_rounded,
      ),
    ],
    messages: [
      TripChatMessage(
        id: 'l_msg_1',
        senderName: 'Fandi (Host)',
        senderRole: 'Host',
        message: 'Jangan lupa siapkan kamera, pemandangan awan dan Danau Maninjau pagi sangat memukau!',
        timestamp: '07.00 WIB',
      ),
    ],
    whatsappGroupLink: 'https://chat.whatsapp.com/WisgoLawangTrip2026',
  ),

  // TRIP 4: Istano Basa Pagaruyung (Budaya & Nagari)
  OpenTripItem(
    id: 'TRIP-PAGARUYUNG-04',
    title: 'Napak Tilas Kejayaan Kerajaan Minangkabau di Istano Basa Pagaruyung',
    singleDestination: 'Istano Basa Pagaruyung',
    category: 'Budaya & Nagari',
    coverUrl: 'https://images.unsplash.com/photo-1596422846543-75c6fc197f07?w=800',
    departureDate: 'Minggu, 6 Des 2026',
    returnDate: 'Minggu, 6 Des 2026',
    departureTime: '08.00 WIB',
    duration: '1 Hari',
    meetingPointName: 'Stasiun Kereta Api Padang Panjang',
    meetingPointAddress: 'Jl. Sutan Syahrir No. 1, Kota Padang Panjang',
    meetingPointLat: -0.4632,
    meetingPointLng: 100.3986,
    googleMapsUrl: 'https://www.google.com/maps/search/?api=1&query=-0.4632,100.3986',
    pricePerPerson: 95000,
    quotaMax: 12,
    quotaFilled: 8,
    organizer: const VerifiedOrganizer(
      id: 'ORG-04',
      name: 'Mak Katik Sutan Marajo',
      licenseNumber: 'SK-BUDAYA-TD-2022-005',
      ktpStatus: 'KTP Terverifikasi',
      rating: 4.98,
      completedTrips: 64,
      phone: '0812-3344-7788',
      organizationName: 'Komunitas Pemandu Budaya Pagaruyung',
    ),
    offlineRules: const [
      OfflineTripRule(
        title: 'Etika Berbusana Sopan di Kawasan Rumah Gadang',
        ruleDescription: 'Peserta wajib mengenakan pakaian yang menutup aurat dan sopan saat memasuki Rumah Gadang kembar Pagaruyung.',
        iconCode: 'checkroom',
      ),
      OfflineTripRule(
        title: 'Penjelasan Filosofi Ukiran Rumah Adat',
        ruleDescription: 'Dilarang mencoret-coret atau merusak ukiran kayu kayu surian khas Minangkabau.',
        iconCode: 'museum',
      ),
    ],
    readinessChecklist: [
      TripReadinessItem(
        id: 'p_ready_1',
        title: 'Tiket Masuk Resmi Perda Tanah Datar',
        description: 'Telah divalidasi langsung di loket resmi Istano Basa.',
        isDone: true,
        category: 'Perizinan',
      ),
    ],
    jobdeskList: [
      TripJobdeskItem(
        id: 'p_job_1',
        roleTitle: 'Pencerita Sejarah Adat & Silsilah Kerajaan',
        picName: 'Mak Katik Sutan Marajo',
        picRole: 'Penyelenggara',
        tasks: ['Menjelaskan fungsi gonjong, anjuang, dan tiang tuo Rumah Gadang'],
        status: 'Siap',
        icon: Icons.auto_stories_rounded,
      ),
    ],
    packingList: [
      TripPackingItem(
        id: 'p_pack_1',
        category: 'Dokumen & Ibadah',
        itemName: 'Buku Catatan Kecil & Pulpen',
        isPacked: true,
      ),
    ],
    itinerary: [
      TripItineraryStep(
        time: '08.00 - 08.30 WIB',
        activity: 'Kumpul di Stasiun Padang Panjang & Registrasi',
        location: 'Stasiun Padang Panjang',
        notes: 'Briefing rute budaya Tanah Datar.',
        status: 'Akan Datang',
        icon: Icons.place_rounded,
      ),
    ],
    messages: [
      TripChatMessage(
        id: 'p_msg_1',
        senderName: 'Mak Katik (Host)',
        senderRole: 'Host',
        message: 'Bagi peserta yang ingin mencoba pakaian adat kebesaran Minangkabau, sudah kami koordinasikan di lantai 1!',
        timestamp: '07.30 WIB',
      ),
    ],
    whatsappGroupLink: 'https://chat.whatsapp.com/WisgoPagaruyungTrip2026',
  ),

  // TRIP 5: Air Terjun Nyarai (Hidden Gem)
  OpenTripItem(
    id: 'TRIP-NYARAI-05',
    title: 'Jelajah Kolam Hijau Toska & Hutan Asri Air Terjun Nyarai',
    singleDestination: 'Air Terjun Lubuk Nyarai',
    category: 'Hidden Gem',
    coverUrl: 'https://images.unsplash.com/photo-1544644181-1484b3fdfc62?w=800',
    departureDate: 'Sabtu, 12 Des 2026',
    returnDate: 'Sabtu, 12 Des 2026',
    departureTime: '07.30 WIB',
    duration: '1 Hari',
    meetingPointName: 'Pos Registrasi Pokdarwis Nyarai Lubuk Alung',
    meetingPointAddress: 'Nagari Salibutan, Kec. Lubuk Alung, Kab. Padang Pariaman',
    meetingPointLat: -0.6812,
    meetingPointLng: 100.3915,
    googleMapsUrl: 'https://www.google.com/maps/search/?api=1&query=-0.6812,100.3915',
    pricePerPerson: 85000,
    quotaMax: 10,
    quotaFilled: 6,
    organizer: const VerifiedOrganizer(
      id: 'ORG-05',
      name: 'Ritno Kurniawan',
      licenseNumber: 'HPI-SB-2021-0088',
      ktpStatus: 'KTP Terverifikasi',
      rating: 4.96,
      completedTrips: 76,
      phone: '0812-6677-8899',
      organizationName: 'Pokdarwis Ekowisata Nyarai',
    ),
    offlineRules: const [
      OfflineTripRule(
        title: 'Wajib Dipandu Pemandu Resmi Nagari',
        ruleDescription: 'Jalur hutan Gamaran sepanjang 3.5 km wajib didampingi pemandu berlisensi.',
        iconCode: 'hiking',
      ),
      OfflineTripRule(
        title: 'Larangan Meninggalkan Sampah Apapun',
        ruleDescription: 'Zero waste zone: kantong kresek sampah wajib dibawa kembali ke pos registrasi.',
        iconCode: 'nature_people',
      ),
    ],
    readinessChecklist: [
      TripReadinessItem(
        id: 'nyarai_ready_1',
        title: 'Izin Masuk Hutan Lindung Gamaran',
        description: 'Telah terdaftar resmi pada Balai Pengelola Ekowisata Nyarai.',
        isDone: true,
        category: 'Perizinan',
      ),
    ],
    jobdeskList: [
      TripJobdeskItem(
        id: 'ny_job_1',
        roleTitle: 'Pemandu Trekking Hutan',
        picName: 'Ritno Kurniawan',
        picRole: 'Penyelenggara',
        tasks: ['Memimpin rute jalan setapak', 'Edukasi flora fauna hutan'],
        status: 'Siap',
        icon: Icons.hiking_rounded,
      ),
    ],
    packingList: [
      TripPackingItem(
        id: 'ny_pack_1',
        category: 'Pakaian & Alas Kaki',
        itemName: 'Sepatu Trekking Antiselip / Sandal Gunung',
        isPacked: true,
      ),
    ],
    itinerary: [
      TripItineraryStep(
        time: '07.30 - 08.00 WIB',
        activity: 'Briefing Jalur di Posko Nyarai',
        location: 'Pos Ekowisata Lubuk Alung',
        notes: 'Pemberian instruksi keselamatan dan pengecekan perlengkapan.',
        status: 'Akan Datang',
        icon: Icons.place_rounded,
      ),
    ],
    messages: [
      TripChatMessage(
        id: 'ny_msg_1',
        senderName: 'Ritno (Host)',
        senderRole: 'Host',
        message: 'Jalur trekking terpantau kering dan jernih, sangat aman untuk berenang!',
        timestamp: '07.00 WIB',
      ),
    ],
    whatsappGroupLink: 'https://chat.whatsapp.com/WisgoNyaraiTrip2026',
  ),

  // TRIP 6: Masjid Raya Sumbar (Religi)
  OpenTripItem(
    id: 'TRIP-MASJID-06',
    title: 'Wisata Religi & Kemegahan Mahakarya Arsitektur Minangkabau',
    singleDestination: 'Masjid Raya Sumatera Barat',
    category: 'Religi',
    coverUrl: 'https://images.unsplash.com/photo-1596422846543-75c6fc197f07?w=800',
    departureDate: 'Jumat, 18 Des 2026',
    returnDate: 'Jumat, 18 Des 2026',
    departureTime: '10.30 WIB',
    duration: 'Setengah Hari',
    meetingPointName: 'Pelataran Gerbang Utama Masjid Raya Sumbar',
    meetingPointAddress: 'Jl. Khatib Sulaiman, Padang Utara, Kota Padang',
    meetingPointLat: -0.9242,
    meetingPointLng: 100.3626,
    googleMapsUrl: 'https://www.google.com/maps/search/?api=1&query=-0.9242,100.3626',
    pricePerPerson: 50000,
    quotaMax: 15,
    quotaFilled: 9,
    organizer: const VerifiedOrganizer(
      id: 'ORG-06',
      name: 'Ustadz Ilham Siddiq',
      licenseNumber: 'SK-MUI-SB-2023-0144',
      ktpStatus: 'KTP Terverifikasi',
      rating: 4.97,
      completedTrips: 45,
      phone: '0813-7788-9900',
      organizationName: 'Pengurus Masjid Raya Sumatera Barat',
    ),
    offlineRules: const [
      OfflineTripRule(
        title: 'Etika Berbusana Muslim Menutup Aurat',
        ruleDescription: 'Peserta wajib mengenakan pakaian muslim/muslimah rapi dan sopan di area suci masjid.',
        iconCode: 'checkroom',
      ),
    ],
    readinessChecklist: [
      TripReadinessItem(
        id: 'mr_ready_1',
        title: 'Konfirmasi Tur Sejarah & Filosofi Arsitektur',
        description: 'Izin resmi pengurus DKM untuk tur ruang shalat & galeri kubah gonjong.',
        isDone: true,
        category: 'Perizinan',
      ),
    ],
    jobdeskList: [
      TripJobdeskItem(
        id: 'mr_job_1',
        roleTitle: 'Pemandu Sejarah & Muazin',
        picName: 'Ustadz Ilham Siddiq',
        picRole: 'Penyelenggara',
        tasks: ['Kajian arsitektur gonjong bentang kain hajar aswad'],
        status: 'Siap',
        icon: Icons.mosque_rounded,
      ),
    ],
    packingList: [
      TripPackingItem(
        id: 'mr_pack_1',
        category: 'Dokumen & Ibadah',
        itemName: 'Perlengkapan Shalat Pribadi (Mukena / Sarung)',
        isPacked: true,
      ),
    ],
    itinerary: [
      TripItineraryStep(
        time: '10.30 - 11.45 WIB',
        activity: 'Eksplorasi Makna Ukiran & Bentang Kain Ka\'bah',
        location: 'Lantai Utama Masjid Raya',
        notes: 'Pemaparan filosofi Adat Basandi Syarak, Syarak Basandi Kitabullah.',
        status: 'Akan Datang',
        icon: Icons.mosque_rounded,
      ),
    ],
    messages: [
      TripChatMessage(
        id: 'mr_msg_1',
        senderName: 'Ustadz Ilham (Host)',
        senderRole: 'Host',
        message: 'Selamat datang jamaah sekalian, kita kumpul di pelataran barat pukul 10.30 WIB.',
        timestamp: '09.00 WIB',
      ),
    ],
    whatsappGroupLink: 'https://chat.whatsapp.com/WisgoMasjidRaya2026',
  ),

  // TRIP 7: Los Lambuang Bukittinggi (Kuliner)
  OpenTripItem(
    id: 'TRIP-KAPAU-07',
    title: 'Jelajah Kuliner Otentik Los Lambuang & Sentra Rendang Ranah Minang',
    singleDestination: 'Los Lambuang Pasar Ateh Bukittinggi',
    category: 'Kuliner',
    coverUrl: 'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=800',
    departureDate: 'Sabtu, 19 Des 2026',
    returnDate: 'Sabtu, 19 Des 2026',
    departureTime: '11.00 WIB',
    duration: '1 Hari',
    meetingPointName: 'Depan Janjang 40 Pasar Ateh',
    meetingPointAddress: 'Kawasan Pasar Ateh, Benteng Pasar Ateh, Kota Bukittinggi',
    meetingPointLat: -0.3042,
    meetingPointLng: 100.3698,
    googleMapsUrl: 'https://www.google.com/maps/search/?api=1&query=-0.3042,100.3698',
    pricePerPerson: 125000,
    quotaMax: 12,
    quotaFilled: 7,
    organizer: const VerifiedOrganizer(
      id: 'ORG-07',
      name: 'Uni Desi',
      licenseNumber: 'SK-DISPERINDAG-KTB-2022-019',
      ktpStatus: 'KTP Terverifikasi',
      rating: 4.99,
      completedTrips: 88,
      phone: '0812-5544-3322',
      organizationName: 'Paguyuban Kuliner Los Lambuang Bukittinggi',
    ),
    offlineRules: const [
      OfflineTripRule(
        title: 'Paket Menu Otentik Telah Termasuk',
        ruleDescription: 'Harga paket sudah meliputi 1 porsi Nasi Kapau lengkap (Tambusu/Dendeng), Talua Barendo, dan Kawa Daun.',
        iconCode: 'restaurant',
      ),
    ],
    readinessChecklist: [
      TripReadinessItem(
        id: 'kapau_ready_1',
        title: 'Reservasi Meja Panjang Los Lambuang',
        description: 'Area duduk khusus rombongan telah diamankan di lapak Uni Desi.',
        isDone: true,
        category: 'Akomodasi',
      ),
    ],
    jobdeskList: [
      TripJobdeskItem(
        id: 'kp_job_1',
        roleTitle: 'Pemandu Rasa & Master Chef Kapau',
        picName: 'Uni Desi',
        picRole: 'Penyelenggara',
        tasks: ['Mendemonstrasikan cara sendok kuah centong panjang'],
        status: 'Siap',
        icon: Icons.restaurant_menu_rounded,
      ),
    ],
    packingList: [
      TripPackingItem(
        id: 'kp_pack_1',
        category: 'Dokumen & Ibadah',
        itemName: 'Wadah Makanan / Tas Belanja Ramah Lingkungan',
        isPacked: true,
      ),
    ],
    itinerary: [
      TripItineraryStep(
        time: '11.00 - 13.00 WIB',
        activity: 'Makan Bersama di Los Lambuang & Demo Gulai Tambusu',
        location: 'Los Lambuang Pasar Ateh',
        notes: 'Mencicipi aneka lauk khas dan belajar racikan rempah Minang.',
        status: 'Akan Datang',
        icon: Icons.restaurant_rounded,
      ),
    ],
    messages: [
      TripChatMessage(
        id: 'kp_msg_1',
        senderName: 'Uni Desi (Host)',
        senderRole: 'Host',
        message: 'Gulai tambusu dan dendeng batokok hangat sudah siap menunggu kedatangan teman-teman!',
        timestamp: '10.00 WIB',
      ),
    ],
    whatsappGroupLink: 'https://chat.whatsapp.com/WisgoKulinerTrip2026',
  ),
];
