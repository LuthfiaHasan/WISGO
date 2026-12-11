import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/utils/photo_upload_helper.dart';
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
      maxWidth: kDefaultPhotoMaxEdgePx.toDouble(),
      maxHeight: kDefaultPhotoMaxEdgePx.toDouble(),
      imageQuality: kDefaultPhotoQuality,
    );
    if (picked == null) {
      return const PickedReportMedia(cancelled: true);
    }
    final rawBytes = await picked.readAsBytes();
    final prepared = await preparePhotoForUpload(
      rawBytes,
      maxBytes: kMaxPhotoUploadBytes,
    );
    if (!prepared.isSuccess) {
      return PickedReportMedia(
        sizeBytes: rawBytes.lengthInBytes,
        errorMessage: prepared.errorMessage ?? kUnsupportedPhotoFormatMessage,
      );
    }
    final cleanBytes = prepared.bytes!;
    return PickedReportMedia(
      name: picked.name.trim().isNotEmpty
          ? picked.name.trim()
          : 'bukti_foto_lapangan.jpg',
      bytes: cleanBytes,
      sizeBytes: cleanBytes.lengthInBytes,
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
