import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

/// Decode Base64 image data URI (`data:image/<mime>;base64,<payload>`) dengan aman.
Uint8List? decodeArrivalPhotoDataUri(String raw) {
  final trimmed = raw.trim();
  if (!trimmed.startsWith('data:image/')) return null;
  final commaIndex = trimmed.indexOf(',');
  if (commaIndex == -1 || commaIndex + 1 >= trimmed.length) return null;
  try {
    final bytes = base64Decode(trimmed.substring(commaIndex + 1));
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

/// Widget bersama untuk menampilkan foto bukti kedatangan Host baik dari bytes,
/// Base64 Data URI (`data:image/...`), URL HTTP/HTTPS, atau fallback label file.
class ArrivalPhotoPreview extends StatelessWidget {
  final String photoUrl;
  final Uint8List? bytes;
  final double height;
  final BorderRadius borderRadius;

  const ArrivalPhotoPreview({
    super.key,
    required this.photoUrl,
    this.bytes,
    this.height = 128,
    this.borderRadius = const BorderRadius.all(Radius.circular(10)),
  });

  @override
  Widget build(BuildContext context) {
    final raw = photoUrl.trim();
    final memoryBytes = bytes ?? decodeArrivalPhotoDataUri(raw);

    Widget buildFallback(String label) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.cream,
          borderRadius: borderRadius,
          border: Border.all(color: AppColors.warmBorder),
        ),
        child: Row(
          children: [
            const Icon(Icons.photo_library_outlined, size: 16, color: AppColors.forest),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget stretchBox(Widget child) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [child],
      );
    }

    if (memoryBytes != null && memoryBytes.isNotEmpty) {
      return stretchBox(
        SizedBox(
          height: height,
          child: ClipRRect(
            borderRadius: borderRadius,
            child: Image.memory(
              memoryBytes,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => buildFallback('Foto bukti terlampir dari perangkat'),
            ),
          ),
        ),
      );
    }

    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return stretchBox(
        SizedBox(
          height: height,
          child: ClipRRect(
            borderRadius: borderRadius,
            child: Image.network(
              raw,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => buildFallback(raw),
            ),
          ),
        ),
      );
    }

    if (raw.isEmpty) {
      return const SizedBox.shrink();
    }

    return stretchBox(
      buildFallback(
        raw.startsWith('data:image/') ? 'Foto bukti kedatangan terlampir' : raw,
      ),
    );
  }
}
