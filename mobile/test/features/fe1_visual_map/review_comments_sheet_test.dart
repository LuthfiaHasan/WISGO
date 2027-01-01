import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/destination_detail/widgets/destination_reviews_tab.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/destination_detail/widgets/review_comments_sheet.dart';

String _buildTestJwt({
  required String userId,
  required String name,
  required String role,
}) {
  final header = base64Url
      .encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})))
      .replaceAll('=', '');
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({
        'sub': userId,
        'name': name,
        'role': role,
        'exp': (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 3600,
      })))
      .replaceAll('=', '');
  const sig = 'testsignature0123456789abcdef0123456789abcdef';
  return '$header.$payload.$sig';
}

void main() {
  setUp(() {
    ApiConfig.clearAuth();
    ApiConfig.useLocalhost();
    ApiClient.testHttpClient = null;
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    ApiConfig.clearAuth();
  });

  test('UserReview.fromBackendJson mem-parse comment_count dan ReviewCommentItem.fromJson valid', () {
    final rev = UserReview.fromBackendJson({
      'id': 'rev-100',
      'user_name': 'Rizky Pratama',
      'rating': 5,
      'review_comment': 'Pemandangan pagi sangat indah dan jalur trekking terawat rapi.',
      'helpful_count': 4,
      'comment_count': 3,
      'is_gps_verified': true,
      'created_at': DateTime.now().toIso8601String(),
    });
    expect(rev.commentCount, 3);
    expect(rev.helpfulCount, 4);

    final comment = ReviewCommentItem.fromJson({
      'id': '11111111-2222-4333-8444-555555555555',
      'review_id': 'rev-100',
      'user_id': 'usr-01',
      'user_name': 'Uda Zul',
      'user_role': 'pokdarwis',
      'content': 'Terima kasih sudah berkunjung ke nagari kami!',
      'created_at': DateTime.now().toIso8601String(),
    });
    expect(comment.id, '11111111-2222-4333-8444-555555555555');
    expect(comment.userRole, 'pokdarwis');
    expect(comment.userName, 'Uda Zul');
  });

  testWidgets('DestinationReviewCard menampilkan tombol Balasan(N) dan memicu onOpenComments', (tester) async {
    var opened = false;
    const rev = UserReview(
      id: 'rev-card-1',
      author: 'Siti Rahma',
      rating: 5,
      date: 'Hari ini',
      comment: 'Akses jalan mulus, tempat bersih, dan udara sejuk sekali.',
      helpfulCount: 2,
      commentCount: 4,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DestinationReviewCard(
            review: rev,
            onToggleHelpful: () {},
            onShare: () {},
            onOpenComments: () => opened = true,
            onPhotoTap: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Balasan (4)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_review_comments_rev-card-1')));
    await tester.pump();
    expect(opened, isTrue);
  });

  testWidgets(
    'ReviewCommentsSheet: load, validasi < 3 char, kirim komentar, otorisasi hapus pemilik & non-pemilik',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 860));

      ApiConfig.setAuthSession(
        token: _buildTestJwt(
          userId: 'usr-me',
          name: 'Rizky Pratama',
          role: 'tourist',
        ),
        user: UserProfile(
          id: 'usr-me',
          phoneNumber: '628127578953',
          fullName: 'Rizky Pratama',
          role: 'tourist',
        ),
      );

      final serverComments = <Map<String, dynamic>>[
        {
          'id': '11111111-1111-4111-8111-111111111111',
          'review_id': 'rev-1',
          'user_id': 'usr-other',
          'user_name': 'Siti Rahma',
          'user_role': 'tourist',
          'content': 'Apakah parkiran bus besar muat di gerbang utama?',
          'created_at': DateTime.now().toIso8601String(),
        },
      ];

      var postCalls = 0;
      ApiClient.testHttpClient = MockClient((request) async {
        const jsonHeaders = {'content-type': 'application/json; charset=utf-8'};
        if (request.method == 'GET' && request.url.path == '/api/v1/reviews/rev-1/comments') {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'OK',
              'data': {
                'review_id': 'rev-1',
                'total_comments': serverComments.length,
                'comments': serverComments,
              },
            }),
            200,
            headers: jsonHeaders,
          );
        }
        if (request.method == 'POST' && request.url.path == '/api/v1/reviews/rev-1/comments') {
          postCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final created = {
            'id': '22222222-2222-4222-8222-222222222222',
            'review_id': 'rev-1',
            'user_id': 'usr-me',
            'user_name': 'Rizky Pratama',
            'user_role': 'tourist',
            'content': body['content'],
            'created_at': DateTime.now().toIso8601String(),
          };
          serverComments.insert(0, created);
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'Created',
              'data': {
                'comment': created,
                'total_comments': serverComments.length,
              },
            }),
            201,
            headers: jsonHeaders,
          );
        }
        if (request.method == 'DELETE' &&
            request.url.path ==
                '/api/v1/reviews/rev-1/comments/22222222-2222-4222-8222-222222222222') {
          serverComments.removeWhere(
            (c) => c['id'] == '22222222-2222-4222-8222-222222222222',
          );
          return http.Response(
            jsonEncode({
              'status': 'success',
              'message': 'Deleted',
              'data': {
                'review_id': 'rev-1',
                'comment_id': '22222222-2222-4222-8222-222222222222',
                'total_comments': serverComments.length,
              },
            }),
            200,
            headers: jsonHeaders,
          );
        }
        return http.Response('{"status":"error","message":"Not found"}', 404);
      });

      int latestCount = 0;
      const rev = UserReview(
        id: 'rev-1',
        author: 'Budi Santoso',
        rating: 5,
        date: 'Kemarin',
        comment: 'Air terjun sangat jernih dan fasilitas umum bersih terawat.',
        commentCount: 1,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReviewCommentsSheet(
              review: rev,
              onCommentCountChanged: (cnt) => latestCount = cnt,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Komentar awal muncul, dan tombol hapus TIDAK muncul untuk komentar milik usr-other
      expect(
        find.text('Apakah parkiran bus besar muat di gerbang utama?'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('btn_delete_comment_11111111-1111-4111-8111-111111111111')),
        findsNothing,
      );

      // Validasi < 3 karakter ditolak lokal tanpa menembak backend
      await tester.enterText(find.byKey(const Key('input_review_comment')), 'ok');
      await tester.tap(find.byKey(const Key('btn_submit_review_comment')));
      await tester.pump();
      expect(find.byKey(const Key('txt_comment_input_error')), findsOneWidget);
      expect(postCalls, 0);

      // Kirim komentar valid -> muncul & total naik jadi 2
      await tester.enterText(
        find.byKey(const Key('input_review_comment')),
        'Muat kok, area parkir gerbang utama cukup luas!',
      );
      await tester.tap(find.byKey(const Key('btn_submit_review_comment')));
      await tester.pumpAndSettle();

      expect(postCalls, 1);
      expect(latestCount, 2);
      expect(
        find.text('Muat kok, area parkir gerbang utama cukup luas!'),
        findsOneWidget,
      );

      // Tombol hapus MUNCUL untuk komentar milik sendiri -> klik hapus -> total turun jadi 1
      final myDeleteBtn = find.byKey(
        const Key('btn_delete_comment_22222222-2222-4222-8222-222222222222'),
      );
      expect(myDeleteBtn, findsOneWidget);
      await tester.tap(myDeleteBtn);
      await tester.pumpAndSettle();

      expect(latestCount, 1);
      expect(
        find.text('Muat kok, area parkir gerbang utama cukup luas!'),
        findsNothing,
      );
    },
  );

  testWidgets('ReviewCommentsSheet menampilkan tombol hapus bagi admin_dispar/pokdarwis pada komentar user lain', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 860));

    ApiConfig.setAuthSession(
      token: _buildTestJwt(
        userId: 'usr-pokdarwis-1',
        name: 'Uda Zul',
        role: 'pokdarwis',
      ),
      user: UserProfile(
        id: 'usr-pokdarwis-1',
        phoneNumber: '6281200000001',
        fullName: 'Uda Zul',
        role: 'pokdarwis',
      ),
    );

    ApiClient.testHttpClient = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'status': 'success',
          'message': 'OK',
          'data': {
            'review_id': 'rev-9',
            'total_comments': 1,
            'comments': [
              {
                'id': '33333333-3333-4333-8333-333333333333',
                'review_id': 'rev-9',
                'user_id': 'usr-tourist-99',
                'user_name': 'Wisatawan Lain',
                'user_role': 'tourist',
                'content': 'Komentar yang dimoderasi pokdarwis.',
                'created_at': DateTime.now().toIso8601String(),
              },
            ],
          },
        }),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewCommentsSheet(
            review: const UserReview(
              id: 'rev-9',
              author: 'Budi',
              rating: 4,
              date: 'Kemarin',
              comment: 'Suasana tenang dan cocok untuk keluarga di akhir pekan.',
              commentCount: 1,
            ),
            onCommentCountChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('btn_delete_comment_33333333-3333-4333-8333-333333333333')),
      findsOneWidget,
    );
  });
}
