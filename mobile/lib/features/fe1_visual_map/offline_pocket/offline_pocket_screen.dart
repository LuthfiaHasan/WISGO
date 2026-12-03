import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/config/mapbox_config.dart';
import '../../../core/services/network_gps_monitor_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/wisgo_destination_image.dart';
import '../destination_detail/destination_detail_screen.dart';
import '../map_explore_shunlu/widgets/sumbar_real_map_widget.dart';
import 'services/offline_map_tile_service.dart';
import 'widgets/offline_area_map_viewer_screen.dart';

/// Modul FE-1: Mode Zero-Signal / Kantong Offline (Pilar 7)
///
/// Disusun ringkas dan jujur dalam 3 bagian jelas tanpa bundel duplikat:
/// 1. Banner Uji Mode Pesawat / Zero-Signal (terhubung `NetworkGpsMonitorService`)
/// 2. **Peta Lokasi Offline Saya** — satu-satunya daftar peta yang benar-benar sudah
///    diunduh di perangkat (baik dari Detail Wisata `Simpan Offline` maupun dari layar ini)
/// 3. **Unduh Peta Offline Baru** — pilih lokasi & radius luas (`5 / 15 / 30 / 50 / 100 km`)
class OfflinePocketScreen extends StatefulWidget {
  const OfflinePocketScreen({super.key});

  @override
  State<OfflinePocketScreen> createState() => _OfflinePocketScreenState();
}

class _OfflinePocketScreenState extends State<OfflinePocketScreen> {
  final OfflineMapTileService _tileService = OfflineMapTileService.instance;
  final NetworkGpsMonitorService _monitor = NetworkGpsMonitorService.instance;

  bool _isAirplaneModeSimulated = false;
  int _selectedAreaIdx = 1;
  double _selectedRadiusKm = 15.0;
  final Set<OfflineMapStyle> _selectedStyles = <OfflineMapStyle>{
    OfflineMapStyle.medan,
  };

  void _toggleStyle(OfflineMapStyle style) {
    if (_tileService.isDownloading) return;
    setState(() {
      if (_selectedStyles.contains(style)) {
        if (_selectedStyles.length > 1) {
          _selectedStyles.remove(style);
        }
      } else {
        _selectedStyles.add(style);
      }
    });
  }

  static const List<
      ({
        String id,
        String name,
        String regency,
        String imageUrl,
        String entryFee,
        LatLng center,
      })> _downloadPresets = [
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

  @override
  void initState() {
    super.initState();
    _isAirplaneModeSimulated = _monitor.isOffline;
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
      _isAirplaneModeSimulated = _monitor.isOffline;
    });
  }

  LatLng _activeAreaCenter() {
    if (_selectedAreaIdx == 0) {
      return _monitor.currentPosition;
    }
    return _downloadPresets[_selectedAreaIdx].center;
  }

  Future<void> _startMapDownload() async {
    final area = _downloadPresets[_selectedAreaIdx];
    final center = _activeAreaCenter();

    final savedCount = await _tileService.downloadRegionTiles(
      areaId: area.id,
      areaName: area.name,
      regency: area.regency,
      imageUrl: area.imageUrl,
      entryFee: area.entryFee,
      center: center,
      radiusKm: _selectedRadiusKm,
      styles: Set<OfflineMapStyle>.from(_selectedStyles),
    );

    if (!mounted) return;
    final msg = savedCount > 0
        ? 'Peta "${area.name}" (${_selectedRadiusKm.toStringAsFixed(0)} km, $savedCount ubin) berhasil disimpan di perangkat!'
        : 'Unduhan peta dihentikan.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: savedCount > 0 ? AppColors.forest : AppColors.muted,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(
          msg,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Future<void> _clearOfflineMapCache() async {
    await _tileService.clearAllOfflineTiles();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AppColors.ink,
        behavior: SnackBarBehavior.floating,
        content: Text('Seluruh peta offline di perangkat berhasil dibersihkan.'),
      ),
    );
  }

  void _openOfflineMapPreviewSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.78,
          decoration: const BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  const Icon(
                    Icons.map_rounded,
                    color: AppColors.forest,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Pratinjau Peta Offline & GPS Satelit',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
              Text(
                '${_monitor.gpsNote} • ${_tileService.cachedTileCount} ubin tersimpan',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              const Expanded(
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

  @override
  Widget build(BuildContext context) {
    final estimate = _tileService.estimateDownload(
      center: _activeAreaCenter(),
      radiusKm: _selectedRadiusKm,
      styles: _selectedStyles,
    );

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text('Kantong Offline (Mode Zero-Signal)'),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. BANNER ZERO-SIGNAL / SIMULASI MODE PESAWAT
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _isAirplaneModeSimulated
                    ? AppColors.coralTint
                    : AppColors.sage,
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
                        size: 26,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _isAirplaneModeSimulated
                              ? 'Simulasi Mode Pesawat (100% Luring Aktif)'
                              : 'Mode Zero-Signal (Area Blank Spot)',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: _isAirplaneModeSimulated
                                ? AppColors.terracotta
                                : AppColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    _isAirplaneModeSimulated
                        ? 'Koneksi internet dinonaktifkan. Peta Offline tersimpan & GPS satelit tetap berjalan otomatis agar Anda tidak tersesat.'
                        : 'Unduh peta wilayah (5–100 km) sebelum berangkat. Saat sinyal hilang, WISGO otomatis membuka Peta Offline bersama GPS satelit.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.ink,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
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

            // 2. SATU-SATUNYA DAFTAR PETA TERSIMPAN DI PERANGKAT (JUJUR & NYATA)
            _buildSavedOfflineLocationsSection(),
            const SizedBox(height: 18),

            // 3. KARTU UNDUH PETA OFFLINE BARU (RADIUS 5 – 100 KM)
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
                          Icons.download_for_offline_rounded,
                          color: AppColors.forest,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Unduh Peta Offline Baru',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            Text(
                              '${MapboxConfig.activeProviderLabel} • Cakupan luas 5–100 km',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.2,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Pilih Lokasi / Wilayah
                  const Text(
                    '1. Pilih Wilayah / Destinasi',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: List.generate(_downloadPresets.length, (i) {
                      final active = _selectedAreaIdx == i;
                      final item = _downloadPresets[i];
                      final alreadySaved = _tileService.isAreaDownloaded(
                        item.id,
                        areaName: item.name,
                      );
                      return InkWell(
                        onTap: _tileService.isDownloading
                            ? null
                            : () => setState(() => _selectedAreaIdx = i),
                        borderRadius: BorderRadius.circular(999),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6.5,
                          ),
                          decoration: BoxDecoration(
                            color: active ? AppColors.forest : AppColors.cream,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: active
                                  ? AppColors.forest
                                  : AppColors.warmBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (alreadySaved) ...[
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 13,
                                  color: active
                                      ? AppColors.goldSoft
                                      : AppColors.success,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.2,
                                    fontWeight: FontWeight.w700,
                                    color: active ? Colors.white : AppColors.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 14),

                  // Pilih Radius (5 / 15 / 30 / 50 / 100 km)
                  const Text(
                    '2. Pilih Radius Cakupan Peta',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: _radiusOptions.map((km) {
                      final active = _selectedRadiusKm == km;
                      return InkWell(
                        onTap: _tileService.isDownloading
                            ? null
                            : () => setState(() => _selectedRadiusKm = km),
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: active ? AppColors.forest : AppColors.cream,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: active
                                  ? AppColors.forest
                                  : AppColors.warmBorder,
                            ),
                          ),
                          child: Text(
                            '${km.toStringAsFixed(0)} km',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: active ? Colors.white : AppColors.ink,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // 3. Pilih Gaya Peta Offline (Default ringan: Medan; bisa pilih 1–3 gaya)
                  const Row(
                    children: [
                      Expanded(
                        child: Text(
                          '3. Pilih Gaya Peta Offline',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      Text(
                        'Bisa pilih 1–3 gaya',
                        style: TextStyle(
                          fontSize: 10.8,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: OfflineMapStyle.values.map((style) {
                      final active = _selectedStyles.contains(style);
                      final isLast = style == OfflineMapStyle.values.last;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: isLast ? 0 : 7),
                          child: InkWell(
                            onTap: _tileService.isDownloading
                                ? null
                                : () => _toggleStyle(style),
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: active ? AppColors.sage : AppColors.cream,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: active
                                      ? AppColors.forest
                                      : AppColors.warmBorder,
                                  width: active ? 1.3 : 1.0,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    active
                                        ? Icons.check_circle_rounded
                                        : style.icon,
                                    size: 14,
                                    color: active
                                        ? AppColors.forest
                                        : AppColors.muted,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      style.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: active
                                            ? AppColors.forest
                                            : AppColors.ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),

                  // Ringkasan Estimasi
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: AppColors.creamSubtle,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.radar_rounded,
                              size: 14,
                              color: AppColors.forest,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                OfflineMapTileService.radiusScopeLabel(
                                  _selectedRadiusKm,
                                ),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Zoom z${estimate.minZoom}–z${estimate.maxZoom} • ±${estimate.tileCount} tile • Estimasi ${estimate.estimatedMb.toStringAsFixed(1)} MB',
                          style: const TextStyle(
                            fontSize: 11.2,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Progress Bar Real-Time saat Unduhan Berjalan
                  if (_tileService.isDownloading) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: _tileService.downloadProgress.clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: AppColors.sage,
                        color: AppColors.forest,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Mengunduh ${_tileService.activeDownloadLabel}…',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.2,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                        ),
                        Text(
                          '${(_tileService.downloadProgress * 100).round()}% (${_tileService.downloadedInSession}/${_tileService.totalInSession})',
                          style: const TextStyle(
                            fontSize: 11.2,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: ElevatedButton.icon(
                            onPressed: _tileService.isDownloading
                                ? _tileService.cancelActiveDownload
                                : _startMapDownload,
                            icon: Icon(
                              _tileService.isDownloading
                                  ? Icons.stop_circle_outlined
                                  : Icons.download_rounded,
                              size: 18,
                            ),
                            label: Text(
                              _tileService.isDownloading
                                  ? 'Hentikan Unduhan'
                                  : 'Unduh Peta (${_selectedRadiusKm.toStringAsFixed(0)} km)',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _tileService.isDownloading
                                  ? AppColors.danger
                                  : AppColors.forest,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed: _openOfflineMapPreviewSheet,
                          icon: const Icon(Icons.map_outlined, size: 17),
                          label: const Text(
                            'Lihat Peta',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.forest,
                            side: const BorderSide(color: AppColors.sageBorder),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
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
  }

  /// Satu-satunya daftar lokasi yang benar-benar sudah tersimpan offline di perangkat.
  Widget _buildSavedOfflineLocationsSection() {
    final areas = _tileService.downloadedAreas;
    final usedMb = _tileService.cachedTotalMb;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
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
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.offline_pin_rounded,
                  color: AppColors.forest,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Peta Lokasi Offline Saya',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      areas.isEmpty
                          ? 'Belum ada peta yang diunduh di perangkat ini'
                          : '${areas.length} lokasi tersimpan • ${usedMb.toStringAsFixed(1)} MB di memori HP',
                      style: const TextStyle(
                        fontSize: 11.2,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (areas.isNotEmpty || _tileService.cachedTileCount > 0)
                TextButton(
                  onPressed: _clearOfflineMapCache,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Hapus Semua',
                    style: TextStyle(
                      fontSize: 11.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (areas.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.creamSubtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.map_outlined,
                    size: 28,
                    color: AppColors.muted,
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Belum Ada Peta Offline Tersimpan',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Unduh peta wilayah di bawah (radius 5–100 km) atau klik tombol "Simpan Offline" di halaman Detail Wisata. Semua hasil unduhan akan muncul di sini.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            )
          else
            ...areas.map((area) {
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppColors.creamSubtle,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.sageBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => DestinationDetailScreen(
                            destination: area.toDestinationModel(),
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(11),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: SizedBox(
                                  width: 54,
                                  height: 54,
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
                                        const SizedBox(width: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.successBg,
                                            borderRadius:
                                                BorderRadius.circular(999),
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
                                              OfflineAreaMapViewerScreen(
                                            area: area,
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.map_rounded,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'Buka Peta Offline',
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
                                    side: const BorderSide(
                                      color: AppColors.warmBorder,
                                    ),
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
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
