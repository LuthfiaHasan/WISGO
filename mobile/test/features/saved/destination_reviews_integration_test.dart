import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/review_photo_helper.dart';
import 'package:rancakin_mobile/features/saved/services/destination_review_store.dart';
import 'package:rancakin_mobile/features/trip_planner/models/ground_condition_model.dart';
import 'package:rancakin_mobile/features/trip_planner/presentation/widgets/ground_condition_sheet.dart';

void main() {
  const validPngDataUri =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

  setUp(() {
    ApiConfig.clearAuth();
    ApiConfig.useLocalhost();
    ApiClient.testHttpClient = null;
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
  });

  group('Destination Reviews Model & Flutter Integration Tests', () {
    test('UserReview & GroundConditionReport memetakan status Hybrid GPS secara akurat', () {
      final nonGps = UserReview.fromBackendJson({
        'id': 'rev-1',
        'user_name': 'Budi',
        'author_badge': 'Wisatawan WISGO',
        'rating': 4,
        'review_comment': 'Pemandangan asri dan bersih, harga parkir sesuai peraturan daerah.',
        'tags': ['Parkir Tertib'],
        'helpful_count': 3,
        'is_gps_verified': false,
        'created_at': DateTime.now().toIso8601String(),
      });
      expect(nonGps.id, 'rev-1');
      expect(nonGps.isGpsVerified, isFalse);
      expect(nonGps.realLocation, isNull);
      expect(nonGps.helpfulCount, 3);
      expect(nonGps.tags, ['Parkir Tertib']);

      final gpsReport = GroundConditionReport.fromBackendJson({
        'id': 'rev-2',
        'destination_name': 'Ngarai Sianok',
        'user_name': 'Sari',
        'rating': 5,
        'review_comment': 'Sudah check-in di lokasi, cuaca cerah dan jalur jalan kaki sangat aman.',
        'tags': ['Cuaca Cerah'],
        'helpful_count': 7,
        'is_gps_verified': true,
        'created_at': DateTime.now().toIso8601String(),
      });
      expect(gpsReport.isFromServer, isTrue);
      expect(gpsReport.isVerifiedTourist, isTrue);
      expect(gpsReport.rating, 5);
      expect(gpsReport.helpfulCount, 7);
    });

    testWidgets(
      'GroundConditionSheet menggabungkan feed API + dummy, validasi inline < 30 char, AuthGuard, lalu submit & helpful',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1100));

        final serverReviews = <Map<String, dynamic>>[
          {
            'id': 'rev-srv-1',
            'destination_id': 'dest-001',
            'destination_name': 'Lembah Harau',
            'user_id': 'usr-seed-1',
            'user_name': 'Siti Live',
            'author_badge': 'Wisatawan WISGO',
            'rating': 4,
            'review_comment': 'Jalan menuju air terjun mulus pagi ini dan loket tiket sesuai aturan.',
            'tags': ['Cuaca Cerah Sejuk'],
            'helpful_count': 2,
            'is_gps_verified': false,
            'is_important': false,
            'created_at': DateTime.now().toIso8601String(),
          },
        ];

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'GET' && request.url.path == '/api/v1/destinations/dest-001/reviews') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OK',
                'data': {
                  'destination_id': 'dest-001',
                  'summary': {'avg_rating': 4.0, 'total_reviews': serverReviews.length, 'verified_count': 0},
                  'reviews': serverReviews,
                },
              }),
              200,
            );
          }

          if (request.method == 'POST' && request.url.path == '/api/v1/destinations/dest-001/reviews') {
            final payload = jsonDecode(request.body) as Map<String, dynamic>;
            final created = {
              'id': 'rev-srv-new',
              'destination_id': 'dest-001',
              'destination_name': 'Lembah Harau',
              'user_id': payload['user_id'] ?? 'usr-tester',
              'user_name': payload['user_name'] ?? 'Rani Uji',
              'author_badge': 'Wisatawan WISGO',
              'rating': payload['rating'] ?? 5,
              'review_comment': payload['review_comment'] ?? '',
              'tags': payload['tags'] ?? <String>[],
              'helpful_count': 0,
              'is_gps_verified': true,
              'is_important': false,
              'created_at': DateTime.now().toIso8601String(),
            };
            serverReviews.insert(0, created);
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OK',
                'data': {'review': created},
              }),
              201,
            );
          }

          if (request.method == 'POST' && request.url.path == '/api/v1/reviews/rev-srv-1/helpful') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OK',
                'data': {
                  'review_id': 'rev-srv-1',
                  'helpful_count': 3,
                  'is_helpful': true,
                },
              }),
              200,
            );
          }

          return http.Response('{}', 404);
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: GroundConditionSheet(
                destinationId: 'dest-001',
                destinationName: 'Lembah Harau',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Siti Live'), findsOneWidget);
        expect(find.text('Fajri Ramadhan'), findsOneWidget);
        expect(find.text('Bermanfaat (2)'), findsOneWidget);

        // Buka form & verifikasi klik submit saat < 30 char memunculkan error inline
        await tester.tap(find.byKey(const Key('btn_open_ground_report_form')));
        await tester.pumpAndSettle();

        expect(find.text('Fasilitas Bersih'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('field_ground_report_comment')),
          'Terlalu singkat',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('btn_submit_ground_report')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('txt_ground_report_error')), findsOneWidget);

        // Isi >= 30 char lalu kirim saat Guest -> wajib memicu AuthGuard
        await tester.enterText(
          find.byKey(const Key('field_ground_report_comment')),
          'Cuaca sangat sejuk pagi ini, jalur aman untuk anak dan parkiran masih lega.',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('btn_submit_ground_report')));
        await tester.pumpAndSettle();
        expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_auth_guard_guest')));
        await tester.pumpAndSettle();

        // Login lalu submit -> masuk API & tampil badge Terverifikasi Check-In GPS
        ApiConfig.setAuthSession(
          token: 'jwt-wisgo-usr-tester-12345',
          user: const UserProfile(
            id: 'usr-tester',
            phoneNumber: '6281234567890',
            fullName: 'Rani Uji',
            role: 'tourist',
          ),
        );

        await tester.tap(find.byKey(const Key('btn_submit_ground_report')));
        await tester.pumpAndSettle();

        expect(find.text('Rani Uji'), findsOneWidget);
        expect(find.text('Terverifikasi Check-In GPS'), findsOneWidget);

        // Toggle Helpful pada item API rev-srv-1 -> Bermanfaat (3)
        final helpfulBtn = find.byKey(const Key('btn_ground_helpful_rev-srv-1'));
        await tester.ensureVisible(helpfulBtn);
        await tester.tap(helpfulBtn);
        await tester.pumpAndSettle();

        expect(find.text('Bermanfaat (3)'), findsOneWidget);
      },
    );

    testWidgets(
      'Detail Destinasi menampilkan ringkasan live, foto base64, pratinjau anti-overflow, & AddReviewModal modular',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(900, 1200));

        const longAuthorName =
            'Andi Saputra Pratama Putra Minangkabau Jelajah Sumatera Barat Sangat Panjang';

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'GET' && request.url.path.contains('/reviews')) {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OK',
                'data': {
                  'destination_id': 'dest-001',
                  'summary': {'avg_rating': 4.8, 'total_reviews': 1, 'verified_count': 1},
                  'reviews': [
                    {
                      'id': 'rev-det-1',
                      'destination_id': 'dest-001',
                      'destination_name': 'Ngarai Sianok',
                      'user_id': 'usr-seed-2',
                      'user_name': longAuthorName,
                      'author_badge': 'Wisatawan WISGO',
                      'rating': 5,
                      'review_comment': 'Pemandangan luar biasa dari gardu pandang utama pagi hari.',
                      'photo_url': validPngDataUri,
                      'tags': ['Fasilitas Bersih'],
                      'helpful_count': 4,
                      'is_gps_verified': true,
                      'is_important': false,
                      'created_at': DateTime.now().toIso8601String(),
                    }
                  ],
                },
              }),
              200,
            );
          }

          if (request.method == 'POST' && request.url.path.contains('/reviews')) {
            final payload = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OK',
                'data': {
                  'review': {
                    'id': 'rev-det-new',
                    'destination_id': 'dest-001',
                    'destination_name': 'Ngarai Sianok',
                    'user_id': payload['user_id'] ?? 'usr-tester',
                    'user_name': payload['user_name'] ?? 'Rani Uji',
                    'author_badge': 'Wisatawan WISGO',
                    'rating': payload['rating'] ?? 5,
                    'review_comment': payload['review_comment'] ?? '',
                    'photo_url': payload['photo_url'] ?? '',
                    'tags': payload['tags'] ?? <String>[],
                    'helpful_count': 0,
                    'is_gps_verified': false,
                    'is_important': false,
                    'created_at': DateTime.now().toIso8601String(),
                  }
                },
              }),
              201,
            );
          }

          return http.Response('{}', 404);
        });

        ApiConfig.setAuthSession(
          token: 'jwt-wisgo-usr-tester-12345',
          user: const UserProfile(
            id: 'usr-tester',
            phoneNumber: '6281234567890',
            fullName: 'Rani Uji',
            role: 'tourist',
          ),
        );

        DestinationReviewStore.instance.unlockFromCompletedOpenTrip(
          kAllSumbarDestinations.first.title,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: SavedPlacesScreen(
              initialTabIndex: 0,
              initialLoading: false,
              initialOfflineMode: true,
              initialDestinationsForTest: kAllSumbarDestinations,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final destTitle = find.text(kAllSumbarDestinations.first.title);
        await tester.scrollUntilVisible(
          destTitle,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(destTitle.first);
        await tester.pumpAndSettle();

        await tester.tap(find.textContaining('Ulasan ('));
        await tester.pumpAndSettle();

        final addReviewBtn = find.byKey(const Key('btn_open_add_review'));
        await tester.scrollUntilVisible(
          addReviewBtn,
          300,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();

        // 1. Kartu ringkasan rating live tampil + foto base64 terender via ReviewPhotoImage
        expect(find.byKey(const Key('card_review_summary')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('card_review_summary')),
            matching: find.text('4.8'),
          ),
          findsOneWidget,
        );
        final reviewPhotoFinder = find.descendant(
          of: find.byKey(const ValueKey('tab-ulasan')),
          matching: find.byType(ReviewPhotoImage),
        );
        expect(reviewPhotoFinder, findsWidgets);

        // 2. Ketuk foto untuk pratinjau -> nama panjang tidak memicu overflow
        await tester.ensureVisible(reviewPhotoFinder.first);
        await tester.pumpAndSettle();
        await tester.tap(reviewPhotoFinder.first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('btn_close_review_photo_preview')));
        await tester.pumpAndSettle();

        // 3. Buka AddReviewModal modular & uji error inline < 30 char lalu kirim valid
        await tester.ensureVisible(addReviewBtn);
        await tester.pumpAndSettle();
        await tester.tap(addReviewBtn);
        await tester.pumpAndSettle();

        expect(find.text('Verifikasi Hybrid GPS Otomatis'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('field_add_review_comment')),
          'Bagus sekali',
        );
        await tester.pumpAndSettle();
        final submitBtn = find.byKey(const Key('btn_submit_add_review'));
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('txt_review_comment_error')), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('field_add_review_comment')),
          'Fasilitas bersih, udara sejuk pagi hari, dan tiket parkir resmi tanpa pungli.',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.text('Rani Uji'), findsOneWidget);
      },
    );
  });
}
