import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rancakin_mobile/core/security/secure_photo_picker.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/data/destination_repository.dart';

Uint8List _validJpegHeader([int totalBytes = 64]) {
  final data = Uint8List(totalBytes);
  data[0] = 0xFF;
  data[1] = 0xD8;
  data[2] = 0xFF;
  data[3] = 0xE0;
  return data;
}

Uint8List _validPngHeader([int totalBytes = 64]) {
  final data = Uint8List(totalBytes);
  data[0] = 0x89;
  data[1] = 0x50;
  data[2] = 0x4E;
  data[3] = 0x47;
  return data;
}

Uint8List _validWebpHeader([int totalBytes = 64]) {
  final data = Uint8List(totalBytes);
  // RIFF....WEBP
  data[0] = 0x52;
  data[1] = 0x49;
  data[2] = 0x46;
  data[3] = 0x46;
  data[8] = 0x57;
  data[9] = 0x45;
  data[10] = 0x42;
  data[11] = 0x50;
  return data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    DestinationRepository.clearScenes360Cache();
  });

  group('Langkah 3 Mobile — Upload Foto Aman (Maks 5 MB + Magic Bytes)', () {
    test('Batas maksimal seragam tepat 5 MB (5 * 1024 * 1024 byte)', () {
      expect(kMaxUploadPhotoBytes, 5 * 1024 * 1024);
      expect(kHighQualityPhotoCompression, 88);
    });

    test('Menerima JPEG, PNG, dan WebP asli dengan ukuran <= 5 MB', () {
      final jpeg = _validJpegHeader(2048);
      final png = _validPngHeader(2048);
      final webp = _validWebpHeader(2048);

      expect(SecurePhotoPicker.detectVerifiedImageMime(jpeg), 'image/jpeg');
      expect(SecurePhotoPicker.detectVerifiedImageMime(png), 'image/png');
      expect(SecurePhotoPicker.detectVerifiedImageMime(webp), 'image/webp');

      expect(SecurePhotoPicker.validatePhotoBytes(jpeg), isNull);
      expect(SecurePhotoPicker.validatePhotoBytes(png), isNull);
      expect(SecurePhotoPicker.validatePhotoBytes(webp), isNull);
    });

    test('Menolak foto yang melebihi batas maksimal 5 MB', () {
      final oversized = _validJpegHeader(kMaxUploadPhotoBytes + 1);
      final err = SecurePhotoPicker.validatePhotoBytes(oversized);
      expect(err, isNotNull);
      expect(err, contains('5 MB'));
    });

    test('Menolak file palsu (teks/HTML/PDF/SVG diganti ekstensi .jpg) lewat Magic Bytes', () {
      final fakeText = Uint8List.fromList(utf8.encode('<script>alert(1)</script>'));
      final fakePdf = Uint8List.fromList(utf8.encode('%PDF-1.7 fake image'));
      final fakeSvg = Uint8List.fromList(utf8.encode('<svg onload="alert(1)"></svg>'));

      expect(SecurePhotoPicker.detectVerifiedImageMime(fakeText), isNull);
      expect(SecurePhotoPicker.detectVerifiedImageMime(fakePdf), isNull);
      expect(SecurePhotoPicker.detectVerifiedImageMime(fakeSvg), isNull);

      expect(SecurePhotoPicker.validatePhotoBytes(fakeText), isNotNull);
      expect(SecurePhotoPicker.validatePhotoBytes(fakePdf), isNotNull);
      expect(SecurePhotoPicker.validatePhotoBytes(fakeSvg), isNotNull);
      expect(SecurePhotoPicker.validatePhotoBytes(Uint8List(0)), isNotNull);
    });
  });

  group('Langkah 3 Mobile — Anti N+1 Cache Scene 360°', () {
    test('fetchLiveScenes360 menyimpan hasil di cache 5 menit agar tidak menembak server berulang', () async {
      int networkCalls = 0;
      final mockClient = MockClient((req) async {
        networkCalls++;
        expect(req.url.path, contains('/destinations/dest-harau-01/scenes-360'));
        return http.Response(
          jsonEncode({
            'scenes_360': [
              {
                'id': 'scene-harau-1',
                'title': 'Puncak Lembah Harau',
                'panorama_url': 'https://cdn.wisgo.id/360/harau.jpg',
                'scene_type': 'aerial',
              },
            ],
          }),
          200,
        );
      });

      final repo = DestinationRepository();

      // Panggilan 1 -> menembak server
      final first = await repo.fetchLiveScenes360('dest-harau-01', client: mockClient);
      expect(first.fromBackend, isTrue);
      expect(first.scenes, hasLength(1));
      expect(networkCalls, 1);

      // Panggilan 2 -> dilayani dari cache (0 request tambahan!)
      final second = await repo.fetchLiveScenes360('dest-harau-01', client: mockClient);
      expect(second.fromBackend, isTrue);
      expect(second.scenes, hasLength(1));
      expect(networkCalls, 1);

      // Panggilan 3 dengan forceRefresh=true -> menarik ulang dari server
      final third = await repo.fetchLiveScenes360(
        'dest-harau-01',
        forceRefresh: true,
        client: mockClient,
      );
      expect(third.fromBackend, isTrue);
      expect(networkCalls, 2);
    });
  });
}
