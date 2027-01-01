import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/services/api_service.dart';
import 'package:rancakin_mobile/core/services/push_notification_service.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/proposal/presentation/widgets/usul_destinasi_sheet.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/review_photo_helper.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiConfig.useLocalhost();
    ApiConfig.clearAuth();
    ApiClient.testHttpClient = null;
    UsulDestinasiSheet.clearSubmittedRegistryForTest();
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
    UsulDestinasiSheet.clearSubmittedRegistryForTest();
  });

  group('PushNotificationService', () {
    test('Non-Android platforms skip Firebase initialization cleanly without throwing', () async {
      final service = PushNotificationService(isAndroidOverride: false);
      String? openedId;

      await service.initialize(
        onOpenDestination: (id) => openedId = id,
      );

      expect(service.isPushActive, isFalse);
      expect(openedId, isNull);
    });

    test('markNewDestinationSeen persists seen IDs and suppresses duplicate In-App popups', () async {
      SharedPreferences.setMockInitialValues({});
      final service = PushNotificationService(isAndroidOverride: false);

      expect(await service.hasSeenNewDestination('dest-999'), isFalse);

      await service.markNewDestinationSeen('dest-999');
      expect(await service.hasSeenNewDestination('dest-999'), isTrue);

      // Marking again stays idempotent and persists across service instances
      await service.markNewDestinationSeen('dest-999');
      final freshInstance = PushNotificationService(isAndroidOverride: false);
      expect(await freshInstance.hasSeenNewDestination('dest-999'), isTrue);
      expect(await freshInstance.hasSeenNewDestination('dest-888'), isFalse);
    });
  });

  group('ApiService Push & Discovery Endpoints', () {
    test(
      'ApiService.registerDevice, submitHiddenGem, getNotifications, and getDestinations serialize expected backend payloads and query params',
      () async {
        final capturedRequests = <http.Request>[];

        ApiClient.testHttpClient = MockClient((request) async {
          capturedRequests.add(request);
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OK',
              'data': {'ok': true},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        // 1. registerDevice
        final regResp = await ApiService.registerDevice(
          deviceId: 'dev-android-001',
          fcmToken: 'fcm-token-xyz',
          platform: 'android',
          latitude: -0.9471,
          longitude: 100.4172,
          notificationsEnabled: true,
        );
        expect(regResp.isSuccess, isTrue);

        // 2. submitHiddenGem
        final hiddenResp = await ApiService.submitHiddenGem(
          name: 'Air Terjun Sarasah Murai',
          cityRegency: 'Kab. Lima Puluh Kota',
          description: 'Air terjun tujuh tingkat tersembunyi di Harau.',
          latitude: -0.098412,
          longitude: 100.672195,
          facilities: 'Area Parkir, Toilet Bersih',
          tipsMenjaga: 'Bawa pulang sampah.',
          tipsAdat: 'Berpakaian sopan.',
          coverImage: 'https://example.com/sarasah.jpg',
          contributor: 'Ahmad Fauzi',
          userId: 'usr-fauzi-99',
        );
        expect(hiddenResp.isSuccess, isTrue);

        // 3. getNotifications
        final notifResp = await ApiService.getNotifications(
          userId: 'usr-fauzi-99',
          lat: -0.9471,
          lng: 100.4172,
          radiusKm: 200,
        );
        expect(notifResp.isSuccess, isTrue);

        // 4. getDestinations with newlyApproved + location filter
        final destResp = await ApiService.getDestinations(
          newlyApproved: true,
          recentDays: 14,
          lat: -0.9471,
          lng: 100.4172,
          radiusKm: 200,
        );
        expect(destResp.isSuccess, isTrue);

        expect(capturedRequests.length, equals(4));

        // Verify registerDevice request
        final regReq = capturedRequests[0];
        expect(regReq.method, equals('POST'));
        expect(regReq.url.path, equals('/api/v1/devices/register'));
        final regBody = jsonDecode(regReq.body) as Map<String, dynamic>;
        expect(regBody['device_id'], equals('dev-android-001'));
        expect(regBody['fcm_token'], equals('fcm-token-xyz'));
        expect(regBody['platform'], equals('android'));
        expect(regBody['latitude'], equals(-0.9471));
        expect(regBody['longitude'], equals(100.4172));
        expect(regBody['notifications_enabled'], isTrue);

        // Verify submitHiddenGem request
        final hiddenReq = capturedRequests[1];
        expect(hiddenReq.method, equals('POST'));
        expect(hiddenReq.url.path, equals('/api/v1/destinations/hidden-gem'));
        final hiddenBody = jsonDecode(hiddenReq.body) as Map<String, dynamic>;
        expect(hiddenBody['user_id'], equals('usr-fauzi-99'));
        expect(hiddenBody['name'], equals('Air Terjun Sarasah Murai'));
        expect(hiddenBody['city_regency'], equals('Kab. Lima Puluh Kota'));
        expect(hiddenBody['description'], equals('Air terjun tujuh tingkat tersembunyi di Harau.'));
        expect(hiddenBody['latitude'], equals(-0.098412));
        expect(hiddenBody['longitude'], equals(100.672195));
        expect(hiddenBody['facilities'], equals('Area Parkir, Toilet Bersih'));
        expect(hiddenBody['tips_menjaga'], equals('Bawa pulang sampah.'));
        expect(hiddenBody['tips_adat'], equals('Berpakaian sopan.'));
        expect(hiddenBody['cover_image'], equals('https://example.com/sarasah.jpg'));
        expect(hiddenBody['contributor'], equals('Ahmad Fauzi'));

        // Verify getNotifications request
        final notifReq = capturedRequests[2];
        expect(notifReq.method, equals('GET'));
        expect(notifReq.url.path, equals('/api/v1/notifications'));
        expect(notifReq.url.queryParameters['user_id'], equals('usr-fauzi-99'));
        expect(notifReq.url.queryParameters['lat'], equals('-0.9471'));
        expect(notifReq.url.queryParameters['lng'], equals('100.4172'));
        expect(notifReq.url.queryParameters['radius_km'], equals('200.0'));

        // Verify getDestinations request
        final destReq = capturedRequests[3];
        expect(destReq.method, equals('GET'));
        expect(destReq.url.path, equals('/api/v1/destinations'));
        expect(destReq.url.queryParameters['newly_approved'], equals('true'));
        expect(destReq.url.queryParameters['recent_days'], equals('14'));
        expect(destReq.url.queryParameters['lat'], equals('-0.9471'));
        expect(destReq.url.queryParameters['lng'], equals('100.4172'));
        expect(destReq.url.queryParameters['radius_km'], equals('200.0'));
      },
    );
  });

  group('SavedDestinationModel new discovery metadata', () {
    test('SavedDestinationModel.fromBackendJson parses verified_at and is_new', () {
      final json = <String, dynamic>{
        'id': 'dest-new-01',
        'slug': 'sarasah-murai-baru',
        'name': 'Air Terjun Sarasah Murai Baru',
        'category': 'Hidden Gem',
        'city_regency': 'Kab. Lima Puluh Kota',
        'description': 'Destinasi baru terverifikasi.',
        'verified_at': '2026-11-29T10:30:00Z',
        'is_new': true,
      };

      final parsed = SavedDestinationModel.fromBackendJson(json);
      expect(parsed.isNew, isTrue);
      expect(parsed.verifiedAt, equals(DateTime.parse('2026-11-29T10:30:00Z')));

      final older = SavedDestinationModel.fromBackendJson(<String, dynamic>{
        'id': 'dest-old-01',
        'name': 'Destinasi Lama',
        'city_regency': 'Kota Padang',
      });
      expect(older.isNew, isFalse);
      expect(older.verifiedAt, isNull);
    });
  });

  group('UsulDestinasiSheet Backend Wiring', () {
    final validPngBytes = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    ]);

    Future<void> selectDropdownOption(
      WidgetTester tester,
      Key dropdownKey,
      String optionText,
    ) async {
      final dropdown = find.byKey(dropdownKey);
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      final opt = find.text(optionText).last;
      await tester.ensureVisible(opt);
      await tester.pumpAndSettle();
      await tester.tap(opt);
      await tester.pumpAndSettle();
    }

    Future<void> fillValidProposalForm(
      WidgetTester tester, {
      String category = 'Hidden Gem',
    }) async {
      await tester.enterText(
        find.byKey(const Key('field_dest_name')),
        'Air Terjun Talang Asri',
      );
      await selectDropdownOption(
        tester,
        const Key('dropdown_region'),
        'Kab. Lima Puluh Kota',
      );

      final gpsBtn = find.byKey(const Key('btn_detect_gps'));
      await tester.ensureVisible(gpsBtn);
      await tester.pumpAndSettle();
      await tester.tap(gpsBtn);
      await tester.pumpAndSettle();

      final catChip = find.text(category);
      await tester.ensureVisible(catChip);
      await tester.pumpAndSettle();
      await tester.tap(catChip);
      await tester.pumpAndSettle();

      final photoBtn = find.byKey(const Key('btn_pick_cover_gallery'));
      await tester.ensureVisible(photoBtn);
      await tester.pumpAndSettle();
      await tester.tap(photoBtn);
      await tester.pumpAndSettle();

      final descField = find.byKey(const Key('field_dest_desc'));
      await tester.ensureVisible(descField);
      await tester.pumpAndSettle();
      await tester.enterText(
        descField,
        'Air terjun alami tiga tingkat yang asri di perbukitan Padang.',
      );

      final mobilChip = find.text('Mobil Pribadi');
      await tester.ensureVisible(mobilChip);
      await tester.pumpAndSettle();
      await tester.tap(mobilChip);
      await tester.pumpAndSettle();

      final trekDropdown = find.byKey(const Key('dropdown_trekking_level'));
      if (trekDropdown.evaluate().isNotEmpty) {
        await selectDropdownOption(
          tester,
          const Key('dropdown_trekking_level'),
          'Sedang',
        );
      }
      await selectDropdownOption(
        tester,
        const Key('dropdown_cellular_signal'),
        'Sinyal Lemah',
      );
      await selectDropdownOption(
        tester,
        const Key('dropdown_guide_need'),
        'Disarankan',
      );

      final tipsMenjagaField = find.byKey(const Key('field_tips_menjaga'));
      await tester.ensureVisible(tipsMenjagaField);
      await tester.pumpAndSettle();
      await tester.enterText(
        tipsMenjagaField,
        'Bawa pulang sampah dan jangan merusak ekosistem air terjun.',
      );

      final tipsAdatField = find.byKey(const Key('field_tips_adat'));
      await tester.ensureVisible(tipsAdatField);
      await tester.pumpAndSettle();
      await tester.enterText(
        tipsAdatField,
        'Berpakaian sopan dan minta izin warga sekitar.',
      );
    }

    testWidgets('sends POST /destinations/hidden-gem and pops on success', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      const user = UserProfile(
        id: 'usr-fauzi-99',
        phoneNumber: '+62 811-2233-4455',
        fullName: 'Ahmad Fauzi',
        role: 'tourist',
      );
      ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

      http.Request? capturedPost;
      ApiClient.testHttpClient = MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/destinations/upload-photo') {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'data': {'url': 'https://cdn.wisgo.id/uploads/talang-asri.png'},
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST') {
          capturedPost = request;
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'Wisata Hidden Gem berhasil diajukan',
              'data': {'id': 'dest-hg-1'},
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'status': 'success', 'total': 0, 'destinations': []}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      String? submittedName;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => UsulDestinasiSheet(
                      onSubmitSuccess: (name) => submittedName = name,
                      onDetectGps: () async => (lat: -0.3055, lng: 100.3692),
                      onPickCoverImageBytes: (_) async => validPngBytes,
                    ),
                  );
                },
                child: const Text('Buka Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka Sheet'));
      await tester.pumpAndSettle();

      await fillValidProposalForm(tester, category: 'Alam & Geopark');

      // Pilih tambahan pill Akses Kendaraan (multi-select FE-1: default 'Mobil Pribadi' + 'Bus Pariwisata')
      final busPill = find.text('Bus Pariwisata');
      await tester.ensureVisible(busPill);
      await tester.pumpAndSettle();
      await tester.tap(busPill);
      await tester.pumpAndSettle();

      // Pilih 3 indikator medan melalui _SmoothDropdownField
      for (final entry in [
        (key: const Key('dropdown_trekking_level'), option: 'Curam / Ekstrem'),
        (key: const Key('dropdown_cellular_signal'), option: 'Blank Spot'),
        (key: const Key('dropdown_guide_need'), option: 'Wajib Pemandu'),
      ]) {
        final dropdown = find.byKey(entry.key);
        await tester.ensureVisible(dropdown);
        await tester.pumpAndSettle();
        await tester.tap(dropdown);
        await tester.pumpAndSettle();

        final optFinder = find.text(entry.option).last;
        await tester.ensureVisible(optFinder);
        await tester.pumpAndSettle();
        await tester.tap(optFinder);
        await tester.pumpAndSettle();
      }

      final submitButton = find.byKey(const Key('btn_submit_proposal'));
      await tester.ensureVisible(submitButton);
      await tester.pumpAndSettle();

      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(capturedPost, isNotNull);
      expect(capturedPost!.method, equals('POST'));
      expect(capturedPost!.url.path, equals('/api/v1/destinations/hidden-gem'));
      final payload = jsonDecode(capturedPost!.body) as Map<String, dynamic>;
      expect(payload['name'], equals('Air Terjun Talang Asri'));
      expect(payload['latitude'], closeTo(-0.3055, 0.0001));
      expect(payload['longitude'], closeTo(100.3692, 0.0001));
      expect(
        payload['cover_image'],
        equals('https://cdn.wisgo.id/uploads/talang-asri.png'),
      );
      expect(payload['category'], equals('Alam & Geopark'));
      expect(payload['estimated_cost'], equals(0));
      expect(
        payload['tips_menjaga'],
        equals('Bawa pulang sampah dan jangan merusak ekosistem air terjun.'),
      );
      expect(
        payload['tips_adat'],
        equals('Berpakaian sopan dan minta izin warga sekitar.'),
      );
      expect(
        payload['vehicle_access'],
        equals('Mobil Pribadi, Bus Pariwisata'),
      );
      expect(payload['trekking_level'], equals('Curam / Ekstrem'));
      expect(payload['cellular_signal'], equals('Blank Spot'));
      expect(payload['guide_need'], equals('Wajib Pemandu'));
      expect(submittedName, contains('Air Terjun Talang Asri'));
      expect(find.byType(UsulDestinasiSheet), findsNothing);
    });

    testWidgets('shows error SnackBar and keeps sheet open when backend fails', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      const user = UserProfile(
        id: 'usr-fauzi-99',
        phoneNumber: '+62 811-2233-4455',
        fullName: 'Ahmad Fauzi',
        role: 'tourist',
      );
      ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

      ApiClient.testHttpClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'status': 'error',
            'message': 'Server sedang sibuk',
          }),
          500,
          headers: {'content-type': 'application/json'},
        );
      });

      String? submittedName;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UsulDestinasiSheet(
              onSubmitSuccess: (name) => submittedName = name,
              onDetectGps: () async => (lat: -0.3055, lng: 100.3692),
              onPickCoverImageBytes: (_) async => validPngBytes,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await fillValidProposalForm(tester);

      final submitButton = find.byKey(const Key('btn_submit_proposal'));
      await tester.ensureVisible(submitButton);
      await tester.pumpAndSettle();

      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(submittedName, isNull);
      expect(find.byType(UsulDestinasiSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('Server sedang sibuk'),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'blocks submit cleanly when name, description, GPS, or cover photo is missing (authenticated)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        const user = UserProfile(
          id: 'usr-fauzi-99',
          phoneNumber: '+62 811-2233-4455',
          fullName: 'Ahmad Fauzi',
          role: 'tourist',
        );
        ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

        bool httpCalled = false;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST') {
            httpCalled = true;
          }
          return http.Response('{}', 200);
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UsulDestinasiSheet(
                onDetectGps: () async => (lat: -0.3055, lng: 100.3692),
                onPickCoverImageBytes: (_) async => validPngBytes,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final submitButton = find.byKey(const Key('btn_submit_proposal'));
        await tester.ensureVisible(submitButton);
        await tester.pumpAndSettle();

        await tester.tap(submitButton);
        await tester.pumpAndSettle();

        expect(httpCalled, isFalse);
        expect(find.byType(UsulDestinasiSheet), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('banner_form_error')),
            matching: find.textContaining('Nama destinasi wajib diisi'),
          ),
          findsOneWidget,
        );

        // Isi Seksi 1 (nama, wilayah, GPS, kategori) namun tanpa foto cover
        await tester.ensureVisible(find.byKey(const Key('field_dest_name')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('field_dest_name')),
          'Bukit Cambai Baru',
        );
        await selectDropdownOption(
          tester,
          const Key('dropdown_region'),
          'Kab. Solok',
        );
        final gpsBtn = find.byKey(const Key('btn_detect_gps'));
        await tester.ensureVisible(gpsBtn);
        await tester.pumpAndSettle();
        await tester.tap(gpsBtn);
        await tester.pumpAndSettle();

        final catChip = find.text('Kuliner');
        await tester.ensureVisible(catChip);
        await tester.pumpAndSettle();
        await tester.tap(catChip);
        await tester.pumpAndSettle();

        await tester.ensureVisible(submitButton);
        await tester.pumpAndSettle();
        await tester.tap(submitButton);
        await tester.pumpAndSettle();

        expect(httpCalled, isFalse);
        expect(
          find.descendant(
            of: find.byKey(const Key('banner_form_error')),
            matching: find.textContaining('Foto cover'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'displays inline duplicate warning when backend returns 409 Conflict',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        const user = UserProfile(
          id: 'usr-fauzi-99',
          phoneNumber: '+62 811-2233-4455',
          fullName: 'Ahmad Fauzi',
          role: 'tourist',
        );
        ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/destinations/upload-photo') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {'url': 'https://cdn.wisgo.id/uploads/dup-test.png'},
              }),
              201,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'status': 'error',
              'code': 'DUPLICATE_DESTINATION',
              'message':
                  'Destinasi Air Terjun Talang Baru sudah terdaftar atau terlalu berdekatan (<= 200 m)',
            }),
            409,
            headers: {'content-type': 'application/json'},
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UsulDestinasiSheet(
                onDetectGps: () async => (lat: -0.3055, lng: 100.3692),
                onPickCoverImageBytes: (_) async => validPngBytes,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await fillValidProposalForm(tester);

        final submitButton = find.byKey(const Key('btn_submit_proposal'));
        await tester.ensureVisible(submitButton);
        await tester.pumpAndSettle();

        await tester.tap(submitButton);
        await tester.pumpAndSettle();

        expect(find.byType(UsulDestinasiSheet), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('banner_duplicate_error')),
            matching: find.textContaining('sudah terdaftar atau terlalu berdekatan'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'shows Riwayat Usulan Saya with rejected admin_notes',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        const user = UserProfile(
          id: 'usr-fauzi-99',
          phoneNumber: '+62 811-2233-4455',
          fullName: 'Ahmad Fauzi',
          role: 'tourist',
        );
        ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/destinations/my-submissions') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'total': 2,
                'destinations': [
                  {
                    'id': 'dest-sub-1',
                    'name': 'Pantai Tersembunyi Painan',
                    'city_regency': 'Kab. Pesisir Selatan',
                    'category': 'Hidden Gem',
                    'verification_status': 'rejected',
                    'admin_notes': 'Koordinat GPS berada di tengah laut, mohon perbaiki.',
                    'contributor_name': 'Ahmad Fauzi',
                  },
                  {
                    'id': 'dest-sub-2',
                    'name': 'Ngalau Batu Putih',
                    'city_regency': 'Kab. Lima Puluh Kota',
                    'category': 'Alam & Geopark',
                    'verification_status': 'pending',
                    'admin_notes': '',
                    'contributor_name': 'Ahmad Fauzi',
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 404);
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: UsulDestinasiSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('tab_riwayat_usulan')));
        await tester.pumpAndSettle();

        expect(find.text('Pantai Tersembunyi Painan'), findsOneWidget);
        expect(find.text('Ditolak'), findsOneWidget);
        expect(
          find.text('Koordinat GPS berada di tengah laut, mohon perbaiki.'),
          findsOneWidget,
        );
        expect(find.text('Ngalau Batu Putih'), findsOneWidget);
        expect(find.text('Menunggu'), findsOneWidget);
      },
    );

    testWidgets(
      'rejects oversized cover photo exceeding 5 MB and shows preview for valid photo',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        const user = UserProfile(
          id: 'usr-fauzi-99',
          phoneNumber: '+62 811-2233-4455',
          fullName: 'Ahmad Fauzi',
          role: 'tourist',
        );
        ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

        // Gunakan header WebP > 5 MB (pass-through tanpa re-encode JPEG) untuk menguji penolakan batas 5 MB
        final oversizedWebpBytes = Uint8List(5 * 1024 * 1024 + 64)
          ..setRange(0, 12, const <int>[
            0x52, 0x49, 0x46, 0x46, // RIFF
            0x00, 0x00, 0x00, 0x00,
            0x57, 0x45, 0x42, 0x50, // WEBP
          ]);
        bool returnOversized = true;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UsulDestinasiSheet(
                onPickCoverImageBytes: (_) async => returnOversized
                    ? oversizedWebpBytes
                    : validPngBytes,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final photoBtn = find.byKey(const Key('btn_pick_cover_gallery'));
        await tester.scrollUntilVisible(
          photoBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(photoBtn);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('melebihi batas maksimal 5 MB'),
          findsOneWidget,
        );
        expect(find.byType(ReviewPhotoImage), findsNothing);

        returnOversized = false;
        await tester.tap(photoBtn);
        await tester.pumpAndSettle();

        expect(find.byType(ReviewPhotoImage), findsOneWidget);
      },
    );

    testWidgets(
      'dynamically loads requires_trekking categories: hides Level Jalur for Kuliner and requires it for Gunung & Pendakian',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        const user = UserProfile(
          id: 'usr-fauzi-99',
          phoneNumber: '+62 811-2233-4455',
          fullName: 'Ahmad Fauzi',
          role: 'tourist',
        );
        ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

        http.Request? capturedPost;
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.method == 'GET' && request.url.path == '/api/v1/categories') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'total': 6,
                'categories': [
                  {'id': 'cat-hidden-gem', 'name': 'Hidden Gem', 'slug': 'hidden-gem', 'requires_trekking': true},
                  {'id': 'cat-alam-geopark', 'name': 'Alam & Geopark', 'slug': 'alam-geopark', 'requires_trekking': true},
                  {'id': 'cat-budaya-nagari', 'name': 'Budaya & Nagari', 'slug': 'budaya-nagari', 'requires_trekking': false},
                  {'id': 'cat-religi', 'name': 'Religi', 'slug': 'religi', 'requires_trekking': false},
                  {'id': 'cat-kuliner', 'name': 'Kuliner', 'slug': 'kuliner', 'requires_trekking': false},
                  {'id': 'cat-gunung-pendakian', 'name': 'Gunung & Pendakian', 'slug': 'gunung-pendakian', 'requires_trekking': true},
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/destinations/upload-photo') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {'url': 'https://cdn.wisgo.id/uploads/gunung.png'},
              }),
              201,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.method == 'POST') {
            capturedPost = request;
            return http.Response(
              jsonEncode({
                'status': 'success',
                'message': 'OK',
                'data': {'id': 'dest-ctx-1'},
              }),
              201,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'status': 'success', 'total': 0, 'destinations': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UsulDestinasiSheet(
                onDetectGps: () async => (lat: -0.3810, lng: 100.4740),
                onPickCoverImageBytes: (_) async => validPngBytes,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Kategori dinamis "Gunung & Pendakian" dari backend langsung tampil
        expect(find.text('Gunung & Pendakian'), findsOneWidget);

        // 2. Pilih Kuliner (requires_trekking=false) -> Level Jalur disembunyikan
        await tester.tap(find.text('Kuliner'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('dropdown_trekking_level')), findsNothing);

        // 3. Pilih Gunung & Pendakian (requires_trekking=true) -> Level Jalur muncul & wajib dipilih
        await tester.tap(find.text('Gunung & Pendakian'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('dropdown_trekking_level')), findsOneWidget);

        // Isi semua field wajib KECUALI Level Jalur -> harus diblokir validasi klien
        await tester.enterText(
          find.byKey(const Key('field_dest_name')),
          'Puncak Gunung Marapi Utara',
        );
        await selectDropdownOption(
          tester,
          const Key('dropdown_region'),
          'Kab. Agam',
        );
        final gpsBtn = find.byKey(const Key('btn_detect_gps'));
        await tester.ensureVisible(gpsBtn);
        await tester.pumpAndSettle();
        await tester.tap(gpsBtn);
        await tester.pumpAndSettle();

        final photoBtn = find.byKey(const Key('btn_pick_cover_gallery'));
        await tester.ensureVisible(photoBtn);
        await tester.pumpAndSettle();
        await tester.tap(photoBtn);
        await tester.pumpAndSettle();

        final descField = find.byKey(const Key('field_dest_desc'));
        await tester.ensureVisible(descField);
        await tester.pumpAndSettle();
        await tester.enterText(
          descField,
          'Jalur pendakian puncak gunung berapi Sumatera Barat.',
        );

        final motorChip = find.text('Motor');
        await tester.ensureVisible(motorChip);
        await tester.pumpAndSettle();
        await tester.tap(motorChip);
        await tester.pumpAndSettle();

        await selectDropdownOption(
          tester,
          const Key('dropdown_cellular_signal'),
          'Sinyal Lemah',
        );
        await selectDropdownOption(
          tester,
          const Key('dropdown_guide_need'),
          'Wajib Pemandu',
        );

        final tipsField = find.byKey(const Key('field_tips_menjaga'));
        await tester.ensureVisible(tipsField);
        await tester.pumpAndSettle();
        await tester.enterText(tipsField, 'Bawa turun sampah dan patuhi posko.');

        final submitButton = find.byKey(const Key('btn_submit_proposal'));
        await tester.ensureVisible(submitButton);
        await tester.pumpAndSettle();
        await tester.tap(submitButton);
        await tester.pumpAndSettle();

        expect(capturedPost, isNull);
        expect(find.textContaining('Level Jalur wajib dipilih'), findsWidgets);

        // 4. Pilih 'Curam / Ekstrem' lalu submit -> terkirim dengan category & trekking_level akurat
        await selectDropdownOption(
          tester,
          const Key('dropdown_trekking_level'),
          'Curam / Ekstrem',
        );

        await tester.ensureVisible(submitButton);
        await tester.pumpAndSettle();
        await tester.tap(submitButton);
        await tester.pumpAndSettle();

        expect(capturedPost, isNotNull);
        final payload = jsonDecode(capturedPost!.body) as Map<String, dynamic>;
        expect(payload['category'], equals('Gunung & Pendakian'));
        expect(payload['trekking_level'], equals('Curam / Ekstrem'));
      },
    );

    testWidgets(
      'starts with empty selection fields, action placeholders, 4 numbered sections, and inline errors on empty submit',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        const user = UserProfile(
          id: 'usr-fauzi-99',
          phoneNumber: '+62 811-2233-4455',
          fullName: 'Ahmad Fauzi',
          role: 'tourist',
        );
        ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: UsulDestinasiSheet()),
          ),
        );
        await tester.pumpAndSettle();

        // 4 seksi bernomor tampil urut
        expect(find.byKey(const Key('section_proposal_1')), findsOneWidget);
        expect(find.byKey(const Key('section_proposal_2')), findsOneWidget);
        expect(find.byKey(const Key('section_proposal_3')), findsOneWidget);
        expect(find.byKey(const Key('section_proposal_4')), findsOneWidget);

        // Placeholder ajakan tampil (tanpa nilai default terisi diam-diam)
        expect(find.text('Pilih kabupaten / kota…'), findsOneWidget);
        expect(find.text('Pilih kondisi sinyal seluler di lokasi…'), findsOneWidget);
        expect(find.text('Pilih kebutuhan pemandu lokal…'), findsOneWidget);
        expect(find.byKey(const Key('dropdown_trekking_level')), findsNothing);

        // Tekan submit saat kosong -> muncul error inline pada field wajib
        final submitButton = find.byKey(const Key('btn_submit_proposal'));
        await tester.ensureVisible(submitButton);
        await tester.pumpAndSettle();
        await tester.tap(submitButton);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('error_field_name')), findsOneWidget);
        expect(find.byKey(const Key('error_field_category')), findsOneWidget);
        expect(find.byKey(const Key('error_field_vehicle')), findsOneWidget);
        expect(find.byKey(const Key('error_field_tips')), findsOneWidget);
      },
    );
  });
}
