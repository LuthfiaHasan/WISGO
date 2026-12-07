import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../../../../core/config/mapbox_config.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../destination_detail/destination_detail_screen.dart';
import '../services/offline_map_tile_service.dart';

/// Layar Peta Area Offline (Fokus Radius + Posisi GPS Satelit Live, Tanpa Direction).
///
/// Dirancang agar wisatawan selalu mengetahui posisi dirinya di dalam radius peta
/// yang telah diunduh meskipun jaringan seluler/internet terputus total:
/// - Lingkaran batas cakupan radius yang diunduh (`area.radiusKm` dalam meter nyata)
/// - Titik biru posisi GPS satelit live + kerucut arah hadap (kompas) + halo akurasi
/// - Status posisi jelas: **"Anda berada di dalam area peta"** vs **"Di luar area • X km"**
/// - Kamera cerdas: jika GPS sudah di dalam radius langsung zoom & ikuti posisi Anda;
///   jika di luar radius menampilkan seluruh lingkaran area
/// - Switcher 3 gaya peta offline (`Jalan` / `Medan` / `Satelit`)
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
  final OfflineMapTileService _tileService = OfflineMapTileService.instance;

  late DownloadedMapArea _area;
  late OfflineMapStyle _activeStyle;
  bool _autoFollowGps = false;
  bool _refreshingGps = false;
  bool _isCardExpanded = true;
  bool _followUser = false;
  bool _showRouteSteps = false;
  bool _isTrekkingMode = false;
  bool _isRecordingBreadcrumb = false;
  final List<LatLng> _breadcrumbPoints = <LatLng>[];
  double _breadcrumbDistanceKm = 0.0;
  OfflineTrailCheckpoint? _selectedCheckpoint;

  CachedTrekkingTrail? get _effectiveTrail =>
      _area.trekkingTrail ??
      OfflineMapTileService.fallbackCuratedTrail(_area.id, _area.name);

  double get _initialZoomForRadius {
    final r = _area.radiusKm;
    if (r <= 5) return 12.8;
    if (r <= 15) return 11.4;
    if (r <= 30) return 10.2;
    if (r <= 50) return 9.4;
    return 8.4;
  }

  LatLng get _visuallyBalancedCenter {
    final r = _area.radiusKm;
    final latOffset = r <= 5
        ? 0.010
        : r <= 15
            ? 0.032
            : r <= 30
                ? 0.068
                : r <= 50
                    ? 0.12
                    : 0.22;
    return LatLng(
      _area.center.latitude - latOffset,
      _area.center.longitude,
    );
  }

  bool get _isUserCurrentlyInsideRadius {
    if (!_monitor.hasRealOrCachedFix) return false;
    final distKm = NetworkGpsMonitorService.distanceKmBetween(
      _monitor.currentPosition,
      _area.center,
    );
    return distKm <= _area.radiusKm;
  }

  LatLng get _initialMapCenter {
    if (_isUserCurrentlyInsideRadius) {
      return _monitor.currentPosition;
    }
    return _visuallyBalancedCenter;
  }

  double get _initialMapZoom {
    if (_isUserCurrentlyInsideRadius) {
      return 14.5;
    }
    return _initialZoomForRadius;
  }

  @override
  void initState() {
    super.initState();
    _area = widget.area;
    _activeStyle = widget.area.effectiveStyles.first;
    _autoFollowGps = _isUserCurrentlyInsideRadius;
    _isTrekkingMode = _effectiveTrail != null || _area.walkingRoute != null;
    _monitor.addListener(_onMonitorChanged);
    _tileService.addListener(_onTileServiceChanged);
    _monitor.ensureStarted();
  }

  @override
  void dispose() {
    _monitor.removeListener(_onMonitorChanged);
    _tileService.removeListener(_onTileServiceChanged);
    super.dispose();
  }

  void _onTileServiceChanged() {
    if (!mounted) return;
    final updated = _tileService.findArea(_area.id, areaName: _area.name);
    if (updated != null && !updated.needsLocalDownload) {
      setState(() => _area = updated);
    } else {
      setState(() {});
    }
  }

  void _onMonitorChanged() {
    if (!mounted) return;
    if (_autoFollowGps && _monitor.hasRealOrCachedFix) {
      double currentZoom = 14.5;
      try {
        currentZoom = _mapController.camera.zoom.clamp(12.5, 16.0);
      } catch (_) {}
      _moveTo(_monitor.currentPosition, currentZoom);
    }
    setState(() {});
  }

  void _moveTo(LatLng target, double zoom) {
    try {
      _mapController.move(target, zoom);
    } catch (_) {}
  }

  void _focusAreaRadius() {
    setState(() => _autoFollowGps = false);
    _moveTo(_visuallyBalancedCenter, _initialZoomForRadius);
  }

  Future<void> _activateOrFollowMyPosition({bool toggleOffIfActive = true}) async {
    if (_monitor.needsGpsAction) {
      if (_monitor.gpsStatus == GpsFixStatus.serviceDisabled) {
        await _monitor.openDeviceGpsSettings();
      } else {
        await _monitor.requestLocationPermissionAndStart();
      }
      return;
    }

    if (toggleOffIfActive && _autoFollowGps) {
      setState(() => _autoFollowGps = false);
      return;
    }

    setState(() {
      _refreshingGps = true;
      _autoFollowGps = true;
      _autoFollowGps = !_autoFollowGps;
    });
    final pos = await _monitor.refreshLocationNow(requestPermission: true);
    if (!mounted) return;
    setState(() => _refreshingGps = false);
    _moveTo(pos, 14.8);

    if (_monitor.hasRealOrCachedFix ||
        _monitor.gpsStatus == GpsFixStatus.simulated) {
      _moveTo(pos, 14.2);
    }

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        backgroundColor:
            _autoFollowGps ? const Color(0xFF2563EB) : AppColors.ink,
        behavior: SnackBarBehavior.floating,
        content: Text(
          _autoFollowGps
              ? 'Peta mengikuti lokasi Anda secara otomatis.'
              : 'Mode ikuti lokasi dimatikan.',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Future<void> _toggleStartWalkingSession() async {
    final willRecord = !_isRecordingBreadcrumb;
    setState(() {
      _isRecordingBreadcrumb = willRecord;
      if (willRecord) {
        _autoFollowGps = true;
        final pos = _monitor.currentPosition;
        if (_breadcrumbPoints.isEmpty &&
            (_monitor.hasRealOrCachedFix ||
                _monitor.gpsStatus == GpsFixStatus.simulated)) {
          _breadcrumbPoints.add(pos);
        }
      }
    });

    if (willRecord && _monitor.needsGpsAction) {
      await _monitor.requestLocationPermissionAndStart();
    }
    if (!mounted) return;

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        backgroundColor:
            willRecord ? const Color(0xFF7E22CE) : AppColors.ink,
        behavior: SnackBarBehavior.floating,
        content: Text(
          willRecord
              ? 'Rekam Jejak Jalan Kaki aktif — garis ungu akan membantu Anda pulang lewat jalur yang sama.'
              : 'Rekam jejak dihentikan (${NetworkGpsMonitorService.formatDistance(_breadcrumbDistanceKm)} tercatat).',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  void _clearBreadcrumb() {
    setState(() {
      _isRecordingBreadcrumb = false;
      _breadcrumbPoints.clear();
      _breadcrumbDistanceKm = 0.0;
    });
  }

  void _copyCurrentCoords() {
    final pos = _monitor.currentPosition;
    final text =
        '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Koordinat GPS disalin: $text',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  /// Modal Info Peta & Koordinat Darurat (di ikon `i` AppBar).
  void _showMapInfoAndSosSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return ListenableBuilder(
          listenable: Listenable.merge([_monitor, _tileService]),
          builder: (ctx, _) {
            final pos = _monitor.currentPosition;
            final isOffline = _monitor.isOffline;
            final isDownloading = _tileService.isDownloading;
            return Container(
              decoration: const BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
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
                            Icons.info_outline_rounded,
                            color: AppColors.forest,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Info Peta & Koordinat Darurat',
                              style: TextStyle(
                                fontSize: 15.5,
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
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            padding: EdgeInsets.zero,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Koordinat GPS Darurat
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.my_location_rounded,
                              color: Color(0xFF1D4ED8),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Koordinat GPS Anda Saat Ini',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.muted,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  Text(
                                    _monitor.gpsNote,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _copyCurrentCoords,
                              icon: const Icon(Icons.copy_rounded, size: 15),
                              label: const Text(
                                'Salin',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.forest,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Detail Teknis Paket Offline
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
                            const Text(
                              'Detail Paket Peta Tersimpan',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '• Sumber: ${MapboxConfig.activeProviderLabel}\n'
                              '• Gaya Peta: ${_area.stylesLabel}\n'
                              '• Cakupan: Radius ${_area.radiusKm.toStringAsFixed(0)} km (Zoom z${_area.minZoom}–z${_area.maxZoom})\n'
                              '• Ukuran di HP: ${_area.tileCount} ubin (${_area.sizeMb.toStringAsFixed(1)} MB)',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isOffline) ...[
                        const SizedBox(height: 12),
                        if (isDownloading) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value:
                                  _tileService.downloadProgress.clamp(0.0, 1.0),
                              minHeight: 8,
                              backgroundColor: AppColors.sage,
                              color: AppColors.forest,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Memperbarui peta… ${(_tileService.downloadProgress * 100).round()}%',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                        ] else
                          SizedBox(
                            height: 44,
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                await _tileService.downloadTilesForCloudArea(
                                  _area,
                                );
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: AppColors.forest,
                                    behavior: SnackBarBehavior.floating,
                                    content: Text(
                                      'Peta area offline berhasil diperbarui!',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.refresh_rounded, size: 17),
                              label: const Text(
                                'Perbarui Peta Area',
                                style: TextStyle(
                                  fontSize: 12.5,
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
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// 1 Pill Status GPS & Mode Offline yang jujur dan mudah dipahami.
  Widget _buildUnifiedStatusPill() {
    final isOffline = _monitor.isOffline;
    final status = _monitor.gpsStatus;

    Color bgColor;
    IconData icon;
    String label;

    if (status == GpsFixStatus.permissionDenied ||
        status == GpsFixStatus.serviceDisabled) {
      bgColor = AppColors.danger;
      icon = Icons.location_disabled_rounded;
      label = status == GpsFixStatus.serviceDisabled
          ? 'Nyalakan GPS HP'
          : 'Aktifkan Izin GPS';
    } else if (status == GpsFixStatus.locked) {
      bgColor = isOffline ? AppColors.terracotta : AppColors.forest;
      icon = isOffline
          ? Icons.airplanemode_active_rounded
          : Icons.satellite_alt_rounded;
      label = isOffline
          ? 'Mode Offline • GPS Satelit Aktif'
          : 'Siap Offline • GPS Aktif';
    } else if (status == GpsFixStatus.lastKnown) {
      bgColor = const Color(0xFFB45309);
      icon = Icons.gps_not_fixed_rounded;
      label = 'Posisi Terakhir • Mencari Satelit…';
    } else if (status == GpsFixStatus.searching) {
      bgColor = const Color(0xFF1D4ED8);
      icon = Icons.satellite_alt_rounded;
      label = 'Mencari Sinyal Satelit GPS…';
    } else {
      bgColor = isOffline ? AppColors.terracotta : AppColors.forest;
      icon = isOffline ? Icons.cloud_off_rounded : Icons.offline_pin_rounded;
      label = isOffline ? 'Mode Offline • Simulasi' : 'Siap Offline';
    }

    return GestureDetector(
      onTap: () => _activateOrFollowMyPosition(toggleOffIfActive: false),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 7,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 14),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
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
    );
  }

  /// Switcher 3 gaya peta offline (Jalan / Medan / Satelit) dengan tanda centang
  /// pada gaya yang sudah tersimpan di HP.
  Widget _buildStyleSwitcherPill(DownloadedMapArea area) {
    return Container(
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
                color: selected ? AppColors.forest : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (downloaded) ...[
                    Icon(
                      Icons.offline_pin_rounded,
                      size: 11,
                      color: selected ? AppColors.goldSoft : AppColors.success,
                    ),
                    const SizedBox(width: 3),
                  ],
                  Text(
                    style.label,
                    style: TextStyle(
                      fontSize: 10.8,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  /// Pin pusat area/destinasi yang bersih dan mudah dibaca.
  Widget _buildCenterPin(String label) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.terracotta,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(
            Icons.location_on_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                blurRadius: 4,
              ),
            ],
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  /// Marker Posisi Pengguna Real-Time: titik biru GPS + kerucut arah hadap + label.
  Widget _buildUserPositionMarker({
    required Color dotColor,
    required GpsFixStatus gpsStatus,
    required double? headingDegrees,
  }) {
    final hasHeading = headingDegrees != null && gpsStatus == GpsFixStatus.locked;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (hasHeading)
                Transform.rotate(
                  angle: headingDegrees * math.pi / 180.0,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: CustomPaint(
                      size: const Size(22, 22),
                      painter: _HeadingBeamPainter(color: dotColor),
                    ),
                  ),
                ),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: dotColor.withValues(alpha: 0.24),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.6),
                    boxShadow: [
                      BoxShadow(
                        color: dotColor.withValues(alpha: 0.4),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
          decoration: BoxDecoration(
            color: dotColor,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 4,
              ),
            ],
          ),
          child: Text(
            gpsStatus == GpsFixStatus.simulated ? 'Simulasi' : 'Posisi Anda',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  /// Kotak status posisi pengguna di dalam atau di luar radius area peta.
  Widget _buildPositionStatusCard({
    required DownloadedMapArea area,
    required bool hasFix,
    required GpsFixStatus gpsStatus,
    required double distanceToCenterKm,
    required double bearingDeg,
    required String compassDir,
  }) {
    final isInsideRadius = hasFix && distanceToCenterKm <= area.radiusKm;
    final distFromEdgeKm = math.max(0.0, distanceToCenterKm - area.radiusKm);
    final accText = _monitor.accuracyMeters != null
        ? 'Akurasi ±${_monitor.accuracyMeters!.round()} m'
        : null;
    final headingText = (_monitor.headingDegrees != null &&
            gpsStatus == GpsFixStatus.locked)
        ? 'Menghadap ${NetworkGpsMonitorService.compassDirectionId(_monitor.headingDegrees!)}'
        : null;

    if (_monitor.needsGpsAction) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.location_disabled_rounded,
              color: AppColors.danger,
              size: 20,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'GPS Perangkat Belum Aktif',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.danger,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Aktifkan GPS satelit agar titik posisi Anda muncul di dalam radius ${area.radiusKm.toStringAsFixed(0)} km walau tanpa internet.',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.ink,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (isInsideRadius) {
      final metaParts = <String>[
        '${NetworkGpsMonitorService.formatDistance(distanceToCenterKm)} dari pusat area',
        if (accText != null) accText,
        if (headingText != null) headingText,
      ];
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10.5),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFA7F3D0)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.verified_rounded,
                size: 18,
                color: Color(0xFF047857),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Anda berada di dalam area peta (Radius ${area.radiusKm.toStringAsFixed(0)} km)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF065F46),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    metaParts.join(' • '),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF047857),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (hasFix) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10.5),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFED7AA)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.explore_rounded,
                size: 18,
                color: Color(0xFFC2410C),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Anda di luar radius peta • ${NetworkGpsMonitorService.formatDistance(distFromEdgeKm)} dari batas area',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF9A3412),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Jarak ke pusat area ${NetworkGpsMonitorService.formatDistance(distanceToCenterKm)} (Arah $compassDir ${bearingDeg.round()}°)${accText != null ? ' • $accText' : ''}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFC2410C),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Sedang mencari satelit GPS / Mode Simulasi
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10.5),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.satellite_alt_rounded,
              size: 17,
              color: Color(0xFF1D4ED8),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              gpsStatus == GpsFixStatus.simulated
                  ? 'Mode Simulasi Web • Di HP Android/iOS, titik biru posisi Anda tampil real-time lewat satelit GPS meski tanpa sinyal.'
                  : 'Mencari sinyal satelit GPS… Posisi Anda di dalam radius ${area.radiusKm.toStringAsFixed(0)} km akan tampil otomatis meski tanpa internet.',
              style: const TextStyle(
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E40AF),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final area = _area;
    final isOffline = _monitor.isOffline;
    final gpsStatus = _monitor.gpsStatus;
    final hasFix = _monitor.hasRealOrCachedFix;
    final showUserDot = hasFix || gpsStatus == GpsFixStatus.simulated;
    final gpsPos = _monitor.currentPosition;

    final distanceToCenterKm =
        NetworkGpsMonitorService.distanceKmBetween(gpsPos, area.center);
    final bearingDeg =
        NetworkGpsMonitorService.bearingDegrees(gpsPos, area.center);
    final compassDir =
        NetworkGpsMonitorService.compassDirectionId(bearingDeg);

    final trail = _effectiveTrail;
    final trailDeviation = (trail != null && hasFix)
        ? trail.nearestPointAndDistanceMeters(gpsPos)
        : null;
    final isOffTrail = _isTrekkingMode &&
        trailDeviation != null &&
        trailDeviation.distanceMeters > 60.0 &&
        trailDeviation.distanceMeters < 5000.0;
    final offTrailReturnDir = isOffTrail
        ? NetworkGpsMonitorService.compassDirectionId(
            NetworkGpsMonitorService.bearingDegrees(
              gpsPos,
              trailDeviation.nearestPoint,
            ),
          )
        : '';

    final Color userDotColor = gpsStatus == GpsFixStatus.locked
        ? const Color(0xFF2563EB)
        : gpsStatus == GpsFixStatus.lastKnown
            ? const Color(0xFFD97706)
            : const Color(0xFF6B7280);

    final shortDestLabel = area.name.split('&').first.split('—').first.trim();
    // Kunci maxNativeZoom sesuai zoom asli paket radius agar overzoom tetap tajam (tidak polos)
    final expectedMaxZoom =
        OfflineMapTileService.zoomRangeForRadius(area.radiusKm).maxZoom;
    final safeMaxNativeZoom =
        math.min(area.maxZoom, expectedMaxZoom).clamp(11, 14);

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
              isOffline
                  ? 'Mode Tanpa Sinyal • Radius ${area.radiusKm.toStringAsFixed(0)} km'
                  : 'Peta Area Offline • Radius ${area.radiusKm.toStringAsFixed(0)} km',
              style: TextStyle(
                fontSize: 11,
                color: Colors.white.withValues(alpha: 0.9),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Lihat Seluruh Radius Area',
            onPressed: _focusAreaRadius,
            icon: const Icon(
              Icons.center_focus_strong_rounded,
              color: Colors.white,
            ),
          ),
          IconButton(
            tooltip: 'Info Peta & Koordinat Darurat',
            onPressed: _showMapInfoAndSosSheet,
            icon: const Icon(
              Icons.info_outline_rounded,
              color: Colors.white,
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          // 1. PETA AREA OFFLINE MURNI (RADIUS + POSISI GPS SATELIT LIVE)
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _initialMapCenter,
              initialZoom: _initialMapZoom,
              minZoom: 7.0,
              maxZoom: 16.5,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onPositionChanged: (_, hasGesture) {
                if (hasGesture && _autoFollowGps && mounted) {
                  setState(() => _autoFollowGps = false);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: _activeStyle.tileUrlTemplate,
                tileProvider: _tileProviders[_activeStyle]!,
                userAgentPackageName: 'com.wisgo.rancakin',
                minNativeZoom: 7,
                maxNativeZoom: safeMaxNativeZoom,
                maxZoom: 16.5,
                panBuffer: 1,
              ),
              // Lingkaran Batas Radius Unduhan + Halo Akurasi GPS Live
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: area.center,
                    radius: area.radiusKm * 1000,
                    useRadiusInMeter: true,
                    color: AppColors.forest.withValues(alpha: 0.08),
                    borderColor: AppColors.forest.withValues(alpha: 0.65),
                    borderStrokeWidth: 2.0,
                  ),
                  if (hasFix && (_monitor.accuracyMeters ?? 0) > 0)
                    CircleMarker(
                      point: gpsPos,
                      radius: (_monitor.accuracyMeters ?? 25.0)
                          .clamp(12.0, 250.0),
                      useRadiusInMeter: true,
                      color: userDotColor.withValues(alpha: 0.16),
                      borderColor: userDotColor.withValues(alpha: 0.55),
                      borderStrokeWidth: 1.4,
                    ),
                ],
              ),
              // Pin Pusat Area & Marker Posisi Pengguna Real-Time
              MarkerLayer(
                markers: [
                  Marker(
                    point: area.center,
                    width: 132,
                    height: 66,
                    alignment: Alignment.center,
                    rotate: true,
                    child: _buildCenterPin(
                      shortDestLabel.length > 18
                          ? '${shortDestLabel.substring(0, 17)}…'
                          : shortDestLabel,
                    ),
                  ),
                  if (showUserDot)
                    Marker(
                      point: gpsPos,
                      width: 84,
                      height: 64,
                      alignment: Alignment.center,
                      rotate: true,
                      child: _buildUserPositionMarker(
                        dotColor: userDotColor,
                        gpsStatus: gpsStatus,
                        headingDegrees: _monitor.headingDegrees,
                      ),
                    ),
                ],
              ),
            ],
          ),

          // 2. ATAS KIRI: 1 PILL STATUS GPS + SWITCHER 3 GAYA PETA (Jalan/Medan/Satelit)
          Positioned(
            top: 12,
            left: 12,
            right: 68,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildUnifiedStatusPill(),
                const SizedBox(height: 6),
                _buildStyleSwitcherPill(area),
                if (isOffTrail) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.danger,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.warning_rounded,
                          color: Colors.white,
                          size: 14,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Anda keluar jalur ${trailDeviation.distanceMeters.round()} m • Kembali ke arah $offTrailReturnDir',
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
                ],
                if (_isRecordingBreadcrumb) ...[
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: _clearBreadcrumb,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7E22CE),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.fiber_manual_record_rounded,
                            color: Colors.white,
                            size: 11,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Jejak ${_breadcrumbDistanceKm.toStringAsFixed(2)} km • Ketuk reset',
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
                  ),
                ],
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

          // 3. KANAN ATAS: TOMBOL LOKASI SAYA / IKUTI POSISI LIVE
          Positioned(
            top: 12,
            right: 12,
            child: Material(
              color: _autoFollowGps ? const Color(0xFF2563EB) : Colors.white,
              shape: const CircleBorder(),
              elevation: 4,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _activateOrFollowMyPosition(
                  toggleOffIfActive: true,
                ),
                child: Tooltip(
                  message: _autoFollowGps
                      ? 'Mengikuti Posisi Anda'
                      : 'Pusatkan & Ikuti Posisi Saya',
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: _refreshingGps
                        ? Padding(
                            padding: const EdgeInsets.all(11),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _autoFollowGps
                                  ? Colors.white
                                  : const Color(0xFF2563EB),
                            ),
                          )
                        : Icon(
                            _monitor.needsGpsAction
                                ? Icons.location_disabled_rounded
                                : (_autoFollowGps
                                    ? Icons.gps_fixed_rounded
                                    : Icons.my_location_rounded),
                            color: _monitor.needsGpsAction
                                ? AppColors.danger
                                : (_autoFollowGps
                                    ? Colors.white
                                    : const Color(0xFF2563EB)),
                            size: 21,
                          ),
                  ),
                ),
              ),
            ),
          ),

          // 4. KARTU BAWAH RINGKAS: STATUS POSISI DALAM RADIUS + TOMBOL IKUTI SAYA
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(13),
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
                    // Header Area + Tombol Ciutkan
                    InkWell(
                      onTap: () =>
                          setState(() => _isCardExpanded = !_isCardExpanded),
                      borderRadius: BorderRadius.circular(12),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: WisgoDestinationImage(
                                source: area.imageUrl,
                                destinationId: area.id,
                                destinationTitle: area.name,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  area.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${area.regency} • Radius ${area.radiusKm.toStringAsFixed(0)} km • ${area.stylesLabel}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.2,
                                    color: AppColors.muted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppColors.creamSubtle,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              _isCardExpanded
                                  ? Icons.keyboard_arrow_down_rounded
                                  : Icons.keyboard_arrow_up_rounded,
                              color: AppColors.ink,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_isCardExpanded) ...[
                      const SizedBox(height: 10),
                      _buildPositionStatusCard(
                        area: area,
                        hasFix: hasFix,
                        gpsStatus: gpsStatus,
                        distanceToCenterKm: distanceToCenterKm,
                        bearingDeg: bearingDeg,
                        compassDir: compassDir,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 42,
                              child: ElevatedButton.icon(
                                onPressed: () => _activateOrFollowMyPosition(
                                  toggleOffIfActive: true,
                                ),
                                icon: Icon(
                                  _monitor.needsGpsAction
                                      ? Icons.location_searching_rounded
                                      : (_autoFollowGps
                                          ? Icons.gps_fixed_rounded
                                          : Icons.my_location_rounded),
                                  size: 17,
                                ),
                                label: Text(
                                  _monitor.needsGpsAction
                                      ? 'Aktifkan GPS'
                                      : (_autoFollowGps
                                          ? 'Mengikuti Posisi'
                                          : 'Ikuti Posisi Saya'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _monitor.needsGpsAction
                                      ? AppColors.danger
                                      : (_autoFollowGps
                                          ? const Color(0xFF1D4ED8)
                                          : AppColors.forest),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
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
                              height: 42,
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => DestinationDetailScreen(
                                        destination: area.toDestinationModel(),
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.explore_outlined,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Detail Wisata',
                                  style: TextStyle(
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.forest,
                                  side: const BorderSide(
                                    color: AppColors.warmBorder,
                                  ),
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

/// Menggambar kerucut arah hadap (heading beam) halus di atas titik biru GPS.
class _HeadingBeamPainter extends CustomPainter {
  const _HeadingBeamPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, size.height)
      ..lineTo(size.width * 0.12, 0)
      ..quadraticBezierTo(size.width / 2, -3, size.width * 0.88, 0)
      ..close();

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          color.withValues(alpha: 0.55),
          color.withValues(alpha: 0.05),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _HeadingBeamPainter oldDelegate) =>
      oldDelegate.color != color;
}
