import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:rancakin_mobile/core/security/secure_photo_picker.dart';

import 'report_media_helper.dart';

Future<PickedReportMedia> pickReportEvidencePhoto() async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return const PickedReportMedia(
      name: 'bukti_foto_lapangan.jpg',
      bytes: null,
      sizeBytes: 185 * 1024,
    );
  }

  final picked = await SecurePhotoPicker.pickPhoto(
    source: ImageSource.gallery,
    maxWidth: kStandardPhotoMaxDimension,
    maxHeight: kStandardPhotoMaxDimension,
    imageQuality: kHighQualityPhotoCompression,
    maxBytes: kMaxUploadPhotoBytes,
    fallbackFileName: 'bukti_foto_lapangan.jpg',
  );

  if (picked.cancelled) {
    return const PickedReportMedia(cancelled: true);
  }
  if (!picked.isSuccess) {
    return PickedReportMedia(
      sizeBytes: picked.sizeBytes,
      errorMessage:
          picked.errorMessage ?? 'Gagal memilih foto dari perangkat. Coba lagi.',
    );
  }
  return PickedReportMedia(
    name: picked.fileName,
    bytes: picked.bytes,
    sizeBytes: picked.sizeBytes,
  );
}
