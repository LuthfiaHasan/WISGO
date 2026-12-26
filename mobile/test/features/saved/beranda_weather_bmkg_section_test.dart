import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/hazard_alert_sos/bmkg_weather_coverage.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/beranda_current_weather_card.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/beranda_weather_bmkg_section.dart';
import 'package:rancakin_mobile/features/trip_planner/models/weather_model.dart';

void main() {
  testWidgets('Beranda hides weather alerts until there is a GPS match',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BerandaWeatherBmkgSection(onOpenSos: () {})),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PERINGATAN CUACA BMKG'), findsNothing);
    expect(find.text('CUACA TERKINI'), findsOneWidget);
    expect(find.text('Menunggu lokasi perangkat'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('The green card shows measured weather and its source',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final weather = DestinationWeather(
      cityName: 'Kota Padang',
      destinationName: 'Kota Padang',
      currentTemp: 27,
      feelsLikeTemp: 30,
      currentCondition: 'Cerah Berawan',
      conditionIcon: Icons.wb_cloudy_rounded,
      humidity: 82,
      windSpeedKmh: 14,
      visibilityKm: 8.5,
      observedAt: DateTime.utc(2026, 12, 23, 14),
      uvIndex: '',
      rainProbability: 0,
      lastUpdatedTime: '',
      hourlyForecast: const [],
      tripAlert: const WeatherTripAlert(
        severity: '',
        title: '',
        description: '',
        validUntil: '',
        practicalAdvice: [],
      ),
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: BerandaCurrentWeatherCard(
          weather: weather,
          hasLocation: true,
          isLoading: false,
        ),
      ),
    ));

    expect(find.text('27°C'), findsOneWidget);
    expect(find.text('82%'), findsOneWidget);
    expect(find.text('14 km/j'), findsOneWidget);
    expect(find.text('8.5 km'), findsOneWidget);
    expect(find.textContaining('WeatherAPI'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A matched BMKG warning shows its headline and opens SOS',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var openedSos = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: LocalBmkgWarningCard(
              warning: BmkgAreaWarning(
                title: 'Hujan lebat disertai petir',
                area: 'Contoh wilayah BMKG',
                expires: DateTime.utc(2026, 12, 24),
                rings: const [],
              ),
              onOpenSos: () => openedSos = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final heading = find.text('PERINGATAN CUACA BMKG');
    expect(heading, findsOneWidget);
    expect(find.text('Hujan lebat disertai petir'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(heading);
    expect(openedSos, isTrue);
  });
}
