/// Format timestamp ISO-8601 backend menjadi label relatif ramah pengguna
String formatReviewTimeAgo(String? isoTimestamp) {
  if (isoTimestamp == null || isoTimestamp.trim().isEmpty) {
    return 'Baru saja';
  }
  final parsed = DateTime.tryParse(isoTimestamp.trim())?.toLocal();
  if (parsed == null) return 'Baru saja';
  final diff = DateTime.now().difference(parsed);
  if (diff.isNegative || diff.inMinutes < 1) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
  final day = parsed.day.toString().padLeft(2, '0');
  final month = parsed.month.toString().padLeft(2, '0');
  return '$day/$month/${parsed.year}';
}

/// Model Laporan Pengalaman & Kondisi Nyata di Lokasi (Crowdsourced Wisatawan)
/// Aturan: Bebas tanpa template kaku, tetapi WAJIB minimal karakter agar informatif.
class GroundConditionReport {
  final String id;
  final String destinationName;
  final String authorName;
  final String authorBadge;
  final String timeAgo;
  final String freeformContent; // Teks pengalaman nyata tanpa template khusus
  final List<String> tags; // Contoh: 'Jalur Licin', 'Debit Air Deras', 'Parkir Longgar', 'Tiket Sesuai Perda'
  final int rating;
  final int helpfulCount;
  final bool isHelpfulByMe;
  final bool isVerifiedTourist;
  final bool isImportant;
  final bool isFromServer;
  final String? panoramaAvailable;

  const GroundConditionReport({
    required this.id,
    required this.destinationName,
    required this.authorName,
    this.authorBadge = 'Wisatawan Terverifikasi',
    required this.timeAgo,
    required this.freeformContent,
    required this.tags,
    this.rating = 5,
    this.helpfulCount = 12,
    this.isHelpfulByMe = false,
    this.isVerifiedTourist = true,
    this.isImportant = false,
    this.isFromServer = false,
    this.panoramaAvailable,
  });

  GroundConditionReport copyWith({
    int? helpfulCount,
    bool? isHelpfulByMe,
  }) {
    return GroundConditionReport(
      id: id,
      destinationName: destinationName,
      authorName: authorName,
      authorBadge: authorBadge,
      timeAgo: timeAgo,
      freeformContent: freeformContent,
      tags: tags,
      rating: rating,
      helpfulCount: helpfulCount ?? this.helpfulCount,
      isHelpfulByMe: isHelpfulByMe ?? this.isHelpfulByMe,
      isVerifiedTourist: isVerifiedTourist,
      isImportant: isImportant,
      isFromServer: isFromServer,
      panoramaAvailable: panoramaAvailable,
    );
  }

  factory GroundConditionReport.fromBackendJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    final parsedTags = rawTags is List
        ? rawTags.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
        : <String>[];
    final isGpsVerified = json['is_gps_verified'] == true;
    final rawBadge = json['author_badge']?.toString().trim() ?? '';
    return GroundConditionReport(
      id: json['id']?.toString() ?? '',
      destinationName: json['destination_name']?.toString() ?? '',
      authorName: json['user_name']?.toString().trim().isNotEmpty == true
          ? json['user_name'].toString().trim()
          : 'Wisatawan WISGO',
      authorBadge: rawBadge.isNotEmpty
          ? rawBadge
          : (isGpsVerified ? 'Terverifikasi GPS' : 'Wisatawan WISGO'),
      timeAgo: formatReviewTimeAgo(json['created_at']?.toString()),
      freeformContent: json['review_comment']?.toString() ?? '',
      tags: parsedTags,
      rating: (json['rating'] is num) ? (json['rating'] as num).toInt() : 5,
      helpfulCount: (json['helpful_count'] is num) ? (json['helpful_count'] as num).toInt() : 0,
      isHelpfulByMe: false,
      isVerifiedTourist: isGpsVerified,
      isImportant: json['is_important'] == true,
      isFromServer: true,
    );
  }
}

/// Batas Minimal Karakter untuk Laporan Kondisi Nyata
const int kMinGroundReportChars = 30;

/// Daftar kanonik 8 tag kondisi lapangan (seimbang antara positif & peringatan medan)
/// Dipakai bersama oleh AddReviewModal & GroundConditionSheet.
const List<String> kCanonicalReviewConditionTags = [
  'Cuaca Cerah Sejuk',
  'Jalur Aman & Kering',
  'Jalur Licin / Berlumpur',
  'Fasilitas Bersih',
  'Parkiran Longgar',
  'Pengunjung Padat',
  'Tarif Sesuai Perda',
  'Debit Air Deras',
];

/// Data Simulasi Laporan Lapangan Terkini dari Wisatawan
final List<GroundConditionReport> kSampleGroundReports = [
  const GroundConditionReport(
    id: 'rep-01',
    destinationName: 'Lembah Harau & Sarasah Bunta',
    authorName: 'Fajri Ramadhan',
    authorBadge: 'Wisatawan Lokal Luhak 50',
    timeAgo: '20 menit lalu',
    freeformContent:
        'Kondisi air terjun Sarasah Bunta hari ini airnya sangat jernih dan debitnya sedang, pas untuk mandi. Jalur setapak dari parkiran ke Sarasah agak licin kena embun pagi, jadi hati-hati kalau bawa anak kecil. Tiket resmi loket Perda Rp10.000 pas tanpa pungli.',
    tags: ['Debit Air Pas', 'Jalur Agak Licin', 'Bebas Pungli', 'Parkir Aman'],
    helpfulCount: 28,
    isVerifiedTourist: true,
  ),
  const GroundConditionReport(
    id: 'rep-02',
    destinationName: 'Lembah Harau & Sarasah Bunta',
    authorName: 'dr. Sarah Nabila',
    authorBadge: 'Trekker Aktif WISGO',
    timeAgo: '1 jam lalu',
    freeformContent:
        'Parkiran mobil di depan gazebo utama mulai ramai sejak jam 09.30 WIB. Buat yang mau trekking ke Sarasah Murai disarankan sewa pemandu lokal Pokdarwis seharga Rp85.000 karena jalurnya banyak cabang baru di dekat hutan pinus.',
    tags: ['Parkiran Padat', 'Saran Pemandu Pokdarwis', 'Trekking Sejuk'],
    helpfulCount: 19,
    isVerifiedTourist: true,
  ),
  const GroundConditionReport(
    id: 'rep-03',
    destinationName: 'Kawasan Wisata Mandeh',
    authorName: 'Ilham Kurnia',
    authorBadge: 'Wisatawan Bahari',
    timeAgo: '45 menit lalu',
    freeformContent:
        'Cuaca di Teluk Mandeh sangat cerah tanpa ombak besar, perahu motor nelayan beroperasi normal sesuai standar SOP rompi pelampung. Jarak pandang bawah air untuk snorkeling di Pulau Sironjong tembus sampai 8 meter.',
    tags: ['Ombak Tenang', 'Air Jernih 8m', 'SOP Rompi Patuh'],
    helpfulCount: 34,
    isVerifiedTourist: true,
  ),
];
