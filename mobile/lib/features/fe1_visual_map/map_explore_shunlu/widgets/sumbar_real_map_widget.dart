import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/config/mapbox_config.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../reports/services/destination_closure_report_service.dart';
import '../../models/destination_model.dart';
import '../../offline_pocket/offline_pocket_screen.dart';
import '../../offline_pocket/services/offline_map_tile_service.dart';
import '../../offline_pocket/widgets/offline_area_map_viewer_screen.dart';

/// Gaya peta real (tanpa perlu API Key berbayar)
enum SumbarMapLayer {
  jalan('Jalan', 'Street', Icons.map_rounded),
  satelit('Satelit', 'Satellite', Icons.satellite_alt_rounded),
  medan('Medan', 'Terrain', Icons.terrain_rounded);

  const SumbarMapLayer(this.labelId, this.labelEn, this.icon);
  final String labelId;
  final String labelEn;
  final IconData icon;

  String get label => AppLocale.isEn ? labelEn : labelId;

  String get tileUrl {
    switch (this) {
      case SumbarMapLayer.jalan:
        // Mapbox Streets v12 (otomatis fallback ke Voyager bersih bila token belum diisi)
        return MapboxConfig.streetsTileUrl;
      case SumbarMapLayer.satelit:
        // Mapbox Satellite Streets v12 (fallback ke Esri World Imagery bila token belum diisi)
        return MapboxConfig.satelliteStreetsTileUrl;
      case SumbarMapLayer.medan:
        // Mapbox Outdoors v12: kontur gunung, lembah, sungai & hillshade Sumbar
        return MapboxConfig.outdoorsTileUrl;
    }
  }

  /// Overlay nama kota & tempat transparan khusus mode Satelit saat fallback tanpa token Mapbox
  String? get labelOverlayUrl {
    if (this == SumbarMapLayer.satelit && !MapboxConfig.hasValidToken) {
      return 'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}';
    }
    return null;
  }
}

/// Gaya visual pin peta (ikon 3D custom + ikon fallback + warna) yang dihasilkan otomatis dari kategori
class SumbarPinStyle {
  const SumbarPinStyle({
    required this.icon,
    required this.color,
    required this.normalizedGroup,
    required this.pinAsset,
  });

  final IconData icon;
  final Color color;
  final String normalizedGroup;
  final String pinAsset;
}

/// Auto-mapper terpusat: Kategori / Category ID / Nama Destinasi -> Ikon 3D & Warna Pin Peta.
/// Digunakan untuk memetakan data destinasi lokal maupun destinasi baru dari Backend/Web Admin
/// secara otomatis tanpa perlu upload ikon manual satu per satu.
SumbarPinStyle resolveSumbarPinStyle({
  required String category,
  String name = '',
  String categoryId = '',
}) {
  final text = '${category.toLowerCase()} ${categoryId.toLowerCase()} ${name.toLowerCase()}';

  // 1. Religi / Masjid / Surau
  if (text.contains('masjid') ||
      text.contains('religi') ||
      text.contains('surau') ||
      text.contains('cat-religi')) {
    return const SumbarPinStyle(
      icon: Icons.mosque_rounded,
      color: AppColors.goldMinang,
      normalizedGroup: 'Religi',
      pinAsset: 'assets/images/ikon-peta/pin_religi.png',
    );
  }

  // 2. Air Terjun / Sarasah / Lubuk
  if (text.contains('air terjun') ||
      text.contains('sarasah') ||
      text.contains('lubuk') ||
      text.contains('waterfall')) {
    return const SumbarPinStyle(
      icon: Icons.water_drop_rounded,
      color: AppColors.info,
      normalizedGroup: 'Air Terjun',
      pinAsset: 'assets/images/ikon-peta/pin_airterjun.png',
    );
  }

  // 3. Pulau / Bahari / Pelayaran / Mandeh
  if (text.contains('pulau') ||
      text.contains('mandeh') ||
      text.contains('bahari') ||
      text.contains('island') ||
      text.contains('sailing')) {
    return const SumbarPinStyle(
      icon: Icons.sailing_rounded,
      color: AppColors.goldMinang,
      normalizedGroup: 'Pantai & Bahari',
      pinAsset: 'assets/images/ikon-peta/pin_pantai.png',
    );
  }

  // 4. Pantai / Taplau / Pesisir
  if (text.contains('pantai') ||
      text.contains('taplau') ||
      text.contains('beach') ||
      text.contains('pesisir')) {
    return const SumbarPinStyle(
      icon: Icons.beach_access_rounded,
      color: AppColors.info,
      normalizedGroup: 'Pantai & Bahari',
      pinAsset: 'assets/images/ikon-peta/pin_pantai.png',
    );
  }

  // 5. Danau / Telaga / Sungai
  if (text.contains('danau') ||
      text.contains('telaga') ||
      text.contains('lake') ||
      text.contains('sungai')) {
    return const SumbarPinStyle(
      icon: Icons.water_rounded,
      color: AppColors.info,
      normalizedGroup: 'Danau & Alam',
      pinAsset: 'assets/images/ikon-peta/pin_airterjun.png',
    );
  }

  // 6. Museum / Galeri
  if (text.contains('museum') || text.contains('galeri')) {
    return const SumbarPinStyle(
      icon: Icons.museum_rounded,
      color: AppColors.warningDark,
      normalizedGroup: 'Sejarah & Budaya',
      pinAsset: 'assets/images/ikon-peta/pin_budaya.png',
    );
  }

  // 7. Ikon Kota / Jam Gadang / Monumen
  if (text.contains('jam gadang') ||
      text.contains('ikon') ||
      text.contains('monumen')) {
    return const SumbarPinStyle(
      icon: Icons.location_city_rounded,
      color: AppColors.terracotta,
      normalizedGroup: 'Ikon & Budaya',
      pinAsset: 'assets/images/ikon-peta/pin_budaya.png',
    );
  }

  // 8. Budaya / Sejarah / Nagari Adat / Istano / Rumah Gadang
  if (text.contains('budaya') ||
      text.contains('sejarah') ||
      text.contains('adat') ||
      text.contains('nagari') ||
      text.contains('istano') ||
      text.contains('pagaruyung') ||
      text.contains('cat-budaya')) {
    return const SumbarPinStyle(
      icon: Icons.account_balance_rounded,
      color: AppColors.warningDark,
      normalizedGroup: 'Sejarah & Budaya',
      pinAsset: 'assets/images/ikon-peta/pin_budaya.png',
    );
  }

  // 9. Kuliner / Rumah Makan / Kafe
  if (text.contains('kuliner') ||
      text.contains('restoran') ||
      text.contains('makan') ||
      text.contains('kopi') ||
      text.contains('cat-kuliner')) {
    return const SumbarPinStyle(
      icon: Icons.restaurant_rounded,
      color: AppColors.terracotta,
      normalizedGroup: 'Kuliner',
      pinAsset: 'assets/images/ikon-peta/pin_kuliner.png',
    );
  }

  // 10. Hutan / Pinus / Taman / Rimba
  if (text.contains('hutan') ||
      text.contains('pinus') ||
      text.contains('taman') ||
      text.contains('rimba')) {
    return const SumbarPinStyle(
      icon: Icons.forest_rounded,
      color: AppColors.brush,
      normalizedGroup: 'Gunung & Alam',
      pinAsset: 'assets/images/ikon-peta/pin_gunung.png',
    );
  }

  // 11. Gunung / Puncak / Lembah / Ngarai / Geopark / Alam / Hidden Gem
  if (text.contains('gunung') ||
      text.contains('puncak') ||
      text.contains('lembah') ||
      text.contains('ngarai') ||
      text.contains('bukit') ||
      text.contains('geopark') ||
      text.contains('alam') ||
      text.contains('hidden') ||
      text.contains('cat-alam') ||
      text.contains('cat-hidden')) {
    return const SumbarPinStyle(
      icon: Icons.terrain_rounded,
      color: AppColors.forest,
      normalizedGroup: 'Gunung & Alam',
      pinAsset: 'assets/images/ikon-peta/pin_gunung.png',
    );
  }

  // Fallback default WISGO
  return const SumbarPinStyle(
    icon: Icons.place_rounded,
    color: AppColors.forest,
    normalizedGroup: 'Wisata Sumbar',
    pinAsset: 'assets/images/ikon-peta/pin_gunung.png',
  );
}

double _haversineKm(LatLng a, LatLng b) {
  const double earthRadiusKm = 6371.0;
  final dLat = (b.latitude - a.latitude) * math.pi / 180.0;
  final dLon = (b.longitude - a.longitude) * math.pi / 180.0;
  final lat1 = a.latitude * math.pi / 180.0;
  final lat2 = b.latitude * math.pi / 180.0;
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) *
          math.cos(lat2) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  return 2 * earthRadiusKm * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
}

String _estimateDurationLabelFromKm(double km) {
  // Estimasi rata-rata jalur jalan Sumatera Barat (~42 km/jam)
  final minutes = (km / 42.0 * 60.0).round().clamp(5, 600);
  if (minutes < 60) return '$minutes mnt';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h jam' : '$h jam $m mnt';
}

class SumbarMapDestination {
  const SumbarMapDestination({
    required this.id,
    required this.name,
    required this.region,
    required this.category,
    required this.distanceLabel,
    required this.durationLabel,
    required this.position,
    required this.routeFromPadang,
    required this.color,
    required this.icon,
    this.pinAsset,
  });

  final String id;
  final String name;
  final String region;
  final String category;
  final String distanceLabel;
  final String durationLabel;
  final LatLng position;
  final List<LatLng> routeFromPadang;
  final Color color;
  final IconData icon;
  final String? pinAsset;

  /// Mengembalikan aset pin 3D otomatis (baik untuk data lokal maupun API/Admin)
  String get resolvedPinAsset =>
      pinAsset ?? resolveSumbarPinStyle(category: category, name: name).pinAsset;

  /// Membuat pin peta otomatis dari `DestinationModel` (hasil fetch API / Web Admin)
  factory SumbarMapDestination.fromDestinationModel(DestinationModel model) {
    final pos = LatLng(model.latitude, model.longitude);
    final pin = resolveSumbarPinStyle(
      category: model.category,
      name: model.name,
      categoryId: model.categoryId,
    );
    final computedKm = _haversineKm(kPadangUserPosition, pos);
    final distText = (model.distanceKm.trim().isNotEmpty &&
            model.distanceKm.trim() != '0 km')
        ? model.distanceKm.trim()
        : '${computedKm.toStringAsFixed(computedKm < 10 ? 1 : 0)} km';
    final durText = (model.travelTime.trim().isNotEmpty &&
            model.travelTime.trim() != '0 mnt')
        ? model.travelTime.trim()
        : _estimateDurationLabelFromKm(computedKm);

    return SumbarMapDestination(
      id: model.id,
      name: model.name,
      region: model.cityRegency.trim().isEmpty
          ? 'Sumatera Barat'
          : model.cityRegency.trim(),
      category: model.category.trim().isEmpty
          ? pin.normalizedGroup
          : model.category.trim(),
      distanceLabel: distText,
      durationLabel: durText,
      position: pos,
      routeFromPadang: [kPadangUserPosition, pos],
      color: pin.color,
      icon: pin.icon,
      pinAsset: pin.pinAsset,
    );
  }

  /// Membuat pin peta otomatis langsung dari payload JSON Backend/Admin
  /// (mengembalikan `null` bila koordinat GPS kosong/tidak valid)
  static SumbarMapDestination? fromApiJson(Map<String, dynamic> json) {
    final lat = (json['latitude'] as num?)?.toDouble();
    final lng = (json['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null || (lat == 0.0 && lng == 0.0)) {
      return null;
    }
    return SumbarMapDestination.fromDestinationModel(
      DestinationModel.fromJson(json),
    );
  }
}

/// Lokasi GPS pengguna saat ini (Pusat Kota Padang)
const LatLng kPadangUserPosition = LatLng(-0.9471, 100.3543);

/// Koordinat GPS asli 10 destinasi wisata unggulan Sumatera Barat + rute arteri realistis
const List<SumbarMapDestination> kSumbarMapDestinations = [
  SumbarMapDestination(
    id: 'gunung-padang',
    name: 'Taman Siti Nurbaya & Gunung Padang',
    region: 'Padang Selatan',
    category: 'Gunung & Puncak',
    distanceLabel: '4.5 km',
    durationLabel: '12 mnt',
    position: LatLng(-0.9628, 100.3547),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.9548, 100.3562),
      LatLng(-0.9602, 100.3578),
      LatLng(-0.9628, 100.3547),
    ],
    color: AppColors.forest,
    icon: Icons.landscape_rounded,
  ),
  SumbarMapDestination(
    id: 'lubuk-hitam-padang',
    name: 'Air Terjun Lubuk Hitam 3 Tingkat',
    region: 'Bungus, Padang',
    category: 'Air Terjun',
    distanceLabel: '18 km',
    durationLabel: '35 mnt',
    position: LatLng(-1.0086, 100.4284),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.9675, 100.3820),
      LatLng(-0.9890, 100.4025),
      LatLng(-1.0086, 100.4284),
    ],
    color: AppColors.info,
    icon: Icons.water_drop_rounded,
  ),
  SumbarMapDestination(
    id: 'kawasan-mandeh',
    name: 'Kawasan Wisata Bahari Mandeh',
    region: 'Pesisir Selatan',
    category: 'Pantai & Bahari',
    distanceLabel: '56 km',
    durationLabel: '1 jam 15 mnt',
    position: LatLng(-1.2016, 100.4158),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.9890, 100.4025),
      LatLng(-1.0640, 100.4190),
      LatLng(-1.1320, 100.4420),
      LatLng(-1.2016, 100.4158),
    ],
    color: AppColors.goldMinang,
    icon: Icons.sailing_rounded,
  ),
  SumbarMapDestination(
    id: 'nyarai-terpencil',
    name: 'Air Terjun Nyarai Gamaran',
    region: 'Padang Pariaman',
    category: 'Hutan & Air Terjun',
    distanceLabel: '42 km',
    durationLabel: '1 jam 10 mnt',
    position: LatLng(-0.6736, 100.3208),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.8310, 100.3390),
      LatLng(-0.6870, 100.2890),
      LatLng(-0.6736, 100.3208),
    ],
    color: AppColors.brush,
    icon: Icons.forest_rounded,
  ),
  SumbarMapDestination(
    id: 'pariangan-terpencil',
    name: 'Nagari Tuo Pariangan',
    region: 'Tanah Datar',
    category: 'Nagari Adat',
    distanceLabel: '82 km',
    durationLabel: '2 jam',
    position: LatLng(-0.4539, 100.4932),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.6870, 100.2890),
      LatLng(-0.4640, 100.3988),
      LatLng(-0.4539, 100.4932),
    ],
    color: AppColors.warningDark,
    icon: Icons.temple_buddhist_rounded,
  ),
  SumbarMapDestination(
    id: 'istano-basa-pagaruyung',
    name: 'Istano Basa Pagaruyung',
    region: 'Batusangkar, Tanah Datar',
    category: 'Sejarah & Budaya',
    distanceLabel: '98 km',
    durationLabel: '2 jam 25 mnt',
    position: LatLng(-0.4713, 100.6214),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.6870, 100.2890),
      LatLng(-0.4640, 100.3988),
      LatLng(-0.4539, 100.4932),
      LatLng(-0.4713, 100.6214),
    ],
    color: AppColors.warningDark,
    icon: Icons.account_balance_rounded,
  ),
  SumbarMapDestination(
    id: 'jam-gadang-ngarai',
    name: 'Jam Gadang & Ngarai Sianok',
    region: 'Bukittinggi',
    category: 'Ikon & Panorama',
    distanceLabel: '93 km',
    durationLabel: '2 jam 15 mnt',
    position: LatLng(-0.3051, 100.3692),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.6870, 100.2890),
      LatLng(-0.4640, 100.3988),
      LatLng(-0.3800, 100.3850),
      LatLng(-0.3051, 100.3692),
    ],
    color: AppColors.danger,
    icon: Icons.location_city_rounded,
  ),
  SumbarMapDestination(
    id: 'danau-maninjau',
    name: 'Danau Maninjau & Kelok 44',
    region: 'Kabupaten Agam',
    category: 'Danau & Panorama',
    distanceLabel: '112 km',
    durationLabel: '2 jam 50 mnt',
    position: LatLng(-0.3125, 100.1869),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.6870, 100.2890),
      LatLng(-0.4640, 100.3988),
      LatLng(-0.3051, 100.3692),
      LatLng(-0.2780, 100.2610),
      LatLng(-0.3125, 100.1869),
    ],
    color: AppColors.info,
    icon: Icons.water_rounded,
  ),
  SumbarMapDestination(
    id: 'kapalo-banda-taram',
    name: 'Kapalo Banda Taram',
    region: 'Lima Puluh Kota',
    category: 'Hutan Pinus & Air',
    distanceLabel: '132 km',
    durationLabel: '3 jam 15 mnt',
    position: LatLng(-0.2007, 100.7131),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.6870, 100.2890),
      LatLng(-0.4640, 100.3988),
      LatLng(-0.3051, 100.3692),
      LatLng(-0.2230, 100.6320),
      LatLng(-0.2007, 100.7131),
    ],
    color: AppColors.success,
    icon: Icons.park_rounded,
  ),
  SumbarMapDestination(
    id: 'lembah-harau',
    name: 'Lembah Harau & Sarasah Bunta',
    region: 'Lima Puluh Kota',
    category: 'Lembah & Air Terjun',
    distanceLabel: '138 km',
    durationLabel: '3 jam 25 mnt',
    position: LatLng(-0.1023, 100.6728),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.6870, 100.2890),
      LatLng(-0.4640, 100.3988),
      LatLng(-0.3051, 100.3692),
      LatLng(-0.2230, 100.6320),
      LatLng(-0.1023, 100.6728),
    ],
    color: AppColors.forest,
    icon: Icons.terrain_rounded,
  ),
  SumbarMapDestination(
    id: 'masjid-raya-sumbar',
    name: 'Masjid Raya Syekh Ahmad Khatib',
    region: 'Padang Utara, Kota Padang',
    category: 'Sejarah & Budaya',
    distanceLabel: '3.2 km',
    durationLabel: '10 mnt',
    position: LatLng(-0.9242, 100.3624),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.9242, 100.3624),
    ],
    color: AppColors.goldMinang,
    icon: Icons.mosque_rounded,
  ),
  SumbarMapDestination(
    id: 'pantai-air-manis',
    name: 'Pantai Air Manis & Malin Kundang',
    region: 'Padang Selatan, Kota Padang',
    category: 'Pantai & Budaya',
    distanceLabel: '10 km',
    durationLabel: '22 mnt',
    position: LatLng(-0.9906, 100.3596),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.9906, 100.3596),
    ],
    color: AppColors.info,
    icon: Icons.beach_access_rounded,
  ),
  SumbarMapDestination(
    id: 'taplau-pantai-padang',
    name: 'Taplau Pantai Padang',
    region: 'Padang Barat, Kota Padang',
    category: 'Pantai & Bahari',
    distanceLabel: '2.5 km',
    durationLabel: '8 mnt',
    position: LatLng(-0.9378, 100.3504),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.9378, 100.3504),
    ],
    color: AppColors.info,
    icon: Icons.waves_rounded,
  ),
  SumbarMapDestination(
    id: 'kota-tua-padang',
    name: 'Kota Tua & Jembatan Siti Nurbaya',
    region: 'Padang Selatan, Kota Padang',
    category: 'Sejarah & Budaya',
    distanceLabel: '3.5 km',
    durationLabel: '11 mnt',
    position: LatLng(-0.9636, 100.3609),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.9636, 100.3609),
    ],
    color: AppColors.warningDark,
    icon: Icons.account_balance_rounded,
  ),
  SumbarMapDestination(
    id: 'pulau-pasumpahan',
    name: 'Pulau Pasumpahan',
    region: 'Bungus, Kota Padang',
    category: 'Pantai & Bahari',
    distanceLabel: '24 km',
    durationLabel: '55 mnt',
    position: LatLng(-1.1194, 100.3672),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-1.1194, 100.3672),
    ],
    color: AppColors.goldMinang,
    icon: Icons.sailing_rounded,
  ),
  SumbarMapDestination(
    id: 'museum-adityawarman',
    name: 'Museum Adityawarman',
    region: 'Padang Barat, Kota Padang',
    category: 'Sejarah & Budaya',
    distanceLabel: '1.8 km',
    durationLabel: '6 mnt',
    position: LatLng(-0.9539, 100.3556),
    routeFromPadang: [
      LatLng(-0.9471, 100.3543),
      LatLng(-0.9539, 100.3556),
    ],
    color: AppColors.warningDark,
    icon: Icons.museum_rounded,
  ),
];

/// Kategori filter cepat + legenda ikon pin 3D untuk Tab Peta Wisata Sumbar
enum SumbarMapCategory {
  semua('Semua', 'All', Icons.explore_rounded, 'assets/images/ikon-kategori/cat_peta.png'),
  pantai('Pantai', 'Beach', Icons.sailing_rounded, 'assets/images/ikon-peta/pin_pantai.png'),
  gunung('Gunung', 'Mountain', Icons.terrain_rounded, 'assets/images/ikon-peta/pin_gunung.png'),
  airTerjun('Air Terjun', 'Waterfall', Icons.water_drop_rounded, 'assets/images/ikon-peta/pin_airterjun.png'),
  budaya('Budaya', 'Culture', Icons.account_balance_rounded, 'assets/images/ikon-peta/pin_budaya.png'),
  religi('Religi', 'Religious', Icons.mosque_rounded, 'assets/images/ikon-peta/pin_religi.png');

  const SumbarMapCategory(this.labelId, this.labelEn, this.icon, this.pinAsset);
  final String labelId;
  final String labelEn;
  final IconData icon;
  final String pinAsset;

  String get label => AppLocale.isEn ? labelEn : labelId;

  bool matches(SumbarMapDestination dest) {
    if (this == SumbarMapCategory.semua) return true;
    final cat = dest.category.toLowerCase();
    final name = dest.name.toLowerCase();
    final combined = '$cat $name';
    switch (this) {
      case SumbarMapCategory.semua:
        return true;
      case SumbarMapCategory.pantai:
        return combined.contains('pantai') ||
            combined.contains('bahari') ||
            combined.contains('pulau') ||
            combined.contains('mandeh');
      case SumbarMapCategory.gunung:
        return combined.contains('gunung') ||
            combined.contains('puncak') ||
            combined.contains('hutan') ||
            combined.contains('lembah') ||
            combined.contains('alam') ||
            combined.contains('geopark') ||
            combined.contains('hidden');
      case SumbarMapCategory.airTerjun:
        return combined.contains('air terjun') ||
            combined.contains('sarasah') ||
            combined.contains('lubuk') ||
            combined.contains('danau');
      case SumbarMapCategory.budaya:
        if (combined.contains('masjid') || combined.contains('religi')) {
          return false;
        }
        return combined.contains('budaya') ||
            combined.contains('adat') ||
            combined.contains('sejarah') ||
            combined.contains('ikon') ||
            combined.contains('museum');
      case SumbarMapCategory.religi:
        return combined.contains('masjid') ||
            combined.contains('religi') ||
            combined.contains('surau');
    }
  }
}

/// Registry dinamis pin peta WISGO (menggabungkan 16 destinasi lokal unggulan
/// dengan destinasi baru yang disinkronkan dari Backend API / Web Admin secara
/// otomatis tanpa duplikasi).
class SumbarMapRegistry extends ChangeNotifier {
  SumbarMapRegistry._();
  static final SumbarMapRegistry instance = SumbarMapRegistry._();

  final List<SumbarMapDestination> _dynamicDestinations = [];

  List<SumbarMapDestination> get allDestinations =>
      List.unmodifiable([...kSumbarMapDestinations, ..._dynamicDestinations]);

  /// Sinkronisasi daftar destinasi dari respons JSON Backend/Web Admin.
  /// Setiap destinasi baru otomatis mendapat ikon & warna pin sesuai kategorinya.
  int syncFromApiJsonList(List<dynamic> items) {
    int added = 0;
    for (final raw in items) {
      if (raw is! Map<String, dynamic>) continue;
      final mapped = SumbarMapDestination.fromApiJson(raw);
      if (mapped == null) continue;
      if (_upsertIfUnique(mapped)) added++;
    }
    if (added > 0) notifyListeners();
    return added;
  }

  /// Sinkronisasi daftar `DestinationModel` ke peta secara otomatis.
  int syncFromDestinationModels(Iterable<DestinationModel> models) {
    int added = 0;
    for (final model in models) {
      if (model.latitude == 0.0 && model.longitude == 0.0) continue;
      final mapped = SumbarMapDestination.fromDestinationModel(model);
      if (_upsertIfUnique(mapped)) added++;
    }
    if (added > 0) notifyListeners();
    return added;
  }

  void clearDynamicDestinations() {
    if (_dynamicDestinations.isEmpty) return;
    _dynamicDestinations.clear();
    notifyListeners();
  }

  bool _upsertIfUnique(SumbarMapDestination candidate) {
    final normName = candidate.name.trim().toLowerCase();
    final existingAll = [...kSumbarMapDestinations, ..._dynamicDestinations];
    final isDuplicate = existingAll.any((d) {
      if (d.id.isNotEmpty && d.id == candidate.id) return true;
      if (d.name.trim().toLowerCase() == normName) return true;
      // Cek kedekatan GPS (< 100 meter) agar pin tidak menumpuk di titik sama
      return _haversineKm(d.position, candidate.position) < 0.1;
    });
    if (isDuplicate) return false;
    _dynamicDestinations.add(candidate);
    return true;
  }
}

/// Mengembalikan daftar destinasi peta (lokal + API/Admin) yang sesuai filter kategori aktif
List<SumbarMapDestination> filterSumbarMapDestinations(
  SumbarMapCategory category, {
  List<SumbarMapDestination>? source,
}) {
  final list = source ?? SumbarMapRegistry.instance.allDestinations;
  return list.where(category.matches).toList();
}

/// Helper terpusat untuk membuka rute destinasi di Google Maps secara ringan & stabil
/// (Android/iOS/Web). Menggunakan Universal Google Maps Directions URL agar langsung
/// membuka aplikasi Google Maps pada layar pratinjau rute (tidak freeze/lag menunggu
/// GPS lock seperti mode `google.navigation:` di emulator), dengan fallback `geo:`.
bool _isLaunchingExternalMaps = false;

Future<bool> launchWisgoGoogleMapsRoute({
  required double lat,
  required double lng,
  String? destinationName,
}) async {
  if (_isLaunchingExternalMaps) return false;
  _isLaunchingExternalMaps = true;
  try {
    final directionsUri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '$lat,$lng',
      'travelmode': 'driving',
    });
    if (await launchUrl(directionsUri, mode: LaunchMode.externalApplication)) {
      return true;
    }

    final encodedLabel = Uri.encodeComponent(destinationName ?? '$lat,$lng');
    final geoUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng($encodedLabel)');
    if (await launchUrl(geoUri, mode: LaunchMode.externalApplication)) {
      return true;
    }

    return await launchUrl(directionsUri, mode: LaunchMode.platformDefault);
  } catch (_) {
    return false;
  } finally {
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      _isLaunchingExternalMaps = false;
    });
  }
}

/// Helper terpusat untuk membuka pencarian lokasi sekitar di Google Maps (RM Padang, SPBU, Masjid, ATM)
Future<bool> launchWisgoGoogleMapsSearch(String query) async {
  if (_isLaunchingExternalMaps) return false;
  _isLaunchingExternalMaps = true;
  try {
    final searchUri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': query,
    });
    if (await launchUrl(searchUri, mode: LaunchMode.externalApplication)) {
      return true;
    }
    final geoSearchUri = Uri.parse('geo:0,0?q=${Uri.encodeComponent(query)}');
    if (await launchUrl(geoSearchUri, mode: LaunchMode.externalApplication)) {
      return true;
    }
    return await launchUrl(searchUri, mode: LaunchMode.platformDefault);
  } catch (_) {
    return false;
  } finally {
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      _isLaunchingExternalMaps = false;
    });
  }
}

/// Peta Interaktif Real Sumatera Barat menggunakan flutter_map + Esri Street / Satellite / Topo
class SumbarRealMapWidget extends StatefulWidget {
  const SumbarRealMapWidget({
    super.key,
    this.height = 310,
    this.destinations,
    this.selectedDestinationId,
    this.onDestinationSelected,
    this.onOpenDestinationDetail,
    this.onOpenFullShunlu,
    this.compactNavigationTitle,
    this.onLaunchGoogleMapsRoute,
    this.onOpenGoogleMapsHub,
    this.onInteractionChanged,
  });

  final double height;
  final List<SumbarMapDestination>? destinations;
  final String? selectedDestinationId;
  final ValueChanged<SumbarMapDestination>? onDestinationSelected;
  final ValueChanged<SumbarMapDestination>? onOpenDestinationDetail;
  final VoidCallback? onOpenFullShunlu;
  final String? compactNavigationTitle;
  final ValueChanged<SumbarMapDestination>? onLaunchGoogleMapsRoute;
  final VoidCallback? onOpenGoogleMapsHub;
  final ValueChanged<bool>? onInteractionChanged;

  @override
  State<SumbarRealMapWidget> createState() => _SumbarRealMapWidgetState();
}

class _SumbarRealMapWidgetState extends State<SumbarRealMapWidget> {
  final MapController _mapController = MapController();
  SumbarMapLayer _activeLayer = SumbarMapLayer.jalan;
  String? _selectedId;
  double _currentZoom = 8.4;
  int _activePointers = 0;

  void _handlePointerDelta(int delta) {
    final prevActive = _activePointers > 0;
    _activePointers = (_activePointers + delta).clamp(0, 10);
    final nextActive = _activePointers > 0;
    if (prevActive != nextActive) {
      widget.onInteractionChanged?.call(nextActive);
    }
  }

  static const LatLng _sumbarCenter = LatLng(-0.62, 100.43);

  Future<void> _launchGmapsRoute(SumbarMapDestination dest) async {
    if (widget.onLaunchGoogleMapsRoute != null) {
      widget.onLaunchGoogleMapsRoute!(dest);
      return;
    }
    await launchWisgoGoogleMapsRoute(
      lat: dest.position.latitude,
      lng: dest.position.longitude,
      destinationName: dest.name,
    );
  }

  List<SumbarMapDestination> get _visibleDestinations =>
      widget.destinations ?? SumbarMapRegistry.instance.allDestinations;

  void _onRegistryUpdated() {
    if (mounted && widget.destinations == null) {
      setState(() {});
    }
  }

  final WisgoOfflineFirstTileProvider _offlineTileProvider =
      WisgoOfflineFirstTileProvider(cacheFetchedTiles: true);

  void _onNetworkOrTilesChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _selectedId = widget.selectedDestinationId;
    SumbarMapRegistry.instance.addListener(_onRegistryUpdated);
    NetworkGpsMonitorService.instance.addListener(_onNetworkOrTilesChanged);
    OfflineMapTileService.instance.addListener(_onNetworkOrTilesChanged);
    NetworkGpsMonitorService.instance.ensureStarted();
    OfflineMapTileService.instance.refreshStats();
  }

  @override
  void dispose() {
    SumbarMapRegistry.instance.removeListener(_onRegistryUpdated);
    NetworkGpsMonitorService.instance.removeListener(_onNetworkOrTilesChanged);
    OfflineMapTileService.instance.removeListener(_onNetworkOrTilesChanged);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SumbarRealMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedDestinationId != oldWidget.selectedDestinationId) {
      setState(() {
        _selectedId = widget.selectedDestinationId;
      });
      final target = _findById(widget.selectedDestinationId);
      if (target != null) {
        _focusDestination(target);
      }
    }
    if (_selectedId != null &&
        !_visibleDestinations.any((d) => d.id == _selectedId)) {
      setState(() {
        _selectedId = null;
      });
    }
  }

  SumbarMapDestination? _findById(String? id) {
    if (id == null) return null;
    for (final d in _visibleDestinations) {
      if (d.id == id) return d;
    }
    return null;
  }

  String _shortPinLabel(String name) {
    if (name.contains('&')) {
      return name.split('&').first.trim();
    }
    final words = name.trim().split(RegExp(r'\s+'));
    if (words.length <= 3) return name;
    return words.take(3).join(' ');
  }

  void _focusDestination(SumbarMapDestination dest) {
    _currentZoom = 11.5;
    try {
      _mapController.move(dest.position, _currentZoom);
    } catch (_) {}
  }

  void _resetOverview() {
    setState(() {
      _selectedId = null;
    });
    _currentZoom = 8.4;
    try {
      _mapController.move(_sumbarCenter, _currentZoom);
    } catch (_) {}
  }

  void _zoomBy(double delta) {
    _currentZoom = (_currentZoom + delta).clamp(6.5, 17.5);
    try {
      _mapController.move(_mapController.camera.center, _currentZoom);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final selectedDest = _findById(_selectedId);

    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: AppColors.sage,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.warmBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22.8),
        child: ValueListenableBuilder<Map<String, DestinationClosureStatus>>(
          valueListenable:
              DestinationClosureReportService.instance.closedDestinations,
          builder: (context, closedMap, _) {
            final selectedClosure =
                selectedDest != null ? closedMap[selectedDest.id] : null;
            return Stack(
          children: [
            // 1. REAL INTERACTIVE FLUTTER MAP (Support pinch-to-zoom 2 jari, drag, double-tap, scroll wheel)
            Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => _handlePointerDelta(1),
              onPointerUp: (_) => _handlePointerDelta(-1),
              onPointerCancel: (_) => _handlePointerDelta(-1),
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: selectedDest?.position ?? _sumbarCenter,
                  initialZoom: selectedDest != null ? 11.5 : 8.4,
                  minZoom: 6.5,
                  maxZoom: 18.0,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.drag |
                        InteractiveFlag.pinchZoom |
                        InteractiveFlag.pinchMove |
                        InteractiveFlag.doubleTapZoom |
                        InteractiveFlag.scrollWheelZoom,
                  ),
                  onPositionChanged: (pos, _) {
                    _currentZoom = pos.zoom;
                  },
                ),
              children: [
                TileLayer(
                  urlTemplate: NetworkGpsMonitorService.instance.isOffline
                      ? OfflineMapTileService.activeTileUrlTemplate
                      : _activeLayer.tileUrl,
                  tileProvider: _offlineTileProvider,
                  userAgentPackageName: 'com.wisgo.rancakin',
                  maxZoom: 18,
                ),
                if (OfflineMapTileService.instance.downloadedAreas.isNotEmpty)
                  CircleLayer(
                    circles: OfflineMapTileService.instance.downloadedAreas
                        .map(
                          (area) => CircleMarker(
                            point: area.center,
                            radius: area.radiusKm * 1000,
                            useRadiusInMeter: true,
                            color: AppColors.forest.withValues(alpha: 0.08),
                            borderColor:
                                AppColors.forest.withValues(alpha: 0.55),
                            borderStrokeWidth: 1.6,
                          ),
                        )
                        .toList(),
                  ),
                if (_activeLayer.labelOverlayUrl != null &&
                    !NetworkGpsMonitorService.instance.isOffline)
                  TileLayer(
                    urlTemplate: _activeLayer.labelOverlayUrl!,
                    userAgentPackageName: 'com.wisgo.rancakin',
                    maxZoom: 18,
                  ),

                // Markers: Lokasi Pengguna (GPS Satelit Live) + Destinasi Sumbar
                MarkerLayer(
                  markers: [
                    // Lokasi Pengguna (Blue GPS Dot — tetap aktif via satelit saat offline)
                    Marker(
                      point: NetworkGpsMonitorService.instance.currentPosition,
                      width: 36,
                      height: 36,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.pinNavigasiBiru.withValues(alpha: 0.22),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: AppColors.pinNavigasiBiru,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2.5),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.pinNavigasiBiru.withValues(alpha: 0.5),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Marker Destinasi Asli Sumbar (Pin 3D Clay Auto-Mapping, ujung pin tepat di titik GPS)
                    ..._visibleDestinations.map((dest) {
                      final isSelected = dest.id == _selectedId;
                      final isPinClosed = closedMap.containsKey(dest.id);
                      final pinSize = isSelected ? 46.0 : 34.0;
                      return Marker(
                        point: dest.position,
                        width: isSelected ? 170 : 42,
                        height: isSelected ? 78 : 42,
                        alignment: Alignment.bottomCenter,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(24),
                            onTap: () {
                              setState(() {
                                _selectedId = dest.id;
                              });
                              _focusDestination(dest);
                              widget.onDestinationSelected?.call(dest);
                            },
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (isSelected) ...[
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 3),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isPinClosed
                                          ? const Color(0xFFDC2626)
                                          : Colors.white.withValues(alpha: 0.96),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: isPinClosed
                                            ? Colors.white
                                            : AppColors.forest.withValues(alpha: 0.25),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.ink.withValues(alpha: 0.16),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      isPinClosed
                                          ? 'DITUTUP • ${_shortPinLabel(dest.name)}'
                                          : _shortPinLabel(dest.name),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: isPinClosed ? Colors.white : AppColors.ink,
                                      ),
                                    ),
                                  ),
                                ],
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  curve: Curves.easeOutBack,
                                  width: pinSize,
                                  height: pinSize,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.ink.withValues(
                                          alpha: isSelected ? 0.28 : 0.16,
                                        ),
                                        blurRadius: isSelected ? 10 : 5,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Image.asset(
                                    dest.resolvedPinAsset,
                                    width: pinSize,
                                    height: pinSize,
                                    fit: BoxFit.contain,
                                    filterQuality: FilterQuality.medium,
                                    errorBuilder: (_, __, ___) => Container(
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? AppColors.terracotta
                                            : dest.color,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2,
                                        ),
                                      ),
                                      child: Icon(
                                        dest.icon,
                                        color: Colors.white,
                                        size: isSelected ? 19 : 14,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),
            ),

            // 1B. TOP LEFT: Status Peta Offline / Pintasan Unduh OSM + GPS Satelit
            Positioned(
              top: 12,
              left: 12,
              child: GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const OfflinePocketScreen(),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: NetworkGpsMonitorService.instance.isOffline
                        ? AppColors.terracotta.withValues(alpha: 0.94)
                        : Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: NetworkGpsMonitorService.instance.isOffline
                          ? Colors.white.withValues(alpha: 0.35)
                          : AppColors.warmBorder,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.ink.withValues(alpha: 0.10),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        NetworkGpsMonitorService.instance.isOffline
                            ? Icons.gps_fixed_rounded
                            : Icons.download_for_offline_outlined,
                        size: 14,
                        color: NetworkGpsMonitorService.instance.isOffline
                            ? Colors.white
                            : AppColors.forest,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        NetworkGpsMonitorService.instance.isOffline
                            ? AppLocale.tr(
                                'Offline • GPS Aktif',
                                'Offline • GPS On',
                              )
                            : OfflineMapTileService
                                    .instance.downloadedAreas.isNotEmpty
                                ? 'Offline (${OfflineMapTileService.instance.downloadedAreas.length} Lokasi)'
                                : OfflineMapTileService.instance.hasOfflineTiles
                                    ? 'Mapbox (${OfflineMapTileService.instance.cachedTileCount})'
                                    : AppLocale.tr('Peta Offline', 'Offline Map'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: NetworkGpsMonitorService.instance.isOffline
                              ? Colors.white
                              : AppColors.forest,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 1C. CHIP PINTASAN LOKASI OFFLINE TERSIMPAN (1 Tap Langsung Fokus / Buka Peta Offline)
            if (OfflineMapTileService.instance.downloadedAreas.isNotEmpty)
              Positioned(
                top: 48,
                left: 12,
                right: 12,
                child: SizedBox(
                  height: 30,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount:
                        OfflineMapTileService.instance.downloadedAreas.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (ctx, i) {
                      final area =
                          OfflineMapTileService.instance.downloadedAreas[i];
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            try {
                              _mapController.move(
                                area.center,
                                area.radiusKm <= 15 ? 11.5 : 10.2,
                              );
                            } catch (_) {}
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    OfflineAreaMapViewerScreen(area: area),
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.forest.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.3),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.16),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.offline_pin_rounded,
                                  size: 13,
                                  color: AppColors.goldSoft,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${_shortPinLabel(area.name)} (${area.radiusKm.toStringAsFixed(0)} km)',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

            // 2. TOP RIGHT: Minimalist Map Layer Switcher (Jalan / Satelit / Medan)
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.ink.withValues(alpha: 0.10),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: SumbarMapLayer.values.map((layer) {
                    final active = _activeLayer == layer;
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => setState(() => _activeLayer = layer),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: active ? AppColors.forest : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            layer.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                              color: active ? Colors.white : AppColors.muted,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),

            // 3. RIGHT SIDE: Compact Zoom Pill & Recenter
            Positioned(
              right: 12,
              bottom: selectedDest != null ? 78 : 62,
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.ink.withValues(alpha: 0.10),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () => _zoomBy(1.2),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                          child: const SizedBox(
                            width: 34,
                            height: 32,
                            child: Icon(Icons.add_rounded, size: 17, color: AppColors.ink),
                          ),
                        ),
                        Container(width: 20, height: 1, color: AppColors.warmBorder),
                        InkWell(
                          onTap: () => _zoomBy(-1.2),
                          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
                          child: const SizedBox(
                            width: 34,
                            height: 32,
                            child: Icon(Icons.remove_rounded, size: 17, color: AppColors.ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  _MapControlBtn(
                    icon: Icons.my_location_rounded,
                    tooltip: AppLocale.tr('Lihat Semua Sumbar', 'Reset Overview'),
                    onTap: _resetOverview,
                  ),
                ],
              ),
            ),

            // 4. BOTTOM FLOATING CARD (Clean & Minimalist)
            Positioned(
              bottom: 12,
              left: 12,
              right: 12,
              child: selectedDest != null
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.ink.withValues(alpha: 0.12),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: selectedDest.color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              selectedDest.icon,
                              color: selectedDest.color,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  selectedDest.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  selectedClosure != null
                                      ? 'DITUTUP • ${selectedClosure.reason}'
                                      : '${selectedDest.distanceLabel} • ${selectedDest.durationLabel}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: selectedClosure != null
                                        ? const Color(0xFFDC2626)
                                        : AppColors.muted,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (widget.onOpenDestinationDetail != null) ...[
                            Material(
                              color: AppColors.sage,
                              borderRadius: BorderRadius.circular(10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => widget.onOpenDestinationDetail!(selectedDest),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    AppLocale.tr('Detail', 'Detail'),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.forest,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Material(
                            color: selectedClosure != null
                                ? const Color(0xFFDC2626)
                                : AppColors.forest,
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                if (selectedClosure != null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      backgroundColor: const Color(0xFFDC2626),
                                      behavior: SnackBarBehavior.floating,
                                      content: Text(
                                        'Rute ke ${selectedDest.name} ditangguhkan: ${selectedClosure.reason}',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                _launchGmapsRoute(selectedDest);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      selectedClosure != null
                                          ? Icons.block_rounded
                                          : Icons.near_me_rounded,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      selectedClosure != null
                                          ? 'Ditutup'
                                          : AppLocale.tr('Rute', 'Route'),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          IconButton(
                            onPressed: _resetOverview,
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AppColors.muted,
                            ),
                            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                            padding: EdgeInsets.zero,
                            tooltip: AppLocale.tr('Tutup', 'Close'),
                          ),
                        ],
                      ),
                    )
                  : Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.ink.withValues(alpha: 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.touch_app_rounded,
                              color: AppColors.forest,
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                AppLocale.tr(
                                  'Ketuk pin untuk rute Google Maps',
                                  'Tap a pin for Google Maps route',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        );
          },
        ),
      ),
    );
  }
}

class _MapControlBtn extends StatelessWidget {
  const _MapControlBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(10),
        elevation: 2,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(icon, size: 17, color: AppColors.forest),
          ),
        ),
      ),
    );
  }
}
