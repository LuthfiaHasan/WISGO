import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../../../core/utils/photo_upload_helper.dart';
import 'organizer_media_helper.dart';

Future<PickedPhotoResult> pickOrganizerPhotoMax250Kb({
  String defaultFileName = 'foto_ktp.jpg',
}) {
  final completer = Completer<PickedPhotoResult>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/jpeg,image/jpg,image/png,image/webp';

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

    final fileName = file.name.trim().isNotEmpty ? file.name.trim() : defaultFileName;
    final sizeBytes = file.size;
    if (sizeBytes > kMaxRawDecodeGuardBytes) {
      if (!completer.isCompleted) {
        completer.complete(
          PickedPhotoResult(
            sizeBytes: sizeBytes,
            errorMessage: buildPhotoTooLargeMessage(sizeBytes),
          ),
        );
      }
      return;
    }

    final reader = web.FileReader();
    reader.onload = (web.Event _) {
      final result = reader.result;
      Uint8List? rawBytes;
      if (result != null) {
        try {
          rawBytes = (result as JSArrayBuffer).toDart.asUint8List();
        } catch (_) {
          rawBytes = null;
        }
      }
      if (rawBytes == null || rawBytes.isEmpty) {
        if (!completer.isCompleted) {
          completer.complete(
            const PickedPhotoResult(
              errorMessage: 'File foto kosong atau gagal dibaca.',
            ),
          );
        }
        return;
      }
      preparePhotoForUpload(
        rawBytes,
        maxBytes: kMaxPhotoUploadBytes,
        maxEdgePx: kKycPhotoMaxEdgePx,
      ).then((prepared) {
        if (completer.isCompleted) return;
        if (!prepared.isSuccess) {
          completer.complete(
            PickedPhotoResult(
              sizeBytes: rawBytes!.lengthInBytes,
              errorMessage:
                  prepared.errorMessage ?? kUnsupportedPhotoFormatMessage,
            ),
          );
          return;
        }
        final cleanBytes = prepared.bytes!;
        completer.complete(
          PickedPhotoResult(
            name: fileName,
            bytes: cleanBytes,
            sizeBytes: cleanBytes.lengthInBytes,
          ),
        );
      });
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
