import 'package:url_launcher/url_launcher.dart';

/// Utilitas terpusat untuk validasi, sanitasi input, dan keamanan tautan eksternal (Anti-XSS).
class InputSecurity {
  InputSecurity._();

  static const Set<String> defaultSafeSchemes = <String>{
    'https',
    'http',
    'tel',
    'mailto',
    'geo',
    'google.navigation',
  };

  static final RegExp _scriptBlockRegex = RegExp(
    r'<\s*(script|style|iframe|object|embed)[^>]*>[\s\S]*?<\s*/\s*\1\s*>',
    caseSensitive: false,
  );
  static final RegExp _htmlTagRegex = RegExp(r'<[^>]*>');
  static final RegExp _controlCharsSingleLine = RegExp(r'[\x00-\x1F\x7F]');
  static final RegExp _controlCharsMultiLine =
      RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]');
  static final RegExp _multiSpaceRegex = RegExp(r'\s+');
  static final RegExp _emailRegex =
      RegExp(r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$');

  /// Bersihkan teks satu baris (nama, judul, kota, pencarian):
  /// hapus blok script/tag HTML, karakter kontrol tak terlihat, spasi ganda, dan batasi panjang.
  static String sanitizePlainText(
    String raw, {
    int maxLength = 200,
  }) {
    var cleaned = raw.replaceAll(_scriptBlockRegex, ' ');
    cleaned = cleaned.replaceAll(_htmlTagRegex, ' ');
    cleaned = cleaned.replaceAll(_controlCharsSingleLine, ' ');
    cleaned = cleaned.replaceAll(_multiSpaceRegex, ' ').trim();
    if (maxLength > 0 && cleaned.length > maxLength) {
      cleaned = cleaned.substring(0, maxLength).trim();
    }
    return cleaned;
  }

  /// Bersihkan teks banyak baris (deskripsi, ulasan, kronologi laporan):
  /// tetap mempertahankan pemisah baris (`\n`), tapi membuang tag HTML/script & karakter berbahaya.
  static String sanitizeMultilineText(
    String raw, {
    int maxLength = 1500,
  }) {
    var cleaned = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    cleaned = cleaned.replaceAll(_scriptBlockRegex, '');
    cleaned = cleaned.replaceAll(_htmlTagRegex, '');
    cleaned = cleaned.replaceAll(_controlCharsMultiLine, '');
    final lines = cleaned
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .toList();
    cleaned = lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    if (maxLength > 0 && cleaned.length > maxLength) {
      cleaned = cleaned.substring(0, maxLength).trim();
    }
    return cleaned;
  }

  /// Bersihkan nomor telepon sehingga hanya menyisakan angka dan awalan `+` opsional.
  static String sanitizePhone(String raw, {int maxDigits = 15}) {
    final trimmed = raw.trim();
    final hasPlus = trimmed.startsWith('+');
    var digits = trimmed.replaceAll(RegExp(r'\D'), '');
    if (digits.length > maxDigits) {
      digits = digits.substring(0, maxDigits);
    }
    if (digits.isEmpty) return '';
    return hasPlus ? '+$digits' : digits;
  }

  /// Validasi format nomor HP Indonesia (minimal 8 digit, maksimal 15 digit).
  static bool isValidIndonesianPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    return digits.length >= 8 && digits.length <= 15;
  }

  /// Format nomor HP yang digunakan API profil, tanpa mengubah input berlebih.
  static String? normalizeIndonesianMobileNumber(String raw) {
    final input = raw.trim();
    if (!RegExp(r'^\+?[\d\s().-]+$').hasMatch(input)) return null;
    var digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('6208')) {
      digits = '62${digits.substring(3)}';
    } else if (digits.startsWith('08')) {
      digits = '62${digits.substring(1)}';
    } else if (digits.startsWith('8')) {
      digits = '62$digits';
    }
    return RegExp(r'^628\d{7,12}$').hasMatch(digits) ? digits : null;
  }

  /// Validasi format alamat email standar.
  static bool isValidEmail(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty || cleaned.length > 254) return false;
    return _emailRegex.hasMatch(cleaned);
  }

  /// Validasi koordinat geografis bumi (`lat`: -90..90, `lng`: -180..180).
  static bool isValidCoordinate(double lat, double lng) {
    if (!lat.isFinite || !lng.isFinite) return false;
    if (lat == 0 && lng == 0) return false;
    return lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0;
  }

  /// Validasi & parse URL eksternal agar aman dari XSS (`javascript:`, `file:`, `data:`, `intent:`).
  /// Mengembalikan `null` jika tautan tidak aman atau rusak.
  static Uri? parseSafeExternalUri(
    String rawUrl, {
    Set<String> allowedSchemes = defaultSafeSchemes,
  }) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    // Tolak karakter baris baru / kontrol (mencegah URL/header injection)
    if (_controlCharsSingleLine.hasMatch(trimmed)) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return null;

    final scheme = uri.scheme.toLowerCase();
    if (!allowedSchemes.contains(scheme)) return null;

    // Untuk http/https wajib punya host valid (bukan http:///...)
    if ((scheme == 'http' || scheme == 'https') && uri.host.trim().isEmpty) {
      return null;
    }
    return uri;
  }

  /// Cek apakah sebuah `Uri` aman dibuka di aplikasi eksternal.
  static bool isSafeExternalUri(
    Uri uri, {
    Set<String> allowedSchemes = defaultSafeSchemes,
  }) {
    return parseSafeExternalUri(
          uri.toString(),
          allowedSchemes: allowedSchemes,
        ) !=
        null;
  }

  /// Membuka URL eksternal secara aman melalui penyaring whitelist skema (Anti-XSS).
  static Future<bool> safeLaunchExternalUrl(
    String rawUrl, {
    LaunchMode mode = LaunchMode.externalApplication,
    Set<String> allowedSchemes = defaultSafeSchemes,
  }) async {
    final safeUri = parseSafeExternalUri(
      rawUrl,
      allowedSchemes: allowedSchemes,
    );
    if (safeUri == null) return false;
    try {
      return await launchUrl(safeUri, mode: mode);
    } catch (_) {
      return false;
    }
  }

  /// Membuka `Uri` secara aman melalui penyaring whitelist skema (Anti-XSS).
  static Future<bool> safeLaunchExternalUri(
    Uri uri, {
    LaunchMode mode = LaunchMode.externalApplication,
    Set<String> allowedSchemes = defaultSafeSchemes,
  }) async {
    return safeLaunchExternalUrl(
      uri.toString(),
      mode: mode,
      allowedSchemes: allowedSchemes,
    );
  }
}
