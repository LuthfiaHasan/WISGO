import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import '../../../../core/config/mapbox_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../models/destination_model.dart';
import '../offline_pocket_screen.dart';
import '../services/offline_map_tile_service.dart';
import 'offline_area_map_viewer_screen.dart';

/// Layar 1 — Bottom Sheet "Simpan Peta Offline" langsung dari halaman Detail Destinasi.
///
/// Memungkinkan pengguna memilih jangkauan peta Mapbox (5 / 15 / 30 / 50 km),
/// melihat estimasi MB & rentang zoom adaptif, mengunduh dengan progress bar 0–100%,
/// lalu langsung membuka Peta Offline atau mengecek daftar "Peta Lokasi Offline Saya"
/// di Kantong Offline.
Future<void> showSaveOfflineMapSheet(
  BuildContext context, {
  required DestinationModel destination,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _SaveOfflineMapSheet(destination: destination),
  );
}

class _SaveOfflineMapSheet extends StatefulWidget {
  final DestinationModel destination;

  const _SaveOfflineMapSheet({required this.destination});

  @override
  State<_SaveOfflineMapSheet> createState() => _SaveOfflineMapSheetState();
}

class _SaveOfflineMapSheetState extends State<_SaveOfflineMapSheet> {
  final OfflineMapTileService _service = OfflineMapTileService.instance;
  double _selectedRadiusKm = 15.0;
  final Set<OfflineMapStyle> _selectedStyles = <OfflineMapStyle>{
    OfflineMapStyle.medan,
  };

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

  void _toggleStyle(OfflineMapStyle style) {
    if (_service.isDownloading) return;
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

  @override
  void initState() {
    super.initState();
    _service.addListener(_onServiceChanged);
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted) setState(() {});
  }

  LatLng get _destCenter => LatLng(
        widget.destination.latitude == 0.0
            ? -0.9471
            : widget.destination.latitude,
        widget.destination.longitude == 0.0
            ? 100.4172
            : widget.destination.longitude,
      );

  Future<void> _startDownload() async {
    await _service.saveDestinationOffline(
      destination: widget.destination,
      radiusKm: _selectedRadiusKm,
      styles: Set<OfflineMapStyle>.from(_selectedStyles),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dest = widget.destination;
    final foundArea = _service.findArea(
      dest.id,
      areaName: dest.name,
      center: _destCenter,
    );
    final savedArea =
        (foundArea != null && !foundArea.needsLocalDownload) ? foundArea : null;
    final estimate = _service.estimateDownload(
      center: _destCenter,
      radiusKm: _selectedRadiusKm,
      styles: _selectedStyles,
    );

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.warmBorder,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Header Lokasi + Status Tersimpan
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 56,
                      height: 56,
                      child: WisgoDestinationImage(
                        source: dest.coverImage,
                        destinationId: dest.id,
                        destinationTitle: dest.name,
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
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: savedArea != null
                                    ? AppColors.successBg
                                    : AppColors.sage,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                savedArea != null
                                    ? AppLocale.tr(
                                        '✓ TERSIMPAN OFFLINE',
                                        '✓ SAVED OFFLINE',
                                      )
                                    : MapboxConfig.activeProviderLabel
                                        .toUpperCase(),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: savedArea != null
                                      ? AppColors.success
                                      : AppColors.forest,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppLocale.tr(
                            'Simpan Offline: ${dest.name}',
                            'Save Offline: ${dest.name}',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          '${dest.cityRegency} • ${AppLocale.tr('Peta Area Radius + Posisi GPS Offline', 'Radius Area Map + Offline GPS Position')}',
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
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Pilihan Jangkauan Radius (5 / 15 / 30 / 50 / 100 km)
              Text(
                AppLocale.tr(
                  '1. Pilih Jangkauan Peta Offline:',
                  '1. Select Offline Map Coverage:',
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: OfflineMapTileService.supportedRadiusOptionsKm
                    .map((km) {
                  final active = _selectedRadiusKm == km;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: km == 100.0 ? 0 : 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _service.isDownloading
                            ? null
                            : () => setState(() => _selectedRadiusKm = km),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: active ? AppColors.forest : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: active
                                  ? AppColors.forest
                                  : AppColors.warmBorder,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${km.toStringAsFixed(0)} km',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11.5,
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
              const SizedBox(height: 12),

              // Pilihan Gaya Peta Offline (Default ringan: Medan; bisa pilih 1–3 gaya)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocale.tr(
                        '2. Gaya Peta Offline:',
                        '2. Offline Map Style:',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  Text(
                    AppLocale.tr('Pilih 1–3 gaya', 'Choose 1–3 styles'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Row(
                children: OfflineMapStyle.values.map((style) {
                  final active = _selectedStyles.contains(style);
                  final isLast = style == OfflineMapStyle.values.last;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: isLast ? 0 : 7),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _service.isDownloading
                            ? null
                            : () => _toggleStyle(style),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: active ? AppColors.sage : Colors.white,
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
              const SizedBox(height: 10),

              // Kartu Ringkasan Estimasi Ukuran & Lokasi Penyimpanan
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.map_outlined,
                          size: 16,
                          color: AppColors.forest,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            _radiusScopeLabel(_selectedRadiusKm),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        Text(
                          '~${estimate.estimatedMb.toStringAsFixed(1)} MB',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AppLocale.tr(
                        '${estimate.tileCount} ubin peta (zoom ${estimate.minZoom}–${estimate.maxZoom}). Setelah selesai, lokasi ini tersimpan di menu Kantong Offline & muncul otomatis sebagai pintasan di Tab Peta saat sinyal hilang.',
                        '${estimate.tileCount} map tiles (zoom ${estimate.minZoom}–${estimate.maxZoom}). Once finished, this area is saved in Offline Pocket & appears automatically in the Map Tab when signal drops.',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Progress Bar Real-time saat Mengunduh
              if (_service.isDownloading) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: _service.downloadProgress,
                    minHeight: 9,
                    backgroundColor: AppColors.sage,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.forest,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Mengunduh ${_service.downloadedInSession}/${_service.totalInSession} ubin...',
                        'Downloading ${_service.downloadedInSession}/${_service.totalInSession} tiles...',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                      ),
                    ),
                    Text(
                      '${(_service.downloadProgress * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              // Jika sudah tersimpan: tampilkan 2 tombol langsung Buka Peta Offline & Lihat Kantong Offline
              if (savedArea != null && !_service.isDownloading) ...[
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => OfflineAreaMapViewerScreen(
                                  area: savedArea,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.map_rounded, size: 17),
                          label: Text(
                            AppLocale.tr(
                              'Buka Peta Offline',
                              'Open Offline Map',
                            ),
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
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const OfflinePocketScreen(),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.forest,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: AppColors.sageBorder),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        child: Text(
                          AppLocale.tr('Kantong Offline', 'Offline Pocket'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        onPressed: _startDownload,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: Text(
                          AppLocale.tr(
                            'Perbarui ke ${_selectedRadiusKm.toStringAsFixed(0)} km',
                            'Update to ${_selectedRadiusKm.toStringAsFixed(0)} km',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.forest,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        _service.removeSavedArea(savedArea.id);
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      label: Text(
                        AppLocale.tr('Hapus', 'Delete'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                    ),
                  ],
                ),
              ] else ...[
                // Tombol Mulai Unduh / Batalkan
                SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _service.isDownloading
                        ? _service.cancelActiveDownload
                        : _startDownload,
                    icon: Icon(
                      _service.isDownloading
                          ? Icons.stop_circle_outlined
                          : Icons.download_for_offline_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _service.isDownloading
                          ? AppLocale.tr(
                              'Batalkan Unduhan',
                              'Cancel Download',
                            )
                          : AppLocale.tr(
                              'Unduh Peta Offline (${_selectedRadiusKm.toStringAsFixed(0)} km)',
                              'Download Offline Map (${_selectedRadiusKm.toStringAsFixed(0)} km)',
                            ),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _service.isDownloading
                          ? AppColors.danger
                          : AppColors.forest,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
