import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'organizer_media_helper.dart';

const int _kMaxPhotoBytes = 250 * 1024; // 250 KB

Future<PickedPhotoResult> pickOrganizerPhotoMax250Kb({
  String defaultFileName = 'foto_ktp.jpg',
}) {
  final completer = Completer<PickedPhotoResult>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/jpeg,image/jpg,image/png,image/webp,image/*';

  input.onchange = (web.Event _) {
    final files = input.files;
    if (files == null || files.length == 0) {
      if (!completer.isCompleted) {
        completer.complete(const PickedPhotoResult(cancelled: true));
      }
      return;
    }

    final file = files.item(0);
    if (file == null) {
      if (!completer.isCompleted) {
        completer.complete(const PickedPhotoResult(cancelled: true));
      }
      return;
    }

    final fileName = file.name;
    final lowerName = fileName.toLowerCase();
    final isImageMime = file.type.startsWith('image/');
    final isImageExt = lowerName.endsWith('.jpg') ||
        lowerName.endsWith('.jpeg') ||
        lowerName.endsWith('.png') ||
        lowerName.endsWith('.webp') ||
        lowerName.endsWith('.gif') ||
        lowerName.endsWith('.bmp') ||
        lowerName.endsWith('.heic');

    if (!isImageMime && !isImageExt) {
      if (!completer.isCompleted) {
        completer.complete(
          const PickedPhotoResult(
            errorMessage: 'Format file harus berupa foto JPG, JPEG, PNG, atau format gambar lainnya.',
          ),
        );
      }
      return;
    }

    final sizeBytes = file.size;
    if (sizeBytes > _kMaxPhotoBytes) {
      final kb = (sizeBytes / 1024).ceil();
      if (!completer.isCompleted) {
        completer.complete(
          PickedPhotoResult(
            sizeBytes: sizeBytes,
            errorMessage: 'Ukuran foto $kb KB melebihi batas maksimal 250 KB.',
          ),
        );
      }
      return;
    }

    final reader = web.FileReader();
    reader.onload = (web.Event _) {
      final result = reader.result;
      Uint8List? bytes;
      if (result != null) {
        try {
          bytes = (result as JSArrayBuffer).toDart.asUint8List();
        } catch (_) {
          bytes = null;
        }
      }
      if (!completer.isCompleted) {
        completer.complete(
          PickedPhotoResult(
            name: fileName,
            bytes: bytes,
            sizeBytes: sizeBytes,
          ),
        );
      }
    }.toJS;
    reader.onerror = (web.Event _) {
      if (!completer.isCompleted) {
        completer.complete(
          const PickedPhotoResult(
            errorMessage: 'Gagal membaca file foto. Coba pilih ulang.',
          ),
        );
      }
    }.toJS;
    reader.readAsArrayBuffer(file);
  }.toJS;

  input.oncancel = (web.Event _) {
    if (!completer.isCompleted) {
      completer.complete(const PickedPhotoResult(cancelled: true));
    }
  }.toJS;

  input.click();
  return completer.future;
}

Future<bool> downloadStoryPngFile({
  required Uint8List pngBytes,
  required String fileName,
}) async {
  try {
    final jsBytes = pngBytes.toJS;
    final parts = <JSAny>[jsBytes].toJS;
    final blob = web.Blob(parts, web.BlobPropertyBag(type: 'image/png'));
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = fileName;
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
    return true;
  } catch (_) {
    return false;
  }
}
