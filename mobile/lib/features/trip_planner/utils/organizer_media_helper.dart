import 'package:flutter/foundation.dart';

import 'organizer_media_helper_stub.dart'
    if (dart.library.js_interop) 'organizer_media_helper_web.dart' as impl;

/// Hook khusus pengujian widget agar tes dapat menyuntikkan hasil pemilihan foto nyata.
@visibleForTesting
Future<PickedPhotoResult> Function({String defaultFileName})?
    organizerPhotoPickerOverride;

class PickedPhotoResult {
  final String? name;
  final Uint8List? bytes;
  final int sizeBytes;
  final String? errorMessage;
  final bool cancelled;

  const PickedPhotoResult({
    this.name,
    this.bytes,
    this.sizeBytes = 0,
    this.errorMessage,
    this.cancelled = false,
  });

  bool get isValid => errorMessage == null && !cancelled && name != null;

  String get formattedSizeKb => '${(sizeBytes / 1024).ceil()} KB';
}

/// Membuka pemilih file gambar (jpg, jpeg, png, webp, dll) dengan batas maksimal 250 KB.
Future<PickedPhotoResult> pickOrganizerPhotoMax250Kb({
  String defaultFileName = 'foto_ktp.jpg',
}) {
  final override = organizerPhotoPickerOverride;
  if (override != null) {
    return override(defaultFileName: defaultFileName);
  }
  return impl.pickOrganizerPhotoMax250Kb(defaultFileName: defaultFileName);
}

/// Mengunduh bytes PNG sebagai file gambar (.png) untuk dibagikan ke WhatsApp / IG Story.
Future<bool> downloadStoryPngFile({
  required Uint8List pngBytes,
  required String fileName,
}) {
  return impl.downloadStoryPngFile(pngBytes: pngBytes, fileName: fileName);
}
