import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../../core/widgets/wisgo_logo.dart';
import '../../../auth/services/auth_session.dart';
import '../../../trip_planner/presentation/widgets/travel_share_card_sheet.dart'
    show WisgoQrCodePainter;
import '../../models/destination_model.dart';
import '../destination_detail_screen.dart';
import '../utils/poster_share_helper.dart';
import 'destination_share_poster_sheet.dart';
import 'poster_png_preview_dialog.dart';

/// Data titik jejak lokasi wisata yang pernah dikunjungi pengguna di peta Sumbar.
/// Menggunakan koordinat geografis asli (`latitude`, `longitude`) yang diproyeksikan
/// tepat di atas peta siluet geografis Provinsi Sumatera Barat + Kepulauan Mentawai.
class VisitedSumbarPin {
  final String id;
  final String name;
  final String regency;
  final String category;
  final String imageUrl;
  final double rating;
  final int visitorCount;
  final String proposerName;
  final String entryFee;
  final String distanceKm;
  final String description;
  final double latitude;
  final double longitude;

  const VisitedSumbarPin({
    required this.id,
    required this.name,
    required this.regency,
    required this.category,
    required this.imageUrl,
    required this.rating,
    required this.visitorCount,
    required this.proposerName,
    required this.entryFee,
    required this.distanceKm,
    required this.description,
    required this.latitude,
    required this.longitude,
  });

  DestinationModel toDestinationModel() {
    return DestinationModel(
      id: id,
      name: name,
      category: category,
      cityRegency: regency,
      description: description,
      latitude: latitude,
      longitude: longitude,
      coverImage: imageUrl,
      crowdLevel: 'Sedang',
      distanceKm: distanceKm,
      travelTime: '2j 15m',
      entryFee: entryFee,
    );
  }
}

/// 14 jejak destinasi unggulan Sumatera Barat dengan foto asli lokal (`gambar_asli/`)
/// dan koordinat GPS nyata.
const List<VisitedSumbarPin> kUserVisitedSumbarPins = [
  VisitedSumbarPin(
    id: 'dest_harau',
    name: 'Lembah Harau',
    regency: 'Lima Puluh Kota',
    category: 'Alam & Geopark',
    imageUrl: 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg',
    rating: 4.9,
    visitorCount: 240,
    proposerName: 'Budi',
    entryFee: 'Rp 10.000',
    distanceKm: '138 km',
    description:
        'Tebing granit raksasa setinggi 100–500 meter dengan hamparan sawah hijau dan air terjun alami di Kabupaten Lima Puluh Kota.',
    latitude: -0.1056,
    longitude: 100.6644,
  ),
  VisitedSumbarPin(
    id: 'dest_sarugo',
    name: 'Kampung Adat Sarugo',
    regency: 'Lima Puluh Kota',
    category: 'Budaya & Nagari',
    imageUrl: 'assets/images/gambar_asli/12_kampung_adat_sarugo.jpg',
    rating: 4.8,
    visitorCount: 130,
    proposerName: 'Rahmat',
    entryFee: 'Rp 10.000',
    distanceKm: '162 km',
    description:
        'Perkampungan adat Minangkabau asri berderet rumah gadang seragam di kawasan perbukitan utara Lima Puluh Kota.',
    latitude: 0.1450,
    longitude: 100.4600,
  ),
  VisitedSumbarPin(
    id: 'dest_taram',
    name: 'Kapalo Banda Taram',
    regency: 'Lima Puluh Kota',
    category: 'Alam & Geopark',
    imageUrl: 'assets/images/gambar_asli/04_kapalo_banda_taram.jpg',
    rating: 4.8,
    visitorCount: 175,
    proposerName: 'Riko',
    entryFee: 'Rp 5.000',
    distanceKm: '132 km',
    description:
        'Bendungan hijau jernih dengan wisata rakit bambu dan hutan pinus sejuk di Nagari Taram.',
    latitude: -0.2150,
    longitude: 100.7150,
  ),
  VisitedSumbarPin(
    id: 'dest_jamgadang',
    name: 'Jam Gadang & Ngarai Sianok',
    regency: 'Bukittinggi',
    category: 'Budaya & Nagari',
    imageUrl: 'assets/images/gambar_asli/05_jam_gadang_ngarai_sianok.jpg',
    rating: 4.9,
    visitorCount: 520,
    proposerName: 'Fadhil',
    entryFee: 'Gratis',
    distanceKm: '91 km',
    description:
        'Menara jam ikonik peninggalan 1926 beratap gonjong Minangkabau dan lembah curam Ngarai Sianok di Bukittinggi.',
    latitude: -0.3052,
    longitude: 100.3695,
  ),
  VisitedSumbarPin(
    id: 'dest_maninjau',
    name: 'Danau Maninjau & Kelok 44',
    regency: 'Agam',
    category: 'Alam & Geopark',
    imageUrl: 'assets/images/gambar_asli/10_danau_maninjau_kelok_44.jpg',
    rating: 4.8,
    visitorCount: 195,
    proposerName: 'Siti',
    entryFee: 'Gratis',
    distanceKm: '108 km',
    description:
        'Danau vulkanik kaldera yang tenang dengan panorama Kelok 44 ikonik dan kampung kelahiran Buya Hamka.',
    latitude: -0.3300,
    longitude: 100.1850,
  ),
  VisitedSumbarPin(
    id: 'dest_pagaruyung',
    name: 'Istano Basa Pagaruyung',
    regency: 'Tanah Datar',
    category: 'Budaya & Nagari',
    imageUrl: 'assets/images/gambar_asli/09_istano_basa_pagaruyung.jpg',
    rating: 4.9,
    visitorCount: 410,
    proposerName: 'Dian',
    entryFee: 'Rp 15.000',
    distanceKm: '106 km',
    description:
        'Replika istana megah Kerajaan Pagaruyung berlantai tiga dengan ukiran khas Minangkabau dan penyewaan baju adat.',
    latitude: -0.4712,
    longitude: 100.6215,
  ),
  VisitedSumbarPin(
    id: 'dest_pariangan',
    name: 'Nagari Tuo Pariangan',
    regency: 'Tanah Datar',
    category: 'Budaya & Nagari',
    imageUrl: 'assets/images/gambar_asli/07_nagari_tuo_pariangan.jpg',
    rating: 4.8,
    visitorCount: 165,
    proposerName: 'Aulia',
    entryFee: 'Rp 10.000',
    distanceKm: '95 km',
    description:
        'Desa terindah di dunia di lereng Gunung Marapi dengan Masjid Ishlah bersejarah dan pemandian air panas alami.',
    latitude: -0.4530,
    longitude: 100.4910,
  ),
  VisitedSumbarPin(
    id: 'dest_nyarai',
    name: 'Air Terjun Lubuk Nyarai',
    regency: 'Padang Pariaman',
    category: 'Hidden Gem',
    imageUrl: 'assets/images/gambar_asli/06_air_terjun_nyarai.jpg',
    rating: 4.9,
    visitorCount: 145,
    proposerName: 'Budi',
    entryFee: 'Rp 30.000',
    distanceKm: '48 km',
    description:
        'Air terjun kolam zamrud alami di tengah Hutan Gamaran dengan jalur trekking menyegarkan dan pemandu lokal.',
    latitude: -0.6625,
    longitude: 100.3412,
  ),
  VisitedSumbarPin(
    id: 'dest_masjidraya',
    name: 'Masjid Raya Syekh Ahmad Khatib',
    regency: 'Kota Padang',
    category: 'Religi',
    imageUrl: 'assets/images/gambar_asli/14_masjid_raya_sumbar.jpg',
    rating: 4.9,
    visitorCount: 490,
    proposerName: 'Hendra',
    entryFee: 'Gratis',
    distanceKm: '3 km',
    description:
        'Mahakarya arsitektur modern beratap gonjong peraih penghargaan internasional tanpa kubah di pusat Kota Padang.',
    latitude: -0.9242,
    longitude: 100.3623,
  ),
  VisitedSumbarPin(
    id: 'dest_airmanis',
    name: 'Pantai Air Manis',
    regency: 'Kota Padang',
    category: 'Alam & Geopark',
    imageUrl: 'assets/images/gambar_asli/15_pantai_air_manis.jpg',
    rating: 4.7,
    visitorCount: 280,
    proposerName: 'Nadia',
    entryFee: 'Rp 10.000',
    distanceKm: '12 km',
    description:
        'Pantai legendaris Batu Malin Kundang dengan hamparan pasir landai dan jalur jalan kaki ke Pulau Pisang Kecil.',
    latitude: -0.9906,
    longitude: 100.3602,
  ),
  VisitedSumbarPin(
    id: 'dest_lubukhitam',
    name: 'Air Terjun Lubuk Hitam',
    regency: 'Kota Padang',
    category: 'Hidden Gem',
    imageUrl: 'assets/images/gambar_asli/01_air_terjun_lubuk_hitam.jpg',
    rating: 4.8,
    visitorCount: 110,
    proposerName: 'Tari',
    entryFee: 'Rp 10.000',
    distanceKm: '21 km',
    description:
        'Air terjun bertingkat tiga eksotis di perbukitan Bungus Teluk Kabung yang asri dan menyegarkan.',
    latitude: -1.0450,
    longitude: 100.4600,
  ),
  VisitedSumbarPin(
    id: 'dest_mandeh',
    name: 'Kawasan Wisata Mandeh',
    regency: 'Pesisir Selatan',
    category: 'Alam & Geopark',
    imageUrl: 'assets/images/gambar_asli/08_kawasan_mandeh.jpg',
    rating: 4.9,
    visitorCount: 330,
    proposerName: 'Farhan',
    entryFee: 'Rp 15.000',
    distanceKm: '56 km',
    description:
        'Raja Ampatnya Sumatera Barat — gugusan pulau tropis biru jernih dengan Puncak Mandeh dan wisata perahu.',
    latitude: -1.2465,
    longitude: 100.4520,
  ),
  VisitedSumbarPin(
    id: 'dest_silokek',
    name: 'Geopark Nasional Silokek',
    regency: 'Sijunjung',
    category: 'Alam & Geopark',
    imageUrl: 'assets/images/gambar_asli/11_geopark_silokek.jpg',
    rating: 4.8,
    visitorCount: 120,
    proposerName: 'Ilham',
    entryFee: 'Rp 10.000',
    distanceKm: '122 km',
    description:
        'Tebing karst purba, gua alami, dan arus arung jeram Batang Kuantan yang memukau di Kabupaten Sijunjung.',
    latitude: -0.6850,
    longitude: 100.9850,
  ),
  VisitedSumbarPin(
    id: 'dest_pasumpahan',
    name: 'Pulau Pasumpahan',
    regency: 'Kota Padang',
    category: 'Alam & Geopark',
    imageUrl: 'assets/images/gambar_asli/18_pulau_pasumpahan.jpg',
    rating: 4.8,
    visitorCount: 215,
    proposerName: 'Yusuf',
    entryFee: 'Rp 35.000',
    distanceKm: '24 km',
    description:
        'Pulau pasir putih dengan gradasi laut biru toska dan bukit pandang indah di perairan selatan Kota Padang.',
    latitude: -1.1180,
    longitude: 100.3680,
  ),
];

/// Proyektor koordinat geografis asli (latitude, longitude) Provinsi Sumatera Barat
/// + Kepulauan Mentawai ke kanvas Flutter dengan rasio aspek presisi.
class _SumbarGeoProjection {
  static const double minLng = 98.48;
  static const double maxLng = 101.92;
  static const double maxLat = 0.96;
  static const double minLat = -3.32;

  static Offset project(double lat, double lng, Size size) {
    const double padX = 6.0;
    const double padY = 4.0;
    final double availW = math.max(1.0, size.width - padX * 2);
    final double availH = math.max(1.0, size.height - padY * 2);

    const double spanLng = maxLng - minLng;
    const double spanLat = maxLat - minLat;

    // Pertahankan rasio geografis asli agar bentuk Sumatera Barat tidak gepeng/melar
    final double scale = math.min(availW / spanLng, availH / spanLat);
    final double mapW = spanLng * scale;
    final double mapH = spanLat * scale;
    final double offsetX = (size.width - mapW) / 2;
    final double offsetY = (size.height - mapH) / 2;

    final double x = offsetX + (lng - minLng) * scale;
    final double y = offsetY + (maxLat - lat) * scale;
    return Offset(x, y);
  }
}

/// Model cluster untuk penggabungan otomatis pin yang terlalu berdekatan
/// saat peta Jejak Petualanganku dilihat pada zoom awal (`< 1.6×`).
class VisitedPinCluster {
  final List<VisitedSumbarPin> pins;
  final Offset center;

  const VisitedPinCluster({
    required this.pins,
    required this.center,
  });

  bool get isCluster => pins.length > 1;
  VisitedSumbarPin get primaryPin => pins.first;

  /// Ambang zoom di mana pin cluster otomatis pecah menjadi pin satuan.
  static const double splitZoomThreshold = 1.6;

  /// Mengelompokkan pin yang jarak proyeksi layarnya < `clusterRadiusPx` saat zoom < 1.6×,
  /// lalu menjalankan algoritma anti-tumpuk (minimum spacing / repulsion) agar tidak ada
  /// dua bulatan cluster atau pin yang saling menindih di atas peta Sumbar.
  static List<VisitedPinCluster> buildClusters({
    required List<VisitedSumbarPin> pins,
    required Size mapSize,
    required double zoom,
    double clusterRadiusPx = 34.0,
    double minSpacingPx = 30.0,
  }) {
    final projected = <MapEntry<VisitedSumbarPin, Offset>>[
      for (final p in pins)
        MapEntry(p, _SumbarGeoProjection.project(p.latitude, p.longitude, mapSize)),
    ];

    List<VisitedPinCluster> clusters;
    if (zoom >= splitZoomThreshold) {
      clusters = projected
          .map((e) => VisitedPinCluster(pins: [e.key], center: e.value))
          .toList();
      final zoomMinSpacing = math.max(14.0, 24.0 / zoom);
      return _applyAntiOverlapSpacing(
        clusters: clusters,
        mapSize: mapSize,
        minSpacingPx: zoomMinSpacing,
      );
    }

    final visited = List<bool>.filled(projected.length, false);
    final result = <VisitedPinCluster>[];

    for (int i = 0; i < projected.length; i++) {
      if (visited[i]) continue;
      visited[i] = true;
      final groupPins = <VisitedSumbarPin>[projected[i].key];
      double sumX = projected[i].value.dx;
      double sumY = projected[i].value.dy;

      for (int j = i + 1; j < projected.length; j++) {
        if (visited[j]) continue;
        final cx = sumX / groupPins.length;
        final cy = sumY / groupPins.length;
        final dist = (projected[j].value - Offset(cx, cy)).distance;
        if (dist <= clusterRadiusPx) {
          visited[j] = true;
          groupPins.add(projected[j].key);
          sumX += projected[j].value.dx;
          sumY += projected[j].value.dy;
        }
      }

      result.add(
        VisitedPinCluster(
          pins: groupPins,
          center: Offset(sumX / groupPins.length, sumY / groupPins.length),
        ),
      );
    }

    return _applyAntiOverlapSpacing(
      clusters: result,
      mapSize: mapSize,
      minSpacingPx: minSpacingPx,
    );
  }

  /// Algoritma anti-tumpuk (repulsion) untuk mendorong dua titik/cluster yang jaraknya
  /// lebih rapat dari `minSpacingPx` agar saling menjauh rapi tanpa keluar area peta.
  static List<VisitedPinCluster> _applyAntiOverlapSpacing({
    required List<VisitedPinCluster> clusters,
    required Size mapSize,
    required double minSpacingPx,
  }) {
    if (clusters.length <= 1) return clusters;

    final positions = clusters.map((c) => c.center).toList();
    const minX = 16.0;
    final maxX = math.max(minX, mapSize.width - 16.0);
    const minY = 16.0;
    final maxY = math.max(minY, mapSize.height - 16.0);

    for (int iter = 0; iter < 18; iter++) {
      bool moved = false;
      for (int i = 0; i < positions.length; i++) {
        for (int j = i + 1; j < positions.length; j++) {
          final delta = positions[j] - positions[i];
          final dist = delta.distance;
          if (dist < minSpacingPx) {
            final safeDist = dist < 0.001 ? 0.001 : dist;
            final dir = dist < 0.001
                ? Offset(math.cos(i + j), math.sin(i + j))
                : delta / safeDist;
            final push = (minSpacingPx - dist) * 0.52;
            positions[i] = Offset(
              (positions[i].dx - dir.dx * push).clamp(minX, maxX),
              (positions[i].dy - dir.dy * push).clamp(minY, maxY),
            );
            positions[j] = Offset(
              (positions[j].dx + dir.dx * push).clamp(minX, maxX),
              (positions[j].dy + dir.dy * push).clamp(minY, maxY),
            );
            moved = true;
          }
        }
      }
      if (!moved) break;
    }

    return [
      for (int i = 0; i < clusters.length; i++)
        VisitedPinCluster(pins: clusters[i].pins, center: positions[i]),
    ];
  }
}

/// Widget "Jejak Petualanganku" (Persis Desain Kartu Kanan):
/// - Background hijau hutan topografi + profil pengguna & badge Penjelajah Lv. 4
/// - Peta siluet geografis AKURAT Sumatera Barat & Kepulauan Mentawai + 14 pin merah INTERAKTIF
/// - Klik 1 pin merah -> callout destinasi LANGSUNG muncul di atas peta (foto HD + tombol Buka Wisata & Poster!)
/// - 3 kotak statistik (Lokasi Wisata, Kabupaten/Kota, Kategori Favorit)
/// - Footer Logo Resmi WISGO + QR Code + tombol Bagikan Poster Jejak (PNG) tanpa link!
class JejakPetualangMapView extends StatefulWidget {
  final ValueChanged<VisitedSumbarPin>? onOpenDestination;
  final String? fallbackUserName;
  final String? fallbackLevelLabel;

  const JejakPetualangMapView({
    super.key,
    this.onOpenDestination,
    this.fallbackUserName,
    this.fallbackLevelLabel,
  });

  @override
  State<JejakPetualangMapView> createState() => _JejakPetualangMapViewState();
}

class _JejakPetualangMapViewState extends State<JejakPetualangMapView> {
  final GlobalKey _posterKey = GlobalKey();
  final TransformationController _mapTransformCtrl = TransformationController();
  late VisitedSumbarPin _selectedPin;
  VisitedPinCluster? _selectedCluster;
  bool _showPinCallout = false;
  bool _hideControlsForCapture = false;
  bool _isExporting = false;
  double _currentZoom = 1.0;

  @override
  void initState() {
    super.initState();
    _selectedPin = kUserVisitedSumbarPins.first;
    _mapTransformCtrl.addListener(_onMapTransformChanged);
  }

  @override
  void dispose() {
    _mapTransformCtrl.removeListener(_onMapTransformChanged);
    _mapTransformCtrl.dispose();
    super.dispose();
  }

  void _onMapTransformChanged() {
    final scale = _mapTransformCtrl.value.getMaxScaleOnAxis();
    if ((scale - _currentZoom).abs() > 0.05 && mounted) {
      setState(() {
        _currentZoom = scale;
        if (_currentZoom >= VisitedPinCluster.splitZoomThreshold) {
          _selectedCluster = null;
        }
      });
    }
  }

  void _applyZoomFactor(
    double targetScale,
    Size viewportSize, {
    Offset? focalPoint,
  }) {
    final clamped = targetScale.clamp(1.0, 4.0);
    if (clamped <= 1.02) {
      _mapTransformCtrl.value = Matrix4.identity();
      setState(() {
        _currentZoom = 1.0;
      });
      return;
    }
    final cx = focalPoint?.dx ?? (viewportSize.width / 2);
    final cy = focalPoint?.dy ?? (viewportSize.height / 2);
    final tx = (viewportSize.width / 2) - cx * clamped;
    final ty = (viewportSize.height / 2) - cy * clamped;
    final matrix = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(clamped, clamped, 1, 1);
    _mapTransformCtrl.value = matrix;
    setState(() {
      _currentZoom = clamped;
      if (_currentZoom >= VisitedPinCluster.splitZoomThreshold) {
        _selectedCluster = null;
      }
    });
  }

  int get _uniqueRegencyCount =>
      kUserVisitedSumbarPins.map((p) => p.regency).toSet().length;

  void _selectPin(VisitedSumbarPin pin, {bool showCallout = true}) {
    setState(() {
      _selectedPin = pin;
      _selectedCluster = null;
      _showPinCallout = showCallout;
    });
  }

  void _selectCluster(VisitedPinCluster cluster) {
    setState(() {
      _selectedCluster = cluster;
      _selectedPin = cluster.primaryPin;
      _showPinCallout = false;
    });
  }

  void _openDestinationDetail(VisitedSumbarPin pin) {
    if (widget.onOpenDestination != null) {
      widget.onOpenDestination!(pin);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DestinationDetailScreen(
          destination: pin.toDestinationModel(),
        ),
      ),
    );
  }

  void _openLocationPoster(VisitedSumbarPin pin) {
    showDestinationSharePosterSheet(
      context,
      destination: pin.toDestinationModel(),
      provinceName: 'Sumatera Barat',
      rating: pin.rating,
      visitorCount: pin.visitorCount,
      proposerName: pin.proposerName,
    );
  }

  Future<Uint8List?> _captureJejakPng() async {
    // Sembunyikan callout, cluster picker & tombol zoom sementara saat merender poster agar hasil PNG bersih
    final wasShowing = _showPinCallout;
    final prevCluster = _selectedCluster;
    if (mounted) {
      setState(() {
        _showPinCallout = false;
        _selectedCluster = null;
        _hideControlsForCapture = true;
      });
      await WidgetsBinding.instance.endOfFrame;
    }
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _posterKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    final ui.Image? img =
        boundary != null ? await boundary.toImage(pixelRatio: 3.0) : null;
    final byteData =
        img != null ? await img.toByteData(format: ui.ImageByteFormat.png) : null;
    if (mounted) {
      setState(() {
        _showPinCallout = wasShowing;
        _selectedCluster = prevCluster;
        _hideControlsForCapture = false;
      });
    }
    return byteData?.buffer.asUint8List();
  }

  Future<void> _handleShareJejakPoster() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureJejakPng();
      if (bytes == null) {
        _showSnack('Gagal merender poster jejak. Coba lagi ya.', true);
        return;
      }
      final displayName = _resolveDisplayName();
      final msg = await shareDestinationPosterPng(
        pngBytes: bytes,
        fileName: 'wisgo_jejak_petualanganku.png',
        caption:
            'Jejak Petualanganku ($displayName): ${kUserVisitedSumbarPins.length} Lokasi Wisata di $_uniqueRegencyCount Kabupaten/Kota Sumatera Barat! Sudah sejauh mana jejakmu? Unduh WISGO sekarang!',
      );
      if (mounted) _showSnack(msg, false);
    } catch (e) {
      if (mounted) _showSnack('Gagal membagikan poster jejak: $e', true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _handleSaveJejakPoster() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureJejakPng();
      if (bytes == null) {
        _showSnack('Gagal merender poster jejak.', true);
        return;
      }
      final msg = await saveDestinationPosterPng(
        pngBytes: bytes,
        fileName: 'wisgo_jejak_petualanganku.png',
      );
      if (mounted) {
        await showRenderedPosterPreviewDialog(
          context,
          pngBytes: bytes,
          fileName: 'wisgo_jejak_petualanganku.png',
          statusMessage: msg,
          onSharePressed: _handleShareJejakPoster,
        );
      }
    } catch (e) {
      if (mounted) _showSnack('Gagal menyimpan poster PNG: $e', true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showSnack(String message, bool isError) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: isError ? AppColors.danger : AppColors.forest,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(
          message,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  String _resolveDisplayName() {
    final session = AuthSession.instance;
    if (!session.isGuest && session.userName.trim().isNotEmpty) {
      return session.userName;
    }
    return widget.fallbackUserName ?? 'Latifa Keysha';
  }

  @override
  Widget build(BuildContext context) {
    final displayName = _resolveDisplayName();
    final levelBadge = widget.fallbackLevelLabel ?? 'Penjelajah Lv. 4';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Petunjuk interaktif singkat
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.sage,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.sageBorder),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.touch_app_rounded,
                  size: 16,
                  color: AppColors.forest,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLocale.tr(
                      'Pin berdekatan otomatis digabung (angka) biar rapi. Ketuk pin angka atau zoom (≥ 1.6×) untuk memecah tiap lokasi!',
                      'Nearby pins auto-cluster cleanly. Tap a numbered cluster or zoom (≥ 1.6×) to expand individual pins!',
                    ),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.forest,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // KARTU UTAMA JEJAK PETUALANGANKU (Persis Gambar Kanan — Siap Capture PNG!)
          Center(
            child: RepaintBoundary(
              key: _posterKey,
              child: Container(
                width: 316,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF0F3E28),
                      Color(0xFF0C3120),
                      Color(0xFF082216),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 24,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    // Tekstur Garis Kontur Topografi Halus
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _TopoContourPainter(),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Header Profil Pengguna + Badge Level Emas
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
                          child: Row(
                            children: [
                              _buildUserCircleAvatar(),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFB88A2E)
                                            .withValues(alpha: 0.24),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                          color: const Color(0xFFE6C16C)
                                              .withValues(alpha: 0.6),
                                          width: 1.0,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.workspace_premium_rounded,
                                            color: Color(0xFFF5C963),
                                            size: 13,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              levelBadge,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Color(0xFFF6D98B),
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        // 2. Judul "Jejak Petualanganku"
                        Text(
                          'Jejak Petualanganku',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 2),

                        // 3. Peta Geografis Akurat Sumatera Barat + Mentawai (Bisa Zoom/Geser + Pin Merah Interaktif)
                        SizedBox(
                          height: 262,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final mapSize = Size(
                                constraints.maxWidth,
                                constraints.maxHeight,
                              );
                              return Stack(
                                clipBehavior: Clip.hardEdge,
                                children: [
                                  InteractiveViewer(
                                    transformationController: _mapTransformCtrl,
                                    minScale: 1.0,
                                    maxScale: 4.0,
                                    boundaryMargin: const EdgeInsets.all(24),
                                    child: SizedBox(
                                      width: mapSize.width,
                                      height: mapSize.height,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Positioned.fill(
                                            child: GestureDetector(
                                              behavior:
                                                  HitTestBehavior.translucent,
                                              onTap: () {
                                                if (_showPinCallout ||
                                                    _selectedCluster != null) {
                                                  setState(() {
                                                    _showPinCallout = false;
                                                    _selectedCluster = null;
                                                  });
                                                }
                                              },
                                              child: CustomPaint(
                                                painter:
                                                    _SumbarMapSilhouettePainter(),
                                              ),
                                            ),
                                          ),
                                          // Pin Merah & Cluster Otomatis pada Koordinat GPS Asli Sumatera Barat
                                          ...VisitedPinCluster.buildClusters(
                                            pins: kUserVisitedSumbarPins,
                                            mapSize: mapSize,
                                            zoom: _currentZoom,
                                          ).map((cluster) {
                                            if (cluster.isCluster) {
                                              final isClusterActive =
                                                  _selectedCluster?.pins.first.id ==
                                                      cluster.pins.first.id;
                                              return Positioned(
                                                left: cluster.center.dx - 12,
                                                top: cluster.center.dy - 12,
                                                child: GestureDetector(
                                                  behavior:
                                                      HitTestBehavior.opaque,
                                                  onTap: () =>
                                                      _selectCluster(cluster),
                                                  child: Tooltip(
                                                    message:
                                                        '${cluster.pins.length} lokasi di sekitar ${cluster.primaryPin.regency}',
                                                    child: AnimatedScale(
                                                      duration: const Duration(
                                                        milliseconds: 180,
                                                      ),
                                                      scale: isClusterActive
                                                          ? 1.18
                                                          : 1.0,
                                                      child: _buildClusterBadge(
                                                        count:
                                                            cluster.pins.length,
                                                        isSelected:
                                                            isClusterActive,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              );
                                            }

                                            final pin = cluster.primaryPin;
                                            final isSelected =
                                                pin.id == _selectedPin.id;
                                            return Positioned(
                                              left: cluster.center.dx - 12,
                                              top: cluster.center.dy - 21,
                                              child: GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: () => _selectPin(pin),
                                                child: Tooltip(
                                                  message: pin.name,
                                                  child: AnimatedScale(
                                                    duration: const Duration(
                                                      milliseconds: 180,
                                                    ),
                                                    scale: isSelected
                                                        ? 1.25
                                                        : 1.0,
                                                    child: _buildRedMapPin(
                                                        isSelected),
                                                  ),
                                                ),
                                              ),
                                            );
                                          }),
                                        ],
                                      ),
                                    ),
                                  ),

                                  // Indikator Zoom & Cluster di pojok kiri atas peta
                                  if (!_hideControlsForCapture)
                                    Positioned(
                                      top: 6,
                                      left: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.42),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.22),
                                          ),
                                        ),
                                        child: Text(
                                          _currentZoom >=
                                                  VisitedPinCluster
                                                      .splitZoomThreshold
                                              ? '${_currentZoom.toStringAsFixed(1)}× • Semua Pin'
                                              : '${_currentZoom.toStringAsFixed(1)}× • Cluster Aktif',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),

                                  // Tombol Kontrol Zoom (+ / - / Reset) di pojok kanan atas peta
                                  if (!_hideControlsForCapture)
                                    Positioned(
                                      top: 6,
                                      right: 10,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.42),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: Colors.white
                                                .withValues(alpha: 0.22),
                                          ),
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _buildMapZoomBtn(
                                              icon: Icons.add_rounded,
                                              tooltip: 'Perbesar Peta',
                                              onTap: () => _applyZoomFactor(
                                                _currentZoom + 0.65,
                                                mapSize,
                                              ),
                                            ),
                                            Container(
                                              width: 22,
                                              height: 1,
                                              color: Colors.white
                                                  .withValues(alpha: 0.18),
                                            ),
                                            _buildMapZoomBtn(
                                              icon: Icons.remove_rounded,
                                              tooltip: 'Perkecil Peta',
                                              onTap: () => _applyZoomFactor(
                                                _currentZoom - 0.65,
                                                mapSize,
                                              ),
                                            ),
                                            if (_currentZoom > 1.05) ...[
                                              Container(
                                                width: 22,
                                                height: 1,
                                                color: Colors.white
                                                    .withValues(alpha: 0.18),
                                              ),
                                              _buildMapZoomBtn(
                                                icon: Icons.refresh_rounded,
                                                tooltip: 'Reset Zoom',
                                                onTap: () => _applyZoomFactor(
                                                  1.0,
                                                  mapSize,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),

                                  // DAFTAR LOKASI DI DALAM CLUSTER SAAT PIN ANGKA DIKETUK!
                                  if (_selectedCluster != null &&
                                      !_hideControlsForCapture)
                                    Positioned(
                                      left: 10,
                                      right: 10,
                                      bottom: 6,
                                      child: _buildFloatingClusterCallout(
                                        _selectedCluster!,
                                        mapSize,
                                      ),
                                    )
                                  // CALLOUT FLOATING LANGSUNG DI ATAS PETA SAAT 1 PIN DIKLIK!
                                  else if (_showPinCallout)
                                    Positioned(
                                      left: 12,
                                      right: 12,
                                      bottom: 6,
                                      child: _buildFloatingPinCallout(
                                        _selectedPin,
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ),

                        // 4. 3 Kotak Statistik (Lokasi Wisata | Kabupaten/Kota | Kategori Favorit)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                          child: Row(
                            children: [
                              _buildStatCard(
                                topWidget: Text(
                                  '${kUserVisitedSumbarPins.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    height: 1.05,
                                  ),
                                ),
                                label: 'Lokasi Wisata',
                              ),
                              const SizedBox(width: 8),
                              _buildStatCard(
                                topWidget: Text(
                                  '$_uniqueRegencyCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    height: 1.05,
                                  ),
                                ),
                                label: 'Kabupaten/Kota',
                              ),
                              const SizedBox(width: 8),
                              _buildStatCard(
                                topWidget: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Image.asset(
                                      'assets/images/ikon-peta/pin_airterjun.png',
                                      width: 22,
                                      height: 22,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => const Icon(
                                        Icons.water_rounded,
                                        color: Color(0xFF7DD3FC),
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    const Text(
                                      'Alam',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        height: 1.0,
                                      ),
                                    ),
                                  ],
                                ),
                                label: 'Kategori Favorit',
                              ),
                            ],
                          ),
                        ),

                        // 5. Footer Logo Resmi WISGO Asli (Full Color) + Ajakan Unduh + QR Code
                        Container(
                          color: const Color(0xFF071E13),
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 11),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.96),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const WisgoLogo(width: 56),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Sudah sejauh mana jejakmu?\nUnduh WISGO sekarang!',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 9.8,
                                    fontWeight: FontWeight.w500,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                width: 54,
                                height: 54,
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: CustomPaint(
                                  painter: WisgoQrCodePainter(
                                    data: WisgoQrCodePainter.buildExplorerShareUrl(),
                                    darkColor: const Color(0xFF0A2619),
                                    lightColor: Colors.white,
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
            ),
          ),

          const SizedBox(height: 14),

          // KARTU PREVIEW PIN TERPILIH (Lengkap dengan Foto HD & Aksi)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.warmBorder),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 60,
                        height: 60,
                        child: WisgoDestinationImage(
                          source: _selectedPin.imageUrl,
                          destinationId: _selectedPin.id,
                          destinationTitle: _selectedPin.name,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEE2E2),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'PERNAH DIKUNJUNGI',
                                  style: TextStyle(
                                    color: Color(0xFFDC2626),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '★ ${_selectedPin.rating.toStringAsFixed(1)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFD97706),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _selectedPin.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          Text(
                            '${_selectedPin.regency}, Sumatera Barat • ${_selectedPin.entryFee}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: ElevatedButton.icon(
                          onPressed: () =>
                              _openDestinationDetail(_selectedPin),
                          icon: const Icon(Icons.explore_rounded, size: 15),
                          label: const Text(
                            'Buka Halaman Wisata',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.forest,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 38,
                      child: OutlinedButton.icon(
                        onPressed: () => _openLocationPoster(_selectedPin),
                        icon: const Icon(
                          Icons.photo_camera_back_rounded,
                          size: 15,
                        ),
                        label: const Text(
                          'Poster Lokasi',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.forest,
                          side: const BorderSide(color: AppColors.sageBorder),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Daftar Pill Lokasi yang Pernah Dikunjungi
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kUserVisitedSumbarPins.length,
              separatorBuilder: (_, __) => const SizedBox(width: 7),
              itemBuilder: (context, idx) {
                final pin = kUserVisitedSumbarPins[idx];
                final active = pin.id == _selectedPin.id;
                return InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _selectPin(pin),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      color: active ? AppColors.forest : Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: active ? AppColors.forest : AppColors.warmBorder,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on_rounded,
                          size: 13,
                          color: active
                              ? const Color(0xFFFCA5A5)
                              : const Color(0xFFEF4444),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          pin.name,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight:
                                active ? FontWeight.w800 : FontWeight.w600,
                            color: active ? Colors.white : AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 14),

          // Tombol Bagikan Poster Jejak (PNG) + Simpan PNG
          Row(
            children: [
              SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: _isExporting ? null : _handleSaveJejakPoster,
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: const Text(
                    'Simpan',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.forest,
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.sageBorder),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _isExporting ? null : _handleShareJejakPoster,
                    icon: _isExporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.share_rounded, size: 17),
                    label: Text(
                      _isExporting
                          ? 'Menyiapkan Foto...'
                          : 'Bagikan Poster Jejak (Foto)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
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

  Widget _buildMapZoomBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 30,
          height: 30,
          child: Icon(icon, size: 17, color: Colors.white),
        ),
      ),
    );
  }

  /// Pin bulat berangka ramping (24×24) untuk gabungan beberapa destinasi yang saling berdekatan.
  Widget _buildClusterBadge({
    required int count,
    required bool isSelected,
  }) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isSelected
              ? const [Color(0xFFF59E0B), Color(0xFFD97706)]
              : const [Color(0xFFEF4444), Color(0xFFB91C1C)],
        ),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white,
          width: isSelected ? 2.0 : 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.36),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          height: 1.0,
        ),
      ),
    );
  }

  /// Panel daftar destinasi saat pengguna mengetuk pin cluster berangka.
  Widget _buildFloatingClusterCallout(
    VisitedPinCluster cluster,
    Size mapSize,
  ) {
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 146),
        padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.97),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.warmBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.30),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${cluster.pins.length} lokasi',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFB91C1C),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    cluster.primaryPin.regency,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => _applyZoomFactor(
                    2.2,
                    mapSize,
                    focalPoint: cluster.center,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sage,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.zoom_in_rounded,
                          size: 12,
                          color: AppColors.forest,
                        ),
                        SizedBox(width: 3),
                        Text(
                          'Zoom',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                InkWell(
                  onTap: () => setState(() => _selectedCluster = null),
                  borderRadius: BorderRadius.circular(999),
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 15,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: cluster.pins.length,
                separatorBuilder: (_, __) => const Divider(
                  height: 6,
                  color: AppColors.warmBorder,
                ),
                itemBuilder: (_, idx) {
                  final pin = cluster.pins[idx];
                  return InkWell(
                    onTap: () => _selectPin(pin),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: WisgoDestinationImage(
                                source: pin.imageUrl,
                                destinationId: pin.id,
                                destinationTitle: pin.name,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pin.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                                Text(
                                  '${pin.category} • ★ ${pin.rating.toStringAsFixed(1)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9.8,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: AppColors.forest,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Callout mini yang LANGSUNG muncul di atas peta saat 1 pin merah diketuk!
  Widget _buildFloatingPinCallout(VisitedSumbarPin pin) {
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.sageBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.30),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: 44,
                height: 44,
                child: WisgoDestinationImage(
                  source: pin.imageUrl,
                  destinationId: pin.id,
                  destinationTitle: pin.name,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    pin.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${pin.regency} • ★ ${pin.rating.toStringAsFixed(1)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: () => _openLocationPoster(pin),
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.photo_camera_back_rounded,
                  size: 15,
                  color: AppColors.forest,
                ),
              ),
            ),
            const SizedBox(width: 5),
            InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: () => _openDestinationDetail(pin),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.forest,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Text(
                  'Buka',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserCircleAvatar() {
    final bytes = AuthSession.instance.avatarBytes;
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: bytes != null
          ? Image.memory(bytes, fit: BoxFit.cover)
          : Image.asset(
              AuthSession.defaultAvatarAsset,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: AppColors.sage,
                alignment: Alignment.center,
                child: Text(
                  AuthSession.instance.userInitials,
                  style: const TextStyle(
                    color: AppColors.forest,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildRedMapPin(bool isSelected) {
    return SizedBox(
      width: 24,
      height: 24,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (isSelected)
            Positioned(
              top: 1,
              child: Container(
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFFBBF24).withValues(alpha: 0.38),
                  border: Border.all(
                    color: const Color(0xFFFDE68A),
                    width: 1.5,
                  ),
                ),
              ),
            ),
          Icon(
            Icons.location_on_rounded,
            size: isSelected ? 21 : 18,
            color: isSelected
                ? const Color(0xFFFF6B4A)
                : const Color(0xFFE95238),
            shadows: [
              Shadow(
                color: Colors.black.withValues(alpha: 0.48),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          Positioned(
            top: isSelected ? 7.5 : 8.5,
            child: Container(
              width: 5.0,
              height: 5.0,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required Widget topWidget,
    required String label,
  }) {
    return Expanded(
      child: Container(
        height: 76,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.28),
            width: 1.0,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            topWidget,
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 9.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Painter garis kontur topografi halus pada background hijau hutan
class _TopoContourPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF42A87A).withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (int i = 0; i < 8; i++) {
      final dy = size.height * (0.06 + i * 0.13);
      final path = Path()
        ..moveTo(-20, dy)
        ..cubicTo(
          size.width * 0.25,
          dy - 26 + (i.isEven ? 12 : -10),
          size.width * 0.65,
          dy + 28 - (i.isEven ? 8 : -14),
          size.width + 20,
          dy - 10,
        );
      canvas.drawPath(path, paint);
    }

    for (int r = 1; r <= 4; r++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * 0.88, size.height * 0.22),
          width: 48.0 * r,
          height: 36.0 * r,
        ),
        paint,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * 0.14, size.height * 0.68),
          width: 42.0 * r,
          height: 54.0 * r,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Painter siluet geografis AKURAT Provinsi Sumatera Barat (berdasarkan koordinat
/// batas wilayah asli: Pasaman/Rao -> Air Bangis -> Tiku -> Pariaman -> Padang ->
/// Painan -> Lunang Silaut -> Solok Selatan -> Dharmasraya -> Sijunjung ->
/// Lima Puluh Kota/Harau + gugusan 4 pulau Kepulauan Mentawai).
class _SumbarMapSilhouettePainter extends CustomPainter {
  /// Batas daratan utama Provinsi Sumatera Barat (Pasangan [lat, lng] searah jarum jam)
  static const List<List<double>> _mainlandCoords = [
    // Utara: Pasaman (Rao) berbatasan Sumut
    [0.88, 99.95],
    [0.62, 100.18],
    [0.34, 100.28],
    // Timur Laut: Lima Puluh Kota (Pangkalan / Harau / Sarugo) berbatasan Riau
    [0.24, 100.56],
    [0.08, 100.78],
    [-0.18, 100.88],
    [-0.38, 100.92],
    // Timur: Sijunjung & Dharmasraya (tonjolan ke timur berbatasan Riau & Jambi)
    [-0.56, 101.18],
    [-0.78, 101.48],
    [-0.95, 101.82],
    [-1.18, 101.84],
    [-1.38, 101.66],
    // Tenggara: Solok Selatan (berbatasan Jambi / Kerinci)
    [-1.56, 101.42],
    [-1.68, 101.18],
    // Selatan: Ekor panjang Pesisir Selatan (Indrapura -> Tapan -> Lunang Silaut)
    [-1.98, 101.20],
    [-2.28, 101.26],
    [-2.52, 101.16],
    [-2.48, 100.98],
    [-2.18, 100.88],
    [-1.84, 100.76],
    [-1.55, 100.58],
    // Pesisir Barat: Painan -> Mandeh -> Padang -> Pariaman -> Tiku -> Air Bangis
    [-1.32, 100.46],
    [-1.08, 100.38],
    [-0.92, 100.34],
    [-0.64, 100.12],
    [-0.38, 99.92],
    [-0.08, 99.78],
    [0.16, 99.38],
    [0.28, 99.26],
    // Barat Laut: Pasaman Barat -> Pasaman Utara
    [0.48, 99.48],
    [0.68, 99.68],
  ];

  /// Pulau Siberut (Mentawai Utara)
  static const List<List<double>> _siberutCoords = [
    [-0.98, 98.84],
    [-1.06, 99.12],
    [-1.34, 99.26],
    [-1.66, 99.22],
    [-1.80, 99.04],
    [-1.62, 98.78],
    [-1.26, 98.64],
  ];

  /// Pulau Sipora (Mentawai Tengah)
  static const List<List<double>> _siporaCoords = [
    [-2.02, 99.58],
    [-2.12, 99.78],
    [-2.38, 99.84],
    [-2.34, 99.62],
    [-2.16, 99.52],
  ];

  /// Pulau Pagai Utara
  static const List<List<double>> _pagaiUtaraCoords = [
    [-2.52, 99.96],
    [-2.62, 100.18],
    [-2.84, 100.18],
    [-2.78, 99.96],
  ];

  /// Pulau Pagai Selatan
  static const List<List<double>> _pagaiSelatanCoords = [
    [-2.88, 100.22],
    [-3.02, 100.44],
    [-3.28, 100.48],
    [-3.22, 100.28],
    [-3.00, 100.18],
  ];

  Path _buildGeoPath(List<List<double>> coords, Size size) {
    final path = Path();
    for (int i = 0; i < coords.length; i++) {
      final pt = _SumbarGeoProjection.project(coords[i][0], coords[i][1], size);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF45C296),
          Color(0xFF2B8C6E),
          Color(0xFF1D6252),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final borderPaint = Paint()
      ..color = const Color(0xFF8BF0C6).withValues(alpha: 0.52)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeJoin = StrokeJoin.round;

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.36)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);

    final polygons = [
      _buildGeoPath(_mainlandCoords, size),
      _buildGeoPath(_siberutCoords, size),
      _buildGeoPath(_siporaCoords, size),
      _buildGeoPath(_pagaiUtaraCoords, size),
      _buildGeoPath(_pagaiSelatanCoords, size),
    ];

    for (final p in polygons) {
      canvas.save();
      canvas.translate(0, 4);
      canvas.drawPath(p, shadowPaint);
      canvas.restore();
      canvas.drawPath(p, fillPaint);
      canvas.drawPath(p, borderPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
