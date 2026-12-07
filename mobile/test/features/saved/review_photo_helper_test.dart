import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/review_photo_helper.dart';
import 'package:rancakin_mobile/features/trip_planner/models/ground_condition_model.dart';

void main() {
  const validPngDataUri =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

  group('Review Photo Helper & Canonical Condition Tags Tests', () {
    test('decodeReviewPhotoDataUri memvalidasi base64 gambar dengan aman', () {
      final bytes = decodeReviewPhotoDataUri(validPngDataUri);
      expect(bytes, isNotNull);
      expect(bytes!.isNotEmpty, isTrue);
      expect(isReviewPhotoDataUri(validPngDataUri), isTrue);

      expect(decodeReviewPhotoDataUri(''), isNull);
      expect(decodeReviewPhotoDataUri('https://example.com/a.jpg'), isNull);
      expect(decodeReviewPhotoDataUri('data:image/svg+xml;base64,PHN2Zz48L3N2Zz4='), isNull);
      expect(decodeReviewPhotoDataUri('data:image/png;base64,!!!korup!!!'), isNull);
    });

    test('kCanonicalReviewConditionTags berisi 8 tag unik seimbang', () {
      expect(kCanonicalReviewConditionTags.length, 8);
      expect(kCanonicalReviewConditionTags.toSet().length, 8);
      expect(kCanonicalReviewConditionTags, contains('Jalur Licin / Berlumpur'));
      expect(kCanonicalReviewConditionTags, contains('Tarif Sesuai Perda'));
    });

    testWidgets('ReviewPhotoImage merender MemoryImage untuk data URI valid dan fallback aman bila korup',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ReviewPhotoImage(
                  key: Key('img_valid_data_uri'),
                  photoUrl: validPngDataUri,
                  width: 120,
                  height: 90,
                ),
                ReviewPhotoImage(
                  key: Key('img_corrupt_data_uri'),
                  photoUrl: 'data:image/png;base64,!!!korup!!!',
                  width: 120,
                  height: 90,
                ),
              ],
            ),
          ),
        ),
      );

      final validImg = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const Key('img_valid_data_uri')),
          matching: find.byType(Image),
        ),
      );
      expect(validImg.image, isA<MemoryImage>());

      expect(
        find.descendant(
          of: find.byKey(const Key('img_corrupt_data_uri')),
          matching: find.byIcon(Icons.image_not_supported_rounded),
        ),
        findsOneWidget,
      );
    });
  });
}
