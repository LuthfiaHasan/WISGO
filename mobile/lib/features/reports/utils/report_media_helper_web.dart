import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../../../core/utils/photo_upload_helper.dart';
import 'report_media_helper.dart';

Future<PickedReportMedia> pickReportEvidencePhoto() {
  final completer = Completer<PickedReportMedia>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/jpeg,image/jpg,image/png,image/webp';

  input.onChange.listen((_) {
    final files = input.files;
    if (files == null || files.length == 0) {
      if (!completer.isCompleted) {
        completer.complete(const PickedReportMedia(cancelled: true));
      }
      return;
    }

    final file = files.item(0);
    if (file == null) {
      if (!completer.isCompleted) {
        completer.complete(const PickedReportMedia(cancelled: true));
      }
      return;
    }

    final fileName = file.name;
    final sizeBytes = file.size;
    if (sizeBytes > kMaxRawDecodeGuardBytes) {
      if (!completer.isCompleted) {
        completer.complete(
          PickedReportMedia(
            sizeBytes: sizeBytes,
            errorMessage: buildPhotoTooLargeMessage(sizeBytes),
          ),
        );
      }
      return;
    }

    final reader = web.FileReader();
    reader.onLoadEnd.listen((_) {
      Uint8List? rawBytes;
      final result = reader.result;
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
            const PickedReportMedia(
              errorMessage: 'File foto kosong atau gagal dibaca.',
            ),
          );
        }
        return;
      }
      preparePhotoForUpload(
        rawBytes,
        maxBytes: kMaxPhotoUploadBytes,
      ).then((prepared) {
        if (completer.isCompleted) return;
        if (!prepared.isSuccess) {
          completer.complete(
            PickedReportMedia(
              sizeBytes: rawBytes!.lengthInBytes,
              errorMessage:
                  prepared.errorMessage ?? kUnsupportedPhotoFormatMessage,
            ),
          );
          return;
        }
        final cleanBytes = prepared.bytes!;
        completer.complete(
          PickedReportMedia(
            name: fileName,
            bytes: cleanBytes,
            sizeBytes: cleanBytes.lengthInBytes,
          ),
        );
      });
    });
    reader.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.complete(
          PickedReportMedia(
            name: fileName,
            sizeBytes: sizeBytes,
          ),
        );
      }
    }).toJS;
    reader.readAsArrayBuffer(file);
  });

  input.click();
  return completer.future;
}
