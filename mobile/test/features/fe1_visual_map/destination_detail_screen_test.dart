import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/destination_detail/destination_detail_screen.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/destination_detail/utils/destination_travel_estimator.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/models/destination_model.dart';
import 'package:rancakin_mobile/features/reports/services/destination_closure_report_service.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/add_review_modal.dart';
import 'package:rancakin_mobile/features/saved/services/destination_review_store.dart';

DestinationModel _makeTestDestination({
  String id = 'test-dest-harau',
  String name = 'Lembah Harau Test',
  String distanceKm = '120 km',
  MedanIndicatorModel? medanIndicator,
}) {
  return DestinationModel(
    id: id,
    name: name,
    category: 'Alam & Geopark',
    cityRegency: 'Kab. Lima Puluh Kota',
    description: 'Tebing granit alami yang asri untuk uji halaman detail destinasi.',
    latitude: -0.108,
    longitude: 100.665,
    coverImage: '',
    crowdLevel: 'Sepi',
    distanceKm: distanceKm,
    travelTime: '2 jam',
    entryFee: 'Rp 5.000',
    medanIndicator: medanIndicator,
  );
}

SavedDestinationModel _makeTestPlace({
  String id = 'test-dest-harau',
  String title = 'Lembah Harau Test',
  List<UserReview> reviews = const [],
}) {
  return SavedDestinationModel(
    id: id,
    baroIndex: 0,
    region: 'Lima Puluh Kota',
    subRegion: 'Kab. Lima Puluh Kota',
    natureType: 'Alam & Geopark',
    categoryTag: 'Alam & Geopark',
    title: title,
    distance: '120 km',
    distanceKm: 120.0,
    duration: '2 jam',
    terrainNote: 'Aspal mulus',
    imageUrl: '',
    perdaRef: '',
    rating: 0.0,
    reviewsCount: reviews.length,
    facilities: const ['Parkir Luas', 'Toilet Bersih'],
    reviews: reviews,
    denahPoints: const [],
    verticalFees: const [],
    calcRates: const CalcRates(tiket: 5000, motor: 2000, mobil: 5000),
    tariffs: const [],
    latitude: -0.108,
    longitude: 100.665,
    province: 'Sumatera Barat',
  );
}

void main() {
  const validTestJwt =
      'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1c3ItdGVzdCJ9.abcdefghijklmnopqrstuvwxyz0123456789';

  setUp(() {
    AppLocale.setLocale('id');
    ApiConfig.clearAuth();
    ApiConfig.useLocalhost();
    ApiClient.testHttpClient = null;
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
    DestinationClosureReportService.instance.reopenDestination('test-dest-harau');
  });

  group('DestinationTravelEstimator unit tests', () {
    test('parseDestinationDistanceKm supports comma decimal and fallback', () {
      expect(parseDestinationDistanceKm('12,5 km dari Padang'), 12.5);
      expect(parseDestinationDistanceKm('0 km', fallbackDistanceKm: 18.0), 18.0);
      expect(parseDestinationDistanceKm('-', fallbackDistanceKm: 0.0), 0.0);
    });

    test('formatEstimatedMinutes clamps bounds and formats hours/minutes', () {
      expect(formatEstimatedMinutes(2), '± 5 mnt');
      expect(formatEstimatedMinutes(45), '± 45 mnt');
      expect(formatEstimatedMinutes(120), '± 2 jam');
      expect(formatEstimatedMinutes(135), '± 2j 15m');
      expect(formatEstimatedMinutes(999), '± 12 jam');
    });

    test('resolveVehicleEstimates handles empty, multi-mode, walk-only, and custom text', () {
      final dest = _makeTestDestination(distanceKm: '40 km');
      const emptyMedan = MedanIndicatorModel(
        vehicleAccess: '-',
        trekkingLevel: '-',
        cellularSignal: '-',
        facilities: '-',
        guideNeed: '-',
      );
      expect(resolveVehicleEstimates(destination: dest, medan: emptyMedan), isEmpty);

      const multiMedan = MedanIndicatorModel(
        vehicleAccess: 'Motor, Mobil, Jalan Kaki',
        trekkingLevel: 'Sedang',
        cellularSignal: '4G Kuat',
        facilities: 'Ada',
        guideNeed: 'Opsional',
      );
      final modes = resolveVehicleEstimates(destination: dest, medan: multiMedan);
      expect(modes.map((m) => m.mode).toList(), ['Motor', 'Mobil Pribadi', 'Jalan Kaki']);
      expect(modes.last.isFinalLeg, isTrue);

      final nearDest = _makeTestDestination(distanceKm: '2 km');
      const walkOnly = MedanIndicatorModel(
        vehicleAccess: 'Jalan Kaki',
        trekkingLevel: 'Mudah',
        cellularSignal: '4G Kuat',
        facilities: '-',
        guideNeed: '-',
      );
      final walkModes = resolveVehicleEstimates(destination: nearDest, medan: walkOnly);
      expect(walkModes.length, 1);
      expect(walkModes.first.isFinalLeg, isFalse);
      expect(walkModes.first.durationLabel, '± 30 mnt');

      const customMedan = MedanIndicatorModel(
        vehicleAccess: 'Kereta Gantung',
        trekkingLevel: '-',
        cellularSignal: '-',
        facilities: '-',
        guideNeed: '-',
      );
      final customModes = resolveVehicleEstimates(destination: dest, medan: customMedan);
      expect(customModes.length, 1);
      expect(customModes.first.mode, 'Kereta Gantung');
      expect(customModes.first.durationLabel, '-');
    });
  });

  group('DestinationDetailScreen security, state & resilience tests', () {
    testWidgets('closure banner hides admin reopen button for tourists (#1)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      ApiClient.testHttpClient = MockClient((_) async => http.Response('{}', 404));

      final place = _makeTestPlace();
      DestinationClosureReportService.instance.closeDestinationDirectly(
        destinationId: place.id,
        destinationTitle: place.title,
        reason: 'Longsor',
        description: 'Akses jalan terputus sementara.',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DestinationDetailScreen(
            destination: _makeTestDestination(),
            fullData: place,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DESTINASI RESMI DITUTUP PERMANEN'), findsOneWidget);
      expect(find.text('Buka Kembali (Admin)'), findsNothing);
      expect(find.text('Reopen (Admin)'), findsNothing);
    });

    testWidgets('reviews tab removes fake Comment UI, keeps counts in sync, and handles broken avatar (#3, #4, #5, #7)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));

      ApiClient.testHttpClient = MockClient((request) async {
        if (request.url.path.endsWith('/reviews')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OK',
              'data': {
                'summary': {
                  'avg_rating': 4.5,
                  'total_reviews': 12,
                  'verified_count': 5,
                },
                'reviews': [
                  {
                    'id': 'rev-live-1',
                    'user_name': 'Siti Rahma',
                    'rating': 4.5,
                    'review_comment': 'Pemandangan sangat bersih dan udara sejuk di pagi hari.',
                    'helpful_count': 3,
                    'is_gps_verified': true,
                    'avatar_url': 'https://invalid.local/offline-avatar.png',
                    'created_at': DateTime.now().toIso8601String(),
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: DestinationDetailScreen(
            destination: _makeTestDestination(),
            fullData: _makeTestPlace(),
            initialSection: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tab switcher and summary card both report 12 (synced with _effectiveTotalReviews)
      expect(find.text('Ulasan (12)'), findsOneWidget);
      expect(find.text('12 Ulasan'), findsOneWidget);
      // Fake Comment UI is completely gone; localized Bagikan is rendered
      expect(find.text('Comment'), findsNothing);
      expect(find.text('Fajar Ramadhan'), findsNothing);
      expect(find.text('Bagikan'), findsOneWidget);
      // No unhandled image exception on broken avatar URL
      expect(tester.takeException(), isNull);
    });

    testWidgets('bookmark uses AuthGuard consistently and blocks unauthenticated taps (#6)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      ApiClient.testHttpClient = MockClient((_) async => http.Response('{}', 404));

      var toggled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: DestinationDetailScreen(
            destination: _makeTestDestination(),
            fullData: _makeTestPlace(),
            onToggleBookmark: () => toggled = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Unauthenticated: tapping bookmark opens AuthGuard instead of toggling
      await tester.tap(find.byIcon(Icons.bookmark_border_rounded));
      await tester.pumpAndSettle();
      expect(toggled, isFalse);
      expect(find.text('Masuk untuk Simpan Destinasi'), findsOneWidget);
    });

    testWidgets('helpful vote API failure shows feedback and releases in-flight lock (#13)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      ApiConfig.setAuthSession(
        token: validTestJwt,
        user: const UserProfile(
          id: 'usr-test-1',
          phoneNumber: '081234567890',
          fullName: 'Rani Tester',
          isProfileComplete: true,
        ),
      );

      var helpfulCalls = 0;
      ApiClient.testHttpClient = MockClient((request) async {
        if (request.method == 'GET' && request.url.path.endsWith('/reviews')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OK',
              'data': {
                'summary': {'avg_rating': 5.0, 'total_reviews': 1, 'verified_count': 1},
                'reviews': [
                  {
                    'id': 'rev-helpful-1',
                    'user_name': 'Andi',
                    'rating': 5,
                    'review_comment': 'Jalur rapi dan parkiran tertib sesuai tarif nagari.',
                    'helpful_count': 1,
                    'is_gps_verified': true,
                    'created_at': DateTime.now().toIso8601String(),
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.method == 'POST' && request.url.path.endsWith('/helpful')) {
          helpfulCalls++;
          if (helpfulCalls == 1) {
            return http.Response(
              jsonEncode({'status': 'error', 'message': 'Server sibuk'}),
              500,
            );
          }
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OK',
              'data': {'helpful_count': 2, 'is_helpful': true},
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: DestinationDetailScreen(
            destination: _makeTestDestination(),
            fullData: _makeTestPlace(),
            initialSection: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // First tap fails -> shows SnackBar error and releases lock
      await tester.tap(find.text('Bermanfaat (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Server sibuk'), findsOneWidget);

      // Second tap succeeds -> proves lock was properly released
      await tester.tap(find.text('Bermanfaat (1)'));
      await tester.pumpAndSettle();
      expect(helpfulCalls, 2);
      expect(find.text('Bermanfaat (2)'), findsOneWidget);
    });

    testWidgets('submitting a new review recalculates avg rating and total count (#5)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      const destId = 'test-dest-rating-sync';
      const destName = 'Air Terjun Uji Rating';

      ApiConfig.setAuthSession(
        token: validTestJwt,
        user: const UserProfile(
          id: 'usr-test-2',
          phoneNumber: '081234567891',
          fullName: 'Budi Tester',
          isProfileComplete: true,
        ),
      );
      DestinationReviewStore.instance.unlockFromCompletedOpenTrip(destName);

      var serverReviews = <Map<String, dynamic>>[
        {
          'id': 'rev-existing-1',
          'user_name': 'Sari',
          'rating': 4.0,
          'review_comment': 'Tempatnya sangat asri dan jalur trekking cukup aman.',
          'helpful_count': 0,
          'is_gps_verified': true,
          'created_at': DateTime.now().toIso8601String(),
        },
      ];

      ApiClient.testHttpClient = MockClient((request) async {
        if (request.method == 'GET' && request.url.path.endsWith('/reviews')) {
          final avg = serverReviews.fold<double>(
                0.0,
                (acc, r) => acc + (r['rating'] as num).toDouble(),
              ) /
              serverReviews.length;
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OK',
              'data': {
                'summary': {
                  'avg_rating': avg,
                  'total_reviews': serverReviews.length,
                  'verified_count': serverReviews.length,
                },
                'reviews': serverReviews,
              },
            }),
            200,
          );
        }
        if (request.method == 'POST' && request.url.path.endsWith('/reviews')) {
          final created = {
            'id': 'rev-new-2',
            'user_name': 'Budi Tester',
            'rating': 2.0,
            'review_comment': 'Jalan agak licin saat hujan, perlu lebih hati-hati di tanjakan.',
            'helpful_count': 0,
            'is_gps_verified': true,
            'created_at': DateTime.now().toIso8601String(),
          };
          serverReviews = [created, ...serverReviews];
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OK',
              'data': {'review': created},
            }),
            201,
          );
        }
        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: DestinationDetailScreen(
            destination: _makeTestDestination(id: destId, name: destName),
            fullData: _makeTestPlace(id: destId, title: destName),
            initialSection: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ulasan (1)'), findsOneWidget);
      expect(find.text('4.0'), findsWidgets);

      // Open Add Review modal, choose 2 stars, enter valid >=30 char comment, and submit
      await tester.tap(find.byKey(const Key('btn_open_add_review')));
      await tester.pumpAndSettle();

      // Tap star 2 inside AddReviewModal (scoped to modal so we don't hit hero/summary stars behind it)
      final modalStars = find.descendant(
        of: find.byType(AddReviewModal),
        matching: find.byIcon(Icons.star_rounded),
      );
      await tester.tap(modalStars.at(1));
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('field_add_review_comment')),
        'Jalan agak licin saat hujan, perlu lebih hati-hati di tanjakan.',
      );
      await tester.pump();

      final submitBtn = find.byKey(const Key('btn_submit_add_review'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      // Average of 4.0 and 2.0 must update to 3.0 and count to 2 (not stuck at 4.0)
      expect(find.text('Ulasan (2)'), findsOneWidget);
      expect(find.text('2 Ulasan'), findsOneWidget);
      expect(find.text('3.0'), findsWidgets);
    });
  });
}
