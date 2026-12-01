import 'dart:typed_data';
import 'organizer_media_helper.dart';

Future<PickedPhotoResult> pickOrganizerPhotoMax250Kb({
  String defaultFileName = 'foto_ktp.jpg',
}) async {
  return PickedPhotoResult(
    name: defaultFileName,
    bytes: null,
    sizeBytes: 148 * 1024,
  );
}

Future<bool> downloadStoryPngFile({
  required Uint8List pngBytes,
  required String fileName,
}) async {
  return pngBytes.isNotEmpty;
}
