import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'report_media_helper.dart';

const int _kMaxPhotoBytes = 5 * 1024 * 1024; // 5 MB
const int _kMaxVideoBytes = 25 * 1024 * 1024; // 25 MB

Future<PickedReportMedia> pickReportEvidencePhoto() {
  return _pickWebMedia(
    accept: 'image/jpeg,image/jpg,image/png,image/webp,image/*',
    isVideo: false,
    maxBytes: _kMaxPhotoBytes,
    maxLabel: '5 MB',
    readBytes: true,
  );
}

Future<PickedReportMedia> pickReportEvidenceVideo() {
  return _pickWebMedia(
    accept: 'video/mp4,video/quicktime,video/webm,video/x-matroska,video/*',
    isVideo: true,
    maxBytes: _kMaxVideoBytes,
    maxLabel: '25 MB',
    readBytes: false,
  );
}

Future<PickedReportMedia> _pickWebMedia({
  required String accept,
  required bool isVideo,
  required int maxBytes,
  required String maxLabel,
  required bool readBytes,
}) {
  final completer = Completer<PickedReportMedia>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = accept;

  input.onchange = (web.Event _) {
    final files = input.files;
    if (files == null || files.length == 0) {
      if (!completer.isCompleted) {
        completer.complete(PickedReportMedia(cancelled: true, isVideo: isVideo));
      }
      return;
    }

    final file = files.item(0);
    if (file == null) {
      if (!completer.isCompleted) {
        completer.complete(PickedReportMedia(cancelled: true, isVideo: isVideo));
      }
      return;
    }

    final fileName = file.name;
    final lowerName = fileName.toLowerCase();
    final isValidMime = isVideo
        ? file.type.startsWith('video/')
        : file.type.startsWith('image/');
    final isValidExt = isVideo
        ? (lowerName.endsWith('.mp4') ||
            lowerName.endsWith('.mov') ||
            lowerName.endsWith('.webm') ||
            lowerName.endsWith('.mkv') ||
            lowerName.endsWith('.avi') ||
            lowerName.endsWith('.3gp'))
        : (lowerName.endsWith('.jpg') ||
            lowerName.endsWith('.jpeg') ||
            lowerName.endsWith('.png') ||
            lowerName.endsWith('.webp') ||
            lowerName.endsWith('.heic'));

    if (!isValidMime && !isValidExt) {
      if (!completer.isCompleted) {
        completer.complete(
          PickedReportMedia(
            isVideo: isVideo,
            errorMessage: isVideo
                ? 'Format file harus berupa video (MP4, MOV, WebM, dll).'
                : 'Format file harus berupa foto (JPG, JPEG, PNG, WebP, dll).',
          ),
        );
      }
      return;
    }

    final sizeBytes = file.size;
    if (sizeBytes > maxBytes) {
      if (!completer.isCompleted) {
        completer.complete(
          PickedReportMedia(
            sizeBytes: sizeBytes,
            isVideo: isVideo,
            errorMessage:
                'Ukuran ${isVideo ? 'video' : 'foto'} melebihi batas maksimal $maxLabel.',
          ),
        );
      }
      return;
    }

    if (!readBytes) {
      if (!completer.isCompleted) {
        completer.complete(
          PickedReportMedia(
            name: fileName,
            sizeBytes: sizeBytes,
            isVideo: true,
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
          PickedReportMedia(
            name: fileName,
            bytes: bytes,
            sizeBytes: sizeBytes,
            isVideo: isVideo,
          ),
        );
      }
    }.toJS;
    reader.onerror = (web.Event _) {
      if (!completer.isCompleted) {
        completer.complete(
          PickedReportMedia(
            isVideo: isVideo,
            errorMessage: 'Gagal membaca file. Silakan pilih ulang.',
          ),
        );
      }
    }.toJS;
    reader.readAsArrayBuffer(file);
  }.toJS;

  input.oncancel = (web.Event _) {
    if (!completer.isCompleted) {
      completer.complete(PickedReportMedia(cancelled: true, isVideo: isVideo));
    }
  }.toJS;

  input.click();
  return completer.future;
}
