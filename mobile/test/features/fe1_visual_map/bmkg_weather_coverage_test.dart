import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/hazard_alert_sos/bmkg_weather_coverage.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/hazard_alert_sos/hazard_sos_screen.dart';

void main() {
  testWidgets('The SOS card reports unavailable GPS without a weather status',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: HazardSosScreen()));
    await tester.pump(const Duration(milliseconds: 500));

    final location = find.text('GPS belum tersedia');
    await tester.scrollUntilVisible(
      location,
      220,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first,
    );
    expect(location, findsOneWidget);
    expect(find.text('Lokasi belum tersedia'), findsOneWidget);
    expect(find.text('Tanpa peringatan aktif'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('A Padang Pariaman warning does not apply to Kota Padang', () {
    final now = DateTime.utc(2026, 12, 23, 7);
    final coverage = BmkgWeatherCoverage.fromJson({
      'synced_at': now.toIso8601String(),
      'complete': true,
      'warnings': [
        {
          'title': '2 x 11 Anam Lingkuang',
          'area': 'Padang Pariaman',
          'expires': now.add(const Duration(hours: 1)).toIso8601String(),
          'rings': [
            [
              [-0.58, 100.24],
              [-0.58, 100.31],
              [-0.68, 100.31],
              [-0.68, 100.24],
              [-0.58, 100.24],
            ],
          ],
        },
      ],
    });

    expect(coverage.warningAt(const LatLng(-0.95, 100.36), now), isNull);
    expect(coverage.warningAt(const LatLng(-0.61, 100.27), now)?.title,
        '2 x 11 Anam Lingkuang');
    expect(coverage.warningAt(const LatLng(-0.58, 100.27), now), isNotNull);
    expect(
      coverage.warningAt(
        const LatLng(-0.61, 100.27),
        now.add(const Duration(hours: 1)),
      ),
      isNull,
    );
  });
}
