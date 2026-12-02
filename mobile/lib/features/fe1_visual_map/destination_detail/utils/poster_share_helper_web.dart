import 'dart:js_interop';
import 'dart:typed_data';
import 'package:share_plus/share_plus.dart';
import 'package:web/web.dart' as web;

/// Membagikan poster lokasi wisata sebagai gambar PNG nyata di Web.
/// Jika browser tidak mendukung Web Share API untuk file (desktop Chrome),
/// otomatis mengunduh file gambar PNG agar pengguna bisa langsung kirim fotonya.
Future<String> shareDestinationPosterPng({
  required Uint8List pngBytes,
  required String fileName,
  required String caption,
}) async {
  final safeName = fileName.endsWith('.png') ? fileName : '$fileName.png';
  try {
    final xFile = XFile.fromData(
      pngBytes,
      mimeType: 'image/png',
      name: safeName,
    );
    await Share.shareXFiles(
      [xFile],
      text: caption,
      subject: 'Rekomendasi Wisata WISGO',
    );
    return 'Poster foto berhasil dibagikan!';
  } catch (_) {
    _triggerBrowserPngDownload(pngBytes, safeName);
    return 'Poster foto PNG diunduh — siap kirim ke WhatsApp / IG Story!';
  }
}

/// Mengunduh poster lokasi wisata langsung sebagai file PNG di browser.
Future<String> saveDestinationPosterPng({
  required Uint8List pngBytes,
  required String fileName,
}) async {
  final safeName = fileName.endsWith('.png') ? fileName : '$fileName.png';
  _triggerBrowserPngDownload(pngBytes, safeName);
  return 'Poster foto PNG berhasil diunduh ($safeName)';
}

void _triggerBrowserPngDownload(Uint8List bytes, String fileName) {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'image/png'),
  );
  final objectUrl = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = objectUrl
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(objectUrl);
}
