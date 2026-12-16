import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/add_review_modal.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/review_photo_helper.dart';

void main() {
  final samplePngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  setUp(() {
    ApiConfig.clearAuth();
    ApiConfig.useLocalhost();
    ApiClient.testHttpClient = null;
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
  });

  group('AddReviewModal Overhaul Tests', () {
    testWidgets(
      'Tidak menampilkan preset Unsplash maupun emoji bintang; klik submit < 30 char menampilkan error inline tanpa request',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));

        int postCount = 0;
        ApiClient.testHttpClient = MockClient((request) async {
          postCount++;
          return http.Response('{}', 500);
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AddReviewModal(
                destination: kAllSumbarDestinations.first,
                onReviewSubmitted: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Pilih contoh bukti foto'), findsNothing);
        expect(find.textContaining('⭐'), findsNothing);
        expect(find.textContaining('+ Tarif resmi sesuai Perda'), findsNothing);
        expect(find.text('5 Bintang — Sangat Memuaskan'), findsOneWidget);
        expect(find.byKey(const Key('box_review_photo_placeholder')), findsOneWidget);

        // Tombol submit tetap aktif sebelum request, klik saat < 30 char -> error inline muncul & 0 request API
        await tester.enterText(
          find.byKey(const Key('field_add_review_comment')),
          'Terlalu pendek',
        );
        await tester.pumpAndSettle();

        final submitBtn = find.byKey(const Key('btn_submit_add_review'));
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('txt_review_comment_error')), findsOneWidget);
        expect(postCount, 0);
      },
    );

    testWidgets(
      'Mendukung Kamera/Galeri, Hapus Foto, tolak file > 2 MB, dan kirim payload tanpa/dengan foto base64',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));

        ApiConfig.setAuthSession(
          token: 'jwt-wisgo-usr-tester-12345',
          user: const UserProfile(
            id: 'usr-tester',
            phoneNumber: '6281234567890',
            fullName: 'Rani Uji',
            role: 'tourist',
          ),
        );

        final capturedPayloads = <Map<String, dynamic>>[];
        ApiClient.testHttpClient = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          capturedPayloads.add(body);
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OK',
              'data': {
                'review': {
                  'id': 'rev-photo-1',
                  'destination_id': kAllSumbarDestinations.first.id,
                  'destination_name': kAllSumbarDestinations.first.title,
                  'user_id': 'usr-tester',
                  'user_name': 'Rani Uji',
                  'author_badge': 'Wisatawan WISGO',
                  'rating': body['rating'] ?? 5,
                  'review_comment': body['review_comment'] ?? '',
                  'photo_url': body['photo_url'] ?? '',
                  'tags': body['tags'] ?? <String>[],
                  'helpful_count': 0,
                  'is_gps_verified': false,
                  'is_important': false,
                  'created_at': DateTime.now().toIso8601String(),
                }
              },
            }),
            201,
          );
        });

        bool returnOversized = true;
        UserReview? submitted;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AddReviewModal(
                destination: kAllSumbarDestinations.first,
                onReviewSubmitted: (rev) => submitted = rev,
                onPickPhoto: (source) async {
                  if (returnOversized) {
                    final oversized = Uint8List(kMaxReviewPhotoBytes + 10)
                      ..setRange(0, 12, const <int>[
                        0x52, 0x49, 0x46, 0x46,
                        0x00, 0x00, 0x00, 0x00,
                        0x57, 0x45, 0x42, 0x50,
                      ]);
                    return XFile.fromData(
                      oversized,
                      name: 'besar.webp',
                      mimeType: 'image/webp',
                    );
                  }
                  return XFile.fromData(
                    samplePngBytes,
                    name: 'bukti.png',
                    mimeType: 'image/png',
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Pilih foto > 2 MB -> ditolak secara inline
        await tester.tap(find.byKey(const Key('btn_review_pick_gallery')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('txt_review_photo_error')), findsOneWidget);
        expect(find.byType(ReviewPhotoImage), findsNothing);

        // 2. Pilih foto valid -> preview tampil, lalu klik Hapus Foto -> preview hilang
        returnOversized = false;
        await tester.tap(find.byKey(const Key('btn_review_pick_camera')));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewPhotoImage), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_review_remove_photo')));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewPhotoImage), findsNothing);

        // 3. Pilih foto valid lagi & kirim review -> payload mengandung data:image/png;base64,
        await tester.tap(find.byKey(const Key('btn_review_pick_gallery')));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewPhotoImage), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('field_add_review_comment')),
          'Akses jalan ke lokasi aman, fasilitas bersih, dan petugas loket sangat ramah.',
        );
        await tester.pumpAndSettle();

        final submitBtn = find.byKey(const Key('btn_submit_add_review'));
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(capturedPayloads.length, 1);
        expect(
          (capturedPayloads.first['photo_url'] as String).startsWith('data:image/png;base64,'),
          isTrue,
        );
        expect(submitted, isNotNull);
      },
    );

    testWidgets('Guest Mode mengetik >= 30 karakter lalu klik Submit memicu AuthGuard', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1200));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddReviewModal(
              destination: kAllSumbarDestinations.first,
              onReviewSubmitted: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('field_add_review_comment')),
        'Pemandangan pagi hari sangat cerah dan tarif masuk sesuai dengan papan Perda.',
      );
      await tester.pumpAndSettle();

      final submitBtn = find.byKey(const Key('btn_submit_add_review'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
    });
  });
}
