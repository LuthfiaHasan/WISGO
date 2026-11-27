import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

/// Batas maksimal ukuran binary bukti foto ulasan (2 MB)
const int kMaxReviewPhotoBytes = 2 * 1024 * 1024;

const List<String> _kAllowedReviewPhotoDataPrefixes = [
  'data:image/jpeg;base64,',
  'data:image/png;base64,',
  'data:image/webp;base64,',
];

/// Mengembalikan true bila string adalah data URI gambar yang diizinkan (JPEG/PNG/WebP)
bool isReviewPhotoDataUri(String? raw) {
  if (raw == null) return false;
  final lower = raw.trim().toLowerCase();
  for (final prefix in _kAllowedReviewPhotoDataPrefixes) {
    if (lower.startsWith(prefix)) return true;
  }
  return false;
}

/// Mendekode data URI gambar (JPEG/PNG/WebP) secara aman; mengembalikan null bila tidak valid/korup
Uint8List? decodeReviewPhotoDataUri(String? raw) {
  if (!isReviewPhotoDataUri(raw)) return null;
  final trimmed = raw!.trim();
  final commaIndex = trimmed.indexOf(',');
  if (commaIndex < 0 || commaIndex + 1 >= trimmed.length) return null;
  try {
    final bytes = base64Decode(trimmed.substring(commaIndex + 1).trim());
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

/// Widget gambar bukti foto ulasan yang mendukung data URI base64 (Image.memory) dan URL jaringan (Image.network)
class ReviewPhotoImage extends StatelessWidget {
  final String photoUrl;
  final double? width;
  final double? height;
  final BoxFit fit;

  const ReviewPhotoImage({
    super.key,
    required this.photoUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  Widget _buildFallback() {
    return Container(
      width: width ?? double.infinity,
      height: height ?? 100,
      color: AppColors.creamSubtle,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_not_supported_rounded,
        color: AppColors.muted,
        size: 28,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = photoUrl.trim();
    if (trimmed.isEmpty) {
      return _buildFallback();
    }

    if (trimmed.toLowerCase().startsWith('data:')) {
      final bytes = decodeReviewPhotoDataUri(trimmed);
      if (bytes == null) {
        return _buildFallback();
      }
      return Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildFallback(),
      );
    }

    return Image.network(
      trimmed,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => _buildFallback(),
    );
  }
}
