import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/services/api_service.dart';
import 'package:rancakin_mobile/core/services/push_notification_service.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/new_destinations_showcase.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/review_photo_helper.dart';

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

        // 1. In-App Discovery Pop-Up (FE full-bleed poster) appears with CTA 'Lihat Lokasi Wisata Baru' and close button
        expect(find.text('Lihat Lokasi Wisata Baru'), findsOneWidget);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);

        // Dismiss popup via close icon
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);

        // 2. Beranda displays unified FE NewlyAddedDestinationsSection with live BE-2 destination
        await tester.scrollUntilVisible(
          find.text('Baru Ditambahkan di Sekitarmu'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Baru Ditambahkan di Sekitarmu'), findsOneWidget);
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

        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Baru Ditambahkan di Sekitarmu'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Baru Ditambahkan di Sekitarmu'), findsOneWidget);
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
        final capturedNotifQueries = <Map<String, String>>[];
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
          if (request.url.path.endsWith('/notifications')) {
            capturedNotifQueries.add(request.url.queryParameters);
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
        await tester.scrollUntilVisible(
          find.text('Baru Ditambahkan di Sekitarmu'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Baru Ditambahkan di Sekitarmu'), findsOneWidget);
        expect(find.text('Puncak Awan Harau'), findsWidgets);
        final newlyQueries =
            capturedQueries.where((q) => q['newly_approved'] == 'true').toList();
        expect(newlyQueries, isNotEmpty);
        expect(newlyQueries.every((q) => !q.containsKey('radius_km')), isTrue);
        expect(capturedNotifQueries, isNotEmpty);
        expect(
          capturedNotifQueries.every((q) => !q.containsKey('radius_km')),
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

        expect(find.text('Baru Ditambahkan di Sekitarmu'), findsNothing);
        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);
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

    testWidgets(
      'Pull-to-Refresh triggers Beranda refresh, updates dynamic header count "Online • 2 Destinasi", and reveals newly approved showcase + popup',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        SharedPreferences.setMockInitialValues({});

        bool includeNewDest = false;
        final catalogDest1 = {
          'id': 'dest-cat-01',
          'slug': 'dest-cat-01',
          'name': 'Pantai Padang Lama',
          'category': 'Pantai',
          'city_regency': 'Kota Padang',
          'description': 'Pantai ikonik kota Padang.',
          'latitude': -0.9471,
          'longitude': 100.3542,
          'cover_image': '',
          'crowd_level': 'Ramai',
          'estimated_cost': 10000,
          'verified_at': '2025-01-01T00:00:00Z',
          'is_new': false,
        };
        final catalogDest2 = {
          'id': 'dest-cat-02',
          'slug': 'dest-cat-02',
          'name': 'Jam Gadang Klasik',
          'category': 'Budaya',
          'city_regency': 'Kota Bukittinggi',
          'description': 'Landmark bersejarah Sumatera Barat.',
          'latitude': -0.3052,
          'longitude': 100.3692,
          'cover_image': '',
          'crowd_level': 'Ramai',
          'estimated_cost': 0,
          'verified_at': '2025-01-01T00:00:00Z',
          'is_new': false,
        };
        final newlyApprovedDest = buildNewDestinationJson(
          id: 'dest-pull-01',
          name: 'Air Terjun Nyata',
          distanceKm: 19.5,
        );

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/destinations')) {
            if (request.url.queryParameters['newly_approved'] == 'true') {
              return http.Response(
                jsonEncode(includeNewDest ? [newlyApprovedDest] : []),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode(
                includeNewDest
                    ? [catalogDest1, catalogDest2, newlyApprovedDest]
                    : [catalogDest1, catalogDest2],
              ),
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

        expect(find.text('Online • 2 Destinasi'), findsOneWidget);
        expect(find.text('Online • 10 Destinasi'), findsNothing);
        expect(find.text('Baru Ditambahkan di Sekitarmu'), findsNothing);
        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);

        includeNewDest = true;
        await tester.dragFrom(
          const Offset(215, 200),
          const Offset(0, 550),
        );
        await tester.pumpAndSettle();

        expect(find.text('Online • 3 Destinasi'), findsOneWidget);
        expect(find.text('Lihat Lokasi Wisata Baru'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);

        await tester.scrollUntilVisible(
          find.text('Baru Ditambahkan di Sekitarmu'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Baru Ditambahkan di Sekitarmu'), findsOneWidget);
        expect(find.text('Air Terjun Nyata'), findsWidgets);
      },
    );

    testWidgets(
      'Tab-switch back to Beranda and AppLifecycleState.resumed respect 15s debounce and show popup once per new destination ID in same session',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        SharedPreferences.setMockInitialValues({});

        DateTime fakeNow = DateTime(2026, 12, 1, 10, 0, 0);
        final destFirst = buildNewDestinationJson(
          id: 'dest-first',
          name: 'Air Terjun Pertama',
          distanceKm: 12.0,
        );
        final destSecond = buildNewDestinationJson(
          id: 'dest-second',
          name: 'Puncak Kedua',
          distanceKm: 24.0,
        );
        final destThird = buildNewDestinationJson(
          id: 'dest-third',
          name: 'Ngarai Ketiga',
          distanceKm: 31.0,
        );

        var activeNewDests = [destFirst];

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/destinations')) {
            return http.Response(
              jsonEncode(activeNewDests),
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
              berandaRefreshClock: () => fakeNow,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // First destination triggers popup once
        expect(find.text('Lihat Lokasi Wisata Baru'), findsOneWidget);
        expect(find.text('Air Terjun Pertama'), findsWidgets);
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);

        // Switch to Tab 1 ('Trip Go'), add second destination, return within 5s (debounced)
        await tester.tap(find.text('Trip Go').last);
        await tester.pumpAndSettle();
        activeNewDests = [destFirst, destSecond];
        fakeNow = fakeNow.add(const Duration(seconds: 5));

        await tester.tap(find.text('Beranda'));
        await tester.pumpAndSettle();
        expect(find.text('Puncak Kedua'), findsNothing);
        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);

        // Switch to Tab 1 again, advance >= 15s, return to Tab 0 -> refresh runs + popup appears for dest-second
        await tester.tap(find.text('Trip Go').last);
        await tester.pumpAndSettle();
        fakeNow = fakeNow.add(const Duration(seconds: 16));

        await tester.tap(find.text('Beranda'));
        await tester.pumpAndSettle();
        expect(find.text('Puncak Kedua'), findsWidgets);
        expect(find.text('Lihat Lokasi Wisata Baru'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Baru Ditambahkan di Sekitarmu'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Baru Ditambahkan di Sekitarmu'), findsOneWidget);
        expect(find.text('Puncak Kedua'), findsWidgets);

        // AppLifecycleState.resumed after >= 15s cooldown picks up third destination
        activeNewDests = [destFirst, destSecond, destThird];
        fakeNow = fakeNow.add(const Duration(seconds: 16));
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(find.text('Ngarai Ketiga'), findsWidgets);
        expect(find.text('Lihat Lokasi Wisata Baru'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);
      },
    );

    testWidgets(
      'Notification bell renders HIDDEN_GEM_STATUS rejection with title, admin notes, and status icon',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        SharedPreferences.setMockInitialValues({});

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/notifications')) {
            return http.Response(
              jsonEncode({
                'status': 'ok',
                'total': 1,
                'notifications': [
                  {
                    'id': 'notif-hg-reject-1',
                    'user_id': 'usr-test-1',
                    'notification_type': 'HIDDEN_GEM_STATUS',
                    'title': 'Usulan Destinasi Ditolak: Curug Rahasia',
                    'message':
                        'Usulan destinasi Curug Rahasia belum dapat disetujui. Catatan admin: Foto buram dan titik GPS di luar jalur.',
                    'reference_id': 'dest-hg-rej-1',
                    'is_read': false,
                    'created_at': DateTime.now().toUtc().toIso8601String(),
                  },
                ],
              }),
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

        await tester.tap(find.byTooltip('Pusat Notifikasi & Pengingat WISGO'));
        await tester.pumpAndSettle();

        expect(
          find.text('Usulan Destinasi Ditolak: Curug Rahasia'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Catatan admin: Foto buram dan titik GPS di luar jalur.',
          ),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.fact_check_rounded), findsOneWidget);
      },
    );

    testWidgets(
      'Delayed GPS resolves BEFORE calling newly_approved & notifications and excludes destinations > 100km from popup',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 932));
        SharedPreferences.setMockInitialValues({});

        final newlyQueries = <Map<String, String>>[];
        final notifQueries = <Map<String, String>>[];
        final farDestWithoutGps = buildNewDestinationJson(
          id: 'dest-far-258',
          name: 'eww',
          distanceKm: 258.9,
        )
          ..['latitude'] = 0.503396
          ..['longitude'] = 101.420685;

        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/settings/discovery-radius')) {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'data': {'discovery_radius_km': 100},
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/destinations')) {
            if (request.url.queryParameters['newly_approved'] == 'true') {
              newlyQueries.add(request.url.queryParameters);
              // Simulate a server response still containing a 258.9 km destination
              return http.Response(
                jsonEncode([farDestWithoutGps]),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode([farDestWithoutGps]),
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

        // 1. Slow GPS (50ms) -> every newly_approved and notification request must already contain lat & lng (no pre-GPS race)
        await tester.pumpWidget(
          MaterialApp(
            home: SavedPlacesScreen(
              initialOfflineMode: false,
              initialLoading: false,
              onFetchDeviceGps: () async {
                await Future<void>.delayed(const Duration(milliseconds: 50));
                return (lat: -0.9471, lng: 100.4172);
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(newlyQueries, isNotEmpty);
        expect(
          newlyQueries.every(
            (q) => q['lat'] == '-0.9471' && q['lng'] == '100.4172',
          ),
          isTrue,
        );
        expect(notifQueries, isNotEmpty);
        expect(
          notifQueries.every(
            (q) => q['lat'] == '-0.9471' && q['lng'] == '100.4172',
          ),
          isTrue,
        );
        // Even with GPS resolved, destination > 100km from Padang must NOT show in showcase/popup
        expect(find.text('Baru Ditambahkan di Sekitarmu'), findsNothing);
        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);

        // 2. Without GPS too, out-of-radius destination (distance_km: 258.9 > 100 km) must NEVER show in showcase or popup
        await tester.pumpWidget(
          const MaterialApp(
            home: SavedPlacesScreen(
              key: ValueKey('no-gps-out-of-radius'),
              initialOfflineMode: false,
              initialLoading: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Baru Ditambahkan di Sekitarmu'), findsNothing);
        expect(find.text('Lihat Lokasi Wisata Baru'), findsNothing);
      },
    );
  });

  group('Shared Data URI Photo Renderer, Submission Metadata & ApiService Contracts', () {
    const validPngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

    testWidgets(
      'ReviewPhotoImage renders MemoryImage for valid Data URI, invokes custom errorBuilder when empty/corrupt, and NewDestinationsShowcase renders Data URI cover',
      (tester) async {
        final showcaseDest = SavedDestinationModel.fromBackendJson({
          'id': 'dest-data-uri-01',
          'slug': 'dest-data-uri-01',
          'name': 'Danau Data URI',
          'category': 'Alam',
          'city_regency': 'Kab. Solok',
          'description': 'Danau indah dengan foto cover base64.',
          'latitude': -0.95,
          'longitude': 100.65,
          'cover_image': validPngDataUri,
          'distance_km': 25.0,
          'is_new': true,
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  ReviewPhotoImage(
                    key: const Key('photo_valid_data_uri'),
                    photoUrl: validPngDataUri,
                    width: 80,
                    height: 60,
                    alignment: Alignment.bottomCenter,
                    errorBuilder: (_) => const Text('CUSTOM_FALLBACK_VALID'),
                  ),
                  ReviewPhotoImage(
                    key: const Key('photo_empty'),
                    photoUrl: '',
                    width: 80,
                    height: 60,
                    errorBuilder: (_) => const Text('CUSTOM_FALLBACK_EMPTY'),
                  ),
                  ReviewPhotoImage(
                    key: const Key('photo_corrupt'),
                    photoUrl: 'data:image/png;base64,!!!not-base64!!!',
                    width: 80,
                    height: 60,
                    errorBuilder: (_) => const Text('CUSTOM_FALLBACK_CORRUPT'),
                  ),
                  Expanded(
                    child: NewDestinationsShowcase(
                      destinations: [showcaseDest],
                      onTapDestination: (_) {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        final directImg = tester.widget<Image>(
          find.descendant(
            of: find.byKey(const Key('photo_valid_data_uri')),
            matching: find.byType(Image),
          ),
        );
        expect(directImg.image, isA<MemoryImage>());
        expect(directImg.alignment, equals(Alignment.bottomCenter));
        expect(find.text('CUSTOM_FALLBACK_VALID'), findsNothing);

        expect(find.text('CUSTOM_FALLBACK_EMPTY'), findsOneWidget);
        expect(find.text('CUSTOM_FALLBACK_CORRUPT'), findsOneWidget);

        final showcaseImg = tester.widget<Image>(
          find.descendant(
            of: find.byType(NewDestinationsShowcase),
            matching: find.byType(Image),
          ),
        );
        expect(showcaseImg.image, isA<MemoryImage>());
      },
    );

    test(
      'SavedDestinationModel.fromBackendJson parses verification_status, admin_notes, and contributor_name with safe defaults',
      () {
        final rejected = SavedDestinationModel.fromBackendJson({
          'id': 'dest-sub-01',
          'name': 'Air Terjun Tersembunyi',
          'city_regency': 'Kab. Agam',
          'verification_status': 'rejected',
          'admin_notes': 'Foto buram, harap unggah ulang foto lokasi asli.',
          'contributor_name': 'Siti Rahma',
        });

        expect(rejected.verificationStatus, equals('rejected'));
        expect(
          rejected.adminNotes,
          equals('Foto buram, harap unggah ulang foto lokasi asli.'),
        );
        expect(rejected.contributorName, equals('Siti Rahma'));

        final defaults = SavedDestinationModel.fromBackendJson({
          'id': 'dest-sub-02',
          'name': 'Pantai Carocok',
          'city_regency': 'Kab. Pesisir Selatan',
        });

        expect(defaults.verificationStatus, equals('verified'));
        expect(defaults.adminNotes, equals(''));
        expect(defaults.contributorName, equals(''));
      },
    );

    test(
      'ApiService.getMyHiddenGemSubmissions and submitHiddenGem serialize expected query and body fields',
      () async {
        final captured = <http.Request>[];
        ApiClient.testHttpClient = MockClient((request) async {
          captured.add(request);
          return http.Response(
            jsonEncode({
              'status': 'success',
              'total': 0,
              'destinations': [],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final myRes = await ApiService.getMyHiddenGemSubmissions(userId: 'usr-01');
        expect(myRes.isSuccess, isTrue);

        final submitRes = await ApiService.submitHiddenGem(
          name: 'Bukit Takuruang',
          cityRegency: 'Kab. Agam',
          description: 'Pemandangan ngarai ikonik.',
          latitude: -0.305,
          longitude: 100.369,
          coverImage: validPngDataUri,
          category: 'Hidden Gem',
          estimatedCost: 15000,
          vehicleAccess: 'Mobil OK',
          trekkingLevel: 'Datar / Mudah',
          cellularSignal: '4G Kuat',
          guideNeed: 'Mandiri',
          facilities: 'Area Parkir, Toilet',
          tipsMenjaga: 'Jangan buang sampah.',
          tipsAdat: 'Sapa warga sekitar.',
          contributor: 'Budi',
          userId: 'usr-01',
        );
        expect(submitRes.isSuccess, isTrue);
        expect(captured.length, equals(2));

        final myReq = captured[0];
        expect(myReq.method, equals('GET'));
        expect(myReq.url.path, equals('/api/v1/destinations/my-submissions'));
        expect(myReq.url.queryParameters['user_id'], equals('usr-01'));

        final subReq = captured[1];
        expect(subReq.method, equals('POST'));
        expect(subReq.url.path, equals('/api/v1/destinations/hidden-gem'));
        final body = jsonDecode(subReq.body) as Map<String, dynamic>;
        expect(body['cover_image'], equals(validPngDataUri));
        expect(body['category'], equals('Hidden Gem'));
        expect(body['estimated_cost'], equals(15000));
        expect(body['vehicle_access'], equals('Mobil OK'));
        expect(body['trekking_level'], equals('Datar / Mudah'));
        expect(body['cellular_signal'], equals('4G Kuat'));
        expect(body['guide_need'], equals('Mandiri'));
      },
    );
  });
}
