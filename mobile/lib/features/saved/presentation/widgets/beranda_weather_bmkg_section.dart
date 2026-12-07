import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../fe1_visual_map/data/destination_repository.dart';
import '../../../fe1_visual_map/models/destination_model.dart';

/// Kondisi cuaca dinamis untuk ilustrasi di dalam kartu hijau WISGO.
enum WisgoWeatherCondition {
  sunny,
  partlyCloudy,
  cloudy,
  rain,
  storm,
}

class _WeatherDisplayMeta {
  final String tempC;
  final String statusId;
  final String statusEn;
  final String humidity;
  final String windId;
  final String windEn;
  final String visibility;
  final IconData badgeIcon;
  final Color accentColor;
  final Color dotColor;

  const _WeatherDisplayMeta({
    required this.tempC,
    required this.statusId,
    required this.statusEn,
    required this.humidity,
    required this.windId,
    required this.windEn,
    required this.visibility,
    required this.badgeIcon,
    required this.accentColor,
    required this.dotColor,
  });
}

/// Widget **Cuaca Terkini + Peringatan Dini BMKG Ringkas** untuk Beranda WISGO.
///
/// - Latar kartu cuaca **tetap hijau khas WISGO**, namun ilustrasi atmosfer
///   di dalamnya (matahari, awan, rintik air hujan, petir) + metrik berubah
///   otomatis menyesuaikan kondisi cuaca secara ringan via `CustomPainter` statis
///   (`RepaintBoundary`, 0% beban animasi CPU/GPU saat diam).
/// - Kartu **Peringatan BMKG (merah)** di bawah kartu cuaca **hanya muncul**
///   ketika `BMKGNowcastStatusModel.hasActiveSumbarAlert == true` (sinkron
///   dengan kartu BMKG pada halaman SOS).
class BerandaWeatherBmkgSection extends StatefulWidget {
  final VoidCallback onOpenSos;

  /// Opsional: override status BMKG (berguna untuk pengujian & pratinjau).
  final BMKGNowcastStatusModel? initialBmkgStatus;

  /// Opsional: override kondisi cuaca (berguna untuk pengujian & pratinjau).
  final WisgoWeatherCondition? initialCondition;

  /// Opsional: lewati fetch jaringan otomatis (berguna di lingkungan test).
  final bool autoFetchBmkg;

  const BerandaWeatherBmkgSection({
    super.key,
    required this.onOpenSos,
    this.initialBmkgStatus,
    this.initialCondition,
    this.autoFetchBmkg = true,
  });

  @override
  State<BerandaWeatherBmkgSection> createState() =>
      _BerandaWeatherBmkgSectionState();
}

class _BerandaWeatherBmkgSectionState extends State<BerandaWeatherBmkgSection> {
  final DestinationRepository _repository = DestinationRepository();
  BMKGNowcastStatusModel? _bmkgStatus;

  @override
  void initState() {
    super.initState();
    _bmkgStatus = widget.initialBmkgStatus;
    if (widget.autoFetchBmkg && widget.initialBmkgStatus == null) {
      _loadBmkgStatusOnce();
    }
  }

  Future<void> _loadBmkgStatusOnce() async {
    try {
      final status = await _repository.getBMKGNowcastAlerts();
      if (!mounted) return;
      setState(() => _bmkgStatus = status);
    } catch (_) {
      // Aman saat offline: tidak mengganggu Beranda
    }
  }

  WisgoWeatherCondition _resolveCondition() {
    if (widget.initialCondition != null) return widget.initialCondition!;

    final bmkg = _bmkgStatus;
    if (bmkg != null && bmkg.hasActiveSumbarAlert) {
      final alertTitle = bmkg.alerts.isNotEmpty
          ? '${bmkg.alerts.first.title} ${bmkg.alerts.first.description}'
          : '';
      final text =
          '${bmkg.sumbarStatus} ${bmkg.sumbarSummary} $alertTitle'.toLowerCase();
      if (text.contains('petir') ||
          text.contains('kilat') ||
          text.contains('badai') ||
          text.contains('angin kencang') ||
          text.contains('siaga') ||
          text.contains('ekstrem')) {
        return WisgoWeatherCondition.storm;
      }
      return WisgoWeatherCondition.rain;
    }

    // Kondisi normal berdasarkan waktu lokal (WIB)
    final hour = DateTime.now().hour;
    if (hour >= 6 && hour < 12) return WisgoWeatherCondition.sunny;
    if (hour >= 12 && hour < 17) return WisgoWeatherCondition.partlyCloudy;
    return WisgoWeatherCondition.cloudy;
  }

  _WeatherDisplayMeta _metaFor(WisgoWeatherCondition condition) {
    switch (condition) {
      case WisgoWeatherCondition.sunny:
        return const _WeatherDisplayMeta(
          tempC: '29°C',
          statusId: 'Cerah • Sangat nyaman untuk jelajah',
          statusEn: 'Sunny • Ideal for exploring',
          humidity: '72%',
          windId: '9 km/j',
          windEn: '9 km/h',
          visibility: '10 km',
          badgeIcon: Icons.wb_sunny_rounded,
          accentColor: Color(0xFFFDE68A),
          dotColor: Color(0xFF86EFAC),
        );
      case WisgoWeatherCondition.partlyCloudy:
        return const _WeatherDisplayMeta(
          tempC: '28°C',
          statusId: 'Cerah Berawan • Nyaman untuk wisata',
          statusEn: 'Partly Cloudy • Great for travel',
          humidity: '80%',
          windId: '11 km/j',
          windEn: '11 km/h',
          visibility: '10 km',
          badgeIcon: Icons.wb_cloudy_rounded,
          accentColor: Color(0xFFFDE68A),
          dotColor: Color(0xFF86EFAC),
        );
      case WisgoWeatherCondition.cloudy:
        return const _WeatherDisplayMeta(
          tempC: '26°C',
          statusId: 'Berawan Sejuk • Udara lembap nyaman',
          statusEn: 'Cloudy & Cool • Comfortable breeze',
          humidity: '85%',
          windId: '12 km/j',
          windEn: '12 km/h',
          visibility: '9 km',
          badgeIcon: Icons.cloud_rounded,
          accentColor: Color(0xFFBAE6FD),
          dotColor: Color(0xFF93C5FD),
        );
      case WisgoWeatherCondition.rain:
        return const _WeatherDisplayMeta(
          tempC: '25°C',
          statusId: 'Hujan Ringan–Sedang • Siapkan jas hujan',
          statusEn: 'Rainy • Bring rain gear',
          humidity: '91%',
          windId: '18 km/j',
          windEn: '18 km/h',
          visibility: '6 km',
          badgeIcon: Icons.water_drop_rounded,
          accentColor: Color(0xFF7DD3FC),
          dotColor: Color(0xFF38BDF8),
        );
      case WisgoWeatherCondition.storm:
        return const _WeatherDisplayMeta(
          tempC: '24°C',
          statusId: 'Hujan Lebat & Petir • Waspada jalur wisata',
          statusEn: 'Heavy Rain & Storm • Stay cautious',
          humidity: '94%',
          windId: '26 km/j',
          windEn: '26 km/h',
          visibility: '4 km',
          badgeIcon: Icons.thunderstorm_rounded,
          accentColor: Color(0xFFFCD34D),
          dotColor: Color(0xFFFCA5A5),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final condition = _resolveCondition();
    final meta = _metaFor(condition);
    final bmkg = _bmkgStatus;
    final hasBmkgAlert = bmkg?.hasActiveSumbarAlert == true;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildGreenWeatherCard(condition: condition, meta: meta),
        if (hasBmkgAlert && bmkg != null) ...[
          const SizedBox(height: 10),
          _buildCompactBmkgAlertCard(bmkg),
        ],
      ],
    );
  }

  Widget _buildGreenWeatherCard({
    required WisgoWeatherCondition condition,
    required _WeatherDisplayMeta meta,
  }) {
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
                                    color: meta.dotColor,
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
                                'Kota Padang, Sumbar',
                                'Padang City, West Sumatra',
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
                              AppLocale.tr(meta.statusId, meta.statusEn),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.82),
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
                              meta.badgeIcon,
                              size: 20,
                              color: meta.accentColor,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              meta.tempC,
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
                            iconColor: meta.accentColor,
                            label: AppLocale.tr('Kelembaban', 'Humidity'),
                            value: meta.humidity,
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
                            iconColor: meta.accentColor,
                            label: AppLocale.tr('Angin', 'Wind'),
                            value: AppLocale.tr(meta.windId, meta.windEn),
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
                            iconColor: meta.accentColor,
                            label: AppLocale.tr('Pandangan', 'Visibility'),
                            value: meta.visibility,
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

  /// Versi singkat Card Peringatan Dini BMKG berwarna merah di Beranda.
  /// Hanya tampil saat ada peringatan cuaca buruk aktif di Sumatera Barat.
  Widget _buildCompactBmkgAlertCard(BMKGNowcastStatusModel bmkg) {
    final firstAlert = bmkg.alerts.isNotEmpty ? bmkg.alerts.first : null;
    final headline = (firstAlert != null && firstAlert.description.trim().isNotEmpty)
        ? firstAlert.description.trim()
        : (firstAlert != null && firstAlert.title.trim().isNotEmpty)
            ? firstAlert.title.trim()
            : bmkg.sumbarSummary.trim();
    final isSiaga = bmkg.sumbarStatus.toUpperCase().contains('SIAGA');
    final levelBadge = isSiaga ? 'SIAGA BMKG' : 'WASPADA BMKG';

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: widget.onOpenSos,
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
                          'LIVE • PERINGATAN CUACA BMKG',
                          'LIVE • BMKG WEATHER ALERT',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        levelBadge,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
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
                            headline,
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
                              'Ketuk untuk detail BMKG & info jalur di SOS',
                              'Tap for BMKG details & SOS info',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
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
            fontSize: 9.5,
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
  final WisgoWeatherCondition condition;

  const _WeatherAtmospherePainter({required this.condition});

  @override
  void paint(Canvas canvas, Size size) {
    switch (condition) {
      case WisgoWeatherCondition.sunny:
        _drawSun(
          canvas,
          center: Offset(size.width - 42, 26),
          radius: 17,
          withRays: true,
          glowRadius: 72,
        );
        break;

      case WisgoWeatherCondition.partlyCloudy:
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

      case WisgoWeatherCondition.cloudy:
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

      case WisgoWeatherCondition.rain:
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

      case WisgoWeatherCondition.storm:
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

    canvas.drawCircle(Offset(origin.dx + 18 * scale, baseY - 4 * scale), r1, paint);
    canvas.drawCircle(Offset(origin.dx + 36 * scale, baseY - 10 * scale), r2, paint);
    canvas.drawCircle(Offset(origin.dx + 54 * scale, baseY - 3 * scale), r3, paint);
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
