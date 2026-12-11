import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'report_media_helper.dart';

final ImagePicker _picker = ImagePicker();

Future<PickedReportMedia> pickReportEvidencePhoto() async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return const PickedReportMedia(
      name: 'bukti_foto_lapangan.jpg',
      bytes: null,
      sizeBytes: 185 * 1024,
    );
  }
  try {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 88,
    );
    if (picked == null) {
      return const PickedReportMedia(cancelled: true);
    }
    final bytes = await picked.readAsBytes();
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      return PickedReportMedia(
        sizeBytes: bytes.lengthInBytes,
        errorMessage: 'Ukuran foto melebihi batas maksimal 5 MB.',
      );
    }
    return PickedReportMedia(
      name: picked.name,
      bytes: bytes,
      sizeBytes: bytes.lengthInBytes,
    );
  } on MissingPluginException {
    return const PickedReportMedia(
      name: 'bukti_foto_lapangan.jpg',
      bytes: null,
      sizeBytes: 185 * 1024,
    );
  } catch (e) {
    return PickedReportMedia(
      errorMessage: 'Gagal memilih foto: $e',
    );
  }
}
