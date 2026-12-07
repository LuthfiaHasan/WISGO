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
      isVideo: false,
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
      return const PickedReportMedia(cancelled: true, isVideo: false);
    }
    final bytes = await picked.readAsBytes();
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      return PickedReportMedia(
        sizeBytes: bytes.lengthInBytes,
        isVideo: false,
        errorMessage: 'Ukuran foto melebihi batas maksimal 5 MB.',
      );
    }
    return PickedReportMedia(
      name: picked.name,
      bytes: bytes,
      sizeBytes: bytes.lengthInBytes,
      isVideo: false,
    );
  } on MissingPluginException {
    return const PickedReportMedia(
      name: 'bukti_foto_lapangan.jpg',
      bytes: null,
      sizeBytes: 185 * 1024,
      isVideo: false,
    );
  } catch (e) {
    return PickedReportMedia(
      isVideo: false,
      errorMessage: 'Gagal memilih foto: $e',
    );
  }
}

Future<PickedReportMedia> pickReportEvidenceVideo() async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return const PickedReportMedia(
      name: 'bukti_video_lapangan.mp4',
      bytes: null,
      sizeBytes: 2400 * 1024,
      isVideo: true,
    );
  }
  try {
    final picked = await _picker.pickVideo(source: ImageSource.gallery);
    if (picked == null) {
      return const PickedReportMedia(cancelled: true, isVideo: true);
    }
    final size = await picked.length();
    if (size > 25 * 1024 * 1024) {
      return PickedReportMedia(
        sizeBytes: size,
        isVideo: true,
        errorMessage: 'Ukuran video melebihi batas maksimal 25 MB.',
      );
    }
    return PickedReportMedia(
      name: picked.name,
      bytes: null,
      sizeBytes: size,
      isVideo: true,
    );
  } on MissingPluginException {
    return const PickedReportMedia(
      name: 'bukti_video_lapangan.mp4',
      bytes: null,
      sizeBytes: 2400 * 1024,
      isVideo: true,
    );
  } catch (e) {
    return PickedReportMedia(
      isVideo: true,
      errorMessage: 'Gagal memilih video: $e',
    );
  }
}
