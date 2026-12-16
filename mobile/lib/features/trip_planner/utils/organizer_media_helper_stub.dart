import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:rancakin_mobile/core/security/secure_photo_picker.dart';
import 'organizer_media_helper.dart';

/// Memilih foto KTP / Lisensi Penyelenggara Open Trip dengan batas maksimal 5 MB,
/// validasi ketat Magic Bytes (JPG/PNG/WebP), dan kompresi tajam (kualitas 88, tidak burik).
/// Nama fungsi tetap dipertahankan untuk kompatibilitas pemanggil yang ada.
Future<PickedPhotoResult> pickOrganizerPhotoMax250Kb({
  String defaultFileName = 'foto_ktp.jpg',
}) async {
  final picked = await SecurePhotoPicker.pickPhoto(
    source: ImageSource.gallery,
    maxWidth: kStandardPhotoMaxDimension,
    maxHeight: kStandardPhotoMaxDimension,
    imageQuality: kHighQualityPhotoCompression,
    maxBytes: kMaxUploadPhotoBytes,
    fallbackFileName: defaultFileName,
  );

  if (picked.cancelled) {
    return const PickedPhotoResult(cancelled: true);
  }
  if (!picked.isSuccess) {
    return PickedPhotoResult(
      sizeBytes: picked.sizeBytes,
      errorMessage:
          picked.errorMessage ?? 'Gagal memilih foto dari perangkat. Silakan coba lagi.',
    );
  }

  return PickedPhotoResult(
    name: picked.fileName,
    bytes: picked.bytes,
    sizeBytes: picked.sizeBytes,
  );
}

Future<bool> downloadStoryPngFile({
  required Uint8List pngBytes,
  required String fileName,
}) async {
  return pngBytes.isNotEmpty;
}
