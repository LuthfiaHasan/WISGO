import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;

/// Batas ukuran seragam upload foto reguler WISGO (5 MB) — selaras dengan Backend Go.
const int kMaxPhotoUploadBytes = 5 * 1024 * 1024;

/// Batas ukuran upload foto panorama 360° equirectangular (15 MB) — selaras dengan Backend Go.
const int kMaxPanorama360UploadBytes = 15 * 1024 * 1024;

/// Batas mentah aman sebelum decode di memori klien (25 MB) untuk mencegah OOM.
const int kMaxRawDecodeGuardBytes = 25 * 1024 * 1024;

/// Dimensi maksimal sisi terpanjang untuk foto reguler (Full HD tajam di Retina/Desktop).
const int kDefaultPhotoMaxEdgePx = 1920;

/// Dimensi maksimal sisi terpanjang untuk dokumen KYC (KTP / Lisensi Guide).
const int kKycPhotoMaxEdgePx = 1600;

/// Kualitas JPEG standar (86 — detail tajam, ukuran file hemat 60-80%).
const int kDefaultPhotoQuality = 86;

/// Pesan error seragam saat format foto tidak valid.
const String kUnsupportedPhotoFormatMessage =
    'Format foto tidak didukung. Gunakan file JPG, PNG, atau WEBP.';

/// Hasil validasi & kompresi foto sisi klien sebelum diunggah ke backend.
class PreparedPhotoResult {
  final Uint8List? bytes;
  final String? mime;
  final String? errorMessage;
  final bool wasCompressed;

  const PreparedPhotoResult({
    this.bytes,
    this.mime,
    this.errorMessage,
    this.wasCompressed = false,
  });

  bool get isSuccess =>
      errorMessage == null && bytes != null && bytes!.isNotEmpty && mime != null;
}

/// Verifikasi format gambar yang diizinkan (JPG, PNG, WEBP) berdasarkan magic bytes asli.
/// Mengembalikan null bila file bukan gambar valid (mis. SVG, HTML, PDF, atau file korup).
String? detectSupportedImageMime(Uint8List bytes) {
  if (bytes.length >= 4 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}

/// Memformat pesan error batas ukuran foto yang jelas dan seragam (5 MB reguler / 15 MB 360°).
String buildPhotoTooLargeMessage(
  int actualBytes, {
  int maxBytes = kMaxPhotoUploadBytes,
  bool isPanorama360 = false,
}) {
  final actualMb = (actualBytes / (1024 * 1024)).toStringAsFixed(1);
  final maxMb = maxBytes ~/ (1024 * 1024);
  final label = isPanorama360 ? 'foto 360°' : 'foto';
  return 'Ukuran $label ($actualMb MB) melebihi batas maksimal $maxMb MB. Pilih file JPG, PNG, atau WEBP yang lebih kecil.';
}

class _CompressJob {
  final Uint8List bytes;
  final String mime;
  final int maxBytes;
  final int maxEdgePx;
  final int jpegQuality;

  const _CompressJob({
    required this.bytes,
    required this.mime,
    required this.maxBytes,
    required this.maxEdgePx,
    required this.jpegQuality,
  });
}

class _CompressOutput {
  final Uint8List bytes;
  final String mime;
  final bool compressed;

  const _CompressOutput({
    required this.bytes,
    required this.mime,
    required this.compressed,
  });
}

/// Isolate worker top-level (dipanggil via `compute`) untuk resize & kompresi JPEG/PNG
/// sehingga Windows Desktop & Web (yang mengabaikan `maxWidth`/`imageQuality` pada `image_picker`)
/// tetap mengompresi foto sebelum diunggah tanpa membekukan UI.
_CompressOutput _compressImageInIsolate(_CompressJob job) {
  final decoded = img.decodeImage(job.bytes);
  if (decoded == null) {
    return _CompressOutput(
      bytes: job.bytes,
      mime: job.mime,
      compressed: false,
    );
  }

  final needsResize =
      decoded.width > job.maxEdgePx || decoded.height > job.maxEdgePx;
  final needsShrink = job.bytes.lengthInBytes > job.maxBytes;

  if (!needsResize && !needsShrink) {
    return _CompressOutput(
      bytes: job.bytes,
      mime: job.mime,
      compressed: false,
    );
  }

  img.Image target = decoded;
  if (needsResize) {
    if (decoded.width >= decoded.height) {
      target = img.copyResize(
        decoded,
        width: job.maxEdgePx,
        interpolation: img.Interpolation.cubic,
      );
    } else {
      target = img.copyResize(
        decoded,
        height: job.maxEdgePx,
        interpolation: img.Interpolation.cubic,
      );
    }
  }

  // Pertahankan PNG bila gambar memiliki channel alpha transparan & hasilnya muat di batas ukuran.
  if (job.mime == 'image/png' && target.hasAlpha) {
    final pngBytes = Uint8List.fromList(img.encodePng(target, level: 6));
    if (pngBytes.lengthInBytes <= job.maxBytes &&
        (needsResize || pngBytes.lengthInBytes < job.bytes.lengthInBytes)) {
      return _CompressOutput(
        bytes: pngBytes,
        mime: 'image/png',
        compressed: true,
      );
    }
  }

  final jpgBytes =
      Uint8List.fromList(img.encodeJpg(target, quality: job.jpegQuality));
  if (needsResize || jpgBytes.lengthInBytes < job.bytes.lengthInBytes) {
    return _CompressOutput(
      bytes: jpgBytes,
      mime: 'image/jpeg',
      compressed: true,
    );
  }

  return _CompressOutput(
    bytes: job.bytes,
    mime: job.mime,
    compressed: false,
  );
}

/// Mendeteksi apakah kode berjalan di dalam Flutter widget test (FakeAsync)
/// agar kompresi tidak deadlock menunggu OS Isolate `compute()`, namun tetap
/// menjalankan kompresi penuh di background isolate pada aplikasi nyata.
bool _isRunningInWidgetTest() {
  try {
    return WidgetsBinding.instance.runtimeType.toString().contains('Test');
  } catch (_) {
    return false;
  }
}

/// Pipeline validasi + kompresi otomatis sisi klien untuk semua fitur upload foto WISGO.
///
/// - Foto reguler: batas 5 MB, resize otomatis `<= 1920px` JPEG Q86 (termasuk Windows/Web).
/// - Dokumen KYC: batas 5 MB, resize otomatis `<= 1600px` JPEG Q86.
/// - Panorama 360°: `skipClientCompression: true`, `maxBytes: kMaxPanorama360UploadBytes` (15 MB),
///   kompresi 4K equirectangular diserahkan ke backend agar kualitas 360° tetap optimal.
Future<PreparedPhotoResult> preparePhotoForUpload(
  Uint8List rawBytes, {
  int maxBytes = kMaxPhotoUploadBytes,
  int maxEdgePx = kDefaultPhotoMaxEdgePx,
  int jpegQuality = kDefaultPhotoQuality,
  bool skipClientCompression = false,
  bool isPanorama360 = false,
}) async {
  if (rawBytes.isEmpty) {
    return const PreparedPhotoResult(
      errorMessage: 'File foto kosong. Silakan pilih foto lain.',
    );
  }

  final detectedMime = detectSupportedImageMime(rawBytes);
  if (detectedMime == null) {
    return const PreparedPhotoResult(
      errorMessage: kUnsupportedPhotoFormatMessage,
    );
  }

  // Guard anti-OOM di klien sebelum decode gambar raksasa
  if (rawBytes.lengthInBytes > kMaxRawDecodeGuardBytes) {
    return PreparedPhotoResult(
      errorMessage: buildPhotoTooLargeMessage(
        rawBytes.lengthInBytes,
        maxBytes: maxBytes,
        isPanorama360: isPanorama360,
      ),
    );
  }

  Uint8List finalBytes = rawBytes;
  String finalMime = detectedMime;
  bool wasCompressed = false;

  if (!skipClientCompression &&
      (detectedMime == 'image/jpeg' || detectedMime == 'image/png')) {
    try {
      final job = _CompressJob(
        bytes: rawBytes,
        mime: detectedMime,
        maxBytes: maxBytes,
        maxEdgePx: maxEdgePx,
        jpegQuality: jpegQuality,
      );
      final out = _isRunningInWidgetTest()
          ? _compressImageInIsolate(job)
          : await compute(_compressImageInIsolate, job);
      finalBytes = out.bytes;
      finalMime = out.mime;
      wasCompressed = out.compressed;
    } catch (_) {
      // Jika decode gagal pada file korup/parsial, lanjut cek batas ukuran dengan bytes asli.
    }
  }

  if (finalBytes.lengthInBytes > maxBytes) {
    return PreparedPhotoResult(
      errorMessage: buildPhotoTooLargeMessage(
        finalBytes.lengthInBytes,
        maxBytes: maxBytes,
        isPanorama360: isPanorama360,
      ),
    );
  }

  return PreparedPhotoResult(
    bytes: finalBytes,
    mime: finalMime,
    wasCompressed: wasCompressed,
  );
}
