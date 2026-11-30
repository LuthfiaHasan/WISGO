import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Membagikan poster lokasi wisata sebagai file gambar PNG nyata (tanpa link)
/// ke WhatsApp, Instagram Story, Telegram, atau aplikasi lain di Android/iOS/Desktop.
Future<String> shareDestinationPosterPng({
  required Uint8List pngBytes,
  required String fileName,
  required String caption,
}) async {
  final tempDir = await getTemporaryDirectory();
  final safeName = fileName.endsWith('.png') ? fileName : '$fileName.png';
  final file = File('${tempDir.path}/$safeName');
  await file.writeAsBytes(pngBytes, flush: true);

  await Share.shareXFiles(
    [XFile(file.path, mimeType: 'image/png', name: safeName)],
    text: caption,
    subject: 'Rekomendasi Wisata WISGO',
  );
  return 'Poster foto berhasil disiapkan untuk dibagikan!';
}

/// Menyimpan poster lokasi wisata sebagai file PNG di penyimpanan lokal perangkat.
Future<String> saveDestinationPosterPng({
  required Uint8List pngBytes,
  required String fileName,
}) async {
  final dir = await getApplicationDocumentsDirectory();
  final safeName = fileName.endsWith('.png') ? fileName : '$fileName.png';
  final file = File('${dir.path}/$safeName');
  await file.writeAsBytes(pngBytes, flush: true);
  return 'Poster foto tersimpan: $safeName';
}
