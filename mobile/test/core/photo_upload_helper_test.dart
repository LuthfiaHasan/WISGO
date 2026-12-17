import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rancakin_mobile/core/utils/photo_upload_helper.dart';

Uint8List _fakeWebpBytes(int length) {
  final out = Uint8List(length);
  const header = <int>[
    0x52, 0x49, 0x46, 0x46, // RIFF
    0x00, 0x00, 0x00, 0x00,
    0x57, 0x45, 0x42, 0x50, // WEBP
  ];
  out.setRange(0, header.length, header);
  return out;
}

void main() {
  group('preparePhotoForUpload', () {
    test('menolak file kosong dan format non-gambar (SVG/HTML palsu)', () async {
      final emptyRes = await preparePhotoForUpload(Uint8List(0));
      expect(emptyRes.isSuccess, isFalse);
      expect(emptyRes.errorMessage, contains('kosong'));

      final fakeSvg = Uint8List.fromList('<svg><script>x</script></svg>'.codeUnits);
      final badRes = await preparePhotoForUpload(fakeSvg);
      expect(badRes.isSuccess, isFalse);
      expect(badRes.errorMessage, contains('JPG, PNG, atau WEBP'));
    });

    test('mengompresi & mengecilkan otomatis foto > 1920px (termasuk Windows/Web)', () async {
      final large = img.Image(width: 2400, height: 1200);
      img.fill(large, color: img.ColorRgb8(28, 120, 96));
      final rawJpg = Uint8List.fromList(img.encodeJpg(large, quality: 95));

      final res = await preparePhotoForUpload(rawJpg);
      expect(res.isSuccess, isTrue);
      expect(res.wasCompressed, isTrue);
      expect(res.mime, 'image/jpeg');

      final decoded = img.decodeImage(res.bytes!);
      expect(decoded, isNotNull);
      expect(decoded!.width, kDefaultPhotoMaxEdgePx);
      expect(decoded.height, 960);
    });

    test('menolak foto reguler melebihi batas seragam 5 MB dengan pesan jelas', () async {
      final oversized = _fakeWebpBytes(kMaxPhotoUploadBytes + 1024);
      final res = await preparePhotoForUpload(oversized);
      expect(res.isSuccess, isFalse);
      expect(res.errorMessage, contains('5 MB'));
    });

    test('menerima panorama 360° hingga 15 MB dan menolak di atas 15 MB', () async {
      final validPano = _fakeWebpBytes(6 * 1024 * 1024);
      final okRes = await preparePhotoForUpload(
        validPano,
        maxBytes: kMaxPanorama360UploadBytes,
        skipClientCompression: true,
        isPanorama360: true,
      );
      expect(okRes.isSuccess, isTrue);
      expect(okRes.bytes!.lengthInBytes, validPano.lengthInBytes);

      final tooBigPano = _fakeWebpBytes(kMaxPanorama360UploadBytes + 1024);
      final failRes = await preparePhotoForUpload(
        tooBigPano,
        maxBytes: kMaxPanorama360UploadBytes,
        skipClientCompression: true,
        isPanorama360: true,
      );
      expect(failRes.isSuccess, isFalse);
      expect(failRes.errorMessage, contains('15 MB'));
      expect(failRes.errorMessage, contains('360'));
    });
  });
}
