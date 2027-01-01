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
import 'package:rancakin_mobile/features/proposal/presentation/widgets/usul_destinasi_sheet.dart';
import 'package:rancakin_mobile/features/proposal/services/saved_proposal_points_store.dart';

final Uint8List _validPngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ApiConfig.useLocalhost();
    ApiConfig.clearAuth();
    ApiClient.testHttpClient = null;
    UsulDestinasiSheet.clearSubmittedRegistryForTest();
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
  });

  test('SavedProposalPointsStore saves, loads, caps, and deletes offline points', () async {
    final p1 = await SavedProposalPointsStore.savePoint(
      latitude: -0.305500,
      longitude: 100.369200,
      note: 'Air terjun dekat jembatan kayu',
      savedAt: DateTime(2026, 12, 30, 10, 15),
    );
    final p2 = await SavedProposalPointsStore.savePoint(
      latitude: -0.101234,
      longitude: 100.665432,
      note: '',
      savedAt: DateTime(2026, 12, 30, 11, 20),
    );

    final loaded = await SavedProposalPointsStore.loadPoints();
    expect(loaded.length, 2);
    expect(loaded.first.id, p2.id);
    expect(loaded.last.id, p1.id);
    expect(loaded.last.note, 'Air terjun dekat jembatan kayu');

    await SavedProposalPointsStore.deletePoint(p1.id);
    final afterDelete = await SavedProposalPointsStore.loadPoints();
    expect(afterDelete.length, 1);
    expect(afterDelete.first.id, p2.id);
  });

  testWidgets(
    'Simpan Titik Ini bekerja offline, mengunci koordinat saat dilanjutkan, dan mendukung hapus manual',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // Simulasikan offline penuh (semua HTTP throw)
      ApiClient.testHttpClient = MockClient((_) async => throw Exception('offline'));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UsulDestinasiSheet(
              onDetectGps: () async => (lat: -0.305500, lng: 100.369200),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Klik "Simpan Titik Ini (Offline)"
      final saveBtn = find.byKey(const Key('btn_save_current_point'));
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Isi catatan singkat opsional & simpan
      await tester.enterText(
        find.byKey(const Key('field_saved_point_note')),
        'Lubuk tersembunyi dekat surau',
      );
      await tester.tap(find.byKey(const Key('btn_confirm_save_point')));
      await tester.pumpAndSettle();

      final saved = await SavedProposalPointsStore.loadPoints();
      expect(saved.length, 1);
      final pt = saved.first;

      // Daftar titik tampil di Tab 1 & Tab 2 (bahkan saat guest/offline)
      expect(find.byKey(const Key('section_saved_proposal_points')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tab_riwayat_usulan')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('section_saved_proposal_points')), findsOneWidget);

      // 2. Pilih titik dari Tab 2 -> kembali ke Tab 1 & koordinat terkunci
      await tester.tap(find.byKey(Key('btn_use_saved_point_${pt.id}')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('banner_locked_saved_point')), findsOneWidget);
      expect(
        find.textContaining('Asal: Titik GPS Tersimpan • ${pt.formattedSavedAt}'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('btn_detect_gps')), findsNothing);
      expect(find.byKey(const Key('usul_open_gmaps_btn')), findsNothing);
      expect(find.byKey(const Key('usul_paste_gmaps_btn')), findsNothing);
      expect(find.byKey(const Key('btn_save_current_point')), findsNothing);

      final gpsField = tester.widget<TextField>(
        find.byKey(const Key('usul_gps_input_field')),
      );
      expect(gpsField.readOnly, isTrue);
      expect(gpsField.controller?.text, pt.formattedCoordinates);

      // 3. Hapus manual menghapus dari cache & melepas kunci
      final deleteBtn = find.byKey(Key('btn_delete_saved_point_${pt.id}'));
      await tester.ensureVisible(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(await SavedProposalPointsStore.loadPoints(), isEmpty);
      expect(find.byKey(const Key('banner_locked_saved_point')), findsNothing);
    },
  );

  testWidgets(
    'Titik tetap tersimpan bila submitHiddenGem gagal, lalu otomatis terhapus setelah submit sukses',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const user = UserProfile(
        id: 'usr-offline-01',
        phoneNumber: '+62 812-3344-5566',
        fullName: 'Raka Minang',
        role: 'tourist',
        isProfileComplete: true,
      );
      ApiConfig.setAuthSession(token: 'mock-jwt', user: user);

      final savedPt = await SavedProposalPointsStore.savePoint(
        latitude: -0.251234,
        longitude: 100.612345,
        note: 'Puncak bukit baru',
        savedAt: DateTime(2026, 12, 30, 9, 0),
      );

      bool shouldFailSubmit = true;
      Map<String, dynamic>? lastPayload;

      ApiClient.testHttpClient = MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path.endsWith('/destinations/categories')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'categories': [
                {'name': 'Kuliner', 'requires_trekking': false},
              ],
            }),
            200,
          );
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/destinations/upload-photo')) {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'data': {'url': 'https://cdn.wisgo.id/uploads/puncak-baru.png'},
            }),
            201,
          );
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/destinations/hidden-gem')) {
          lastPayload = jsonDecode(request.body) as Map<String, dynamic>;
          if (shouldFailSubmit) {
            return http.Response(
              jsonEncode({'status': 'error', 'message': 'Koneksi terputus'}),
              500,
            );
          }
          return http.Response(
            jsonEncode({
              'status': 'success',
              'data': {'id': 'dest-new-01', 'name': lastPayload!['name']},
            }),
            201,
          );
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/destinations/my-submissions')) {
          return http.Response(
            jsonEncode({'status': 'success', 'destinations': []}),
            200,
          );
        }
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: ctx,
                  isScrollControlled: true,
                  builder: (_) => UsulDestinasiSheet(
                    onPickCoverImageBytes: (_) async => _validPngBytes,
                  ),
                ),
                child: const Text('Buka Usul'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka Usul'));
      await tester.pumpAndSettle();

      // Pilih titik tersimpan
      await tester.tap(find.byKey(Key('btn_use_saved_point_${savedPt.id}')));
      await tester.pumpAndSettle();

      // Isi field wajib (tanpa silent default)
      await tester.enterText(
        find.byKey(const Key('field_dest_name')),
        'Pondok Kopi Puncak Nagari',
      );
      final regionDrop = find.byKey(const Key('dropdown_region'));
      await tester.ensureVisible(regionDrop);
      await tester.pumpAndSettle();
      await tester.tap(regionDrop);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kab. Lima Puluh Kota').last);
      await tester.pumpAndSettle();

      // Pilih kategori Kuliner (tidak memerlukan Level Jalur)
      final kulinerChip = find.text('Kuliner');
      await tester.ensureVisible(kulinerChip);
      await tester.pumpAndSettle();
      await tester.tap(kulinerChip);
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
        'Kedai kopi tradisional dengan panorama lembah dan udara sejuk di nagari.',
      );

      final motorChip = find.text('Motor');
      await tester.ensureVisible(motorChip);
      await tester.pumpAndSettle();
      await tester.tap(motorChip);
      await tester.pumpAndSettle();

      final sigDrop = find.byKey(const Key('dropdown_cellular_signal'));
      await tester.ensureVisible(sigDrop);
      await tester.pumpAndSettle();
      await tester.tap(sigDrop);
      await tester.pumpAndSettle();
      await tester.tap(find.text('4G Kuat').last);
      await tester.pumpAndSettle();

      final guideDrop = find.byKey(const Key('dropdown_guide_need'));
      await tester.ensureVisible(guideDrop);
      await tester.pumpAndSettle();
      await tester.tap(guideDrop);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mandiri').last);
      await tester.pumpAndSettle();

      final tipsField = find.byKey(const Key('field_tips_menjaga'));
      await tester.ensureVisible(tipsField);
      await tester.pumpAndSettle();
      await tester.enterText(
        tipsField,
        'Bawa pulang sampah plastik dan jaga ketenangan lingkungan.',
      );

      final submitBtn = find.byKey(const Key('btn_submit_proposal'));
      await tester.ensureVisible(submitBtn);
      await tester.pumpAndSettle();

      // 1. Submit gagal (500) -> titik HARUS tetap tersimpan
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();
      expect((await SavedProposalPointsStore.loadPoints()).length, 1);

      // 2. Submit sukses (201) -> koordinat terkunci terkirim & titik otomatis terhapus
      shouldFailSubmit = false;
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(lastPayload, isNotNull);
      expect(lastPayload!['latitude'], closeTo(-0.251234, 0.000001));
      expect(lastPayload!['longitude'], closeTo(100.612345, 0.000001));
      expect(await SavedProposalPointsStore.loadPoints(), isEmpty);
    },
  );
}
