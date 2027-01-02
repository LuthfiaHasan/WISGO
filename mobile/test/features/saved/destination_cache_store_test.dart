import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/services/network_gps_monitor_service.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';
import 'package:rancakin_mobile/features/saved/services/destination_cache_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ApiConfig.useLocalhost();
    ApiConfig.clearAuth();
    ApiClient.testHttpClient = null;
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
  });

  test('DestinationCacheStore handles empty/corrupt cache and persists DB JSON', () async {
    final empty = await DestinationCacheStore.loadCache();
    expect(empty.hasData, isFalse);
    expect(empty.syncedAt, isNull);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(DestinationCacheStore.storageKey, '{corrupt-json');
    final corrupt = await DestinationCacheStore.loadCache();
    expect(corrupt.hasData, isFalse);

    final syncedTime = DateTime.utc(2026, 12, 31, 2, 15);
    final savedAt = await DestinationCacheStore.saveCache(
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'dest-db-real-1',
          'name': 'Ngarai Wisata Resmi DB',
          'city_regency': 'Kab. Lima Puluh Kota',
          'category': 'Alam & Geopark',
          'description': 'Data resmi dari database produksi.',
          'latitude': -0.1050,
          'longitude': 100.6640,
          'cover_image': '',
          'rating': 4.9,
        },
      ],
      syncedAt: syncedTime,
    );

    expect(savedAt, isNotNull);
    final loaded = await DestinationCacheStore.loadCache();
    expect(loaded.hasData, isTrue);
    expect(loaded.destinations.length, 1);
    expect(loaded.destinations.first.id, 'dest-db-real-1');
    expect(loaded.destinations.first.title, 'Ngarai Wisata Resmi DB');
    expect(loaded.syncedAt, syncedTime);
    expect(loaded.formattedSyncedAt, isNotEmpty);
  });

  testWidgets(
    'Mode offline tanpa cache menampilkan empty state jujur (tanpa destinasi dummy)',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: SavedPlacesScreen(initialOfflineMode: true),
        ),
      );
      await tester.pumpAndSettle();

      final emptyFinder = find.byKey(const Key('empty_uncached_destinations'));
      await tester.scrollUntilVisible(
        emptyFinder,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(emptyFinder, findsOneWidget);
      expect(
        find.byKey(const Key('btn_retry_load_destinations')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('banner_offline_cached_destinations')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Mode offline dengan cache DB menampilkan data asli + banner waktu sinkronisasi',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await DestinationCacheStore.saveCache(
        <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'dest-db-offline-1',
            'name': 'Air Terjun Resmi Database',
            'city_regency': 'Kab. Agam',
            'category': 'Hidden Gem',
            'description': 'Tersinkron dari backend resmi WISGO.',
            'latitude': -0.2100,
            'longitude': 100.3200,
            'cover_image': '',
            'rating': 4.8,
          },
        ],
        syncedAt: DateTime(2026, 12, 31, 9, 30),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: SavedPlacesScreen(initialOfflineMode: true),
        ),
      );
      await tester.pumpAndSettle();

      final bannerFinder = find.byKey(
        const Key('banner_offline_cached_destinations'),
      );
      await tester.scrollUntilVisible(
        bannerFinder,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(bannerFinder, findsOneWidget);
      expect(find.text('Air Terjun Resmi Database'), findsWidgets);
      expect(
        find.byKey(const Key('empty_uncached_destinations')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Transisi offline ke online otomatis memuat ulang destinasi DB tanpa keluar aplikasi',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      NetworkGpsMonitorService.instance.setSimulatedOffline(true);
      addTearDown(
        () => NetworkGpsMonitorService.instance.setSimulatedOffline(false),
      );

      ApiClient.testHttpClient = MockClient((request) async {
        if (request.url.path.endsWith('/destinations')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'status': 'success',
              'data': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'dest-reconnected-1',
                  'name': 'Danau Reconnect Live DB',
                  'city_regency': 'Kab. Solok',
                  'category': 'Alam & Danau',
                  'description': 'Dimuat otomatis saat jaringan kembali aktif.',
                  'latitude': -0.9500,
                  'longitude': 100.7800,
                  'cover_image': '',
                  'rating': 4.9,
                },
              ],
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode(<String, dynamic>{'status': 'success', 'data': <dynamic>[]}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: SavedPlacesScreen(initialOfflineMode: false),
        ),
      );
      await tester.pumpAndSettle();

      // Awalnya offline tanpa cache -> simulasi jaringan menyala kembali
      NetworkGpsMonitorService.instance.setSimulatedOffline(false);
      await tester.pumpAndSettle();

      // Pastikan data live otomatis masuk ke layar & tersimpan ke cache
      expect(find.text('Danau Reconnect Live DB'), findsWidgets);
      final cached = await DestinationCacheStore.loadCache();
      expect(cached.hasData, isTrue);
      expect(cached.destinations.first.title, 'Danau Reconnect Live DB');
    },
  );
}
