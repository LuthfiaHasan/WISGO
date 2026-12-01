import 'dart:typed_data';

import 'report_media_helper_stub.dart'
    if (dart.library.js_interop) 'report_media_helper_web.dart' as impl;

class PickedReportMedia {
  final String? name;
  final Uint8List? bytes;
  final int sizeBytes;
  final bool isVideo;
  final String? errorMessage;
  final bool cancelled;

  const PickedReportMedia({
    this.name,
    this.bytes,
    this.sizeBytes = 0,
    this.isVideo = false,
    this.errorMessage,
    this.cancelled = false,
  });

  bool get isValid => errorMessage == null && !cancelled && name != null;

  String get formattedSize {
    if (sizeBytes >= 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(sizeBytes / 1024).ceil()} KB';
  }
}

/// Memilih bukti foto kondisi lapangan (maksimal 5 MB).
Future<PickedReportMedia> pickReportEvidencePhoto() {
  return impl.pickReportEvidencePhoto();
}

/// Memilih bukti video kondisi lapangan (maksimal 25 MB).
Future<PickedReportMedia> pickReportEvidenceVideo() {
  return impl.pickReportEvidenceVideo();
}
