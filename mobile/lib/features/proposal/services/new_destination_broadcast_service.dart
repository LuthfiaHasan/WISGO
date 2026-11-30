import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
import '../../fair_price/data/models/fair_price_tariff_model.dart';

class NewDestinationBroadcastEvent {
  final String eventId;
  final SavedDestinationModel destination;
  final DateTime approvedAt;
  final bool matchedUserRegion;

  const NewDestinationBroadcastEvent({
    required this.eventId,
    required this.destination,
    required this.approvedAt,
    required this.matchedUserRegion,
  });
}

/// Layanan Terpusat Lokasi Wisata Terbaru & Pop-Up Broadcast Berbasis Provinsi/Radius.
/// Fokus utama: Sumatera Barat. Jika lokasi baru berada di provinsi pengguna (Sumatera Barat),
/// sistem memunculkan Pop-Up di perangkat pengguna & menyimpannya ke Pusat Notifikasi.
/// Jika lokasi berada di luar provinsi/radius (mis. Aceh), notifikasi tidak dikirim ke pengguna Sumbar.
class NewDestinationBroadcastService {
  NewDestinationBroadcastService._();

  static final NewDestinationBroadcastService instance =
      NewDestinationBroadcastService._();

  /// Provinsi aktif tempat pengguna mengakses aplikasi saat ini (Fokus: Sumatera Barat).
  final ValueNotifier<String> activeUserProvince =
      ValueNotifier<String>('Sumatera Barat');

  /// Koordinat pusat pengguna di Sumatera Barat beserta radius cakupan provinsi (km).
  static const double sumbarCenterLat = -0.7399;
  static const double sumbarCenterLng = 100.8000;
  static const double provinceRadiusKm = 260.0;

  /// Event broadcast terbaru untuk memicu Pop-Up & item Pusat Notifikasi.
  final ValueNotifier<NewDestinationBroadcastEvent?> latestBroadcast =
      ValueNotifier<NewDestinationBroadcastEvent?>(null);

  /// Daftar lokasi wisata yang baru disetujui Admin untuk ditampilkan di section "Lokasi Terbaru" Beranda.
  final ValueNotifier<List<SavedDestinationModel>> latestApprovedDestinations =
      ValueNotifier<List<SavedDestinationModel>>(_initialApprovedNewDestinations);

  static final List<SavedDestinationModel> _initialApprovedNewDestinations = [
    SavedDestinationModel(
      id: 'new-sarasah-murai',
      baroIndex: 1,
      region: 'Lima Puluh Kota',
      subRegion: 'Kawasan Lembah Harau, Kab. Lima Puluh Kota',
      natureType: 'Air Terjun',
      categoryTag: 'Lima Puluh Kota • Air Terjun',
      title: 'Sarasah Murai Tersembunyi',
      distance: '132 km dari Padang',
      distanceKm: 132.0,
      duration: '3 jam berkendara + 25 mnt jalan setapak',
      terrainNote:
          'Jalur setapak alami di lembah granit Harau dengan kolam air terjun jernih.',
      imageUrl:
          'https://images.unsplash.com/photo-1432405972618-c60b0225b8f9?auto=format&fit=crop&w=900&q=80',
      perdaRef: 'Perda Kab. Lima Puluh Kota',
      rating: 4.9,
      reviewsCount: 18,
      facilities: const [
        'Area Parkir',
        'Jalur Trekking',
        'Pemandu Lokal',
        'Spot Foto Alami',
      ],
      reviews: const [],
      denahPoints: const [],
      verticalFees: const [
        VerticalFeeItem(label: 'Tiket Masuk', sub: 'Per orang', price: 'Rp 15.000'),
        VerticalFeeItem(label: 'Parkir Motor', sub: 'Per unit', price: 'Rp 3.000'),
      ],
      calcRates: const CalcRates(tiket: 15000, motor: 3000, mobil: 5000),
      tariffs: const [],
      proposerName: 'Rian Pratama',
      province: 'Sumatera Barat',
      isNewDestination: true,
      approvedAtLabel: 'Baru Disetujui',
    ),
    SavedDestinationModel(
      id: 'new-puncak-gagoan',
      baroIndex: 7,
      region: 'Solok',
      subRegion: 'Nagari Paninggahan, Kab. Solok',
      natureType: 'Bukit & Panorama',
      categoryTag: 'Solok • Panorama Danau',
      title: 'Puncak Gagoan Paninggahan',
      distance: '78 km dari Padang',
      distanceKm: 78.0,
      duration: '2 jam berkendara',
      terrainNote:
          'Tebing karang alami dengan pemandangan langsung ke hamparan Danau Singkarak.',
      imageUrl:
          'https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?auto=format&fit=crop&w=900&q=80',
      perdaRef: 'Retribusi Nagari Paninggahan Solok',
      rating: 4.8,
      reviewsCount: 24,
      facilities: const [
        'Area Parkir',
        'Gazebo / Pondok',
        'Warung Kuliner',
        'Spot Foto Alami',
      ],
      reviews: const [],
      denahPoints: const [],
      verticalFees: const [
        VerticalFeeItem(label: 'Tiket Masuk', sub: 'Per orang', price: 'Rp 10.000'),
        VerticalFeeItem(label: 'Parkir Motor', sub: 'Per unit', price: 'Rp 3.000'),
      ],
      calcRates: const CalcRates(tiket: 10000, motor: 3000, mobil: 5000),
      tariffs: const [],
      proposerName: 'Nur Aisyah',
      province: 'Sumatera Barat',
      isNewDestination: true,
      approvedAtLabel: 'Baru Disetujui',
    ),
    SavedDestinationModel(
      id: 'new-sarasah-bunta-pagi',
      baroIndex: 1,
      region: 'Lima Puluh Kota',
      subRegion: 'Lembah Harau Timur, Kab. Lima Puluh Kota',
      natureType: 'Air Terjun',
      categoryTag: 'Lima Puluh Kota • Hidden Gem',
      title: 'Tebing Cahaya Sarasah Harau',
      distance: '130 km dari Padang',
      distanceKm: 130.0,
      duration: '3 jam berkendara',
      terrainNote:
          'Cahaya matahari pagi menembus celah tebing air terjun, cocok untuk fotografi.',
      imageUrl:
          'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=900&q=80',
      perdaRef: 'Perda Kab. Lima Puluh Kota',
      rating: 4.9,
      reviewsCount: 15,
      facilities: const [
        'Area Parkir',
        'Gazebo / Pondok',
        'Toilet Bersih',
        'Spot Foto Alami',
      ],
      reviews: const [],
      denahPoints: const [],
      verticalFees: const [
        VerticalFeeItem(label: 'Tiket Masuk', sub: 'Per orang', price: 'Rp 15.000'),
      ],
      calcRates: const CalcRates(tiket: 15000, motor: 3000, mobil: 5000),
      tariffs: const [],
      proposerName: 'Siti Rahma',
      province: 'Sumatera Barat',
      isNewDestination: true,
      approvedAtLabel: 'Disetujui Admin',
    ),
  ];

  /// Mengecek apakah lokasi baru berada di provinsi/radius pengguna saat ini.
  bool isWithinUserProvinceOrRadius({
    required String destinationProvince,
    double? latitude,
    double? longitude,
  }) {
    final userProv = activeUserProvince.value.trim().toLowerCase();
    final destProv = destinationProvince.trim().toLowerCase();

    if (userProv == destProv) {
      if (userProv == 'sumatera barat' && latitude != null && longitude != null) {
        // Bounding box longgar wilayah Provinsi Sumatera Barat
        final inSumbarBounds =
            latitude >= -3.6 && latitude <= 0.95 && longitude >= 98.4 && longitude <= 102.1;
        return inSumbarBounds;
      }
      return true;
    }
    return false;
  }

  /// Sinkronisasi opsional dengan endpoint backend `GET /api/v1/destinations/new-tours`
  Future<void> syncApprovedFromBackend() async {
    try {
      final res = await ApiClient.get('/destinations/new-tours');
      if (!res.isSuccess || res.data is! Map<String, dynamic>) return;
      final map = res.data as Map<String, dynamic>;
      final rawList = map['new_tours'];
      if (rawList is! List) return;

      final current = List<SavedDestinationModel>.from(
        latestApprovedDestinations.value,
      );
      bool changed = false;

      for (final item in rawList) {
        if (item is! Map<String, dynamic>) continue;
        final status = (item['status'] as String? ?? '').toLowerCase();
        if (status != 'approved') continue;
        final id = 'new-${item['id'] ?? ''}';
        if (current.any((d) => d.id == id)) continue;

        final city = item['city_regency'] as String? ?? 'Sumatera Barat';
        final name = item['name'] as String? ?? 'Destinasi Baru';
        final submitter = item['submitter_name'] as String? ?? 'Wisatawan WISGO';
        final photo = item['photo_url'] as String? ??
            'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=900&q=80';

        current.insert(
          0,
          SavedDestinationModel(
            id: id,
            baroIndex: 0,
            region: city.replaceAll('Kab. ', '').replaceAll('Kota ', ''),
            subRegion: '$city, Sumatera Barat',
            natureType: item['category'] as String? ?? 'Alam & Geopark',
            categoryTag: '$city • Lokasi Baru',
            title: name,
            distance: '45 km dari Pusat Kota',
            distanceKm: 45.0,
            duration: '1 jam berkendara',
            terrainNote:
                item['description'] as String? ?? 'Destinasi baru terverifikasi.',
            imageUrl: photo,
            perdaRef: 'Terverifikasi Admin Dispar Sumbar',
            rating: 4.9,
            reviewsCount: 1,
            facilities: (item['facilities'] as List<dynamic>?)
                    ?.map((e) => e.toString())
                    .toList() ??
                const ['Area Parkir', 'Spot Foto Alami'],
            reviews: const [],
            denahPoints: const [],
            verticalFees: const [
              VerticalFeeItem(label: 'Tiket Masuk', sub: 'Per orang', price: 'Rp 10.000'),
            ],
            calcRates: const CalcRates(
              tiket: 10000,
              motor: 3000,
              mobil: 5000,
            ),
            tariffs: const [],
            proposerName: submitter,
            province: 'Sumatera Barat',
            isNewDestination: true,
            approvedAtLabel: 'Baru Disetujui',
          ),
        );
        changed = true;
      }

      if (changed) {
        latestApprovedDestinations.value = current;
      }
    } catch (_) {
      // Tetap gunakan data lokal jika backend sedang offline
    }
  }

  /// Dipanggil saat usulan lokasi wisata baru disetujui Admin.
  /// Mengembalikan `true` jika cocok dengan provinsi/radius pengguna (memicu Pop-Up & Notifikasi),
  /// atau `false` jika berada di luar provinsi pengguna (mis. Aceh saat pengguna di Sumatera Barat).
  bool approveAndBroadcastNewDestination({
    required String title,
    required String region,
    required String category,
    required String proposerName,
    required String description,
    String province = 'Sumatera Barat',
    double? latitude,
    double? longitude,
    List<String> facilities = const [
      'Area Parkir',
      'Toilet Bersih',
      'Spot Foto Alami',
    ],
    String? imageUrl,
  }) {
    final cleanRegion = region.replaceAll('Kab. ', '').replaceAll('Kota ', '');
    final newDest = SavedDestinationModel(
      id: 'new-${DateTime.now().millisecondsSinceEpoch}',
      baroIndex: 0,
      region: cleanRegion,
      subRegion: '$region, $province',
      natureType: category,
      categoryTag: '$cleanRegion • $category',
      title: title,
      distance: '38 km dari lokasi Anda',
      distanceKm: 38.0,
      duration: '1 jam berkendara',
      terrainNote: description.trim().isNotEmpty
          ? description.trim()
          : 'Destinasi wisata baru yang telah diverifikasi tim WISGO & Dinas Pariwisata.',
      imageUrl: imageUrl ??
          'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=900&q=80',
      perdaRef: 'Terverifikasi Admin Dispar $province',
      rating: 5.0,
      reviewsCount: 1,
      facilities: facilities,
      reviews: const [],
      denahPoints: const [],
      verticalFees: const [
        VerticalFeeItem(label: 'Tiket Masuk Resmi', sub: 'Per orang', price: 'Rp 10.000'),
        VerticalFeeItem(label: 'Parkir Motor', sub: 'Per unit', price: 'Rp 2.000'),
      ],
      calcRates: const CalcRates(
        tiket: 10000,
        motor: 2000,
        mobil: 5000,
      ),
      tariffs: const [],
      proposerName: proposerName,
      province: province,
      isNewDestination: true,
      approvedAtLabel: 'Baru Saja Disetujui',
    );

    final matched = isWithinUserProvinceOrRadius(
      destinationProvince: province,
      latitude: latitude,
      longitude: longitude,
    );

    if (matched) {
      final updated = List<SavedDestinationModel>.from(
        latestApprovedDestinations.value,
      );
      updated.removeWhere(
        (d) => d.title.toLowerCase() == title.trim().toLowerCase(),
      );
      updated.insert(0, newDest);
      latestApprovedDestinations.value = updated;
    }

    latestBroadcast.value = NewDestinationBroadcastEvent(
      eventId: 'bcast-${DateTime.now().millisecondsSinceEpoch}',
      destination: newDest,
      approvedAt: DateTime.now(),
      matchedUserRegion: matched,
    );

    return matched;
  }
}

/// Dialog Pop-Up Real-Time saat Lokasi Wisata Baru di Provinsi Pengguna (Sumatera Barat) Disetujui Admin.
Future<void> showNewDestinationApprovedPopup({
  required BuildContext context,
  required SavedDestinationModel destination,
  required VoidCallback onViewDetail,
  VoidCallback? onShareStory,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          decoration: BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.warmBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Foto Header dengan Badge Provinsi & Hak Cipta Pengusul
              SizedBox(
                height: 175,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    WisgoDestinationImage(
                      source: destination.imageUrl,
                      destinationId: destination.id,
                      destinationTitle: destination.title,
                      fit: BoxFit.cover,
                      fallback: const ColoredBox(color: AppColors.forest),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.45),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.78),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.forest,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.notifications_active_rounded,
                                  size: 13,
                                  color: AppColors.goldSoft,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'LOKASI BARU • ${destination.province.toUpperCase()}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            onTap: () => Navigator.pop(ctx),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 14,
                      right: 14,
                      bottom: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.50),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.camera_alt_rounded,
                                  size: 11,
                                  color: AppColors.goldSoft,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'Foto & Usulan oleh ${destination.resolvedProposerName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            destination.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Isi Informasi Pop-Up
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          size: 15,
                          color: AppColors.forest,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            destination.subRegion,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      destination.terrainNote,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.ink,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.sage.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.my_location_rounded,
                            size: 16,
                            color: AppColors.forest,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Notifikasi wilayah ${destination.province}: destinasi baru ini berada di provinsi Anda dan sudah masuk ke daftar Lokasi Terbaru.',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.forest,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        if (onShareStory != null) ...[
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              onShareStory();
                            },
                            icon: const Icon(Icons.ios_share_rounded, size: 15),
                            label: const Text(
                              'Story Foto',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.forest,
                              side: const BorderSide(color: AppColors.sageBorder),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              onViewDetail();
                            },
                            icon: const Icon(Icons.explore_rounded, size: 16),
                            label: const Text(
                              'Lihat Lokasi Baru',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.forest,
                              foregroundColor: AppColors.cream,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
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
      );
    },
  );
}
