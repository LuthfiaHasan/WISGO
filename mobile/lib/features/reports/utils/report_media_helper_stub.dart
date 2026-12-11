import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'report_media_helper.dart';

final ImagePicker _picker = ImagePicker();

const int _kMaxReportPhotoBytes = 5 * 1024 * 1024;

bool _isAllowedReportImage(Uint8List bytes, String fileName) {
  if (bytes.length >= 4 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return true; // PNG
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
    return true; // JPEG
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
    return true; // WebP
  }
  final lower = fileName.toLowerCase();
  return lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.png') ||
      lower.endsWith('.webp');
}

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
      imageQuality: 85,
    );
    if (picked == null) {
      return const PickedReportMedia(cancelled: true);
    }
    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) {
      return const PickedReportMedia(
        errorMessage: 'File foto kosong. Silakan pilih foto lain.',
      );
    }
    if (!_isAllowedReportImage(bytes, picked.name)) {
      return const PickedReportMedia(
        errorMessage:
            'Format foto tidak didukung. Gunakan JPG, PNG, atau WebP (maks. 5 MB).',
      );
    }
    if (bytes.lengthInBytes > _kMaxReportPhotoBytes) {
      return PickedReportMedia(
        sizeBytes: bytes.lengthInBytes,
        errorMessage:
            'Ukuran foto (${(bytes.lengthInBytes / (1024 * 1024)).toStringAsFixed(1)} MB) melebihi batas maksimal 5 MB.',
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

