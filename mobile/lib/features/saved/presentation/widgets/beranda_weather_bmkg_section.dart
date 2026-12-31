import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/localization/app_locale.dart';
import '../../../fe1_visual_map/hazard_alert_sos/bmkg_local_weather_monitor.dart';
import '../../../fe1_visual_map/hazard_alert_sos/bmkg_weather_coverage.dart';
import '../../../trip_planner/models/weather_model.dart';
import 'beranda_current_weather_card.dart';

class BerandaWeatherBmkgSection extends StatefulWidget {
  final VoidCallback onOpenSos;

  const BerandaWeatherBmkgSection({super.key, required this.onOpenSos});

  @override
  State<BerandaWeatherBmkgSection> createState() =>
      _BerandaWeatherBmkgSectionState();
}

class _BerandaWeatherBmkgSectionState extends State<BerandaWeatherBmkgSection> {
  final _monitor = BmkgLocalWeatherMonitor.instance;
  DestinationWeather? _currentWeather;
  String? _weatherArea;
  DateTime? _weatherRequestedAt;
  bool _isLoadingWeather = false;

  @override
  void initState() {
    super.initState();
    _monitor.watch(_onWeatherChanged);
    _onWeatherChanged();
  }

  @override
  void dispose() {
    _monitor.unwatch(_onWeatherChanged);
    super.dispose();
  }

  void _onWeatherChanged() {
    final position = _monitor.position;
    // Round the location to the nearby area for routine weather readings.
    final area = position == null
        ? null
        : '${position.latitude.toStringAsFixed(2)},${position.longitude.toStringAsFixed(2)}';
    if (area != _weatherArea) {
      _weatherArea = area;
      _currentWeather = null;
      _weatherRequestedAt = null;
      _isLoadingWeather = false;
    }

    final now = DateTime.now();
    final previousRequest = _weatherRequestedAt;
    final retryAfter = _currentWeather == null
        ? const Duration(minutes: 2)
        : const Duration(minutes: 10);
    if (area != null &&
        (previousRequest == null ||
            now.difference(previousRequest) >= retryAfter)) {
      _weatherRequestedAt = now;
      _isLoadingWeather = true;
      unawaited(_loadWeather(area, now));
    }
    setState(() {});
  }

  Future<void> _loadWeather(String area, DateTime requestedAt) async {
    final coordinates = area.split(',');
    final weather = await DestinationWeather.fetchLiveFromWeatherApi(
      destinationName: 'Sekitar lokasi Anda',
      latitude: double.parse(coordinates[0]),
      longitude: double.parse(coordinates[1]),
    );
    if (!mounted || _weatherRequestedAt != requestedAt) return;
    setState(() {
      if (weather.observedAt != null) _currentWeather = weather;
      _isLoadingWeather = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final warning = _monitor.localWarning;
    final observedAt = _currentWeather?.observedAt;
    final weather = observedAt != null &&
            DateTime.now().difference(observedAt) < const Duration(hours: 1)
        ? _currentWeather
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        children: [
          BerandaCurrentWeatherCard(
            weather: weather,
            hasLocation: _weatherArea != null,
            isLoading: _isLoadingWeather,
          ),
          if (warning != null) ...[
            const SizedBox(height: 10),
            LocalBmkgWarningCard(warning: warning, onOpenSos: widget.onOpenSos),
          ],
        ],
      ),
    );
  }
}

class LocalBmkgWarningCard extends StatelessWidget {
  final BmkgAreaWarning warning;
  final VoidCallback onOpenSos;

  const LocalBmkgWarningCard({
    super.key,
    required this.warning,
    required this.onOpenSos,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onOpenSos,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFFDC2626).withValues(alpha: 0.45),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFDC2626).withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Strip header merah live ringkas (selaras dengan BMKG di SOS)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF991B1B), Color(0xFFDC2626)],
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFCA5A5),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        AppLocale.tr(
                          'PERINGATAN CUACA BMKG',
                          'BMKG WEATHER WARNING',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Konten peringatan singkat + tombol arah ke SOS
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.warning_amber_rounded,
                        size: 19,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            warning.headline,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              height: 1.32,
                              color: Color(0xFF7F1D1D),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppLocale.tr(
                              'Peringatan untuk lokasi Anda · Lihat di SOS',
                              'Warning for your location · View in SOS',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF991B1B)
                                  .withValues(alpha: 0.78),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: Color(0xFFDC2626),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
