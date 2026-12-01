import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/config/mapbox_config.dart';
import '../../../core/services/network_gps_monitor_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pill_button.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
import '../data/destination_repository.dart';
import '../destination_detail/destination_detail_screen.dart';
import '../map_explore_shunlu/widgets/sumbar_real_map_widget.dart';
import 'services/offline_map_tile_service.dart';
import 'widgets/offline_area_map_viewer_screen.dart';

/// Modul FE-1: Mode Zero-Signal / Kantong Offline (Pilar 7)
/// - Unduh tile peta OpenStreetMap (OSM) berdasarkan wilayah & radius ke penyimpanan lokal
/// - Progress bar unduhan (0% - 100%), statistik ukuran MB terpakai, & hapus cache
/// - Simulasi Mode Pesawat terhubung ke NetworkGpsMonitorService (auto-redirect Peta Offline)
/// - Bundel data destinasi Blank Spot (Lembah Harau, Lubuk Nyarai, Silokek)
class OfflinePocketScreen extends StatefulWidget {
  const OfflinePocketScreen({super.key});

  @override
  State<OfflinePocketScreen> createState() => _OfflinePocketScreenState();
}

class _OfflinePocketScreenState extends State<OfflinePocketScreen> {
  final DestinationRepository _repository = DestinationRepository();
  final OfflineMapTileService _tileService = OfflineMapTileService.instance;
  final NetworkGpsMonitorService _monitor = NetworkGpsMonitorService.instance;

  bool _isAirplaneModeSimulated = false;
  bool _isDownloadingAll = false;

  int _selectedAreaIdx = 1;
  double _selectedRadiusKm = 15.0;

  static const List<
      ({
        String id,
        String name,
        String regency,
        String imageUrl,
        String entryFee,
        LatLng center,
      })> _osmAreas = [
    (
      id: 'gps-current',
      name: 'Sekitar Lokasi Saya (Padang)',
      regency: 'Kota Padang',
      imageUrl: 'assets/images/gambar_asli/16_taplau_pantai_padang.jpg',
      entryFee: 'Gratis',
      center: LatLng(-0.9471, 100.4172),
    ),
    (
      id: 'dest_harau',
      name: 'Lembah Harau & Tebing Granit',
      regency: 'Lima Puluh Kota',
      imageUrl: 'assets/images/gambar_asli/03_lembah_harau_sarasah_bunta.jpg',
      entryFee: 'Rp 10.000',
      center: LatLng(-0.1025, 100.6710),
    ),
    (
      id: 'dest_nyarai',
      name: 'Hutan Gamaran & Air Terjun Nyarai',
      regency: 'Padang Pariaman',
      imageUrl: 'assets/images/gambar_asli/06_air_terjun_nyarai.jpg',
      entryFee: 'Rp 30.000',
      center: LatLng(-0.6590, 100.3260),
    ),
    (
      id: 'dest_silokek',
      name: 'Geopark Nasional Silokek',
      regency: 'Sijunjung',
      imageUrl: 'assets/images/gambar_asli/11_geopark_silokek.jpg',
      entryFee: 'Rp 10.000',
      center: LatLng(-0.6315, 100.9852),
    ),
    (
      id: 'dest_mandeh',
      name: 'Kawasan Kepulauan Mandeh',
      regency: 'Pesisir Selatan',
      imageUrl: 'assets/images/gambar_asli/08_kawasan_mandeh.jpg',
      entryFee: 'Rp 15.000',
      center: LatLng(-1.2015, 100.4180),
    ),
    (
      id: 'dest_maninjau',
      name: 'Danau Maninjau & Kelok 44',
      regency: 'Agam',
      imageUrl: 'assets/images/gambar_asli/10_danau_maninjau_kelok_44.jpg',
      entryFee: 'Gratis',
      center: LatLng(-0.3292, 100.1945),
    ),
  ];

  static const List<double> _radiusOptions =
      OfflineMapTileService.supportedRadiusOptionsKm;

  final List<Map<String, dynamic>> _offlineBundles = [
    {
      'id': 'dest-001',
      'name': 'Lembah Harau',
      'sizeMb': 4.2,
      'isDownloaded': true,
      'items': 'Peta Mikro + 5 Indikator Medan + Tarif Resmi Perda + Audio Pemandu',
      'syncedAt': 'Kemarin, 14:20',
    },
    {
      'id': 'dest-002',
      'name': 'Air Terjun Lubuk Nyarai',
      'sizeMb': 3.8,
      'isDownloaded': true,
      'items': 'Jalur Trekking Hutan Gamaran + Titik Posko Pokdarwis + Kontrak Tarif',
      'syncedAt': '3 hari lalu',
    },
    {
      'id': 'dest-003',
      'name': 'Geopark Nasional Silokek',
      'sizeMb': 5.1,
      'isDownloaded': false,
      'items': 'Peta Kawasan Ngalau + Panduan Batuan Purba Permian & Sinyal',
      'syncedAt': 'Belum diunduh',
    },
  ];

  @override
  void initState() {
    super.initState();
    _isAirplaneModeSimulated = _monitor.isSimulatedOffline;
    _tileService.addListener(_onServiceUpdated);
    _monitor.addListener(_onServiceUpdated);
    _tileService.refreshStats();
  }

  @override
  void dispose() {
    _tileService.removeListener(_onServiceUpdated);
    _monitor.removeListener(_onServiceUpdated);
    super.dispose();
  }

  void _onServiceUpdated() {
    if (!mounted) return;
    setState(() {
      _isAirplaneModeSimulated = _monitor.isSimulatedOffline;
    });
  }

  double get _totalDownloadedMb {
    double sum = _tileService.cachedTotalMb;
    for (final b in _offlineBundles) {
      if (b['isDownloaded'] == true) {
        sum += (b['sizeMb'] as double);
      }
    }
    return sum;
  }

  LatLng _activeAreaCenter() {
    if (_selectedAreaIdx == 0) {
      return _monitor.currentPosition;
    }
    return _osmAreas[_selectedAreaIdx].center;
  }

  Future<void> _downloadSelectedOsmMap() async {
    final area = _osmAreas[_selectedAreaIdx];
    final center = _activeAreaCenter();

    final saved = await _tileService.downloadRegionTiles(
      areaId: area.id,
      areaName: area.name,
      regency: area.regency,
      imageUrl: area.imageUrl,
      entryFee: area.entryFee,
      center: center,
      radiusKm: _selectedRadiusKm,
    );

    if (!mounted) return;
    final savedRecord = _tileService.findArea(area.id, areaName: area.name);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        content: Text(
          saved > 0
              ? 'Peta ${area.name} (${_selectedRadiusKm.toStringAsFixed(0)} km) tersimpan ($saved tile siap offline)!'
              : '${area.name} ditambahkan ke Peta Lokasi Offline Saya.',
        ),
        action: savedRecord != null
            ? SnackBarAction(
                label: 'Buka Peta',
                textColor: AppColors.goldSoft,
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          OfflineAreaMapViewerScreen(area: savedRecord),
                    ),
                  );
                },
              )
            : null,
      ),
    );
  }

  void _openOfflineMapPreview() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.78,
          decoration: const BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.warmBorder,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.map_rounded, color: AppColors.forest, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Peta Offline OpenStreetMap • GPS Satelit',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                  ),
                ],
              ),
              Text(
                '${_monitor.gpsNote} • ${_tileService.cachedTileCount} ubin OSM tersimpan',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SumbarRealMapWidget(
                  height: double.infinity,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _toggleDownload(int index) async {
    final bundle = _offlineBundles[index];
    final wasDownloaded = bundle['isDownloaded'] as bool;

    if (!wasDownloaded) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.forest,
          duration: const Duration(seconds: 2),
          content: Text('Mengunduh paket data offline ${bundle['name']}…'),
        ),
      );
      await _repository.getOfflineBundle(bundle['id'] as String);
    }

    if (!mounted) return;
    setState(() {
      bundle['isDownloaded'] = !wasDownloaded;
      bundle['syncedAt'] = !wasDownloaded ? 'Baru saja' : 'Belum diunduh';
    });
  }

  void _downloadAll() async {
    setState(() => _isDownloadingAll = true);
    for (final b in _offlineBundles) {
      await _repository.getOfflineBundle(b['id'] as String);
      b['isDownloaded'] = true;
      b['syncedAt'] = 'Baru saja';
    }
    if (!mounted) return;
    setState(() => _isDownloadingAll = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppColors.forest,
        content: Text('Seluruh paket data destinasi Blank Spot berhasil disimpan di HP!'),
      ),
    );
  }

  void _openOfflineDestination(String id) async {
    final dest = await _repository.getDestinationById(id);
    if (!mounted || dest == null) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DestinationDetailScreen(destination: dest),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final estimate = _tileService.estimateDownload(
      center: _activeAreaCenter(),
      radiusKm: _selectedRadiusKm,
    );

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: const Text('Kantong Offline (Mode Zero-Signal)'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          // 1. BANNER ZERO-SIGNAL / SIMULASI MODE PESAWAT (TERHUBUNG GLOBAL MONITOR)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _isAirplaneModeSimulated ? AppColors.coralTint : AppColors.sage,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _isAirplaneModeSimulated
                    ? AppColors.terracotta.withValues(alpha: 0.3)
                    : AppColors.forest.withValues(alpha: 0.15),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _isAirplaneModeSimulated
                          ? Icons.airplanemode_active_rounded
                          : Icons.signal_cellular_nodata_rounded,
                      color: _isAirplaneModeSimulated
                          ? AppColors.terracotta
                          : AppColors.forest,
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _isAirplaneModeSimulated
                            ? 'Simulasi Mode Pesawat (100% Luring Aktif)'
                            : 'Mode Zero-Signal (Area Blank Spot)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: _isAirplaneModeSimulated
                              ? AppColors.terracotta
                              : AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _isAirplaneModeSimulated
                      ? 'Koneksi internet dinonaktifkan. Peta Offline OSM & GPS satelit tetap berjalan otomatis agar Anda tidak tersesat.'
                      : 'Unduh peta OpenStreetMap per radius sebelum berangkat. Saat sinyal hilang, WISGO otomatis beralih ke Peta Offline sambil menjaga GPS satelit aktif.',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.ink,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      'Uji Mode Pesawat:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _isAirplaneModeSimulated
                            ? AppColors.terracotta
                            : AppColors.forest,
                      ),
                    ),
                    const Spacer(),
                    Switch(
                      value: _isAirplaneModeSimulated,
                      activeThumbColor: AppColors.terracotta,
                      onChanged: (val) {
                        setState(() => _isAirplaneModeSimulated = val);
                        _monitor.setSimulatedOffline(
                          val,
                          triggerAutoRedirect: true,
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor:
                                val ? AppColors.terracotta : AppColors.forest,
                            content: Text(
                              val
                                  ? 'Mode Pesawat Aktif: Peta Offline & GPS Satelit siaga…'
                                  : 'Kembali ke mode daring normal.',
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 1B. DAFTAR "PETA LOKASI OFFLINE SAYA" (HASIL SIMPAN DARI DETAIL WISATA & KANTONG OFFLINE)
          _buildSavedOfflineLocationsSection(),
          const SizedBox(height: 18),

          // 2. KARTU UNDUH PETA OFFLINE MAPBOX (RADIUS LUAS 5 / 15 / 30 / 50 KM)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppColors.forest.withValues(alpha: 0.20),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.sage,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.map_outlined,
                        color: AppColors.forest,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Unduh Peta Offline (${MapboxConfig.activeProviderLabel})',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          Text(
                            'Cakupan luas 5–50 km (kawasan wisata hingga lintas kabupaten)',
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
                const SizedBox(height: 14),

                // Pilih Wilayah / Titik Pusat Unduhan
                const Text(
                  'Area / Kawasan',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<int>(
                  initialValue: _selectedAreaIdx,
                  isExpanded: true,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: AppColors.creamSubtle,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.warmBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.warmBorder),
                    ),
                  ),
                  items: List.generate(_osmAreas.length, (i) {
                    return DropdownMenuItem<int>(
                      value: i,
                      child: Text(
                        _osmAreas[i].name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    );
                  }),
                  onChanged: _tileService.isDownloading
                      ? null
                      : (v) {
                          if (v != null) setState(() => _selectedAreaIdx = v);
                        },
                ),

                const SizedBox(height: 12),

                // Pilih Radius Unduhan (3 km / 5 km / 10 km)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Radius Peta',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      '~${estimate.tileCount} tile (±${estimate.estimatedMb.toStringAsFixed(1)} MB)',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: _radiusOptions.map((r) {
                    final active = _selectedRadiusKm == r;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: r == _radiusOptions.last ? 0 : 8,
                        ),
                        child: InkWell(
                          onTap: _tileService.isDownloading
                              ? null
                              : () => setState(() => _selectedRadiusKm = r),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: active ? AppColors.forest : AppColors.creamSubtle,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: active
                                    ? AppColors.forest
                                    : AppColors.warmBorder,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${r.toStringAsFixed(0)} km',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: active ? Colors.white : AppColors.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),

                const SizedBox(height: 14),

                // Indikator Progres Unduhan Real-Time (0% - 100%)
                if (_tileService.isDownloading) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Mengunduh ${_tileService.activeDownloadLabel}…',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${(_tileService.downloadProgress * 100).round()}% (${_tileService.downloadedInSession}/${_tileService.totalInSession})',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: _tileService.downloadProgress,
                      minHeight: 8,
                      backgroundColor: AppColors.sage,
                      color: AppColors.forest,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _tileService.cancelActiveDownload,
                      child: const Text(
                        'Batalkan Unduhan',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.danger,
                        ),
                      ),
                    ),
                  ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _downloadSelectedOsmMap,
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: Text(
                            'Unduh Peta (${_selectedRadiusKm.toStringAsFixed(0)} km)',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.forest,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _openOfflineMapPreview,
                        icon: const Icon(Icons.map_rounded, size: 16),
                        label: const Text(
                          'Buka Peta',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.forest,
                          side: const BorderSide(color: AppColors.sageBorder),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                if (_tileService.hasOfflineTiles) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sage.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: AppColors.forest,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '${_tileService.cachedTileCount} ubin OSM tersimpan (${_tileService.cachedTotalMb.toStringAsFixed(2)} MB)',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () async {
                            await _tileService.clearAllOfflineTiles();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Cache ubin peta OSM dibersihkan.'),
                              ),
                            );
                          },
                          child: const Text(
                            'Hapus',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 3. KARTU STATISTIK PENYIMPANAN MEMORI HP
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.ink.withValues(alpha: 0.06)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.forest.withValues(alpha: 0.12),
                  child: const Icon(
                    Icons.sd_storage_rounded,
                    color: AppColors.forest,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Penyimpanan Offline Terpakai',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                      Text(
                        '${_totalDownloadedMb.toStringAsFixed(1)} MB / 50.0 MB dialokasikan',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // 4. DAFTAR BUNDEL DESTINASI TERSIMPAN
          const Text(
            'Bundel Destinasi Tersimpan di Perangkat',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 12),

          ..._offlineBundles.asMap().entries.map((entry) {
            final idx = entry.key;
            final b = entry.value;
            final isDownloaded = b['isDownloaded'] as bool;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isDownloaded
                      ? AppColors.forest.withValues(alpha: 0.3)
                      : AppColors.ink.withValues(alpha: 0.06),
                  width: isDownloaded ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.ink.withValues(alpha: 0.02),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isDownloaded
                            ? Icons.check_circle
                            : Icons.cloud_download_outlined,
                        color: isDownloaded ? AppColors.success : AppColors.muted,
                        size: 24,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          b['name'] as String,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${b['sizeMb']} MB',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    b['items'] as String,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.ink,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Sinkronisasi: ${b['syncedAt']}',
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (isDownloaded)
                        OutlinedButton.icon(
                          onPressed: () =>
                              _openOfflineDestination(b['id'] as String),
                          icon: const Icon(Icons.open_in_new, size: 14),
                          label: const Text(
                            'Buka Offline',
                            style: TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.forest,
                            side: const BorderSide(color: AppColors.forest),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                        ),
                      TextButton.icon(
                        onPressed: () => _toggleDownload(idx),
                        icon: Icon(
                          isDownloaded
                              ? Icons.delete_outline
                              : Icons.download_rounded,
                          size: 15,
                          color: isDownloaded
                              ? Colors.red.shade600
                              : AppColors.forest,
                        ),
                        label: Text(
                          isDownloaded ? 'Hapus Cache' : 'Unduh Paket',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDownloaded
                                ? Colors.red.shade600
                                : AppColors.forest,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 16),

          // 5. TOMBOL UNDUH SEMUA BUNDEL (52PX)
          PillButton(
            text: _isDownloadingAll
                ? 'Mengunduh Semua…'
                : 'Unduh Semua Bundel Area Blank Spot',
            icon: const Icon(
              Icons.download_for_offline_outlined,
              color: Colors.white,
              size: 20,
            ),
            height: 52,
            onPressed: _isDownloadingAll ? null : _downloadAll,
          ),
        ],
        ),
      ),
    );
  }

  /// Layar 2: Daftar "Peta Lokasi Offline Saya" (tersinkron dengan tombol ⬇ di Detail Destinasi)
  Widget _buildSavedOfflineLocationsSection() {
    final areas = _tileService.downloadedAreas;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: areas.isNotEmpty
              ? AppColors.forest.withValues(alpha: 0.25)
              : AppColors.warmBorder,
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.offline_pin_rounded,
                size: 19,
                color: AppColors.forest,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Peta Lokasi Offline Saya (${areas.length})',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  MapboxConfig.hasValidToken ? 'Mapbox' : 'Siap Offline',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (areas.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.creamSubtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: const Text(
                'Belum ada lokasi yang disimpan. Ketuk ikon Simpan Offline (⬇) di halaman Detail Wisata mana saja atau unduh lewat form di bawah — semua lokasi tersimpan akan langsung muncul di sini.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.muted,
                  height: 1.45,
                ),
              ),
            )
          else
            ...areas.map((area) {
              return Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.creamSubtle,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.sageBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: SizedBox(
                            width: 52,
                            height: 52,
                            child: WisgoDestinationImage(
                              source: area.imageUrl,
                              destinationId: area.id,
                              destinationTitle: area.name,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      area.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.successBg,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      '✓ Siap',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.success,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Radius ${area.radiusKm.toStringAsFixed(0)} km • ${area.tileCount} tile • ${area.sizeMb.toStringAsFixed(1)} MB',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.forest,
                                ),
                              ),
                              Text(
                                '${area.regency} • Tiket ${area.entryFee}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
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
                            height: 36,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        OfflineAreaMapViewerScreen(area: area),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.map_rounded, size: 15),
                              label: const Text(
                                'Buka Peta',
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
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        SizedBox(
                          height: 36,
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => DestinationDetailScreen(
                                    destination: area.toDestinationModel(),
                                  ),
                                ),
                              );
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.forest,
                              backgroundColor: Colors.white,
                              side: const BorderSide(
                                color: AppColors.sageBorder,
                              ),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text(
                              'Detail',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: IconButton(
                            tooltip: 'Hapus Peta Offline',
                            padding: EdgeInsets.zero,
                            onPressed: () =>
                                _tileService.removeSavedArea(area.id),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: AppColors.danger,
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: AppColors.warmBorder),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
