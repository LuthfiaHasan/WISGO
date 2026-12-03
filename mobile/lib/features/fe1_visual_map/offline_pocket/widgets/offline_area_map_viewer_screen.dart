import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/config/mapbox_config.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../destination_detail/destination_detail_screen.dart';
import '../services/offline_map_tile_service.dart';

/// Layar 3 — Peta Offline Mapbox Khusus 1 Lokasi Tersimpan.
///
/// - Otomatis zoom tepat ke koordinat lokasi yang dipilih (misal Lembah Harau).
/// - Menampilkan lingkaran hijau batas cakupan radius offline (5 / 15 / 30 / 50 km).
/// - Menggunakan `WisgoOfflineFirstTileProvider` (100% dari memori lokal saat sinyal hilang).
/// - Titik biru GPS Satelit tetap aktif real-time di Mode Pesawat / Blank Spot.
class OfflineAreaMapViewerScreen extends StatefulWidget {
  final DownloadedMapArea area;

  const OfflineAreaMapViewerScreen({
    super.key,
    required this.area,
  });

  @override
  State<OfflineAreaMapViewerScreen> createState() =>
      _OfflineAreaMapViewerScreenState();
}

class _OfflineAreaMapViewerScreenState
    extends State<OfflineAreaMapViewerScreen> {
  final MapController _mapController = MapController();
  final Map<OfflineMapStyle, WisgoOfflineFirstTileProvider> _tileProviders = {
    for (final style in OfflineMapStyle.values)
      style: WisgoOfflineFirstTileProvider(styleKey: style.key),
  };
  final NetworkGpsMonitorService _monitor = NetworkGpsMonitorService.instance;
  late OfflineMapStyle _activeStyle;
  bool _followUser = false;

  double get _initialZoomForRadius {
    final r = widget.area.radiusKm;
    if (r <= 5) return 12.6;
    if (r <= 15) return 11.0;
    if (r <= 30) return 10.0;
    if (r <= 50) return 9.2;
    return 8.2;
  }

  /// Menggeser sedikit titik tengah peta ke selatan agar lingkaran & pin tampak
  /// tepat di tengah area pandang di atas kartu info bawah.
  LatLng get _visuallyBalancedCenter {
    final r = widget.area.radiusKm;
    final latOffset = r <= 5
        ? 0.012
        : r <= 15
            ? 0.038
            : r <= 30
                ? 0.075
                : r <= 50
                    ? 0.13
                    : 0.25;
    return LatLng(
      widget.area.center.latitude - latOffset,
      widget.area.center.longitude,
    );
  }

  @override
  void initState() {
    super.initState();
    _activeStyle = widget.area.effectiveStyles.first;
    _monitor.addListener(_onMonitorChanged);
    _monitor.ensureStarted();
  }

  @override
  void dispose() {
    _monitor.removeListener(_onMonitorChanged);
    super.dispose();
  }

  void _onMonitorChanged() {
    if (!mounted) return;
    setState(() {});
    if (_followUser) {
      _moveTo(_monitor.currentPosition, 15.0);
    }
  }

  Future<void> _locateMeOffline() async {
    if (!_monitor.isGpsLocked) {
      await _monitor.requestLocationPermissionAndStart();
    }
    final pos = await _monitor.refreshLocationNow();
    if (!mounted) return;
    setState(() => _followUser = true);
    _moveTo(pos, 15.2);
  }

  void _moveTo(LatLng target, double zoom) {
    try {
      _mapController.move(target, zoom);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final area = widget.area;
    final isOffline = _monitor.isOffline;
    final gpsPos = _monitor.currentPosition;

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: AppColors.forest,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              area.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'Peta Offline • Radius ${area.radiusKm.toStringAsFixed(0)} km • ${MapboxConfig.activeProviderLabel}',
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.white.withValues(alpha: 0.88),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Pusatkan ke Lokasi',
            onPressed: () =>
                _moveTo(_visuallyBalancedCenter, _initialZoomForRadius),
            icon: const Icon(
              Icons.center_focus_strong_rounded,
              color: Colors.white,
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
              // 1. Peta Mapbox Offline-First + Lingkaran Batas Area + GPS Satelit Live
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _visuallyBalancedCenter,
              initialZoom: _initialZoomForRadius,
              minZoom: 7.0,
              maxZoom: 16.5,
              onPositionChanged: (_, hasGesture) {
                if (hasGesture && _followUser) {
                  setState(() => _followUser = false);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: _activeStyle.tileUrlTemplate,
                tileProvider: _tileProviders[_activeStyle]!,
                userAgentPackageName: 'com.wisgo.rancakin',
                maxNativeZoom: 15,
                maxZoom: 16,
              ),
              // Lingkaran Batas Cakupan Radius Offline + Halo Akurasi GPS Live
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: area.center,
                    radius: area.radiusKm * 1000,
                    useRadiusInMeter: true,
                    color: AppColors.forest.withValues(alpha: 0.11),
                    borderColor: AppColors.forest.withValues(alpha: 0.72),
                    borderStrokeWidth: 2.0,
                  ),
                  if (_monitor.isGpsLocked && _monitor.accuracyMeters != null)
                    CircleMarker(
                      point: gpsPos,
                      radius: _monitor.accuracyMeters!.clamp(8.0, 120.0),
                      useRadiusInMeter: true,
                      color: const Color(0xFF2563EB).withValues(alpha: 0.14),
                      borderColor:
                          const Color(0xFF2563EB).withValues(alpha: 0.45),
                      borderStrokeWidth: 1.2,
                    ),
                ],
              ),
              // Jejak langkah perjalanan GPS live (breadcrumb) saat bergerak offline/online
              if (_monitor.trailPoints.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _monitor.trailPoints,
                      strokeWidth: 3.2,
                      color: const Color(0xFF2563EB).withValues(alpha: 0.78),
                    ),
                  ],
                ),
              // Pin Lokasi Tujuan & Titik Biru GPS Satelit Pengguna
              MarkerLayer(
                markers: [
                  Marker(
                    point: gpsPos,
                    width: 30,
                    height: 30,
                    child: Tooltip(
                      message: _monitor.gpsNote,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB).withValues(alpha: 0.22),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Marker(
                    point: area.center,
                    width: 44,
                    height: 44,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.terracotta,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.32),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.location_on_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),

          // 2. Status Pill + Pemilih Gaya Peta Offline (Jalan / Medan / Satelit)
          Positioned(
            top: 12,
            left: 12,
            right: 60,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isOffline ? AppColors.terracotta : AppColors.forest,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOffline
                            ? Icons.offline_pin_rounded
                            : Icons.cloud_done_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          isOffline
                              ? 'Mode Offline • GPS Satelit Aktif'
                              : 'Area Tersimpan • ${area.radiusKm.toStringAsFixed(0)} km',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                // Switcher Gaya Peta Offline (Jalan / Medan / Satelit)
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.warmBorder),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: OfflineMapStyle.values.map((style) {
                      final selected = _activeStyle == style;
                      final downloaded = area.effectiveStyles.contains(style);
                      return InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => setState(() => _activeStyle = style),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4.5,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.forest
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (downloaded) ...[
                                Icon(
                                  Icons.offline_pin_rounded,
                                  size: 11,
                                  color: selected
                                      ? AppColors.goldSoft
                                      : AppColors.success,
                                ),
                                const SizedBox(width: 3),
                              ],
                              Text(
                                style.label,
                                style: TextStyle(
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      selected ? Colors.white : AppColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          // 3. Tombol GPS Live Saya di Kanan Atas (Zoom + Mode Ikuti Saya)
          Positioned(
            top: 12,
            right: 12,
            child: Material(
              color: _followUser ? const Color(0xFF2563EB) : Colors.white,
              shape: const CircleBorder(),
              elevation: 3,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _locateMeOffline,
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    Icons.my_location_rounded,
                    color: _followUser
                        ? Colors.white
                        : const Color(0xFF2563EB),
                    size: 20,
                  ),
                ),
              ),
            ),
          ),

          // 4. Kartu Info Offline Ringkas di Bawah Layar
          Positioned(
            left: 14,
            right: 14,
            bottom: 16,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.warmBorder),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.ink.withValues(alpha: 0.14),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: 56,
                            height: 56,
                            child: WisgoDestinationImage(
                              source: area.imageUrl,
                              destinationId: area.id,
                              destinationTitle: area.name,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                area.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${area.regency} • Tiket ${area.entryFee}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Cakupan ${area.radiusKm.toStringAsFixed(0)} km (z${area.minZoom}–z${area.maxZoom}) • ${area.tileCount} tile • ${area.sizeMb.toStringAsFixed(1)} MB',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: AppColors.forest,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 40,
                            child: OutlinedButton.icon(
                              onPressed: () => _moveTo(
                                _visuallyBalancedCenter,
                                _initialZoomForRadius,
                              ),
                              icon: const Icon(Icons.pin_drop_rounded, size: 15),
                              label: const Text(
                                'Fokus Area',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.forest,
                                side: const BorderSide(
                                  color: AppColors.sageBorder,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SizedBox(
                            height: 40,
                            child: ElevatedButton.icon(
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
                              icon: const Icon(Icons.explore_outlined, size: 16),
                              label: const Text(
                                'Buka Detail',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.forest,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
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
        ],
      ),
    );
  }
}
