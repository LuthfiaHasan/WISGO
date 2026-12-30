import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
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

  static const List<double> _radiusOptions =
      OfflineMapTileService.supportedRadiusOptionsKm;

  List<OfflineRegionPreset> get _presets => _tileService.regionPresets;

  int get _safeSelectedIdx {
    if (_presets.isEmpty) return 0;
    return _selectedAreaIdx.clamp(0, _presets.length - 1);
  }

  @override
  void initState() {
    super.initState();
    _isAirplaneModeSimulated = _monitor.isOffline;
    _tileService.addListener(_onServiceUpdated);
    _monitor.addListener(_onServiceUpdated);
    _monitor.ensureStarted();
    _tileService.initializeAndSync();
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

  String _styleLabel(OfflineMapStyle style) {
    switch (style) {
      case OfflineMapStyle.jalan:
        return AppLocale.tr(style.label, 'Street');
      case OfflineMapStyle.medan:
        return AppLocale.tr(style.label, 'Terrain');
      case OfflineMapStyle.satelit:
        return AppLocale.tr(style.label, 'Satellite');
    }
  }

  String _stylesLabel(DownloadedMapArea area) =>
      area.effectiveStyles.map(_styleLabel).join(' • ');

  String _radiusScopeLabel(double radiusKm) {
    if (!AppLocale.isEn) {
      return OfflineMapTileService.radiusScopeLabel(radiusKm);
    }
    if (radiusKm <= 5) return 'Tourist Area (Full Detail)';
    if (radiusKm <= 15) return 'District & Access Roads';
    if (radiusKm <= 30) return '1 Regency / Tourist Corridor';
    if (radiusKm <= 50) return 'Cross-City / Long Route';
    return 'Multiple Cities / Wide Area';
  }

  String _presetDisplayName(OfflineRegionPreset preset) {
    if (!preset.isCurrentLocationPreset) return preset.name;
    switch (_monitor.gpsStatus) {
      case GpsFixStatus.locked:
        return AppLocale.tr(
          'Sekitar Lokasi Saya (GPS Aktif)',
          'Around My Location (GPS Active)',
        );
      case GpsFixStatus.lastKnown:
        return AppLocale.tr(
          'Sekitar Lokasi Saya (Posisi Terakhir)',
          'Around My Location (Last Position)',
        );
      case GpsFixStatus.simulated:
        return AppLocale.tr(
          'Sekitar Lokasi Saya (Simulasi Padang)',
          'Around My Location (Padang Sim)',
        );
      case GpsFixStatus.searching:
      case GpsFixStatus.permissionDenied:
      case GpsFixStatus.serviceDisabled:
        return AppLocale.tr(
          'Sekitar Lokasi Saya (GPS)',
          'Around My Location (GPS)',
        );
    }
  }

  LatLng _activeAreaCenter() {
    final preset = _presets[_safeSelectedIdx];
    if (preset.isCurrentLocationPreset) {
      return _monitor.currentPosition;
    }
    return preset.center;
  }

  Future<void> _openRegionDropdownSheet() async {
    String query = '';
    final pickedIndex = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final q = query.trim().toLowerCase();
            final filteredIndices = <int>[];
            for (int i = 0; i < _presets.length; i++) {
              final item = _presets[i];
              final displayName = _presetDisplayName(item);
              if (q.isEmpty ||
                  displayName.toLowerCase().contains(q) ||
                  item.regency.toLowerCase().contains(q) ||
                  item.category.toLowerCase().contains(q)) {
                filteredIndices.add(i);
              }
            }

            final maxH = MediaQuery.of(ctx).size.height * 0.72;
            return Container(
              constraints: BoxConstraints(maxHeight: maxH),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.warmBorder,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 14, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppLocale.tr(
                                    'Pilih Wilayah / Destinasi',
                                    'Select Area / Destination',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  AppLocale.tr(
                                    'Menampilkan destinasi aktif yang telah terdaftar di WISGO',
                                    'Showing active destinations registered in WISGO',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            icon: const Icon(
                              Icons.close_rounded,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: TextField(
                        onChanged: (v) => setSheetState(() => query = v),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.ink,
                        ),
                        decoration: InputDecoration(
                          hintText: AppLocale.tr(
                            'Cari nama destinasi atau kabupaten...',
                            'Search destination or regency...',
                          ),
                          hintStyle: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: AppColors.forest,
                          ),
                          filled: true,
                          fillColor: AppColors.cream,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.warmBorder,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.warmBorder,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.forest,
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: AppColors.warmBorder),
                    Flexible(
                      child: filteredIndices.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(28),
                              child: Text(
                                AppLocale.tr(
                                  'Destinasi tidak ditemukan untuk kata kunci tersebut.',
                                  'No destinations match your search.',
                                ),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.muted,
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                              itemCount: filteredIndices.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (_, idx) {
                                final realIdx = filteredIndices[idx];
                                final item = _presets[realIdx];
                                final displayName = _presetDisplayName(item);
                                final isSelected = _safeSelectedIdx == realIdx;
                                final alreadySaved =
                                    _tileService.isAreaDownloaded(
                                  item.id,
                                  areaName: displayName,
                                  center: item.center,
                                );
                                return Material(
                                  color: isSelected
                                      ? AppColors.sage.withValues(alpha: 0.7)
                                      : AppColors.cream.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(14),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () =>
                                        Navigator.pop(sheetCtx, realIdx),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 11,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: isSelected
                                              ? AppColors.forest
                                              : AppColors.warmBorder,
                                          width: isSelected ? 1.3 : 1.0,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            item.isCurrentLocationPreset
                                                ? Icons.my_location_rounded
                                                : (alreadySaved
                                                    ? Icons.offline_pin_rounded
                                                    : Icons.place_outlined),
                                            size: 19,
                                            color: item.isCurrentLocationPreset
                                                ? const Color(0xFF2563EB)
                                                : AppColors.forest,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  displayName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: isSelected
                                                        ? FontWeight.w800
                                                        : FontWeight.w700,
                                                    color: AppColors.ink,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  item.isCurrentLocationPreset
                                                      ? AppLocale.tr(
                                                          'Gunakan koordinat GPS posisi Anda',
                                                          'Use your current GPS coordinates',
                                                        )
                                                      : '${item.regency} • ${AppLocale.translateCategory(item.category)}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: AppColors.muted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (alreadySaved) ...[
                                            const SizedBox(width: 6),
                                            const Icon(
                                              Icons.check_circle_rounded,
                                              size: 16,
                                              color: AppColors.success,
                                            ),
                                          ] else if (isSelected) ...[
                                            const SizedBox(width: 6),
                                            const Icon(
                                              Icons.radio_button_checked_rounded,
                                              size: 17,
                                              color: AppColors.forest,
                                            ),
                                          ],
                                        ],
                                      ),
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
          },
        );
      },
    );

    if (pickedIndex != null && mounted) {
      final item = _presets[pickedIndex.clamp(0, _presets.length - 1)];
      setState(() {
        _selectedAreaIdx = pickedIndex;
        if (!item.isCurrentLocationPreset) {
          _selectedRadiusKm = item.defaultRadiusKm;
        }
      });
    }
  }

  Future<void> _startMapDownload() async {
    final area = _presets[_safeSelectedIdx];
    if (area.isCurrentLocationPreset && !_monitor.hasRealOrCachedFix) {
      await _monitor.refreshLocationNow(requestPermission: true);
    }
    final center = _activeAreaCenter();
    final resolvedName = _presetDisplayName(area);

    final savedCount = await _tileService.downloadRegionTiles(
      areaId: area.id,
      areaName: resolvedName,
      regency: area.isCurrentLocationPreset
          ? '${center.latitude.toStringAsFixed(4)}, ${center.longitude.toStringAsFixed(4)}'
          : area.regency,
      category: area.category,
      description: area.description,
      imageUrl: area.imageUrl,
      entryFee: area.entryFee,
      center: center,
      radiusKm: _selectedRadiusKm,
      styles: Set<OfflineMapStyle>.from(_selectedStyles),
    );

    if (!mounted) return;
    final styleText = _selectedStyles.map(_styleLabel).join(' + ');
    final msg = savedCount > 0
        ? AppLocale.tr(
            'Peta area "$resolvedName" (Radius ${_selectedRadiusKm.toStringAsFixed(0)} km • $styleText • $savedCount ubin) siap digunakan offline!',
            'Map "$resolvedName" (Radius ${_selectedRadiusKm.toStringAsFixed(0)} km • $styleText • $savedCount tiles) is ready offline!',
          )
        : AppLocale.tr('Unduhan peta dihentikan.', 'Map download stopped.');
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

  Future<void> _downloadCloudRestoredArea(DownloadedMapArea area) async {
    final savedCount = await _tileService.downloadTilesForCloudArea(area);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: savedCount > 0 ? AppColors.forest : AppColors.muted,
        behavior: SnackBarBehavior.floating,
        content: Text(
          savedCount > 0
              ? AppLocale.tr(
                  'Tile "${area.name}" ($savedCount ubin) siap digunakan tanpa sinyal di HP ini!',
                  'Tiles for "${area.name}" ($savedCount tiles) are ready offline on this device!',
                )
              : AppLocale.tr(
                  'Unduhan tile dihentikan.',
                  'Tile download stopped.',
                ),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Future<void> _clearOfflineMapCache() async {
    await _tileService.clearAllOfflineTiles();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.ink,
        behavior: SnackBarBehavior.floating,
        content: Text(
          AppLocale.tr(
            'Seluruh peta offline di perangkat berhasil dibersihkan.',
            'All offline maps on this device have been cleared.',
          ),
        ),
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
                  Expanded(
                    child: Text(
                      AppLocale.tr(
                        'Pratinjau Peta Offline & GPS Satelit',
                        'Offline Map & Satellite GPS Preview',
                      ),
                      style: const TextStyle(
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
                '${_monitor.gpsNote} • ${_tileService.cachedTileCount} ${AppLocale.tr('ubin tersimpan', 'tiles saved')}',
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
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            AppLocale.tr(
              'Kantong Offline (Mode Zero-Signal)',
              'Offline Pocket (Zero-Signal Mode)',
            ),
          ),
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
                              ? AppLocale.tr(
                                  'Simulasi Mode Pesawat (100% Luring Aktif)',
                                  'Airplane Mode Simulation (100% Offline)',
                                )
                              : AppLocale.tr(
                                  'Mode Zero-Signal (Area Blank Spot)',
                                  'Zero-Signal Mode (Blank Spot Area)',
                                ),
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
                        ? AppLocale.tr(
                            'Koneksi internet dinonaktifkan. Peta Offline tersimpan & GPS satelit tetap berjalan otomatis agar Anda tidak tersesat.',
                            'Internet disabled. Saved Offline Maps & satellite GPS keep running automatically so you never get lost.',
                          )
                        : AppLocale.tr(
                            'Unduh peta wilayah (5–100 km) sebelum berangkat. Saat sinyal hilang, WISGO otomatis membuka Peta Offline bersama GPS satelit.',
                            'Download area maps (5–100 km) before departure. When signal drops, WISGO automatically opens Offline Maps with satellite GPS.',
                          ),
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
                        AppLocale.tr(
                          'Uji Mode Pesawat:',
                          'Test Airplane Mode:',
                        ),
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
                                    ? AppLocale.tr(
                                        'Mode Pesawat Aktif: Peta Offline & GPS Satelit siaga…',
                                        'Airplane Mode On: Offline Map & Satellite GPS ready…',
                                      )
                                    : AppLocale.tr(
                                        'Kembali ke mode daring normal.',
                                        'Returned to normal online mode.',
                                      ),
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

            // 2B. PENGATURAN PEMICU & UNDUH OTOMATIS SEBELUM MASUK RADIUS BLANK SPOT
            _buildBlankSpotPrefetchSettingsCard(),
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
                            Text(
                              AppLocale.tr(
                                'Unduh Peta Offline Baru',
                                'Download New Offline Map',
                              ),
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            Text(
                              '${MapboxConfig.activeProviderLabel} • ${AppLocale.tr('Cakupan luas 5–100 km', 'Wide coverage 5–100 km')}',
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

                  // Pilih Lokasi / Wilayah (Dropdown dengan Pencarian dari Destinasi Terdaftar)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppLocale.tr(
                            '1. Pilih Wilayah / Destinasi',
                            '1. Select Area / Destination',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${(_presets.length - 1).clamp(0, 999)} ${AppLocale.tr('destinasi', 'places')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.forest,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Builder(
                    builder: (context) {
                      final selected = _presets[_safeSelectedIdx];
                      final selectedName = _presetDisplayName(selected);
                      final selectedSaved = _tileService.isAreaDownloaded(
                        selected.id,
                        areaName: selectedName,
                        center: selected.center,
                      );
                      return InkWell(
                        key: const Key('btn_offline_region_dropdown'),
                        onTap: _tileService.isDownloading
                            ? null
                            : _openRegionDropdownSheet,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.cream,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.sageBorder,
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: selected.isCurrentLocationPreset
                                      ? const Color(0xFFDBEAFE)
                                      : AppColors.sage,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  selected.isCurrentLocationPreset
                                      ? Icons.my_location_rounded
                                      : (selectedSaved
                                          ? Icons.offline_pin_rounded
                                          : Icons.place_rounded),
                                  size: 18,
                                  color: selected.isCurrentLocationPreset
                                      ? const Color(0xFF2563EB)
                                      : AppColors.forest,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      selectedName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      selected.isCurrentLocationPreset
                                          ? AppLocale.tr(
                                              'Koordinat GPS perangkat saat ini',
                                              'Current device GPS coordinates',
                                            )
                                          : '${selected.regency} • ${AppLocale.translateCategory(selected.category)}',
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
                              if (selectedSaved) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.sage,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    AppLocale.tr('Tersimpan', 'Saved'),
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.forest,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 22,
                                color: AppColors.forest,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 14),

                  // Pilih Radius (5 / 15 / 30 / 50 / 100 km)
                  Text(
                    AppLocale.tr(
                      '2. Pilih Radius Cakupan Peta',
                      '2. Select Map Coverage Radius',
                    ),
                    style: const TextStyle(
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppLocale.tr(
                            '3. Pilih Gaya Peta Offline',
                            '3. Select Offline Map Style',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      Text(
                        AppLocale.tr(
                          'Bisa pilih 1–3 gaya',
                          'Choose 1–3 styles',
                        ),
                        style: const TextStyle(
                          fontSize: 11,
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
                                      _styleLabel(style),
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
                                _radiusScopeLabel(_selectedRadiusKm),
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
                          AppLocale.tr(
                            'Zoom z${estimate.minZoom}–z${estimate.maxZoom} • ±${estimate.tileCount} tile • Estimasi ${estimate.estimatedMb.toStringAsFixed(1)} MB',
                            'Zoom z${estimate.minZoom}–z${estimate.maxZoom} • ±${estimate.tileCount} tiles • Est. ${estimate.estimatedMb.toStringAsFixed(1)} MB',
                          ),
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
                            AppLocale.tr(
                              'Mengunduh ${_tileService.activeDownloadLabel}…',
                              'Downloading ${_tileService.activeDownloadLabel}…',
                            ),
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
                                  ? AppLocale.tr(
                                      'Hentikan Unduhan',
                                      'Stop Download',
                                    )
                                  : AppLocale.tr(
                                      'Unduh Peta (${_selectedRadiusKm.toStringAsFixed(0)} km)',
                                      'Download Map (${_selectedRadiusKm.toStringAsFixed(0)} km)',
                                    ),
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
                          label: Text(
                            AppLocale.tr('Lihat Peta', 'View Map'),
                            style: const TextStyle(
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

  /// Kartu pengaturan pemicu & unduh otomatis sebelum masuk radius area Blank Spot.
  Widget _buildBlankSpotPrefetchSettingsCard() {
    final enabled = _tileService.blankSpotPrefetchEnabled;
    final autoSilent = _tileService.blankSpotAutoDownloadSilent;
    final triggerKm = _tileService.blankSpotTriggerRadiusKm;
    final downloadKm = _tileService.blankSpotDefaultDownloadRadiusKm;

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
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.radar_rounded,
                  color: Color(0xFFB45309),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Pemicu Sebelum Masuk Blank Spot',
                        'Blank Spot Approach Trigger',
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      AppLocale.tr(
                        'Hanya aktif untuk wisata Blank Spot / Sinyal Lemah',
                        'Active only for Blank Spot / Weak Signal areas',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: enabled,
                activeThumbColor: AppColors.forest,
                onChanged: (val) =>
                    _tileService.updateBlankSpotPrefetchSettings(enabled: val),
              ),
            ],
          ),
          if (enabled) ...[
            const SizedBox(height: 12),
            Text(
              AppLocale.tr(
                'Aktif saat jarak menuju area blank spot:',
                'Trigger when approaching blank spot:',
              ),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: OfflineMapTileService.supportedBlankSpotTriggerRadiiKm
                  .map((km) {
                final active = triggerKm == km;
                return InkWell(
                  onTap: () => _tileService.updateBlankSpotPrefetchSettings(
                    triggerRadiusKm: km,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6.5,
                    ),
                    decoration: BoxDecoration(
                      color: active ? AppColors.forest : AppColors.cream,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: active ? AppColors.forest : AppColors.warmBorder,
                      ),
                    ),
                    child: Text(
                      '≤ ${km.toStringAsFixed(0)} km',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: active ? Colors.white : AppColors.ink,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 11),
            Text(
              AppLocale.tr(
                'Radius cakupan peta yang disiapkan:',
                'Prepared map coverage radius:',
              ),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: const [5.0, 15.0, 30.0, 50.0].map((km) {
                final active = downloadKm == km;
                return InkWell(
                  onTap: () => _tileService.updateBlankSpotPrefetchSettings(
                    defaultDownloadRadiusKm: km,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6.5,
                    ),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFF1D4ED8) : AppColors.cream,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: active
                            ? const Color(0xFF1D4ED8)
                            : AppColors.warmBorder,
                      ),
                    ),
                    child: Text(
                      '${km.toStringAsFixed(0)} km',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: active ? Colors.white : AppColors.ink,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.creamSubtle,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocale.tr(
                            'Unduh Otomatis Langsung',
                            'Silent Auto-Download',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          autoSilent
                              ? AppLocale.tr(
                                  'Aktif: langsung unduh peta ${downloadKm.toStringAsFixed(0)} km otomatis saat jarak ≤ ${triggerKm.toStringAsFixed(0)} km.',
                                  'On: auto-download ${downloadKm.toStringAsFixed(0)} km map when within ≤ ${triggerKm.toStringAsFixed(0)} km.',
                                )
                              : AppLocale.tr(
                                  'Nonaktif: munculkan konfirmasi 1-klik saat jarak ≤ ${triggerKm.toStringAsFixed(0)} km.',
                                  'Off: show 1-tap prompt when within ≤ ${triggerKm.toStringAsFixed(0)} km.',
                                ),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: autoSilent,
                    activeThumbColor: AppColors.terracotta,
                    onChanged: (val) =>
                        _tileService.updateBlankSpotPrefetchSettings(
                      autoDownloadSilent: val,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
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
                    Text(
                      AppLocale.tr(
                        'Peta Lokasi Offline Saya',
                        'My Offline Area Maps',
                      ),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      areas.isEmpty
                          ? AppLocale.tr(
                              'Belum ada peta yang diunduh di perangkat ini',
                              'No maps downloaded on this device yet',
                            )
                          : AppLocale.tr(
                              '${areas.length} lokasi tersimpan • ${usedMb.toStringAsFixed(1)} MB di memori HP',
                              '${areas.length} saved areas • ${usedMb.toStringAsFixed(1)} MB on device',
                            ),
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
                  child: Text(
                    AppLocale.tr('Hapus Semua', 'Clear All'),
                    style: const TextStyle(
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
              child: Column(
                children: [
                  const Icon(
                    Icons.map_outlined,
                    size: 28,
                    color: AppColors.muted,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    AppLocale.tr(
                      'Belum Ada Peta Offline Tersimpan',
                      'No Saved Offline Maps Yet',
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppLocale.tr(
                      'Unduh peta wilayah di bawah (radius 5–100 km) atau klik tombol "Simpan Offline" di halaman Detail Wisata. Semua hasil unduhan akan muncul di sini.',
                      'Download an area map below (5–100 km radius) or tap "Save Offline" on a Destination page. All downloads appear here.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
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
                                            color: area.needsLocalDownload
                                                ? const Color(0xFFFEF3C7)
                                                : AppColors.successBg,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            area.needsLocalDownload
                                                ? '☁ Cloud'
                                                : (area.syncedToBackend
                                                    ? AppLocale.tr(
                                                        '✓ Siap • Cloud',
                                                        '✓ Ready • Cloud',
                                                      )
                                                    : AppLocale.tr(
                                                        '✓ Siap',
                                                        '✓ Ready',
                                                      )),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: area.needsLocalDownload
                                                  ? const Color(0xFFB45309)
                                                  : AppColors.success,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      area.needsLocalDownload
                                          ? AppLocale.tr(
                                              'Radius ${area.radiusKm.toStringAsFixed(0)} km • Belum diunduh di HP ini',
                                              'Radius ${area.radiusKm.toStringAsFixed(0)} km • Not downloaded on this device',
                                            )
                                          : 'Radius ${area.radiusKm.toStringAsFixed(0)} km • ${_stylesLabel(area)} • ${area.sizeMb.toStringAsFixed(1)} MB',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: area.needsLocalDownload
                                            ? const Color(0xFFB45309)
                                            : AppColors.forest,
                                      ),
                                    ),
                                    Text(
                                      '${area.regency} • ${AppLocale.tr('Tiket', 'Ticket')} ${area.entryFee}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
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
                                    onPressed: area.needsLocalDownload
                                        ? (_tileService.isDownloading
                                            ? null
                                            : () =>
                                                _downloadCloudRestoredArea(area))
                                        : () {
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
                                    icon: Icon(
                                      area.needsLocalDownload
                                          ? Icons.cloud_download_rounded
                                          : Icons.map_rounded,
                                      size: 15,
                                    ),
                                    label: Text(
                                      area.needsLocalDownload
                                          ? AppLocale.tr(
                                              'Unduh Tile di HP Ini',
                                              'Download Tiles Here',
                                            )
                                          : AppLocale.tr(
                                              'Buka Peta Offline',
                                              'Open Offline Map',
                                            ),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: area.needsLocalDownload
                                          ? AppColors.terracotta
                                          : AppColors.forest,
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
                                  tooltip: AppLocale.tr(
                                    'Hapus Peta Offline',
                                    'Delete Offline Map',
                                  ),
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
