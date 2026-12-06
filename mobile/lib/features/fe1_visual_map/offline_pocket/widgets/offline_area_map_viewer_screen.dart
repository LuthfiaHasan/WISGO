import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/config/mapbox_config.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../destination_detail/destination_detail_screen.dart';
import '../services/offline_map_tile_service.dart';

/// Layar 3 — Peta Offline Ramah Wisatawan (Bebas Jargon Teknis + Panduan 2 Tahap).
///
/// - **Tahap 1 (`1. Ke Parkiran`)**: jarak & arah dari posisi GPS pengguna ke
///   Posko/Parkiran terakhir + panduan belokan jalan raya tersimpan.
/// - **Tahap 2 (`2. Jalan Kaki`)**: jalur setapak kurasi dengan label nama langsung
///   di setiap pin (`Parkiran`, `Pos 1`, `Tujuan`), daftar pos yang bisa diketuk,
///   peringatan keluar jalur (*Off-Trail Alert* >60m), dan tombol jelas **`Mulai Jalan`**
///   untuk mengaktifkan Auto-Follow GPS + Rekam Jejak Pulang (*Breadcrumb*).
/// - Detail teknis (`z7–z15`, jumlah ubin, koordinat darurat SOS, & tombol perbarui peta)
///   dirapikan di modal **Info Peta (`i`)** di AppBar.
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
  final WisgoOfflineFirstTileProvider _tileProvider =
      WisgoOfflineFirstTileProvider();
  final NetworkGpsMonitorService _monitor = NetworkGpsMonitorService.instance;
  final OfflineMapTileService _tileService = OfflineMapTileService.instance;

  late DownloadedMapArea _area;
  bool _autoFollowGps = false;
  bool _showRouteSteps = false;
  bool _refreshingGps = false;
  bool _isTrekkingMode = false;
  bool _isCardExpanded = true;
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

  LatLng get _initialMapCenter {
    final trail = _effectiveTrail;
    if (_isTrekkingMode && trail != null && trail.waypoints.isNotEmpty) {
      final mid = trail.waypoints[trail.waypoints.length ~/ 2];
      return LatLng(mid.latitude - 0.0035, mid.longitude);
    }
    return _visuallyBalancedCenter;
  }

  double get _initialMapZoom {
    if (_isTrekkingMode && _effectiveTrail != null) {
      return 14.0;
    }
    return _initialZoomForRadius;
  }

  @override
  void initState() {
    super.initState();
    _area = widget.area;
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
    if (_isRecordingBreadcrumb && _monitor.hasRealOrCachedFix) {
      final pos = _monitor.currentPosition;
      if (_breadcrumbPoints.isEmpty) {
        _breadcrumbPoints.add(pos);
      } else {
        final stepKm = NetworkGpsMonitorService.distanceKmBetween(
          _breadcrumbPoints.last,
          pos,
        );
        if (stepKm >= 0.010) {
          _breadcrumbPoints.add(pos);
          _breadcrumbDistanceKm += stepKm;
        }
      }
    }
    if (_autoFollowGps && _monitor.hasRealOrCachedFix) {
      _moveTo(_monitor.currentPosition, _mapController.camera.zoom);
    }
    setState(() {});
  }

  void _moveTo(LatLng target, double zoom) {
    try {
      _mapController.move(target, zoom);
    } catch (_) {}
  }

  void _focusTrekkingTrail() {
    final trail = _effectiveTrail;
    if (trail != null && trail.waypoints.isNotEmpty) {
      final mid = trail.waypoints[trail.waypoints.length ~/ 2];
      setState(() => _autoFollowGps = false);
      _moveTo(LatLng(mid.latitude - 0.0035, mid.longitude), 14.0);
    } else {
      _moveTo(_visuallyBalancedCenter, _initialZoomForRadius);
    }
  }

  void _focusSmartView() {
    setState(() => _autoFollowGps = false);
    if (_isTrekkingMode && _effectiveTrail != null) {
      _focusTrekkingTrail();
    } else {
      _moveTo(_visuallyBalancedCenter, _initialZoomForRadius);
    }
  }

  Future<void> _handleGpsButtonTap() async {
    if (_monitor.needsGpsAction) {
      if (_monitor.gpsStatus == GpsFixStatus.serviceDisabled) {
        await _monitor.openDeviceGpsSettings();
      } else {
        await _monitor.requestLocationPermissionAndStart();
      }
      if (mounted) setState(() {});
      return;
    }

    setState(() {
      _autoFollowGps = !_autoFollowGps;
      _refreshingGps = true;
    });

    final pos = await _monitor.refreshLocationNow(requestPermission: true);
    if (!mounted) return;
    setState(() => _refreshingGps = false);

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
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        backgroundColor: AppColors.forest,
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Koordinat GPS ($text) berhasil disalin untuk keperluan darurat.',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  /// Modal Info Peta, Koordinat Darurat (SOS), & Tombol Perbarui Kualitas Peta.
  void _showMapInfoAndSosSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return ListenableBuilder(
          listenable: Listenable.merge([_monitor, _tileService]),
          builder: (sheetCtx, _) {
            final pos = _monitor.currentPosition;
            final isOffline = _monitor.isOffline;
            final isDownloading = _tileService.isDownloading;

            return Container(
              decoration: const BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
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
                            borderRadius: BorderRadius.circular(999),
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
                              value: _tileService.downloadProgress.clamp(0.0, 1.0),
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
                                      'Peta offline berhasil diperbarui dengan kualitas tajam!',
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
                                'Perbarui Kualitas Peta (Zoom Tajam)',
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

  /// Label singkat ramah wisatawan untuk pin checkpoint di atas peta.
  String _shortPinLabel(OfflineTrailCheckpoint cp, int index) {
    if (cp.type == 'trailhead') return 'Parkiran';
    if (cp.type == 'water') return 'Pos Sungai';
    final name = cp.name.trim();
    if (name.length <= 16) return name;
    if (name.toLowerCase().startsWith('pos ')) {
      return name.split('—').first.trim();
    }
    return 'Pos $index';
  }

  /// Satu pill status ringkas di kiri atas (bebas tumpukan pill yang bikin bingung).
  Widget _buildUnifiedStatusPill() {
    final isOffline = _monitor.isOffline;
    final status = _monitor.gpsStatus;

    late Color bgColor;
    late IconData icon;
    late String label;
    VoidCallback? onTap;

    if (_monitor.needsGpsAction) {
      bgColor = AppColors.danger;
      icon = Icons.location_off_rounded;
      label = status == GpsFixStatus.serviceDisabled
          ? 'GPS Mati • Ketuk Nyalakan'
          : 'Izin GPS Mati • Ketuk Aktifkan';
      onTap = _handleGpsButtonTap;
    } else if (status == GpsFixStatus.searching) {
      bgColor = const Color(0xFF475569);
      icon = Icons.gps_not_fixed_rounded;
      label = isOffline
          ? 'Mode Offline • Mencari GPS…'
          : 'Mencari Lokasi GPS…';
      onTap = _handleGpsButtonTap;
    } else if (status == GpsFixStatus.simulated) {
      bgColor = isOffline ? AppColors.terracotta : AppColors.forest;
      icon = isOffline ? Icons.offline_pin_rounded : Icons.explore_outlined;
      label = isOffline ? 'Mode Offline • Simulasi' : 'Siap Offline • Simulasi';
    } else {
      bgColor = isOffline ? AppColors.terracotta : AppColors.forest;
      icon = isOffline ? Icons.offline_pin_rounded : Icons.check_circle_rounded;
      label = isOffline ? 'Mode Offline • GPS Aktif' : 'Siap Offline • GPS Aktif';
    }

    return GestureDetector(
      onTap: onTap,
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
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabeledPin({
    required Color color,
    required IconData icon,
    required String label,
    required bool isSelected,
    bool isPrimary = false,
  }) {
    final circleSize = isPrimary ? 36.0 : (isSelected ? 34.0 : 28.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: circleSize,
          height: circleSize,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white,
              width: isSelected || isPrimary ? 2.8 : 2.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(
            icon,
            color: Colors.white,
            size: isPrimary ? 20 : (isSelected ? 17 : 14),
          ),
        ),
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: isSelected || isPrimary
                ? AppColors.ink
                : Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isSelected || isPrimary
                  ? Colors.white.withValues(alpha: 0.4)
                  : AppColors.warmBorder,
            ),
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
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: isSelected || isPrimary ? Colors.white : AppColors.ink,
            ),
          ),
        ),
      ],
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
    final trail = _effectiveTrail;
    final cachedRoute = area.cachedRoute;
    final walkingRoute = area.walkingRoute;

    final driveTarget = trail != null ? trail.trailhead : area.center;
    final distanceToTargetKm =
        NetworkGpsMonitorService.distanceKmBetween(gpsPos, driveTarget);
    final bearingDeg =
        NetworkGpsMonitorService.bearingDegrees(gpsPos, driveTarget);
    final compassDir =
        NetworkGpsMonitorService.compassDirectionId(bearingDeg);

    // Deteksi Off-Trail Alert (>60 meter dari jalur setapak, dalam radius 5 km)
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
                  : 'Peta Offline • Radius ${area.radiusKm.toStringAsFixed(0)} km',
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
            tooltip: 'Pusatkan Peta',
            onPressed: _focusSmartView,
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
          // 1. PETA OFFLINE BERSIH + PIN BERLABEL + GARIS ANTI-TABRAKAN
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _initialMapCenter,
              initialZoom: _initialMapZoom,
              minZoom: 7.0,
              maxZoom: 16.5,
              onPositionChanged: (_, hasGesture) {
                if (hasGesture && _autoFollowGps && mounted) {
                  setState(() => _autoFollowGps = false);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: OfflineMapTileService.activeTileUrlTemplate,
                tileProvider: _tileProvider,
                userAgentPackageName: 'com.wisgo.rancakin',
                minNativeZoom: 7,
                maxNativeZoom: area.maxZoom.clamp(11, 15),
                maxZoom: 16.5,
                panBuffer: 1,
              ),
              CircleLayer(
                circles: [
                  if (!_isTrekkingMode)
                    CircleMarker(
                      point: area.center,
                      radius: area.radiusKm * 1000,
                      useRadiusInMeter: true,
                      color: AppColors.forest.withValues(alpha: 0.08),
                      borderColor: AppColors.forest.withValues(alpha: 0.55),
                      borderStrokeWidth: 1.8,
                    ),
                  if (hasFix && (_monitor.accuracyMeters ?? 0) > 0)
                    CircleMarker(
                      point: gpsPos,
                      radius:
                          (_monitor.accuracyMeters ?? 25.0).clamp(15.0, 1000.0),
                      useRadiusInMeter: true,
                      color: userDotColor.withValues(alpha: 0.14),
                      borderColor: userDotColor.withValues(alpha: 0.5),
                      borderStrokeWidth: 1.5,
                    ),
                ],
              ),
              // Pisahkan garis tegas antara Tab 1 (Ke Parkiran) dan Tab 2 (Jalan Kaki)
              PolylineLayer(
                polylines: [
                  if (!_isTrekkingMode &&
                      cachedRoute != null &&
                      cachedRoute.points.length >= 2) ...[
                    Polyline(
                      points: cachedRoute.points,
                      color: Colors.white.withValues(alpha: 0.92),
                      strokeWidth: 7.0,
                    ),
                    Polyline(
                      points: cachedRoute.points,
                      color: const Color(0xFF1D4ED8),
                      strokeWidth: 4.5,
                    ),
                  ],
                  if (!_isTrekkingMode &&
                      cachedRoute == null &&
                      showUserDot &&
                      distanceToTargetKm > 0.08)
                    Polyline(
                      points: [gpsPos, driveTarget],
                      color: const Color(0xFF1D4ED8).withValues(alpha: 0.8),
                      strokeWidth: 3.0,
                      pattern: StrokePattern.dashed(segments: const [9, 6]),
                    ),
                  if (_isTrekkingMode &&
                      walkingRoute != null &&
                      walkingRoute.points.length >= 2)
                    Polyline(
                      points: walkingRoute.points,
                      color: const Color(0xFF059669),
                      strokeWidth: 4.5,
                      pattern: StrokePattern.dashed(segments: const [8, 5]),
                    ),
                  if (_isTrekkingMode &&
                      trail != null &&
                      trail.waypoints.length >= 2) ...[
                    Polyline(
                      points: trail.waypoints,
                      color: Colors.white.withValues(alpha: 0.94),
                      strokeWidth: 7.2,
                    ),
                    Polyline(
                      points: trail.waypoints,
                      color: const Color(0xFF059669),
                      strokeWidth: 4.6,
                      pattern: StrokePattern.dashed(segments: const [10, 6]),
                    ),
                  ],
                  if (_breadcrumbPoints.length >= 2) ...[
                    Polyline(
                      points: _breadcrumbPoints,
                      color: Colors.white.withValues(alpha: 0.88),
                      strokeWidth: 6.2,
                    ),
                    Polyline(
                      points: _breadcrumbPoints,
                      color: const Color(0xFF9333EA),
                      strokeWidth: 3.8,
                    ),
                  ],
                  if (isOffTrail)
                    Polyline(
                      points: [gpsPos, trailDeviation.nearestPoint],
                      color: AppColors.danger,
                      strokeWidth: 3.2,
                      pattern: StrokePattern.dashed(segments: const [6, 5]),
                    ),
                ],
              ),
              // Pin Berlabel Jelas (Parkiran, Pos, Tujuan, & Lokasi Anda)
              MarkerLayer(
                markers: [
                  if (trail != null)
                    ...trail.checkpoints
                        .asMap()
                        .entries
                        .where((entry) => entry.value.type != 'destination')
                        .map((entry) {
                      final cp = entry.value;
                      final isTrailhead = cp.type == 'trailhead';
                      final isWater = cp.type == 'water';
                      final selected = _selectedCheckpoint?.name == cp.name;
                      final pinColor = isTrailhead
                          ? const Color(0xFF1D4ED8)
                          : isWater
                              ? const Color(0xFF0284C7)
                              : const Color(0xFF059669);
                      return Marker(
                        point: cp.point,
                        width: 108,
                        height: 62,
                        alignment: Alignment.center,
                        child: GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedCheckpoint = cp;
                              _isTrekkingMode = true;
                              _isCardExpanded = true;
                            });
                            _moveTo(
                              LatLng(cp.point.latitude - 0.002, cp.point.longitude),
                              14.6,
                            );
                          },
                          child: _buildLabeledPin(
                            color: pinColor,
                            icon: isTrailhead
                                ? Icons.local_parking_rounded
                                : isWater
                                    ? Icons.water_drop_rounded
                                    : Icons.flag_rounded,
                            label: _shortPinLabel(cp, entry.key),
                            isSelected: selected,
                          ),
                        ),
                      );
                    }),
                  if (_breadcrumbPoints.isNotEmpty)
                    Marker(
                      point: _breadcrumbPoints.first,
                      width: 78,
                      height: 52,
                      child: _buildLabeledPin(
                        color: const Color(0xFF7E22CE),
                        icon: Icons.play_arrow_rounded,
                        label: 'Awal Jalan',
                        isSelected: false,
                      ),
                    ),
                  if (showUserDot)
                    Marker(
                      point: gpsPos,
                      width: 72,
                      height: 48,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: userDotColor.withValues(alpha: 0.24),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: userDotColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2.5,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 1),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: userDotColor,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              gpsStatus == GpsFixStatus.simulated
                                  ? 'Simulasi'
                                  : 'Anda',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Marker(
                    point: area.center,
                    width: 126,
                    height: 66,
                    alignment: Alignment.center,
                    child: _buildLabeledPin(
                      color: AppColors.terracotta,
                      icon: Icons.location_on_rounded,
                      label: shortDestLabel.length > 18
                          ? '${shortDestLabel.substring(0, 17)}…'
                          : shortDestLabel,
                      isSelected: false,
                      isPrimary: true,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // 2. ATAS KIRI: CUKUP 1 PILL STATUS (+ Peringatan Darurat Hanya Bila Perlu)
          Positioned(
            top: 12,
            left: 12,
            right: 68,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildUnifiedStatusPill(),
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
                            color: Color(0xFFFDE047),
                            size: 10,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Jejak Pulang Aktif • ${NetworkGpsMonitorService.formatDistance(_breadcrumbDistanceKm)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 3. ATAS KANAN: HANYA 1 TOMBOL FAMILIAR "LOKASI SAYA"
          Positioned(
            top: 12,
            right: 12,
            child: Material(
              color: _autoFollowGps ? const Color(0xFF2563EB) : Colors.white,
              shape: const CircleBorder(),
              elevation: 4,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _handleGpsButtonTap,
                child: Tooltip(
                  message: 'Lokasi Saya',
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

          // 4. KARTU BAWAH RINGKAS, BAHASA MANUSIA, & BISA DICIUTKAN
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
                    // Header + Tombol Ciutkan / Luaskan Kartu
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
                                  '${area.regency} • Tiket ${area.entryFee}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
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

                      // Tab Berurutan: 1. Ke Parkiran | 2. Jalan Kaki
                      if (trail != null || walkingRoute != null) ...[
                        Row(
                          children: [
                            Expanded(
                              child: _buildModeTabButton(
                                active: !_isTrekkingMode,
                                activeColor: const Color(0xFF1D4ED8),
                                icon: Icons.directions_car_rounded,
                                label: trail != null
                                    ? '1. Ke Parkiran'
                                    : '1. Kendaraan',
                                onTap: () {
                                  setState(() {
                                    _isTrekkingMode = false;
                                    _selectedCheckpoint = null;
                                  });
                                  _moveTo(
                                    _visuallyBalancedCenter,
                                    _initialZoomForRadius,
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildModeTabButton(
                                active: _isTrekkingMode,
                                activeColor: const Color(0xFF059669),
                                icon: Icons.hiking_rounded,
                                label: '2. Jalan Kaki',
                                onTap: () {
                                  setState(() => _isTrekkingMode = true);
                                  _focusTrekkingTrail();
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],

                      // Isi Tab 2: JALAN KAKI (Bersih, tanpa campur jarak kota 97 km)
                      if (_isTrekkingMode && trail != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFA7F3D0),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.hiking_rounded,
                                    size: 16,
                                    color: Color(0xFF047857),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${trail.distanceKm.toStringAsFixed(1)} km • ±${trail.estimatedWalkMinutes} menit • ${trail.difficulty}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF065F46),
                                      ),
                                    ),
                                  ),
                                  if (trail.guideRequired)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        'Wajib Guide',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFFB45309),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              // Daftar Pos Horizontal yang Bisa Diketuk
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: trail.checkpoints
                                      .asMap()
                                      .entries
                                      .map((entry) {
                                    final idx = entry.key;
                                    final cp = entry.value;
                                    final isSelected =
                                        _selectedCheckpoint?.name == cp.name;
                                    final chipTitle = cp.type == 'destination'
                                        ? 'Tujuan'
                                        : _shortPinLabel(cp, idx);
                                    return Padding(
                                      padding: EdgeInsets.only(
                                        right: idx ==
                                                trail.checkpoints.length - 1
                                            ? 0
                                            : 6,
                                      ),
                                      child: InkWell(
                                        onTap: () {
                                          setState(
                                            () => _selectedCheckpoint = cp,
                                          );
                                          _moveTo(
                                            LatLng(
                                              cp.point.latitude - 0.002,
                                              cp.point.longitude,
                                            ),
                                            14.6,
                                          );
                                        },
                                        borderRadius: BorderRadius.circular(999),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isSelected
                                                ? const Color(0xFF059669)
                                                : Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: const Color(0xFF6EE7B7),
                                            ),
                                          ),
                                          child: Text(
                                            '${idx + 1}. $chipTitle',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: isSelected
                                                  ? Colors.white
                                                  : const Color(0xFF065F46),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _selectedCheckpoint != null
                                    ? '${_selectedCheckpoint!.name}: ${_selectedCheckpoint!.note}'
                                    : 'Ketuk salah satu pos di atas untuk melihat titik jalurnya di peta.',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.ink,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        // Isi Tab 1: KE PARKIRAN / KENDARAAN (Ramah & Tanpa Koordinat Mentah)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.creamSubtle,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.warmBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.navigation_rounded,
                                    size: 16,
                                    color: Color(0xFF1D4ED8),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      showUserDot
                                          ? '${NetworkGpsMonitorService.formatDistance(distanceToTargetKm)} dari posisi Anda • Arah $compassDir'
                                          : 'Menunggu lokasi GPS Anda…',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (trail != null) ...[
                                const SizedBox(height: 3),
                                Text(
                                  'Tujuan kendaraan: ${trail.trailheadName}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              if (cachedRoute != null) ...[
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: () => setState(
                                    () => _showRouteSteps = !_showRouteSteps,
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.alt_route_rounded,
                                        size: 14,
                                        color: Color(0xFF1D4ED8),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Rute tersimpan: ${cachedRoute.formattedDistance} (${cachedRoute.formattedDuration})',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF1D4ED8),
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        _showRouteSteps
                                            ? 'Tutup'
                                            : 'Lihat Belokan',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF1D4ED8),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_showRouteSteps &&
                                    cachedRoute.steps.isNotEmpty) ...[
                                  const Divider(height: 12),
                                  ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxHeight: 110),
                                    child: ListView.separated(
                                      shrinkWrap: true,
                                      padding: EdgeInsets.zero,
                                      itemCount: cachedRoute.steps.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: 4),
                                      itemBuilder: (_, i) {
                                        final step = cachedRoute.steps[i];
                                        return Row(
                                          children: [
                                            Text(
                                              '${i + 1}.',
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.forest,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                step.roadName.isNotEmpty
                                                    ? '${step.instruction} (${step.roadName})'
                                                    : step.instruction,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: AppColors.ink,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              step.formattedDistance,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 10),
                      // 2 Tombol Aksi Utama yang Jelas
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 42,
                              child: _isTrekkingMode
                                  ? ElevatedButton.icon(
                                      onPressed: _toggleStartWalkingSession,
                                      icon: Icon(
                                        _isRecordingBreadcrumb
                                            ? Icons.stop_circle_outlined
                                            : Icons.play_arrow_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        _isRecordingBreadcrumb
                                            ? 'Stop Jejak'
                                            : 'Mulai Jalan',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _isRecordingBreadcrumb
                                            ? const Color(0xFF7E22CE)
                                            : const Color(0xFF059669),
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                      ),
                                    )
                                  : OutlinedButton.icon(
                                      onPressed: _focusSmartView,
                                      icon: const Icon(
                                        Icons.pin_drop_rounded,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Fokus Peta',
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
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SizedBox(
                              height: 42,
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
                                icon: const Icon(
                                  Icons.explore_outlined,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Detail Wisata',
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

  Widget _buildModeTabButton({
    required bool active,
    required Color activeColor,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: active ? activeColor : AppColors.creamSubtle,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: active ? activeColor : AppColors.warmBorder,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: active ? Colors.white : activeColor,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: active ? Colors.white : AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
