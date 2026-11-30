import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/services/push_notification_service.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiConfig.useLocalhost();
    ApiConfig.clearAuth();
    ApiClient.testHttpClient = null;
    PushNotificationService.instance.resetForTesting();
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
    PushNotificationService.instance.resetForTesting();
  });

  Map<String, dynamic> buildNewDestinationJson({
    String id = 'dest-new-01',
    String name = 'Puncak Awan Harau',
    double? distanceKm = 42.5,
  }) {
    return {
      'id': id,
      'slug': id,
      'name': name,
      'category': 'Alam',
      'city_regency': 'Kab. Lima Puluh Kota',
      'description': 'Spot panorama tebing Harau yang baru disetujui Dinas Pariwisata.',
      'latitude': -0.1023,
      'longitude': 100.6728,
      'cover_image': '',
      'crowd_level': 'Sepi',
      'estimated_cost': 15000,
      if (distanceKm != null) 'distance_km': distanceKm,
      'verified_at': DateTime.now().toUtc().toIso8601String(),
      'is_new': true,
    };
  }

  group('Beranda New Destination Discovery, Live Bell & Deep-Link', () {
    testWidgets(
      'Beranda displays "Baru Disetujui di Sekitarmu" showcase and shows In-App Pop-Up only once per destination ID',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        SharedPreferences.setMockInitialValues({});

        final newDest = buildNewDestinationJson();
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/destinations')) {
            return http.Response(
              jsonEncode([newDest]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/notifications')) {
            return http.Response(
              jsonEncode({'status': 'ok', 'total': 0, 'notifications': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'status': 'success', 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              initialOfflineMode: false,
              initialLoading: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. In-App Discovery Pop-Up appears with CTA 'Jelajahi Lokasi' and 'Tutup'
        expect(find.text('Jelajahi Lokasi'), findsOneWidget);
        expect(find.text('Tutup'), findsOneWidget);

        // Dismiss popup via 'Tutup'
        await tester.tap(find.text('Tutup'));
        await tester.pumpAndSettle();
        expect(find.text('Jelajahi Lokasi'), findsNothing);

        // 2. Beranda displays showcase section, BARU badge, and destination name
        expect(find.text('Baru Disetujui di Sekitarmu'), findsOneWidget);
        expect(find.text('BARU'), findsWidgets);
        expect(find.text('Puncak Awan Harau'), findsWidgets);

        // 3. Pump a fresh SavedPlacesScreen instance -> popup must NOT reappear for 'dest-new-01'
        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              key: ValueKey('fresh-beranda-after-dismiss'),
              initialOfflineMode: false,
              initialLoading: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Baru Disetujui di Sekitarmu'), findsOneWidget);
        expect(find.text('Jelajahi Lokasi'), findsNothing);
      },
    );

    testWidgets(
      'Beranda renders new destinations gracefully when GPS is unavailable',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        SharedPreferences.setMockInitialValues({
          'wisgo_seen_new_dest_ids': ['dest-new-01'],
        });

        final capturedQueries = <Map<String, String>>[];
        final newDest = buildNewDestinationJson(distanceKm: null);

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/destinations')) {
            capturedQueries.add(request.url.queryParameters);
            return http.Response(
              jsonEncode([newDest]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'status': 'ok', 'notifications': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              initialOfflineMode: false,
              initialLoading: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // No GPS coords required; showcase still renders cleanly without error
        expect(tester.takeException(), isNull);
        expect(find.text('Baru Disetujui di Sekitarmu'), findsOneWidget);
        expect(find.text('Puncak Awan Harau'), findsWidgets);
        expect(
          capturedQueries.any((q) => q['newly_approved'] == 'true'),
          isTrue,
        );
      },
    );

    testWidgets(
      'Notification deep-link fetches uncached destination detail by ID',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        SharedPreferences.setMockInitialValues({});

        bool detailEndpointCalled = false;
        final uncachedDetail = buildNewDestinationJson(
          id: 'dest-fresh-999',
          name: 'Air Terjun Baru Nagari',
          distanceKm: 68.0,
        );

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/destinations/dest-fresh-999')) {
            detailEndpointCalled = true;
            return http.Response(
              jsonEncode(uncachedDetail),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/destinations')) {
            return http.Response(
              jsonEncode([]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'status': 'ok', 'notifications': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              initialOfflineMode: false,
              initialLoading: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Trigger deep-link for uncached destination ID
        PushNotificationService.instance
            .triggerDeepLinkForTesting('dest-fresh-999');
        await tester.pumpAndSettle();

        expect(detailEndpointCalled, isTrue);
        expect(find.text('Air Terjun Baru Nagari'), findsWidgets);
      },
    );

    testWidgets(
      'Notification bell merges live GET /api/v1/notifications items',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        SharedPreferences.setMockInitialValues({});

        bool detailCalledFromBell = false;
        final bellTargetDest = buildNewDestinationJson(
          id: 'dest-bell-777',
          name: 'Lembah Mistis Bukittinggi',
          distanceKm: 42.5,
        );

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/notifications')) {
            return http.Response(
              jsonEncode({
                'status': 'ok',
                'total': 1,
                'notifications': [
                  {
                    'id': 'notif-live-harau',
                    'user_id': '',
                    'notification_type': 'NEW_DESTINATION',
                    'title': 'Destinasi Baru: Lembah Mistis Bukittinggi',
                    'message': 'Baru disetujui 42.5 km dari lokasi Anda.',
                    'reference_id': 'dest-bell-777',
                    'distance_km': 42.5,
                    'radius_km': 200,
                    'is_read': false,
                    'created_at': DateTime.now().toUtc().toIso8601String(),
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/destinations/dest-bell-777')) {
            detailCalledFromBell = true;
            return http.Response(
              jsonEncode(bellTargetDest),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/destinations')) {
            return http.Response(
              jsonEncode([]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'status': 'success', 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              initialOfflineMode: false,
              initialLoading: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap notification bell button in Beranda header via its Tooltip wrapper
        final bellFinder = find.byTooltip('Pusat Notifikasi & Pengingat WISGO');
        expect(bellFinder, findsOneWidget);
        await tester.tap(bellFinder);
        await tester.pumpAndSettle();

        // Assert live NEW_DESTINATION notification title renders & taps through to deep-link
        final liveNotifFinder =
            find.text('Destinasi Baru: Lembah Mistis Bukittinggi');
        expect(liveNotifFinder, findsOneWidget);

        await tester.tap(liveNotifFinder);
        await tester.pumpAndSettle();

        expect(detailCalledFromBell, isTrue);
        expect(find.text('Lembah Mistis Bukittinggi'), findsWidgets);
      },
    );

    testWidgets(
      'SavedPlacesScreen with onFetchDeviceGps syncs (lat, lng) to /devices/register, /destinations?newly_approved=true, and /notifications',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        SharedPreferences.setMockInitialValues({
          'wisgo_seen_new_dest_ids': ['dest-gps-01'],
        });

        PushNotificationService.instance.configureForTesting(
          isAndroid: true,
          isPushActive: true,
          initialized: true,
          fcmToken: 'fcm-test-gps-token',
        );

        Map<String, dynamic>? registerPayload;
        final newlyApprovedQueries = <Map<String, String>>[];
        final notifQueries = <Map<String, String>>[];

        final newDest = buildNewDestinationJson(
          id: 'dest-gps-01',
          name: 'Puncak GPS Padang',
          distanceKm: 18.2,
        );

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/devices/register') &&
              request.method == 'POST') {
            registerPayload = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({'status': 'success', 'data': {'ok': true}}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/destinations')) {
            if (request.url.queryParameters['newly_approved'] == 'true') {
              newlyApprovedQueries.add(request.url.queryParameters);
              return http.Response(
                jsonEncode([newDest]),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode([newDest]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/notifications')) {
            notifQueries.add(request.url.queryParameters);
            return http.Response(
              jsonEncode({'status': 'ok', 'total': 0, 'notifications': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'status': 'success', 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            home: SavedPlacesScreen(
              initialOfflineMode: false,
              initialLoading: false,
              onFetchDeviceGps: () async => (lat: -0.9471, lng: 100.4172),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(registerPayload, isNotNull);
        expect(registerPayload!['latitude'], closeTo(-0.9471, 0.0001));
        expect(registerPayload!['longitude'], closeTo(100.4172, 0.0001));
        expect(registerPayload!['fcm_token'], equals('fcm-test-gps-token'));

        expect(
          newlyApprovedQueries.any(
            (q) => q['lat'] == '-0.9471' && q['lng'] == '100.4172',
          ),
          isTrue,
        );
        expect(
          notifQueries.any(
            (q) => q['lat'] == '-0.9471' && q['lng'] == '100.4172',
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'Empty 200 OK [] from newly_approved=true for out-of-radius user does NOT fall back to catalog',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        SharedPreferences.setMockInitialValues({});

        final catalogNewDest = buildNewDestinationJson(
          id: 'dest-catalog-new-only',
          name: 'Destinasi Jauh di Katalog',
          distanceKm: 650.0,
        );

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/destinations')) {
            if (request.url.queryParameters['newly_approved'] == 'true') {
              return http.Response(
                jsonEncode([]),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode([catalogNewDest]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/notifications')) {
            return http.Response(
              jsonEncode({'status': 'ok', 'total': 0, 'notifications': []}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'status': 'success', 'data': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            home: SavedPlacesScreen(
              initialOfflineMode: false,
              initialLoading: false,
              onFetchDeviceGps: () async => (lat: 5.5483, lng: 95.3238),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Baru Disetujui di Sekitarmu'), findsNothing);
        expect(find.text('Jelajahi Lokasi'), findsNothing);
      },
    );

    test(
      'SavedDestinationModel preserves backendId, latitude, and longitude and passes them to toFe1Destination',
      () {
        final model = SavedDestinationModel.fromBackendJson({
          'id': 'dest-backend-001',
          'slug': 'lembah-harau',
          'name': 'Lembah Harau',
          'category': 'Alam & Geopark',
          'city_regency': 'Kab. Lima Puluh Kota',
          'description': 'Tebing granit ikonik di Harau.',
          'latitude': -0.1023,
          'longitude': 100.6728,
          'is_new': true,
          'verified_at': '2026-11-30T08:00:00Z',
        });

        expect(model.id, equals('lembah-harau'));
        expect(model.backendId, equals('dest-backend-001'));
        expect(model.latitude, closeTo(-0.1023, 0.0001));
        expect(model.longitude, closeTo(100.6728, 0.0001));

        final fe1 = model.toFe1Destination();
        expect(fe1.latitude, closeTo(-0.1023, 0.0001));
        expect(fe1.longitude, closeTo(100.6728, 0.0001));
      },
    );
  });
}
