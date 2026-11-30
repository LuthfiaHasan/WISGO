import 'dart:convert';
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
    testWidgets('sends POST /destinations/hidden-gem and pops on success', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      const user = UserProfile(
        id: 'usr-fauzi-99',
        phoneNumber: '+62 811-2233-4455',
        fullName: 'Ahmad Fauzi',
        role: 'tourist',
      );
      ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

      http.Request? captured;
      ApiClient.testHttpClient = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'status': 'success',
            'message': 'Wisata Hidden Gem berhasil diajukan',
            'data': {'id': 'dest-hg-1'},
          }),
          201,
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

      final submitButton = find.byKey(const Key('btn_submit_proposal'));
      await tester.scrollUntilVisible(
        submitButton,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured!.method, equals('POST'));
      expect(captured!.url.path, equals('/api/v1/destinations/hidden-gem'));
      final payload = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(payload['name'], equals('Sarasah Murai Indah'));
      expect(payload['latitude'], closeTo(-0.098412, 0.0001));
      expect(payload['longitude'], closeTo(100.672195, 0.0001));
      expect(submittedName, contains('Sarasah Murai Indah'));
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
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final submitButton = find.byKey(const Key('btn_submit_proposal'));
      await tester.scrollUntilVisible(
        submitButton,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(submittedName, isNull);
      expect(find.byType(UsulDestinasiSheet), findsOneWidget);
      expect(find.textContaining('Server sedang sibuk'), findsOneWidget);
    });
  });
}
