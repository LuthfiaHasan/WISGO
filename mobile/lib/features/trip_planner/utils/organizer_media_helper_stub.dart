import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'organizer_media_helper.dart';

const int _kMaxPhotoBytes = 250 * 1024; // 250 KB

bool _hasValidImageMagicBytes(Uint8List bytes) {
  if (bytes.length < 4) return false;
  // JPEG: FF D8 FF
  if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true;
  // PNG: 89 50 4E 47
  if (bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return true;
  }
  // WEBP: RIFF....WEBP
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return true;
  }
  return false;
}

Future<PickedPhotoResult> pickOrganizerPhotoMax250Kb({
  String defaultFileName = 'foto_ktp.jpg',
}) async {
  try {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1080,
      maxHeight: 1080,
      imageQuality: 70,
    );
    if (picked == null) {
      return const PickedPhotoResult(cancelled: true);
    }

    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) {
      return const PickedPhotoResult(
        errorMessage: 'File foto kosong atau tidak dapat dibaca.',
      );
    }

    final fileName = picked.name.trim().isNotEmpty ? picked.name.trim() : defaultFileName;
    final lowerName = fileName.toLowerCase();
    final isImageExt = lowerName.endsWith('.jpg') ||
        lowerName.endsWith('.jpeg') ||
        lowerName.endsWith('.png') ||
        lowerName.endsWith('.webp');

    if (!isImageExt && !_hasValidImageMagicBytes(bytes)) {
      return const PickedPhotoResult(
        errorMessage: 'Format file harus berupa foto JPG, JPEG, PNG, atau WEBP.',
      );
    }

    if (bytes.lengthInBytes > _kMaxPhotoBytes) {
      final kb = (bytes.lengthInBytes / 1024).ceil();
      return PickedPhotoResult(
        sizeBytes: bytes.lengthInBytes,
        errorMessage: 'Ukuran foto $kb KB melebihi batas maksimal 250 KB.',
      );
    }

    return PickedPhotoResult(
      name: fileName,
      bytes: bytes,
      sizeBytes: bytes.lengthInBytes,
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
