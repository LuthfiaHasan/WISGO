import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:rancakin_mobile/core/localization/app_locale.dart';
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
  bool _isRecordingBreadcrumb = false;
  final List<LatLng> _breadcrumbPoints = <LatLng>[];
  double _breadcrumbDistanceKm = 0.0;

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

  String _compassDirection(double bearingDeg) {
    if (!AppLocale.isEn) {
      return NetworkGpsMonitorService.compassDirectionId(bearingDeg);
    }
    const labels = [
      'North',
      'Northeast',
      'East',
      'Southeast',
      'South',
      'Southwest',
      'West',
      'Northwest',
    ];
    final idx = ((bearingDeg + 22.5) % 360.0 ~/ 45.0) % 8;
    return labels[idx];
  }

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
    final updated = _tileService.findArea(
      _area.id,
      areaName: _area.name,
      center: _area.center,
    );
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
              ? AppLocale.tr(
                  'Peta mengikuti lokasi Anda secara otomatis.',
                  'Map is automatically following your location.',
                )
              : AppLocale.tr(
                  'Mode ikuti lokasi dimatikan.',
                  'Follow location mode turned off.',
                ),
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
          AppLocale.tr(
            'Koordinat GPS disalin: $text',
            'GPS coordinates copied: $text',
          ),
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
                          Expanded(
                            child: Text(
                              AppLocale.tr(
                                'Info Peta & Koordinat Darurat',
                                'Map Info & Emergency Coords',
                              ),
                              style: const TextStyle(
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
                                  Text(
                                    AppLocale.tr(
                                      'Koordinat GPS Anda Saat Ini',
                                      'Your Current GPS Coordinates',
                                    ),
                                    style: const TextStyle(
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
                                      fontSize: 11,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _copyCurrentCoords,
                              icon: const Icon(Icons.copy_rounded, size: 15),
                              label: Text(
                                AppLocale.tr('Salin', 'Copy'),
                                style: const TextStyle(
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
                            Text(
                              AppLocale.tr(
                                'Detail Paket Peta Tersimpan',
                                'Saved Map Package Details',
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              AppLocale.tr(
                                '• Sumber: ${MapboxConfig.activeProviderLabel}\n'
                                '• Gaya Peta: ${_area.stylesLabel}\n'
                                '• Cakupan: Radius ${_area.radiusKm.toStringAsFixed(0)} km (Zoom z${_area.minZoom}–z${_area.maxZoom})\n'
                                '• Ukuran di HP: ${_area.tileCount} ubin (${_area.sizeMb.toStringAsFixed(1)} MB)',
                                '• Source: ${MapboxConfig.activeProviderLabel}\n'
                                '• Map Style: ${_stylesLabel(_area)}\n'
                                '• Coverage: Radius ${_area.radiusKm.toStringAsFixed(0)} km (Zoom z${_area.minZoom}–z${_area.maxZoom})\n'
                                '• Device Size: ${_area.tileCount} tiles (${_area.sizeMb.toStringAsFixed(1)} MB)',
                              ),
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
                            AppLocale.tr(
                              'Memperbarui peta… ${(_tileService.downloadProgress * 100).round()}%',
                              'Updating map… ${(_tileService.downloadProgress * 100).round()}%',
                            ),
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
                                  SnackBar(
                                    backgroundColor: AppColors.forest,
                                    behavior: SnackBarBehavior.floating,
                                    content: Text(
                                      AppLocale.tr(
                                        'Peta area offline berhasil diperbarui!',
                                        'Offline area map updated!',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.refresh_rounded, size: 17),
                              label: Text(
                                AppLocale.tr(
                                  'Perbarui Peta Area',
                                  'Update Area Map',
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
          ? AppLocale.tr('Nyalakan GPS HP', 'Turn On Device GPS')
          : AppLocale.tr('Aktifkan Izin GPS', 'Enable GPS Permission');
    } else if (status == GpsFixStatus.locked) {
      bgColor = isOffline ? AppColors.terracotta : AppColors.forest;
      icon = isOffline
          ? Icons.airplanemode_active_rounded
          : Icons.satellite_alt_rounded;
      label = isOffline
          ? AppLocale.tr(
              'Mode Offline • GPS Satelit Aktif',
              'Offline Mode • Satellite GPS Active',
            )
          : AppLocale.tr(
              'Siap Offline • GPS Aktif',
              'Offline Ready • GPS Active',
            );
    } else if (status == GpsFixStatus.lastKnown) {
      bgColor = const Color(0xFFB45309);
      icon = Icons.gps_not_fixed_rounded;
      label = AppLocale.tr(
        'Posisi Terakhir • Mencari Satelit…',
        'Last Position • Searching Satellites…',
      );
    } else if (status == GpsFixStatus.searching) {
      bgColor = const Color(0xFF1D4ED8);
      icon = Icons.satellite_alt_rounded;
      label = AppLocale.tr(
        'Mencari Sinyal Satelit GPS…',
        'Searching GPS Satellites…',
      );
    } else {
      bgColor = isOffline ? AppColors.terracotta : AppColors.forest;
      icon = isOffline ? Icons.cloud_off_rounded : Icons.offline_pin_rounded;
      label = isOffline
          ? AppLocale.tr('Mode Offline • Simulasi', 'Offline Mode • Simulated')
          : AppLocale.tr('Siap Offline', 'Offline Ready');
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
                    _styleLabel(style),
                    style: TextStyle(
                      fontSize: 11,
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
              fontSize: 11,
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
            gpsStatus == GpsFixStatus.simulated
                ? AppLocale.tr('Simulasi', 'Simulated')
                : AppLocale.tr('Posisi Anda', 'Your Position'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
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
        ? AppLocale.tr(
            'Akurasi ±${_monitor.accuracyMeters!.round()} m',
            'Accuracy ±${_monitor.accuracyMeters!.round()} m',
          )
        : null;
    final headingText = (_monitor.headingDegrees != null &&
            gpsStatus == GpsFixStatus.locked)
        ? AppLocale.tr(
            'Menghadap ${_compassDirection(_monitor.headingDegrees!)}',
            'Facing ${_compassDirection(_monitor.headingDegrees!)}',
          )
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
                  Text(
                    AppLocale.tr(
                      'GPS Perangkat Belum Aktif',
                      'Device GPS Not Active',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.danger,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppLocale.tr(
                      'Aktifkan GPS satelit agar titik posisi Anda muncul di dalam radius ${area.radiusKm.toStringAsFixed(0)} km walau tanpa internet.',
                      'Enable satellite GPS so your position appears within the ${area.radiusKm.toStringAsFixed(0)} km radius even offline.',
                    ),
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
        AppLocale.tr(
          '${NetworkGpsMonitorService.formatDistance(distanceToCenterKm)} dari pusat area',
          '${NetworkGpsMonitorService.formatDistance(distanceToCenterKm)} from area center',
        ),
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
                    AppLocale.tr(
                      'Anda berada di dalam area peta (Radius ${area.radiusKm.toStringAsFixed(0)} km)',
                      'You are inside the map area (Radius ${area.radiusKm.toStringAsFixed(0)} km)',
                    ),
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
                    AppLocale.tr(
                      'Anda di luar radius peta • ${NetworkGpsMonitorService.formatDistance(distFromEdgeKm)} dari batas area',
                      'Outside map radius • ${NetworkGpsMonitorService.formatDistance(distFromEdgeKm)} from boundary',
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF9A3412),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    AppLocale.tr(
                      'Jarak ke pusat area ${NetworkGpsMonitorService.formatDistance(distanceToCenterKm)} (Arah $compassDir ${bearingDeg.round()}°)${accText != null ? ' • $accText' : ''}',
                      'Distance to center ${NetworkGpsMonitorService.formatDistance(distanceToCenterKm)} ($compassDir ${bearingDeg.round()}°)${accText != null ? ' • $accText' : ''}',
                    ),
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
                  ? AppLocale.tr(
                      'Mode Simulasi Web • Di HP Android/iOS, titik biru posisi Anda tampil real-time lewat satelit GPS meski tanpa sinyal.',
                      'Web Simulation Mode • On Android/iOS, your live blue GPS dot tracks via satellite even without signal.',
                    )
                  : AppLocale.tr(
                      'Mencari sinyal satelit GPS… Posisi Anda di dalam radius ${area.radiusKm.toStringAsFixed(0)} km akan tampil otomatis meski tanpa internet.',
                      'Searching GPS satellite signal… Your position within ${area.radiusKm.toStringAsFixed(0)} km appears automatically even offline.',
                    ),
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
    final compassDir = _compassDirection(bearingDeg);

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
          tooltip: AppLocale.tr('Kembali', 'Back'),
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
                  ? AppLocale.tr(
                      'Mode Tanpa Sinyal • Radius ${area.radiusKm.toStringAsFixed(0)} km',
                      'No-Signal Mode • Radius ${area.radiusKm.toStringAsFixed(0)} km',
                    )
                  : AppLocale.tr(
                      'Peta Area Offline • Radius ${area.radiusKm.toStringAsFixed(0)} km',
                      'Offline Area Map • Radius ${area.radiusKm.toStringAsFixed(0)} km',
                    ),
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
            tooltip: AppLocale.tr(
              'Lihat Seluruh Radius Area',
              'View Full Area Radius',
            ),
            onPressed: _focusAreaRadius,
            icon: const Icon(
              Icons.center_focus_strong_rounded,
              color: Colors.white,
            ),
          ),
          IconButton(
            tooltip: AppLocale.tr(
              'Info Peta & Koordinat Darurat',
              'Map Info & Emergency Coords',
            ),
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
                              AppLocale.tr(
                                'Jejak ${_breadcrumbDistanceKm.toStringAsFixed(2)} km • Ketuk reset',
                                'Track ${_breadcrumbDistanceKm.toStringAsFixed(2)} km • Tap to reset',
                              ),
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
                                _styleLabel(style),
                                style: TextStyle(
                                  fontSize: 11,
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
                      ? AppLocale.tr(
                          'Mengikuti Posisi Anda',
                          'Following Your Position',
                        )
                      : AppLocale.tr(
                          'Pusatkan & Ikuti Posisi Saya',
                          'Center & Follow My Position',
                        ),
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
                                  '${area.regency} • Radius ${area.radiusKm.toStringAsFixed(0)} km • ${_stylesLabel(area)}',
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
                                      ? AppLocale.tr(
                                          'Aktifkan GPS',
                                          'Enable GPS',
                                        )
                                      : (_autoFollowGps
                                          ? AppLocale.tr(
                                              'Mengikuti Posisi',
                                              'Following Position',
                                            )
                                          : AppLocale.tr(
                                              'Ikuti Posisi Saya',
                                              'Follow My Position',
                                            )),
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
                                label: Text(
                                  AppLocale.tr(
                                    'Detail Wisata',
                                    'Place Details',
                                  ),
                                  style: const TextStyle(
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
