import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'safe_logger.dart';

/// Batas maksimal seragam upload foto di seluruh aplikasi Mobile WISGO (5 MB).
const int kMaxUploadPhotoBytes = 5 * 1024 * 1024;

/// Pengaturan kompresi default: resolusi tajam (tidak burik) namun ringan di jaringan.
const double kStandardPhotoMaxDimension = 1600;
const double kPanoramaPhotoMaxWidth = 2048;
const double kPanoramaPhotoMaxHeight = 1024;
const int kHighQualityPhotoCompression = 88;

/// Hasil pemilihan & validasi foto yang aman.
class SecurePickedPhoto {
  final Uint8List? bytes;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final bool cancelled;
  final String? errorMessage;

  const SecurePickedPhoto({
    this.bytes,
    this.fileName = '',
    this.mimeType = '',
    this.sizeBytes = 0,
    this.cancelled = false,
    this.errorMessage,
  });

  bool get isSuccess =>
      !cancelled &&
      errorMessage == null &&
      bytes != null &&
      bytes!.isNotEmpty &&
      mimeType.isNotEmpty;
}

/// Alat terpusat pemilihan, kompresi tajam, dan validasi keamanan foto (Maks 5 MB + Magic Bytes).
class SecurePhotoPicker {
  SecurePhotoPicker._();

  static final ImagePicker _picker = ImagePicker();

  /// Deteksi MIME gambar asli berdasarkan header biner file (Magic Bytes),
  /// bukan sekadar mempercayai ekstensi nama file (`.jpg` palsu langsung ditolak).
  static String? detectVerifiedImageMime(Uint8List bytes) {
    if (bytes.length < 4) return null;

    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'image/jpeg';
    }

    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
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
      return 'image/webp';
    }

    return null;
  }

  /// Format label batas ukuran ramah pengguna (contoh: `5 MB` atau `2 MB`).
  static String formatMaxSizeLabel(int maxBytes) {
    final mb = maxBytes / (1024 * 1024);
    if (mb == mb.roundToDouble()) {
      return '${mb.round()} MB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  /// Validasi byte foto: tidak kosong, ukuran <= batas (default 5 MB), dan Magic Bytes sah.
  /// Mengembalikan pesan error ramah jika gagal, atau `null` jika valid.
  static String? validatePhotoBytes(
    Uint8List bytes, {
    int maxBytes = kMaxUploadPhotoBytes,
  }) {
    if (bytes.isEmpty) {
      return 'File foto kosong atau tidak dapat dibaca. Silakan pilih foto lain.';
    }
    if (bytes.lengthInBytes > maxBytes) {
      final limitLabel = formatMaxSizeLabel(maxBytes);
      return 'Ukuran foto melebihi batas maksimal $limitLabel. Silakan pilih foto lain.';
    }
    final mime = detectVerifiedImageMime(bytes);
    if (mime == null) {
      return 'File bukan gambar asli yang valid. Gunakan foto berformat JPG, PNG, atau WebP.';
    }
    return null;
  }

  /// Pilih foto dari kamera/galeri dengan kompresi tajam (tidak burik) + validasi keamanan lengkap.
  static Future<SecurePickedPhoto> pickPhoto({
    ImageSource source = ImageSource.gallery,
    bool isPanorama360 = false,
    double? maxWidth,
    double? maxHeight,
    int imageQuality = kHighQualityPhotoCompression,
    int maxBytes = kMaxUploadPhotoBytes,
    String fallbackFileName = 'foto_wisgo.jpg',
  }) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: maxWidth ??
            (isPanorama360
                ? kPanoramaPhotoMaxWidth
                : kStandardPhotoMaxDimension),
        maxHeight: maxHeight ??
            (isPanorama360
                ? kPanoramaPhotoMaxHeight
                : kStandardPhotoMaxDimension),
        imageQuality: imageQuality,
      );

      if (picked == null) {
        return const SecurePickedPhoto(cancelled: true);
      }

      final bytes = await picked.readAsBytes();
      final validationError = validatePhotoBytes(bytes, maxBytes: maxBytes);
      if (validationError != null) {
        return SecurePickedPhoto(
          sizeBytes: bytes.lengthInBytes,
          errorMessage: validationError,
        );
      }

      final mime = detectVerifiedImageMime(bytes)!;
      final fileName = picked.name.trim().isNotEmpty
          ? picked.name.trim()
          : fallbackFileName;

      return SecurePickedPhoto(
        bytes: bytes,
        fileName: fileName,
        mimeType: mime,
        sizeBytes: bytes.lengthInBytes,
      );
    } on MissingPluginException {
      return const SecurePickedPhoto(
        errorMessage: 'Pemilih foto tidak tersedia di perangkat ini.',
      );
    } on PlatformException catch (e) {
      SafeLogger.recordError('SecurePhotoPicker', e, contextNote: 'platform');
      return const SecurePickedPhoto(
        errorMessage:
            'Izin akses kamera/galeri ditolak atau perangkat sedang sibuk. Periksa pengaturan izin.',
      );
    } catch (e) {
      SafeLogger.recordError('SecurePhotoPicker', e, contextNote: 'pick');
      return const SecurePickedPhoto(
        errorMessage: 'Gagal memproses foto dari perangkat. Silakan coba lagi.',
      );
    }
  }
}
