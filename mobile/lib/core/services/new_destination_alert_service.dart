import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../network/api_config.dart';
import 'network_gps_monitor_service.dart';
import '../../features/auth/services/auth_session.dart';

/// Model pengumuman lokasi wisata baru yang telah disetujui oleh Admin WISGO.
/// Menyimpan `provinceId` dan koordinat GPS agar sistem dapat memfilter
/// pop-up notifikasi berbasis provinsi atau radius lokasi pengguna.
class ApprovedDestinationAnnouncement {
  final String id;
  final String destinationId;
  final String name;
  final String regency;
  final String provinceId;
  final String provinceName;
  final String category;
  final String imageUrl;
  final double rating;
  final String ticketLabel;
  final double latitude;
  final double longitude;
  final String highlightNote;
  final String approvedBy;
  final DateTime approvedAt;

  const ApprovedDestinationAnnouncement({
    required this.id,
    required this.destinationId,
    required this.name,
    required this.regency,
    required this.provinceId,
    required this.provinceName,
    required this.category,
    required this.imageUrl,
    required this.rating,
    required this.ticketLabel,
    required this.latitude,
    required this.longitude,
    required this.highlightNote,
    required this.approvedBy,
    required this.approvedAt,
  });

  factory ApprovedDestinationAnnouncement.fromJson(Map<String, dynamic> json) {
    return ApprovedDestinationAnnouncement(
      id: (json['id'] ?? 'notif-${DateTime.now().millisecondsSinceEpoch}')
          .toString(),
      destinationId:
          (json['destination_id'] ?? json['reference_id'] ?? 'dest_harau')
              .toString(),
      name: (json['destination_name'] ?? json['title'] ?? 'Destinasi Baru')
          .toString(),
      regency: (json['regency'] ?? json['city_name'] ?? 'Sumatera Barat')
          .toString(),
      provinceId: (json['province_id'] ?? '13').toString(),
      provinceName: (json['province_name'] ?? 'Sumatera Barat').toString(),
      category: (json['category'] ?? 'Alam & Geopark').toString(),
      imageUrl: (json['image_url'] ??
              'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg')
          .toString(),
      rating: (json['rating'] is num)
          ? (json['rating'] as num).toDouble()
          : 4.8,
      ticketLabel: (json['ticket_label'] ?? 'Rp 15.000').toString(),
      latitude: (json['latitude'] is num)
          ? (json['latitude'] as num).toDouble()
          : -0.1056,
      longitude: (json['longitude'] is num)
          ? (json['longitude'] as num).toDouble()
          : 100.6644,
      highlightNote: (json['message'] ??
              json['highlight_note'] ??
              'Lokasi wisata baru telah terverifikasi resmi oleh tim WISGO.')
          .toString(),
      approvedBy: (json['approved_by'] ?? 'Admin Dispar WISGO').toString(),
      approvedAt: DateTime.tryParse((json['approved_at'] ??
                  json['created_at'] ??
                  '')
              .toString()) ??
          DateTime.now(),
    );
  }
}

/// Layanan global untuk Pop-Up Notifikasi Destinasi Baru yang Disetujui Admin.
///
/// Fitur utama:
/// 1. Filter otomatis berbasis **Provinsi** (`AuthSession.provinceId`) atau
///    **Radius GPS** (`NetworkGpsMonitorService.currentPosition`).
///    Contoh: Destinasi di Sumatera Barat (`13`) hanya muncul untuk pengguna di
///    Sumatera Barat/sekitarnya; destinasi di Aceh (`11`) hanya muncul untuk
///    pengguna di Aceh.
/// 2. API-first (`GET /api/v1/notifications`) + hook `receiveFcmPayload()` siap
///    disambungkan langsung dengan Firebase Cloud Messaging (FCM) dari Backend.
class NewDestinationAlertService extends ChangeNotifier {
  NewDestinationAlertService._();
  static final NewDestinationAlertService instance =
      NewDestinationAlertService._();

  /// Radius maksimum pencocokan berbasis GPS (100 km sesuai ketentuan FE-1)
  static const double defaultRadiusKm = 100.0;

  /// Masa tayang sementara di seksi "Baru Ditambahkan" Beranda (14 hari sejak disetujui).
  /// Setelah lewat 14 hari, lokasi otomatis keluar dari strip Baru & tetap tampil di katalog biasa.
  static const Duration newListingWindow = Duration(days: 14);

  /// Aturan frekuensi pop-up otomatis: maksimal 1× per 24 jam,
  /// KECUALI ada lokasi baru lain (ID belum pernah dilihat) yang baru disetujui Admin.
  static const Duration popupCooldown = Duration(hours: 24);

  static const String _prefKeyLastPopupMs = 'wisgo_new_dest_last_popup_ms_v1';
  static const String _prefKeySeenIds = 'wisgo_new_dest_seen_ids_v1';

  /// Topik FCM berdasarkan provinsi pengguna saat ini (contoh: `province_13`)
  String get subscribedProvinceTopic =>
      'province_${AuthSession.instance.provinceId}';

  final List<ApprovedDestinationAnnouncement> _announcements = [
    ApprovedDestinationAnnouncement(
      id: 'approved_sumbar_nyarai_2026',
      destinationId: 'dest_nyarai',
      name: 'Air Terjun Lubuk Nyarai',
      regency: 'Padang Pariaman',
      provinceId: '13',
      provinceName: 'Sumatera Barat',
      category: 'Hidden Gem • Air Terjun',
      imageUrl: 'assets/images/gambar_asli/06_air_terjun_nyarai.jpg',
      rating: 4.9,
      ticketLabel: 'Rp 30.000',
      latitude: -0.6625,
      longitude: 100.3412,
      highlightNote:
          'Permata tersembunyi di Hutan Gamaran lengkap dengan peta offline dan tarif resmi Perda.',
      approvedBy: 'Admin Dispar Sumatera Barat',
      approvedAt: DateTime.now().subtract(const Duration(minutes: 18)),
    ),
    ApprovedDestinationAnnouncement(
      id: 'approved_sumbar_mandeh_2026',
      destinationId: 'dest_mandeh',
      name: 'Kawasan Wisata Mandeh',
      regency: 'Pesisir Selatan',
      provinceId: '13',
      provinceName: 'Sumatera Barat',
      category: 'Bahari & Pulau',
      imageUrl: 'assets/images/gambar_asli/08_kawasan_mandeh.jpg',
      rating: 4.9,
      ticketLabel: 'Rp 15.000',
      latitude: -1.2116,
      longitude: 100.4227,
      highlightNote:
          'Gugusan teluk eksotis berjuluk Raja Ampat-nya Sumatera Barat dengan panorama Puncak Mandeh.',
      approvedBy: 'Admin Dispar Sumatera Barat',
      approvedAt: DateTime.now().subtract(const Duration(hours: 3)),
    ),
    ApprovedDestinationAnnouncement(
      id: 'approved_sumbar_pasumpahan_2026',
      destinationId: 'dest_pasumpahan',
      name: 'Pulau Pasumpahan',
      regency: 'Kota Padang',
      provinceId: '13',
      provinceName: 'Sumatera Barat',
      category: 'Pantai & Pulau',
      imageUrl: 'assets/images/gambar_asli/18_pulau_pasumpahan.jpg',
      rating: 4.8,
      ticketLabel: 'Rp 35.000',
      latitude: -1.1180,
      longitude: 100.3680,
      highlightNote:
          'Pulau pasir putih dengan gradasi laut biru toska dan bukit pandang indah di selatan Padang.',
      approvedBy: 'Admin Dispar Sumatera Barat',
      approvedAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    ApprovedDestinationAnnouncement(
      id: 'approved_sumbar_lubukhitam_2026',
      destinationId: 'dest_lubukhitam',
      name: 'Air Terjun Lubuk Hitam',
      regency: 'Kota Padang',
      provinceId: '13',
      provinceName: 'Sumatera Barat',
      category: 'Hidden Gem',
      imageUrl: 'assets/images/gambar_asli/01_air_terjun_lubuk_hitam.jpg',
      rating: 4.8,
      ticketLabel: 'Rp 10.000',
      latitude: -1.0450,
      longitude: 100.4600,
      highlightNote:
          'Air terjun bertingkat tiga eksotis di perbukitan Bungus Teluk Kabung yang asri dan sejuk.',
      approvedBy: 'Admin Dispar Sumatera Barat',
      approvedAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
    ApprovedDestinationAnnouncement(
      id: 'approved_sumbar_pariangan_2026',
      destinationId: 'dest_pariangan',
      name: 'Nagari Tuo Pariangan',
      regency: 'Tanah Datar',
      provinceId: '13',
      provinceName: 'Sumatera Barat',
      category: 'Budaya & Nagari',
      imageUrl: 'assets/images/gambar_asli/07_nagari_tuo_pariangan.jpg',
      rating: 4.8,
      ticketLabel: 'Rp 10.000',
      latitude: -0.4530,
      longitude: 100.4910,
      highlightNote:
          'Desa terindah di lereng Gunung Marapi dengan Masjid Ishlah bersejarah dan pemandian air panas.',
      approvedBy: 'Admin Dispar Sumatera Barat',
      approvedAt: DateTime.now().subtract(const Duration(days: 4)),
    ),
    ApprovedDestinationAnnouncement(
      id: 'approved_aceh_iboih_2026',
      destinationId: 'dest_aceh_iboih',
      name: 'Pantai Iboih & Pulau Rubiah',
      regency: 'Kota Sabang',
      provinceId: '11',
      provinceName: 'Aceh',
      category: 'Bahari & Snorkeling',
      imageUrl: 'assets/images/gambar_asli/08_kawasan_mandeh.jpg',
      rating: 4.9,
      ticketLabel: 'Rp 25.000',
      latitude: 5.8758,
      longitude: 95.2586,
      highlightNote:
          'Destinasi bahari baru di Provinsi Aceh — otomatis hanya tampil untuk pengguna di Provinsi Aceh.',
      approvedBy: 'Admin Dispar Aceh',
      approvedAt: DateTime.now().subtract(const Duration(minutes: 42)),
    ),
  ];

  final Set<String> _dismissedIds = <String>{};
  DateTime? _lastPopupShownAt;
  bool _hasLoadedPrefs = false;
  bool _hasFetchedBackend = false;

  DateTime? get lastPopupShownAt => _lastPopupShownAt;

  /// Memuat riwayat pop-up 1×24 jam dari penyimpanan lokal perangkat.
  Future<void> loadPopupHistory() async {
    if (_hasLoadedPrefs) return;
    _hasLoadedPrefs = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastMs = prefs.getInt(_prefKeyLastPopupMs);
      if (lastMs != null && lastMs > 0) {
        _lastPopupShownAt = DateTime.fromMillisecondsSinceEpoch(lastMs);
      }
      final seen = prefs.getStringList(_prefKeySeenIds);
      if (seen != null && seen.isNotEmpty) {
        _dismissedIds.addAll(seen);
      }
    } catch (_) {
      // Aman di lingkungan widget test tanpa platform channel
    }
  }

  Future<void> _persistPopupHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_lastPopupShownAt != null) {
        await prefs.setInt(
          _prefKeyLastPopupMs,
          _lastPopupShownAt!.millisecondsSinceEpoch,
        );
      } else {
        await prefs.remove(_prefKeyLastPopupMs);
      }
      await prefs.setStringList(_prefKeySeenIds, _dismissedIds.toList());
    } catch (_) {}
  }

  /// Apakah cooldown 1×24 jam masih berlaku sejak pop-up terakhir ditutup/ditampilkan.
  bool isWithin24HourCooldown({DateTime? now}) {
    final last = _lastPopupShownAt;
    if (last == null) return false;
    final ref = now ?? DateTime.now();
    return ref.difference(last) < popupCooldown;
  }

  List<ApprovedDestinationAnnouncement> get allAnnouncements =>
      List.unmodifiable(_announcements);

  /// Apakah destinasi masih dalam masa tayang sementara "BARU" (<= 14 hari sejak disetujui).
  bool isStillFreshNewListing(
    ApprovedDestinationAnnouncement item, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    return ref.difference(item.approvedAt) <= newListingWindow;
  }

  /// Format usia singkat destinasi baru untuk lencana slider (misal: "Baru saja", "3 jam", "2 hari").
  static String formatApprovedAge(DateTime approvedAt, {DateTime? now}) {
    final diff = (now ?? DateTime.now()).difference(approvedAt);
    if (diff.inMinutes < 60) return 'Baru saja';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    return '${diff.inDays} hari lalu';
  }

  /// Daftar destinasi baru yang lolos filter masa tayang sementara (<= 14 hari)
  /// dan filter Radius GPS 100 km (atau cadangan Provinsi jika GPS nonaktif)
  List<ApprovedDestinationAnnouncement> matchingAnnouncements({
    String? overrideProvinceId,
    double? overrideLat,
    double? overrideLng,
    double maxRadiusKm = defaultRadiusKm,
    bool onlyFreshListings = true,
    DateTime? now,
  }) {
    final userProvinceId =
        overrideProvinceId ?? AuthSession.instance.provinceId;
    final gpsLocked = NetworkGpsMonitorService.instance.isGpsLocked;
    final gps = NetworkGpsMonitorService.instance.currentPosition;
    final lat = overrideLat ?? (gpsLocked ? gps.latitude : null);
    final lng = overrideLng ?? (gpsLocked ? gps.longitude : null);

    return _announcements.where((item) {
      if (onlyFreshListings && !isStillFreshNewListing(item, now: now)) {
        return false;
      }
      return matchesUserRegion(
        item,
        userProvinceId: userProvinceId,
        userLat: lat,
        userLng: lng,
        maxRadiusKm: maxRadiusKm,
      );
    }).toList();
  }

  /// Mengembalikan 1 pengumuman terbaru untuk dipop-up otomatis sesuai aturan **1× per 24 jam**:
  /// - Jika pop-up baru muncul < 24 jam terakhir, TIDAK muncul berulang untuk destinasi lama.
  /// - KECUALI jika ada destinasi baru dengan ID yang benar-benar baru disetujui Admin
  ///   (belum ada di daftar `_dismissedIds` dan baru dipublikasikan setelah pop-up terakhir).
  ApprovedDestinationAnnouncement? get pendingPopupForCurrentUser =>
      resolvePendingPopup();

  ApprovedDestinationAnnouncement? resolvePendingPopup({DateTime? now}) {
    final matched = matchingAnnouncements();
    final inCooldown = isWithin24HourCooldown(now: now);
    final lastShown = _lastPopupShownAt;

    for (final item in matched) {
      if (_dismissedIds.contains(item.id)) continue;
      if (!inCooldown) {
        return item;
      }
      // Dalam masa cooldown 24 jam: hanya izinkan jika item benar-benar baru
      // disetujui SETELAH pop-up terakhir ditampilkan.
      if (lastShown != null && item.approvedAt.isAfter(lastShown)) {
        return item;
      }
    }
    return null;
  }

  /// Mengecek apakah suatu destinasi baru relevan untuk pengguna saat ini:
  /// - Bila GPS tersedia: cocok jika jarak <= `maxRadiusKm` (default 100 km).
  /// - Bila GPS nonaktif: cadangan filter berbasis kesamaan Provinsi (`userProvinceId`).
  bool matchesUserRegion(
    ApprovedDestinationAnnouncement item, {
    required String userProvinceId,
    double? userLat,
    double? userLng,
    double maxRadiusKm = defaultRadiusKm,
  }) {
    if (userLat != null && userLng != null) {
      final distKm = calculateDistanceKm(
        userLat,
        userLng,
        item.latitude,
        item.longitude,
      );
      return distKm <= maxRadiusKm;
    }
    return item.provinceId.trim() == userProvinceId.trim();
  }

  /// Menghitung jarak (km) dari posisi GPS pengguna saat ini ke destinasi baru
  double? distanceFromCurrentUserKm(ApprovedDestinationAnnouncement item) {
    final monitor = NetworkGpsMonitorService.instance;
    if (!monitor.isGpsLocked &&
        AuthSession.instance.provinceId != item.provinceId) {
      return null;
    }
    final gps = monitor.currentPosition;
    return calculateDistanceKm(
      gps.latitude,
      gps.longitude,
      item.latitude,
      item.longitude,
    );
  }

  /// Tandai pengumuman sudah dilihat / ditutup & catat stempel waktu 1×24 jam
  void markAsSeen(String announcementId, {DateTime? shownAt}) {
    _dismissedIds.add(announcementId);
    _lastPopupShownAt = shownAt ?? DateTime.now();
    unawaited(_persistPopupHistory());
    notifyListeners();
  }

  /// Reset status dilihat & cooldown 24 jam (untuk pengujian atau demo presentasi)
  void resetSeenForDemo() {
    _dismissedIds.clear();
    _lastPopupShownAt = null;
    unawaited(_persistPopupHistory());
    notifyListeners();
  }

  /// Menambahkan destinasi yang baru disetujui Admin (dari FCM / approval lokal)
  /// Mengembalikan `true` jika lolos filter wilayah pengguna dan siap dipop-up.
  bool publishApprovedDestination(
    ApprovedDestinationAnnouncement announcement, {
    String? overrideProvinceId,
    double? overrideLat,
    double? overrideLng,
  }) {
    _announcements.removeWhere((a) => a.id == announcement.id);
    _announcements.insert(0, announcement);
    _dismissedIds.remove(announcement.id);
    notifyListeners();
    final monitor = NetworkGpsMonitorService.instance;
    return matchesUserRegion(
      announcement,
      userProvinceId: overrideProvinceId ?? AuthSession.instance.provinceId,
      userLat: overrideLat ??
          (monitor.isGpsLocked ? monitor.currentPosition.latitude : null),
      userLng: overrideLng ??
          (monitor.isGpsLocked ? monitor.currentPosition.longitude : null),
    );
  }

  /// Hook integrasi Firebase Cloud Messaging (FCM) dari Backend.
  /// Saat BE mengirim payload `type == 'new_destination_approved'`, panggil fungsi ini.
  bool receiveFcmPayload(Map<String, dynamic> payload) {
    final type = (payload['notification_type'] ?? payload['type'] ?? '').toString();
    if (type.isNotEmpty &&
        type != 'new_destination_approved' &&
        type != 'destination_approved') {
      return false;
    }
    final item = ApprovedDestinationAnnouncement.fromJson(payload);
    return publishApprovedDestination(item);
  }

  /// Sinkronisasi API-first dari `GET /api/v1/notifications` milik Backend BE-1
  Future<void> syncFromBackendNotifications({bool force = false}) async {
    if (_hasFetchedBackend && !force) return;
    _hasFetchedBackend = true;
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/notifications');
      final headers = <String, String>{
        'Accept': 'application/json',
        if (ApiConfig.authToken != null && ApiConfig.authToken!.isNotEmpty)
          'Authorization': 'Bearer ${ApiConfig.authToken}',
      };
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 4));
      if (response.statusCode != 200) return;

      final decoded = jsonDecode(response.body);
      final data = decoded is Map<String, dynamic> ? decoded['data'] : null;
      final list = data is Map<String, dynamic>
          ? data['notifications']
          : (decoded is Map<String, dynamic> ? decoded['notifications'] : null);
      if (list is! List) return;

      bool changed = false;
      for (final raw in list) {
        if (raw is! Map<String, dynamic>) continue;
        final type = (raw['notification_type'] ?? '').toString();
        if (type == 'new_destination_approved' ||
            type == 'destination_approved') {
          final parsed = ApprovedDestinationAnnouncement.fromJson(raw);
          if (!_announcements.any((a) => a.id == parsed.id)) {
            _announcements.insert(0, parsed);
            changed = true;
          }
        }
      }
      if (changed) notifyListeners();
    } catch (_) {
      // Tetap gunakan data lokal jika server offline / belum mendukung field provinsi
    }
  }

  /// Rumus Haversine menghitung jarak dua titik koordinat (km)
  static double calculateDistanceKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const double earthRadiusKm = 6371.0;
    final double dLat = _degToRad(lat2 - lat1);
    final double dLng = _degToRad(lng2 - lng1);
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);
}
