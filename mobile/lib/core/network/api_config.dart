import 'package:flutter/foundation.dart';
import '../models/user_profile.dart';

/// ==============================================================================
/// WISGO (Rancak.in) - KONFIGURASI PUSAT JEMBATAN REST API
/// Digunakan bersama oleh seluruh modul FE-1, FE-2, BE-1, dan BE-2.
/// ==============================================================================

class ApiConfig {
  // Base URL default untuk pengujian lokal di browser Web / Desktop Windows
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

 // Default aman ke lokal, bisa di-override saat run tanpa ubah kode
  static String baseUrl = _envBaseUrl.isNotEmpty
      ? _envBaseUrl
      : 'http://localhost:8080/api/v1';
  // Opsional: tambah preset WiFi kantor di sebelah useLocalhost()
  static void useOfficeWifi() {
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

  /// Pembaruan sesi terpadu secara atomik untuk mencegah desinkronisasi UI
  static void setAuthSession({required String? token, UserProfile? user}) {
    authToken = token;
    currentUser = user;
    authNotifier.value = user;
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
    authToken = token;
    if (token == null) {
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

  /// Cek apakah pengguna saat ini sudah terautentikasi
  static bool get isAuthenticated => authToken != null && authToken!.isNotEmpty;

  // Helper Getters untuk data wisatawan aktif
  static String get currentUserId => currentUser?.id.isNotEmpty == true ? currentUser!.id : 'usr-001';
  static String get currentUserPhone => currentUser?.phoneNumber ?? '';
  static String get currentUserName => currentUser?.fullName ?? 'Tamu (Guest)';
  static String get currentUserRole => currentUser?.role ?? 'tourist';
}
