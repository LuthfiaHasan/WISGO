import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/photo_upload_helper.dart';

/// Batas maksimal seragam ukuran binary bukti foto ulasan (5 MB — seragam WISGO)
const int kMaxReviewPhotoBytes = kMaxPhotoUploadBytes;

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

/// Cache LRU kecil agar data URI base64 tidak di-decode ulang setiap rebuild UI.
final Map<String, Uint8List> _decodedReviewPhotoCache = <String, Uint8List>{};
const int _kMaxDecodedReviewPhotoCacheEntries = 30;

/// Mendekode data URI gambar (JPEG/PNG/WebP) secara aman; mengembalikan null bila tidak valid/korup
Uint8List? decodeReviewPhotoDataUri(String? raw) {
  if (!isReviewPhotoDataUri(raw)) return null;
  final trimmed = raw!.trim();
  final cached = _decodedReviewPhotoCache[trimmed];
  if (cached != null) return cached;
  final commaIndex = trimmed.indexOf(',');
  if (commaIndex < 0 || commaIndex + 1 >= trimmed.length) return null;
  try {
    final bytes = base64Decode(trimmed.substring(commaIndex + 1).trim());
    if (bytes.isEmpty) return null;
    if (_decodedReviewPhotoCache.length >= _kMaxDecodedReviewPhotoCacheEntries) {
      _decodedReviewPhotoCache.remove(_decodedReviewPhotoCache.keys.first);
    }
    _decodedReviewPhotoCache[trimmed] = bytes;
    return bytes;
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
  final AlignmentGeometry alignment;
  final FilterQuality filterQuality;
  final WidgetBuilder? errorBuilder;
  final ImageLoadingBuilder? loadingBuilder;

  const ReviewPhotoImage({
    super.key,
    required this.photoUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.filterQuality = FilterQuality.medium,
    this.errorBuilder,
    this.loadingBuilder,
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

  Widget _resolveFallback(BuildContext context) {
    return errorBuilder?.call(context) ?? _buildFallback();
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = photoUrl.trim();
    if (trimmed.isEmpty) {
      return _resolveFallback(context);
    }

    if (trimmed.toLowerCase().startsWith('data:')) {
      final bytes = decodeReviewPhotoDataUri(trimmed);
      if (bytes == null) {
        return _resolveFallback(context);
      }
      return Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        filterQuality: filterQuality,
        errorBuilder: (_, __, ___) => _resolveFallback(context),
      );
    }

    return Image.network(
      ApiConfig.resolveMediaUrl(trimmed),
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      filterQuality: filterQuality,
      loadingBuilder: loadingBuilder,
      errorBuilder: (_, __, ___) => _resolveFallback(context),
    );
  }
}
