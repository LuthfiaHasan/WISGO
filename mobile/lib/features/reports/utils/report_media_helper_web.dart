import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'report_media_helper.dart';

const int _kMaxPhotoBytes = 5 * 1024 * 1024; // 5 MB

Future<PickedReportMedia> pickReportEvidencePhoto() {
  final completer = Completer<PickedReportMedia>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/jpeg,image/jpg,image/png,image/webp,image/*';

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
    final lowerName = fileName.toLowerCase();
    final isValidMime = file.type.startsWith('image/');
    final isValidExt = lowerName.endsWith('.jpg') ||
        lowerName.endsWith('.jpeg') ||
        lowerName.endsWith('.png') ||
        lowerName.endsWith('.webp') ||
        lowerName.endsWith('.heic');

    if (!isValidMime && !isValidExt) {
      if (!completer.isCompleted) {
        completer.complete(
          const PickedReportMedia(
            errorMessage:
                'Format file harus berupa foto (JPG, JPEG, PNG, WebP, dll).',
          ),
        );
      }
      return;
    }

    final sizeBytes = file.size;
    if (sizeBytes > _kMaxPhotoBytes) {
      if (!completer.isCompleted) {
        completer.complete(
          PickedReportMedia(
            sizeBytes: sizeBytes,
            errorMessage: 'Ukuran foto melebihi batas maksimal 5 MB.',
          ),
        );
      }
      return;
    }

    final reader = web.FileReader();
    reader.onLoadEnd.listen((_) {
      Uint8List? bytes;
      final result = reader.result;
      if (result != null) {
        try {
          bytes = (result as JSArrayBuffer).toDart.asUint8List();
        } catch (_) {
          bytes = null;
        }
      }
      if (!completer.isCompleted) {
        completer.complete(
          PickedReportMedia(
            name: fileName,
            bytes: bytes,
            sizeBytes: sizeBytes,
          ),
        );
      }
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
