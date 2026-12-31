import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../trip_planner/models/weather_model.dart';

enum _WeatherAtmosphere { sunny, partlyCloudy, cloudy, rain, storm }

class BerandaCurrentWeatherCard extends StatelessWidget {
  const BerandaCurrentWeatherCard({
    super.key,
    required this.weather,
    required this.hasLocation,
    required this.isLoading,
  });

  final DestinationWeather? weather;
  final bool hasLocation;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final current = weather;
    final condition = switch (current?.conditionIcon) {
      Icons.wb_sunny_rounded => _WeatherAtmosphere.sunny,
      Icons.wb_cloudy_rounded => _WeatherAtmosphere.partlyCloudy,
      Icons.grain_rounded ||
      Icons.water_drop_rounded =>
        _WeatherAtmosphere.rain,
      Icons.thunderstorm_rounded => _WeatherAtmosphere.storm,
      _ => _WeatherAtmosphere.cloudy,
    };
    final String status;
    if (current != null) {
      status = AppLocale.tr(
        current.currentCondition,
        current.providerCondition ?? 'Current conditions',
      );
    } else if (!hasLocation) {
      status = AppLocale.tr(
          'Menunggu lokasi perangkat', 'Waiting for your location');
    } else if (isLoading) {
      status = AppLocale.tr('Memuat cuaca…', 'Loading weather…');
    } else {
      status =
          AppLocale.tr('Data cuaca belum tersedia', 'Weather data unavailable');
    }
    final observedAt = current?.observedAt?.toLocal();
    final sourceLabel = observedAt == null
        ? null
        : 'WeatherAPI • ${MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(observedAt),
          )}';
    final visibility = current?.visibilityKm;
    const accent = Color(0xFFFDE68A);

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF173B30),
              Color(0xFF1E4C3E),
              Color(0xFF132D22),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            // 1. Ilustrasi Vektor Atmosfer Cuaca Ringan (Matahari / Awan / Hujan / Petir)
            if (current != null)
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _WeatherAtmospherePainter(condition: condition),
                  ),
                ),
              ),

            // 2. Konten Utama Widget Cuaca
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: current == null
                                        ? AppColors.muted
                                        : const Color(0xFF86EFAC),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    AppLocale.tr(
                                      'CUACA TERKINI',
                                      'LIVE WEATHER',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.0,
                                      color: AppColors.cream
                                          .withValues(alpha: 0.82),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              AppLocale.tr(
                                'Sekitar lokasi Anda',
                                'Near your location',
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              status,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.82),
                              ),
                            ),
                            if (sourceLabel != null)
                              Text(
                                sourceLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.white.withValues(alpha: 0.72),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Icon(
                              current?.conditionIcon ??
                                  Icons.cloud_off_outlined,
                              size: 20,
                              color: accent,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              current == null
                                  ? '—'
                                  : '${current.currentTemp}°C',
                              style: const TextStyle(
                                fontSize: 27,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                height: 1.0,
                                letterSpacing: -0.8,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Strip Metrik Transparan
                  Container(
                    padding:
                        const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildMiniStat(
                            icon: Icons.water_drop_outlined,
                            iconColor: accent,
                            label: AppLocale.tr('Kelembapan', 'Humidity'),
                            value:
                                current == null ? '—' : '${current.humidity}%',
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 24,
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                        Expanded(
                          child: _buildMiniStat(
                            icon: Icons.air_rounded,
                            iconColor: accent,
                            label: AppLocale.tr('Angin', 'Wind'),
                            value: current == null
                                ? '—'
                                : AppLocale.tr(
                                    '${current.windSpeedKmh} km/j',
                                    '${current.windSpeedKmh} km/h',
                                  ),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 24,
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                        Expanded(
                          child: _buildMiniStat(
                            icon: Icons.visibility_outlined,
                            iconColor: accent,
                            label: AppLocale.tr('Pandangan', 'Visibility'),
                            value: visibility == null
                                ? '—'
                                : '${visibility.toStringAsFixed(1)} km',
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
    );
  }

  Widget _buildMiniStat({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: iconColor),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: Colors.white.withValues(alpha: 0.68),
          ),
        ),
      ],
    );
  }
}

/// Painter vektor ultra-ringan untuk menggambar atmosfer cuaca di atas kartu
/// hijau WISGO (matahari, awan, tetes hujan, atau kilat petir) tanpa animasi berat.
class _WeatherAtmospherePainter extends CustomPainter {
  final _WeatherAtmosphere condition;

  const _WeatherAtmospherePainter({required this.condition});

  @override
  void paint(Canvas canvas, Size size) {
    switch (condition) {
      case _WeatherAtmosphere.sunny:
        _drawSun(
          canvas,
          center: Offset(size.width - 42, 26),
          radius: 17,
          withRays: true,
          glowRadius: 72,
        );
        break;

      case _WeatherAtmosphere.partlyCloudy:
        _drawSun(
          canvas,
          center: Offset(size.width - 36, 22),
          radius: 14,
          withRays: false,
          glowRadius: 58,
        );
        _drawCloud(
          canvas,
          origin: Offset(size.width - 88, 22),
          scale: 0.95,
          opacity: 0.22,
        );
        _drawCloud(
          canvas,
          origin: Offset(size.width - 48, 36),
          scale: 0.72,
          opacity: 0.14,
        );
        break;

      case _WeatherAtmosphere.cloudy:
        _drawCloud(
          canvas,
          origin: Offset(size.width - 96, 12),
          scale: 1.05,
          opacity: 0.20,
        );
        _drawCloud(
          canvas,
          origin: Offset(size.width - 54, 30),
          scale: 0.85,
          opacity: 0.14,
        );
        _drawCloud(
          canvas,
          origin: Offset(10, size.height - 46),
          scale: 0.75,
          opacity: 0.08,
        );
        break;

      case _WeatherAtmosphere.rain:
        _drawCloud(
          canvas,
          origin: Offset(size.width - 98, 8),
          scale: 1.05,
          opacity: 0.24,
        );
        _drawCloud(
          canvas,
          origin: Offset(size.width - 52, 20),
          scale: 0.78,
          opacity: 0.16,
        );
        _drawRaindrops(
          canvas,
          size: size,
          heavy: false,
        );
        break;

      case _WeatherAtmosphere.storm:
        _drawCloud(
          canvas,
          origin: Offset(size.width - 104, 6),
          scale: 1.12,
          opacity: 0.28,
        );
        _drawCloud(
          canvas,
          origin: Offset(size.width - 54, 18),
          scale: 0.82,
          opacity: 0.18,
        );
        _drawRaindrops(
          canvas,
          size: size,
          heavy: true,
        );
        _drawLightningBolt(
          canvas,
          top: Offset(size.width - 60, 34),
        );
        break;
    }
  }

  void _drawSun(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required bool withRays,
    required double glowRadius,
  }) {
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFDE68A).withValues(alpha: 0.44),
          const Color(0xFFF59E0B).withValues(alpha: 0.14),
          Colors.transparent,
        ],
        stops: const [0.0, 0.48, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: glowRadius));
    canvas.drawCircle(center, glowRadius, glowPaint);

    if (withRays) {
      final rayPaint = Paint()
        ..color = const Color(0xFFFEF08A).withValues(alpha: 0.45)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      for (int i = 0; i < 8; i++) {
        final angle = i * (math.pi / 4);
        final start = Offset(
          center.dx + math.cos(angle) * (radius + 4),
          center.dy + math.sin(angle) * (radius + 4),
        );
        final end = Offset(
          center.dx + math.cos(angle) * (radius + 11),
          center.dy + math.sin(angle) * (radius + 11),
        );
        canvas.drawLine(start, end, rayPaint);
      }
    }

    final orbPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFEF08A), Color(0xFFF59E0B)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, orbPaint);
  }

  void _drawCloud(
    Canvas canvas, {
    required Offset origin,
    required double scale,
    required double opacity,
  }) {
    final paint = Paint()..color = Colors.white.withValues(alpha: opacity);
    final r1 = 15.0 * scale;
    final r2 = 19.0 * scale;
    final r3 = 13.0 * scale;
    final baseY = origin.dy + 22 * scale;

    canvas.drawCircle(
        Offset(origin.dx + 18 * scale, baseY - 4 * scale), r1, paint);
    canvas.drawCircle(
        Offset(origin.dx + 36 * scale, baseY - 10 * scale), r2, paint);
    canvas.drawCircle(
        Offset(origin.dx + 54 * scale, baseY - 3 * scale), r3, paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          origin.dx + 6 * scale,
          baseY - 6 * scale,
          60 * scale,
          17 * scale,
        ),
        Radius.circular(10 * scale),
      ),
      paint,
    );
  }

  void _drawRaindrops(
    Canvas canvas, {
    required Size size,
    required bool heavy,
  }) {
    final dropPaint = Paint()
      ..color = const Color(0xFFBAE6FD).withValues(alpha: heavy ? 0.55 : 0.45)
      ..strokeWidth = heavy ? 2.0 : 1.7
      ..strokeCap = StrokeCap.round;

    final drops = <Offset>[
      Offset(size.width - 94, 42),
      Offset(size.width - 78, 48),
      Offset(size.width - 62, 40),
      Offset(size.width - 46, 46),
      Offset(size.width - 30, 39),
      Offset(size.width - 86, 62),
      Offset(size.width - 54, 60),
      Offset(size.width - 24, 58),
      if (heavy) ...[
        Offset(size.width - 110, 52),
        Offset(size.width - 70, 68),
        Offset(size.width - 38, 66),
      ],
    ];

    for (final start in drops) {
      final end = Offset(start.dx - 4.5, start.dy + (heavy ? 12.0 : 9.5));
      canvas.drawLine(start, end, dropPaint);
    }
  }

  void _drawLightningBolt(Canvas canvas, {required Offset top}) {
    final path = Path()
      ..moveTo(top.dx + 3, top.dy)
      ..lineTo(top.dx - 5, top.dy + 13)
      ..lineTo(top.dx + 1, top.dy + 13)
      ..lineTo(top.dx - 4, top.dy + 25)
      ..lineTo(top.dx + 8, top.dy + 10)
      ..lineTo(top.dx + 2, top.dy + 10)
      ..close();

    final glowPaint = Paint()
      ..color = const Color(0xFFFDE047).withValues(alpha: 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawPath(path, glowPaint);

    final boltPaint = Paint()..color = const Color(0xFFFDE047);
    canvas.drawPath(path, boltPaint);
  }

  @override
  bool shouldRepaint(covariant _WeatherAtmospherePainter oldDelegate) {
    return oldDelegate.condition != condition;
  }
}
