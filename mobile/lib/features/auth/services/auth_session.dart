import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/models/user_profile.dart';
import '../../../core/network/api_config.dart';
import '../../../core/security/secure_token_storage.dart';
import '../../../core/services/api_service.dart';
import '../../trip_planner/models/open_trip_model.dart';
import '../../trip_planner/services/trip_eticket_store.dart';

/// Pengelola status sesi autentikasi pengguna WISGO (Singleton ChangeNotifier)
/// Tersinkronisasi atomik dengan ApiConfig.authNotifier agar Tab Profil & seluruh
/// fitur tidak pernah mengalami desinkronisasi antara Mode Tamu dan Pengguna Login.
class AuthSession extends ChangeNotifier {
  static final AuthSession _instance = AuthSession._internal();
  static AuthSession get instance => _instance;

  AuthSession._internal() {
    ApiConfig.onSessionExpired = setGuestMode;
  }

  static const String defaultAvatarAsset = 'assets/images/avatar_default.png';
  static const int deletionGracePeriodDays = 7;

  static const String _prefKeyLoggedIn = 'wisgo_session_logged_in';
  static const String _prefKeyProfileJson = 'wisgo_session_profile_json';

  bool _isGuest = true;
  String _activeUserId = '';
  DateTime? _deletionScheduledAt;
  String _userName = 'Wisatawan WISGO';
  String _userPhone = '';
  String _userEmail = '';
  String _userRole = 'Wisatawan Nusantara';
  String _userOrigin = 'Kota Padang, Sumatera Barat';
  String _provinceId = '13';
  String _provinceName = 'Sumatera Barat';
  String _cityId = '1371';
  String _cityName = 'Kota Padang';
  String _emergencyContactName = '';
  String _emergencyContactPhone = '';
  String _emergencyContactRelation = 'Orang Tua';
  String _avatarMode = 'default_3d';
  Uint8List? _avatarBytes;
  String? _avatarUrl;
  bool _isProfileComplete = false;

  bool get isGuest => _isGuest || !ApiConfig.isAuthenticated;
  String get userName => isGuest ? 'Tamu WISGO' : _userName;
  String get userPhone => isGuest ? '-' : _userPhone;
  String get userEmail => isGuest ? '' : _userEmail;
  String get userRole => isGuest ? 'Mode Tamu • Belum Masuk' : _userRole;
  String get userOrigin => isGuest ? 'Ranah Minang' : _userOrigin;
  String get provinceId => _provinceId;
  String get provinceName => _provinceName;
  String get cityId => _cityId;
  String get cityName => _cityName;
  String get emergencyContactName => isGuest ? '' : _emergencyContactName;
  String get emergencyContactPhone => isGuest ? '' : _emergencyContactPhone;
  String get emergencyContactRelation => _emergencyContactRelation;
  bool get hasEmergencyContact =>
      !isGuest &&
      _emergencyContactName.trim().isNotEmpty &&
      _emergencyContactPhone.trim().isNotEmpty;
  String get avatarMode => _avatarMode;
  Uint8List? get avatarBytes => isGuest ? null : _avatarBytes;
  String? get avatarUrl => isGuest ? null : _avatarUrl;
  bool get usesDefault3DAvatar => _avatarMode == 'default_3d';
  bool get usesCustomPhoto =>
      _avatarMode == 'custom_photo' &&
      (_avatarBytes != null || (_avatarUrl != null && _avatarUrl!.isNotEmpty));
  bool get isProfileComplete => _isProfileComplete;
  DateTime? get deletionScheduledAt => isGuest ? null : _deletionScheduledAt;
  bool get isDeletionScheduled => !isGuest && _deletionScheduledAt != null;

  int get deletionDaysRemaining {
    if (_deletionScheduledAt == null) return 0;
    final diffHours =
        _deletionScheduledAt!.difference(DateTime.now()).inHours;
    if (diffHours <= 0) return 0;
    return (diffHours / 24).ceil().clamp(1, deletionGracePeriodDays);
  }

  String get formattedDeletionDate {
    final dt = _deletionScheduledAt;
    if (dt == null) return '-';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  static String? _resolveAvatarUrl(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final origin = ApiConfig.baseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');
    final path = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return '$origin$path';
  }

  /// Memulihkan sesi login yang tersimpan di memori perangkat agar pengguna yang
  /// sudah pernah login langsung masuk ke Beranda tanpa mengulang onboarding/login.
  Future<bool> restorePersistedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final loggedIn = prefs.getBool(_prefKeyLoggedIn) ?? false;
      if (!loggedIn) return false;

      final raw = prefs.getString(_prefKeyProfileJson);
      if (raw != null && raw.isNotEmpty) {
        final map = jsonDecode(raw);
        if (map is Map<String, dynamic>) {
          final scheduledIso = map['deletionScheduledAt']?.toString();
          if (scheduledIso != null && scheduledIso.isNotEmpty) {
            final parsed = DateTime.tryParse(scheduledIso);
            if (parsed != null && DateTime.now().isAfter(parsed)) {
              // Masa tenggang 7 hari telah habis -> hapus permanen otomatis
              deleteAccount();
              return false;
            }
            _deletionScheduledAt = parsed;
          }
          _provinceId = (map['provinceId'] ?? '13').toString();
          _provinceName = (map['provinceName'] ?? 'Sumatera Barat').toString();
          _cityId = (map['cityId'] ?? '1371').toString();
          _cityName = (map['cityName'] ?? 'Kota Padang').toString();
          final legacyPlainToken = (map['authToken'] ?? '').toString().trim();
          final secureToken = (await SecureTokenStorage.readAuthToken() ?? '').trim();
          final savedToken = secureToken.isNotEmpty ? secureToken : legacyPlainToken;

          // Migrasi satu kali: jika token masih ada di SharedPreferences polos,
          // pindahkan ke brankas terenkripsi lalu hapus versi polosnya.
          if (legacyPlainToken.isNotEmpty) {
            if (secureToken.isEmpty &&
                !ApiConfig.isRejectedFakeToken(legacyPlainToken) &&
                !ApiConfig.isJwtExpired(legacyPlainToken)) {
              await SecureTokenStorage.writeAuthToken(legacyPlainToken);
            }
            map.remove('authToken');
            await prefs.setString(_prefKeyProfileJson, jsonEncode(map));
          }

          // Tolak token palsu/kosong/kedaluwarsa agar tidak memulihkan sesi tak sah
          if (ApiConfig.isRejectedFakeToken(savedToken) ||
              ApiConfig.isJwtExpired(savedToken)) {
            await SecureTokenStorage.deleteAuthToken();
            await prefs.setBool(_prefKeyLoggedIn, false);
            await prefs.remove(_prefKeyProfileJson);
            ApiConfig.clearAuth();
            return false;
          }

          final savedUserId = (map['userId'] ?? '').toString().trim();
          final restoredName = (map['name'] ?? 'Wisatawan WISGO').toString();
          final restoredPhone = (map['phone'] ?? '').toString();
          final restoredEmail = (map['email'] ?? '').toString();
          final restoredRole = (map['role'] ?? 'Wisatawan Nusantara').toString();
          final restoredOrigin =
              (map['origin'] ?? 'Kota Padang, Sumatera Barat').toString();
          final restoredEmergencyName =
              (map['emergencyContactName'] ?? '').toString();
          final restoredEmergencyPhone =
              (map['emergencyContactPhone'] ?? '').toString();
          final restoredEmergencyRelation =
              (map['emergencyContactRelation'] ?? 'Orang Tua').toString();
          final restoredComplete = map['isProfileComplete'] == true;
          final restoredAvatarUrl =
              _resolveAvatarUrl(map['avatarUrl']?.toString());
          final restoredAvatarMode = (map['avatarMode'] ?? '').toString().trim();

          _activeUserId = savedUserId;
          _avatarBytes = null;
          _avatarUrl = restoredAvatarUrl;
          _avatarMode = restoredAvatarUrl != null
              ? 'custom_photo'
              : (restoredAvatarMode.isNotEmpty
                  ? restoredAvatarMode
                  : 'default_3d');

          ApiConfig.setAuthSession(
            token: savedToken,
            user: UserProfile(
              id: savedUserId,
              phoneNumber: restoredPhone,
              fullName: restoredName,
              role: restoredRole,
              avatarUrl: restoredAvatarUrl,
              origin: restoredOrigin,
              email: restoredEmail,
              emergencyContactName: restoredEmergencyName,
              emergencyContactPhone: restoredEmergencyPhone,
              isProfileComplete: restoredComplete,
            ),
          );
          setAuthenticatedUser(
            name: restoredName,
            phone: restoredPhone,
            email: restoredEmail,
            role: restoredRole,
            origin: restoredOrigin,
            emergencyContactName: restoredEmergencyName,
            emergencyContactPhone: restoredEmergencyPhone,
            emergencyContactRelation: restoredEmergencyRelation,
            isProfileComplete: restoredComplete,
            persist: false,
          );
          return true;
        }
      }
    } catch (_) {
      // Aman di lingkungan widget test tanpa plugin SharedPreferences
    }
    return false;
  }

  Future<void> _persistSessionState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_isGuest || !ApiConfig.isAuthenticated) {
        await SecureTokenStorage.deleteAuthToken();
        await prefs.setBool(_prefKeyLoggedIn, false);
        await prefs.remove(_prefKeyProfileJson);
        return;
      }
      // Simpan JWT secara terenkripsi di brankas sistem (Android Keystore / iOS Keychain)
      // JANGAN pernah menulis authToken ke SharedPreferences polos.
      await SecureTokenStorage.writeAuthToken(ApiConfig.authToken);
      await prefs.setBool(_prefKeyLoggedIn, true);
      final payload = <String, dynamic>{
        'userId': ApiConfig.currentUser?.id ?? '',
        'name': _userName,
        'phone': _userPhone,
        'email': _userEmail,
        'role': _userRole,
        'origin': _userOrigin,
        'provinceId': _provinceId,
        'provinceName': _provinceName,
        'cityId': _cityId,
        'cityName': _cityName,
        'emergencyContactName': _emergencyContactName,
        'emergencyContactPhone': _emergencyContactPhone,
        'emergencyContactRelation': _emergencyContactRelation,
        'avatarMode': _avatarMode,
        'avatarUrl': _avatarUrl ?? '',
        'isProfileComplete': _isProfileComplete,
        'deletionScheduledAt': _deletionScheduledAt?.toIso8601String(),
      };
      await prefs.setString(_prefKeyProfileJson, jsonEncode(payload));
    } catch (_) {}
  }

  /// Persentase kelengkapan profil (5 field: Nama, WA, Wilayah Asal, Email, Kontak Darurat)
  int get profileCompletionPercent {
    if (isGuest) return 0;
    int filled = 0;
    if (_userName.trim().isNotEmpty && _userName != 'Wisatawan WISGO') filled++;
    if (_userPhone.trim().isNotEmpty) filled++;
    if (_userOrigin.trim().isNotEmpty) filled++;
    if (_userEmail.trim().isNotEmpty) filled++;
    if (_emergencyContactName.trim().isNotEmpty &&
        _emergencyContactPhone.trim().isNotEmpty) {
      filled++;
    }
    return ((filled / 5) * 100).round();
  }

  String get userInitials {
    if (isGuest) return 'TM';
    final parts = _userName
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'WS';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  /// Keluar secara penuh: langsung bersihkan sesi lokal (agar UI responsif meski offline),
  /// hapus token dari brankas terenkripsi, dan cabut token di Backend Go (`/auth/logout` / `/auth/logout-all`).
  Future<void> logoutFromServer({bool allDevices = false}) async {
    final tokenToRevoke = ApiConfig.isAuthenticated ? ApiConfig.authToken : null;
    setGuestMode();
    try {
      await SecureTokenStorage.deleteAuthToken();
      if (tokenToRevoke != null && tokenToRevoke.isNotEmpty) {
        await ApiService.revokeTokenOnServer(
          token: tokenToRevoke,
          allDevices: allDevices,
        );
      }
    } catch (_) {
      // Tetap aman jika perangkat sedang offline saat keluar
    }
  }

  static Future<void> _signOutGoogleQuietly() async {
    try {
      if (kIsWeb) {
        if (ApiConfig.googleServerClientId.isEmpty) return;
        await GoogleSignIn(clientId: ApiConfig.googleServerClientId).signOut();
      } else {
        await GoogleSignIn().signOut();
      }
    } catch (_) {
      // Aman saat berjalan di widget test atau perangkat tanpa Google Play Services.
    }
  }

  void setGuestMode() {
    _isGuest = true;
    _activeUserId = '';
    _userName = 'Wisatawan WISGO';
    _userPhone = '';
    _userEmail = '';
    _userRole = 'Wisatawan Nusantara';
    _userOrigin = 'Padang, Sumatera Barat';
    _emergencyContactName = '';
    _emergencyContactPhone = '';
    _avatarMode = 'default_3d';
    _avatarBytes = null;
    _avatarUrl = null;
    _isProfileComplete = false;
    _deletionScheduledAt = null;
    TripETicketStore.instance.clear();
    OrganizerRatingStore.instance.clear();
    unawaited(MeetingReminderStore.instance.clear());
    unawaited(_signOutGoogleQuietly());
    ApiConfig.clearAuth();
    unawaited(_persistSessionState());
    notifyListeners();
  }

  /// Mengajukan penghapusan akun dengan masa tenggang 7 hari (Grace Period).
  /// Selama 7 hari pengguna masih dapat membatalkan pengajuan dari Tab Profil.
  DateTime requestAccountDeletion({
    int graceDays = deletionGracePeriodDays,
    DateTime? scheduledAt,
  }) {
    final scheduled =
        scheduledAt?.toLocal() ?? DateTime.now().add(Duration(days: graceDays));
    _deletionScheduledAt = scheduled;
    unawaited(_persistSessionState());
    notifyListeners();
    return scheduled;
  }

  /// Membatalkan pengajuan penghapusan akun selama masih dalam masa tenggang 7 hari.
  void cancelAccountDeletion() {
    if (_deletionScheduledAt == null) return;
    _deletionScheduledAt = null;
    unawaited(_persistSessionState());
    notifyListeners();
  }

  /// Menghapus data profil & akun lokal secara permanen lalu beralih ke Mode Tamu
  void deleteAccount() {
    _isGuest = true;
    _activeUserId = '';
    _deletionScheduledAt = null;
    _userName = 'Wisatawan WISGO';
    _userPhone = '';
    _userEmail = '';
    _userRole = 'Wisatawan Nusantara';
    _userOrigin = 'Kota Padang, Sumatera Barat';
    _provinceId = '13';
    _provinceName = 'Sumatera Barat';
    _cityId = '1371';
    _cityName = 'Kota Padang';
    _emergencyContactName = '';
    _emergencyContactPhone = '';
    _emergencyContactRelation = 'Orang Tua';
    _avatarMode = 'default_3d';
    _avatarBytes = null;
    _avatarUrl = null;
    _isProfileComplete = false;
    TripETicketStore.instance.clear();
    OrganizerRatingStore.instance.clear();
    unawaited(MeetingReminderStore.instance.clear());
    unawaited(_signOutGoogleQuietly());
    ApiConfig.clearAuth();
    unawaited(_persistSessionState());
    notifyListeners();
  }

  /// Menyinkronkan state UI AuthSession dari profil backend yang sudah disimpan di ApiConfig
  /// tanpa mereset field role/avatarUrl/createdAt.
  void syncFromApiUser(
    UserProfile user, {
    String? phoneFallback,
    bool? isProfileComplete,
  }) {
    final incomingUserId = user.id.trim();
    final isAccountChanged =
        incomingUserId.isNotEmpty && incomingUserId != _activeUserId;
    if (isAccountChanged) {
      _avatarBytes = null;
      TripETicketStore.instance.clear();
      OrganizerRatingStore.instance.clear();
      unawaited(MeetingReminderStore.instance.clear());
    }
    _activeUserId = incomingUserId;
    _isGuest = false;
    _userName = user.fullName.trim().isNotEmpty ? user.fullName.trim() : 'Wisatawan WISGO';
    final resolvedPhone = user.phoneNumber.trim().isNotEmpty
        ? user.phoneNumber.trim()
        : (phoneFallback?.trim() ?? '');
    _userPhone = resolvedPhone;
    _userRole = user.role.trim().isNotEmpty ? user.role.trim() : 'Wisatawan Nusantara';
    if (user.origin.trim().isNotEmpty) {
      _userOrigin = user.origin.trim();
    }
    _userEmail = user.email.trim();
    _emergencyContactName = user.emergencyContactName.trim();
    _emergencyContactPhone = user.emergencyContactPhone.trim();
    _isProfileComplete = isProfileComplete ?? user.isProfileComplete;
    _deletionScheduledAt = user.deletionScheduledAt?.toLocal();

    final resolvedAvatarUrl = _resolveAvatarUrl(user.avatarUrl);
    if (resolvedAvatarUrl != null) {
      _avatarUrl = resolvedAvatarUrl;
      _avatarMode = 'custom_photo';
    } else if (_avatarBytes == null) {
      _avatarUrl = null;
      _avatarMode = 'default_3d';
    }

    ApiConfig.setCurrentUser(
      user.copyWith(
        phoneNumber: _userPhone,
        fullName: _userName,
        avatarUrl: _avatarUrl,
        origin: _userOrigin,
        email: _userEmail,
        emergencyContactName: _emergencyContactName,
        emergencyContactPhone: _emergencyContactPhone,
        isProfileComplete: _isProfileComplete,
      ),
    );
    unawaited(_persistSessionState());
    notifyListeners();
  }

  /// Segarkan profil aktif dari `GET /api/v1/auth/me` saat aplikasi dibuka.
  /// - 200 OK -> perbarui AuthSession & ApiConfig
  /// - 401    -> token kadaluarsa, reset ke mode tamu
  /// - lain   -> pertahankan sesi cache lokal
  Future<void> refreshSessionFromServer() async {
    if (!ApiConfig.isAuthenticated || _isGuest) return;
    try {
      final response = await ApiService.getCurrentUser();
      if (response.isSuccess && response.data != null) {
        UserProfile? profile;
        if (response.data is UserProfile) {
          profile = response.data as UserProfile;
        } else if (response.data is Map<String, dynamic>) {
          final raw = response.data as Map<String, dynamic>;
          final userMap = raw['user'] is Map<String, dynamic>
              ? raw['user'] as Map<String, dynamic>
              : raw;
          profile = UserProfile.fromJson(userMap);
        }
        if (profile != null) {
          syncFromApiUser(
            profile,
            phoneFallback: _userPhone,
            isProfileComplete: profile.isProfileComplete,
          );
        }
      } else if (response.statusCode == 401) {
        setGuestMode();
      }
    } catch (_) {
      // Pertahankan sesi cache lokal saat offline atau error jaringan.
    }
  }

  void setAuthenticatedUser({
    String name = 'Wisatawan WISGO',
    String phone = '+62 812-7578-953',
    String email = '',
    String role = 'Wisatawan Nusantara',
    String origin = 'Kota Padang, Sumatera Barat',
    String emergencyContactName = '',
    String emergencyContactPhone = '',
    String emergencyContactRelation = 'Orang Tua',
    bool isProfileComplete = false,
    bool persist = true,
    String? authToken,
  }) {
    final effectiveToken = (authToken != null && !ApiConfig.isRejectedFakeToken(authToken))
        ? authToken.trim()
        : (ApiConfig.isAuthenticated ? ApiConfig.authToken : null);

    // Tolak keras membuat token palsu lokal jika tidak ada token sah dari server
    if (effectiveToken == null) {
      setGuestMode();
      return;
    }

    _isGuest = false;
    _userName = name.trim().isEmpty ? 'Wisatawan WISGO' : name.trim();
    _userPhone = phone.trim();
    _userEmail = email.trim();
    _userRole = role.trim().isEmpty ? 'Wisatawan Nusantara' : role.trim();
    _userOrigin = origin.trim().isEmpty ? 'Kota Padang, Sumatera Barat' : origin.trim();
    _emergencyContactName = emergencyContactName.trim();
    _emergencyContactPhone = emergencyContactPhone.trim();
    if (emergencyContactRelation.trim().isNotEmpty) {
      _emergencyContactRelation = emergencyContactRelation.trim();
    }
    _isProfileComplete = isProfileComplete;

    final canonicalPhone = _userPhone.replaceAll(RegExp(r'\D'), '');
    final existing = ApiConfig.currentUser;
    ApiConfig.setAuthSession(
      token: effectiveToken,
      user: UserProfile(
        id: existing?.id.isNotEmpty == true
            ? existing!.id
            : 'usr-${canonicalPhone.isNotEmpty ? canonicalPhone : 'wisgo'}',
        phoneNumber: _userPhone.isNotEmpty ? _userPhone : canonicalPhone,
        fullName: _userName,
        role: existing?.role.isNotEmpty == true ? existing!.role : 'tourist',
        avatarUrl: existing?.avatarUrl,
        createdAt: existing?.createdAt,
        origin: _userOrigin,
        email: _userEmail,
        emergencyContactName: _emergencyContactName,
        emergencyContactPhone: _emergencyContactPhone,
        isProfileComplete: _isProfileComplete,
      ),
    );
    if (persist) {
      unawaited(_persistSessionState());
    }
    notifyListeners();
  }

  void updateProfile({
    String? name,
    String? phone,
    String? email,
    String? role,
    String? origin,
    String? provinceId,
    String? provinceName,
    String? cityId,
    String? cityName,
    String? emergencyContactName,
    String? emergencyContactPhone,
    String? emergencyContactRelation,
    String? avatarMode,
    Uint8List? avatarBytes,
    bool clearAvatarBytes = false,
    String? avatarUrl,
    bool? isProfileComplete,
  }) {
    if (name != null && name.trim().isNotEmpty) _userName = name.trim();
    if (phone != null && phone.trim().isNotEmpty) _userPhone = phone.trim();
    if (email != null) _userEmail = email.trim();
    if (role != null && role.trim().isNotEmpty) _userRole = role.trim();
    if (provinceId != null && provinceId.trim().isNotEmpty) {
      _provinceId = provinceId.trim();
    }
    if (provinceName != null && provinceName.trim().isNotEmpty) {
      _provinceName = provinceName.trim();
    }
    if (cityId != null && cityId.trim().isNotEmpty) {
      _cityId = cityId.trim();
    }
    if (cityName != null && cityName.trim().isNotEmpty) {
      _cityName = cityName.trim();
    }
    if (origin != null && origin.trim().isNotEmpty) {
      _userOrigin = origin.trim();
    } else if (_cityName.isNotEmpty && _provinceName.isNotEmpty) {
      _userOrigin = '$_cityName, $_provinceName';
    }
    if (emergencyContactName != null) {
      _emergencyContactName = emergencyContactName.trim();
    }
    if (emergencyContactPhone != null) {
      _emergencyContactPhone = emergencyContactPhone.trim();
    }
    if (emergencyContactRelation != null &&
        emergencyContactRelation.trim().isNotEmpty) {
      _emergencyContactRelation = emergencyContactRelation.trim();
    }
    if (avatarMode != null && avatarMode.trim().isNotEmpty) {
      _avatarMode = avatarMode.trim();
    }
    if (clearAvatarBytes) {
      _avatarBytes = null;
      _avatarUrl = null;
    } else if (avatarBytes != null) {
      _avatarBytes = avatarBytes;
      _avatarMode = 'custom_photo';
    }
    if (avatarUrl != null && avatarUrl.trim().isNotEmpty) {
      _avatarUrl = _resolveAvatarUrl(avatarUrl);
      if (_avatarUrl != null) {
        _avatarMode = 'custom_photo';
      }
    }
    if (isProfileComplete != null) {
      _isProfileComplete = isProfileComplete;
    }

    if (ApiConfig.isAuthenticated) {
      final existing = ApiConfig.currentUser;
      ApiConfig.setCurrentUser(
        UserProfile(
          id: existing?.id ?? 'usr-wisgo',
          phoneNumber: _userPhone.isNotEmpty
              ? _userPhone
              : (existing?.phoneNumber ?? ''),
          fullName: _userName,
          role: existing?.role ?? 'tourist',
          avatarUrl: _avatarUrl ?? existing?.avatarUrl,
          createdAt: existing?.createdAt,
          origin: _userOrigin,
          email: _userEmail,
          emergencyContactName: _emergencyContactName,
          emergencyContactPhone: _emergencyContactPhone,
          isProfileComplete: _isProfileComplete,
        ),
      );
    }
    if (!_isGuest) {
      unawaited(_persistSessionState());
    }
    notifyListeners();
  }

  /// Mengunggah foto profil terkompresi (`multipart/form-data`) ke Backend WISGO.
  /// Mengembalikan URL foto dari server jika tersedia, atau `null` bila BE belum
  /// online (foto lokal tetap tersimpan & tampil di perangkat).
  Future<String?> uploadAvatarMultipart(Uint8List imageBytes) async {
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/profile/avatar');
      final request = http.MultipartRequest('POST', uri);
      final token = ApiConfig.authToken;
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.files.add(
        http.MultipartFile.fromBytes(
          'avatar',
          imageBytes,
          filename: 'wisgo_avatar_${DateTime.now().millisecondsSinceEpoch}.png',
        ),
      );
      final streamed = await request.send().timeout(const Duration(seconds: 6));
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode >= 200 && streamed.statusCode < 300) {
        final decoded = jsonDecode(body);
        if (decoded is Map) {
          final url = (decoded['avatar_url'] ??
                  decoded['url'] ??
                  (decoded['data'] is Map ? decoded['data']['avatar_url'] : null))
              ?.toString();
          if (url != null && url.isNotEmpty) {
            final resolved = _resolveAvatarUrl(url) ?? url;
            _avatarUrl = resolved;
            _avatarMode = 'custom_photo';
            if (ApiConfig.currentUser != null) {
              ApiConfig.setCurrentUser(
                ApiConfig.currentUser!.copyWith(avatarUrl: resolved),
              );
            }
            if (!_isGuest) {
              unawaited(_persistSessionState());
            }
            notifyListeners();
            return resolved;
          }
        }
      }
    } catch (_) {
      // Fallback mulus: foto lokal tetap aktif meski server belum online
    }
    return null;
  }
}
