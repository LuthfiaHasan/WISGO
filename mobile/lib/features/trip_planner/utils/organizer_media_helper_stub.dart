import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/utils/photo_upload_helper.dart';
import 'organizer_media_helper.dart';

Future<PickedPhotoResult> pickOrganizerPhotoMax250Kb({
  String defaultFileName = 'foto_ktp.jpg',
}) async {
  try {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: kKycPhotoMaxEdgePx.toDouble(),
      maxHeight: kKycPhotoMaxEdgePx.toDouble(),
      imageQuality: kDefaultPhotoQuality,
    );
    if (picked == null) {
      return const PickedPhotoResult(cancelled: true);
    }

    final rawBytes = await picked.readAsBytes();
    final prepared = await preparePhotoForUpload(
      rawBytes,
      maxBytes: kMaxPhotoUploadBytes,
      maxEdgePx: kKycPhotoMaxEdgePx,
    );
    if (!prepared.isSuccess) {
      return PickedPhotoResult(
        sizeBytes: rawBytes.lengthInBytes,
        errorMessage: prepared.errorMessage ?? kUnsupportedPhotoFormatMessage,
      );
    }

    final fileName =
        picked.name.trim().isNotEmpty ? picked.name.trim() : defaultFileName;
    final cleanBytes = prepared.bytes!;

    return PickedPhotoResult(
      name: fileName,
      bytes: cleanBytes,
      sizeBytes: cleanBytes.lengthInBytes,
    );
  } on MissingPluginException {
    return const PickedPhotoResult(
      errorMessage: 'Pemilih foto tidak tersedia di perangkat ini.',
    );
  } on PlatformException catch (e) {
    return PickedPhotoResult(
      errorMessage: e.message?.trim().isNotEmpty == true
          ? e.message!.trim()
          : 'Gagal membuka galeri foto perangkat.',
    );
  } catch (_) {
    return const PickedPhotoResult(
      errorMessage: 'Gagal memilih foto dari perangkat. Silakan coba lagi.',
    );
  }
}

Future<bool> downloadStoryPngFile({
  required Uint8List pngBytes,
  required String fileName,
}) async {
  return pngBytes.isNotEmpty;
}
