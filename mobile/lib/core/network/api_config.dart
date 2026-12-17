import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/user_profile.dart';

/// ==============================================================================
/// WISGO (Rancak.in) - KONFIGURASI PUSAT JEMBATAN REST API
/// Digunakan bersama oleh seluruh modul FE-1, FE-2, BE-1, dan BE-2.
/// ==============================================================================

class ApiConfig {
  // Base URL default untuk pengujian lokal di browser Web / Desktop Windows
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  // Web OAuth 2.0 Client ID Google (diset via --dart-define=GOOGLE_SERVER_CLIENT_ID=...)
  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  // Mengizinkan banner OTP dev pada build --release selama tahap uji coba
  // (bisa dimatikan saat rilis Play Store via --dart-define=ALLOW_DEV_OTP=false;
  // tetap hanya tampil jika backend mengirim otp_code_dev)
  static const bool allowDevOtpInRelease = bool.fromEnvironment(
    'ALLOW_DEV_OTP',
    defaultValue: true,
  );

  static bool get allowDevOtpAssist => kDebugMode || allowDevOtpInRelease;

 // Default aman ke lokal, bisa di-override saat run tanpa ubah kode
  static String baseUrl = _envBaseUrl.isNotEmpty
      ? _envBaseUrl
      : 'http://localhost:8080/api/v1';
  // Preset WiFi lokal hanya aktif pada mode debug (diblokir di build rilis)
  static void useOfficeWifi() {
    if (!kDebugMode) return;
    baseUrl = 'http://192.168.100.33:8080/api/v1';
  }


  // Token JWT autentikasi wisatawan aktif
  static String? authToken;

  // Profil wisatawan terautentikasi aktif
  static UserProfile? currentUser;

  // Timeout standar pemanggilan API (15 detik)
  static const Duration timeout = Duration(seconds: 15);

  /// Notifier reaktif native untuk mendengarkan perubahan status sesi pengguna
  static final ValueNotifier<UserProfile?> authNotifier = ValueNotifier<UserProfile?>(null);

  /// Callback opsional yang dipicu otomatis saat server menolak sesi (HTTP 401)
  static VoidCallback? onSessionExpired;
  static bool _handlingSessionExpired = false;

  /// Cek apakah token merupakan token palsu/tiruan lokal yang wajib ditolak
  static bool isRejectedFakeToken(String? token) {
    final trimmed = token?.trim() ?? '';
    if (trimmed.isEmpty) return true;
    const forbiddenPrefixes = <String>[
      'wisgo-otp-session-',
      'wisgo_sig_',
      'rancakin_sig_',
      'wisgo-komando-sig',
    ];
    for (final prefix in forbiddenPrefixes) {
      if (trimmed.startsWith(prefix)) return true;
    }
    final parts = trimmed.split('.');
    if (parts.length == 3) {
      for (final prefix in forbiddenPrefixes) {
        if (parts[2].startsWith(prefix)) return true;
      }
    }
    return false;
  }

  /// Validasi struktur JWT bertanda tangan asli (header.payload.signature >= 32 char)
  static bool isValidSignedJwt(String? token) {
    final trimmed = token?.trim() ?? '';
    if (isRejectedFakeToken(trimmed)) return false;
    final parts = trimmed.split('.');
    if (parts.length != 3) return false;
    if (parts[0].isEmpty || parts[1].isEmpty || parts[2].length < 32) {
      return false;
    }
    return true;
  }

  /// Cek klaim kedaluwarsa (`exp`) pada payload JWT jika token berbentuk JWT 3 segmen
  static bool isJwtExpired(String? token, {DateTime? now}) {
    final trimmed = token?.trim() ?? '';
    final parts = trimmed.split('.');
    if (parts.length != 3) return false;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final payload = jsonDecode(decoded);
      if (payload is Map<String, dynamic>) {
        final exp = payload['exp'];
        if (exp is num) {
          final currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
          return currentMs >= exp.toInt() * 1000;
        }
      }
    } catch (_) {
      return false;
    }
    return false;
  }

  /// Pemicu terpusat ketika server mengembalikan 401 Unauthorized pada sesi aktif
  static void notifySessionExpired() {
    if (_handlingSessionExpired) return;
    _handlingSessionExpired = true;
    try {
      clearAuth();
      onSessionExpired?.call();
    } finally {
      _handlingSessionExpired = false;
    }
  }

  /// Pembaruan sesi terpadu secara atomik untuk mencegah desinkronisasi UI
  static void setAuthSession({required String? token, UserProfile? user}) {
    final sanitizedToken = (token != null && !isRejectedFakeToken(token))
        ? token.trim()
        : null;
    authToken = sanitizedToken;
    currentUser = sanitizedToken != null ? user : null;
    authNotifier.value = currentUser;
  }

  /// Ubah Base URL secara dinamis ke server mana pun
  static void setBaseUrl(String url) {
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (!url.endsWith('/api/v1')) {
      url = '$url/api/v1';
    }
    baseUrl = url;
  }

  /// Sakelar Cepat: Gunakan Server Lokal Laptop (Browser / Desktop)
  static void useLocalhost() {
    baseUrl = 'http://localhost:8080/api/v1';
  }

  /// Sakelar Cepat: Gunakan Android Emulator Resmi
  static void useAndroidEmulator() {
    baseUrl = 'http://10.0.2.2:8080/api/v1';
  }

  /// Sakelar Cepat: Gunakan Cloudflare Tunnel Publik (Akses dari HP Asli)
  static void useCloudflareTunnel(String domain) {
    setBaseUrl('https://$domain');
  }

  /// Sakelar Cepat: Gunakan Server Cloud Produksi (Render / Zeabur / VPS)
  static void useProduction(String domain) {
    setBaseUrl('https://$domain');
  }

  /// Ubah path media relatif dari backend (`/api/v1/uploads/...` atau `/uploads/...`)
  /// menjadi URL absolut sesuai server aktif (`localhost:8080`, `10.0.2.2:8080`, atau domain produksi).
  static String resolveMediaUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('data:image/') ||
        lower.startsWith('assets/')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      final parsed = Uri.tryParse(baseUrl);
      if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
        final origin = parsed.hasPort
            ? '${parsed.scheme}://${parsed.host}:${parsed.port}'
            : '${parsed.scheme}://${parsed.host}';
        return '$origin$trimmed';
      }
    }
    return trimmed;
  }

  /// Simpan atau hapus Token JWT
  static void setAuthToken(String? token) {
    final sanitized = (token != null && !isRejectedFakeToken(token))
        ? token.trim()
        : null;
    authToken = sanitized;
    if (sanitized == null) {
      currentUser = null;
      authNotifier.value = null;
    }
  }

  /// Simpan profil pengguna aktif
  static void setCurrentUser(dynamic user) {
    if (user == null) {
      currentUser = null;
    } else if (user is UserProfile) {
      currentUser = user;
    } else if (user is Map<String, dynamic>) {
      currentUser = UserProfile.fromJson(user);
    }
    authNotifier.value = currentUser;
  }

  /// Hapus sesi login wisatawan (kembali ke Guest Mode)
  static void clearAuth() {
    setAuthSession(token: null, user: null);
  }

  /// Cek apakah pengguna saat ini sudah terautentikasi dengan token valid
  static bool get isAuthenticated =>
      authToken != null &&
      authToken!.isNotEmpty &&
      !isRejectedFakeToken(authToken);

  // Helper Getters untuk data wisatawan aktif (kosong saat Mode Tamu, tanpa fallback 'usr-001')
  static String get currentUserId =>
      isAuthenticated && (currentUser?.id.isNotEmpty ?? false)
          ? currentUser!.id
          : '';
  static String get currentUserPhone => isAuthenticated ? (currentUser?.phoneNumber ?? '') : '';
  static String get currentUserName =>
      isAuthenticated && (currentUser?.fullName.isNotEmpty ?? false)
          ? currentUser!.fullName
          : 'Tamu (Guest)';
  static String get currentUserRole => isAuthenticated ? (currentUser?.role ?? 'tourist') : 'guest';
}
