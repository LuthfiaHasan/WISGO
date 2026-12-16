import '../network/api_client.dart';
import '../network/api_config.dart';
import '../models/user_profile.dart';
import '../security/input_security.dart';

/// ==============================================================================
/// WISGO (Rancak.in) - JEMBATAN LAYANAN API TERPADU (UNIFIED API SERVICE)
/// 
/// Menyediakan akses lengkap ke seluruh 48+ endpoint backend untuk semua modul:
/// • Modul BE-1: Core, Spasial, 360°, Shunlu, Audio GPS, Pungli, Budaya & Bencana
/// • Modul BE-2: Auth, Saved, Mitra Nagari, Planner, Escrow, Komunitas & Paspor
/// ==============================================================================
class ApiService {
  // ============================================================================
  // 1. SISTEM & KESEHATAN KONEKSI (HEALTH CHECK)
  // ============================================================================

  /// Cek status koneksi server backend dan database cloud Supabase
  static Future<ApiResponse<dynamic>> checkHealth() async {
    // Memanggil endpoint /health di root server (bukan /api/v1/health)
    return ApiClient.getRoot('/health');
  }

  // ============================================================================
  // 2. AUTENTIKASI & SIMPAN TEMPAT (BE-2 · PILAR 4 & 5)
  // ============================================================================

  /// Kirim kode OTP 4-digit ke nomor WhatsApp/SMS wisatawan
  static Future<ApiResponse<dynamic>> requestOtp({required String phoneNumber}) async {
    return await ApiClient.post('/auth/request-otp', body: {
      'phone_number': phoneNumber,
    });
  }

  static bool lastVerifyIsNewUser = false;
  static bool lastVerifyProfileComplete = false;
  static bool lastVerifyHasProfileCompleteFlag = false;

  static ApiResponse<dynamic> _applyAuthSessionResponse(
    ApiResponse<dynamic> response,
  ) {
    if (response.isSuccess && response.data is Map<String, dynamic>) {
      final map = response.data as Map<String, dynamic>;
      final token = map['token']?.toString();
      if (ApiConfig.isRejectedFakeToken(token)) {
        return ApiResponse.error(
          message: 'Token autentikasi dari server tidak valid.',
          statusCode: 401,
        );
      }
      final userMap = map['user'];
      final hasExplicitTopFlag = map.containsKey('is_profile_complete');
      final hasExplicitUserFlag = userMap is Map<String, dynamic> &&
          userMap.containsKey('is_profile_complete');
      lastVerifyHasProfileCompleteFlag =
          hasExplicitTopFlag || hasExplicitUserFlag;
      final topComplete = map['is_profile_complete'] == true;
      lastVerifyIsNewUser = map['is_new_user'] == true;

      UserProfile? profile;
      if (userMap is Map<String, dynamic>) {
        profile = UserProfile.fromJson(userMap);
        if (topComplete && !profile.isProfileComplete) {
          profile = profile.copyWith(isProfileComplete: true);
        }
      }
      lastVerifyProfileComplete =
          topComplete || (profile?.isProfileComplete ?? false);
      ApiConfig.setAuthSession(token: token, user: profile);
    }
    return response;
  }

  /// Verifikasi kode OTP dan dapatkan token autentikasi JWT
  static Future<ApiResponse<dynamic>> verifyOtp({
    required String phoneNumber,
    required String otpCode,
    String? fullName,
  }) async {
    final response = await ApiClient.post('/auth/verify-otp', body: {
      'phone_number': phoneNumber,
      'otp_code': otpCode,
      if (fullName != null) 'full_name': fullName,
    });
    return _applyAuthSessionResponse(response);
  }

  /// Autentikasi menggunakan Google OIDC ID Token (Android/iOS) atau Access Token (Web) (`POST /api/v1/auth/google`)
  static Future<ApiResponse<dynamic>> loginWithGoogle({
    String? idToken,
    String? accessToken,
  }) async {
    final cleanId = (idToken ?? '').trim();
    final cleanAccess = (accessToken ?? '').trim();
    final response = await ApiClient.post('/auth/google', body: {
      if (cleanId.isNotEmpty) 'id_token': cleanId,
      if (cleanAccess.isNotEmpty) 'access_token': cleanAccess,
    });
    return _applyAuthSessionResponse(response);
  }

  /// Ambil profil wisatawan yang sedang login
  static Future<ApiResponse<dynamic>> getCurrentUser() async {
    return await ApiClient.get('/auth/me');
  }

  /// Simpan atau perbarui data diri wisatawan ke backend (PUT /api/v1/auth/profile)
  static Future<ApiResponse<dynamic>> updateProfile({
    required String fullName,
    String? origin,
    String? email,
    String? phoneNumber,
    String? emergencyContactName,
    String? emergencyContactPhone,
    bool isProfileComplete = true,
  }) async {
    final safeName = InputSecurity.sanitizePlainText(fullName, maxLength: 100);
    final safeOrigin = origin != null
        ? InputSecurity.sanitizePlainText(origin, maxLength: 120)
        : null;
    final safeEmail = email != null
        ? InputSecurity.sanitizePlainText(email, maxLength: 254)
        : null;
    final safePhone = (phoneNumber != null && phoneNumber.trim().isNotEmpty)
        ? InputSecurity.sanitizePhone(phoneNumber)
        : null;
    final safeEmergencyName = emergencyContactName != null
        ? InputSecurity.sanitizePlainText(emergencyContactName, maxLength: 100)
        : null;
    final safeEmergencyPhone = emergencyContactPhone != null
        ? InputSecurity.sanitizePhone(emergencyContactPhone)
        : null;

    final body = <String, dynamic>{
      'full_name': safeName,
      if (safeOrigin != null) 'origin': safeOrigin,
      if (safeEmail != null) 'email': safeEmail,
      if (safePhone != null && safePhone.isNotEmpty) 'phone_number': safePhone,
      if (safeEmergencyName != null)
        'emergency_contact_name': safeEmergencyName,
      if (safeEmergencyPhone != null)
        'emergency_contact_phone': safeEmergencyPhone,
      'is_profile_complete': isProfileComplete,
    };
    final response = await ApiClient.put('/auth/profile', body: body);
    if (response.isSuccess && response.data is Map<String, dynamic>) {
      final userMap = response.data as Map<String, dynamic>;
      if (userMap.containsKey('id') || userMap.containsKey('full_name')) {
        ApiConfig.setCurrentUser(UserProfile.fromJson(userMap));
      }
    }
    return response;
  }

  /// Ambil daftar destinasi yang disimpan (favorit/bookmark)
  static Future<ApiResponse<dynamic>> getSavedPlaces({String? userId}) async {
    final uid = userId ?? ApiConfig.currentUserId;
    return await ApiClient.get('/users/saved', queryParams: {'user_id': uid});
  }

  /// Toggle simpan / hapus destinasi dari daftar favorit
  static Future<ApiResponse<dynamic>> toggleSavedPlace({
    required String destinationId,
    String? userId,
  }) async {
    final cleanId = Uri.encodeComponent(destinationId.trim());
    final uid = userId ?? ApiConfig.currentUserId;
    return await ApiClient.post('/users/saved/$cleanId', body: {
      'destination_id': destinationId.trim(),
      'user_id': uid,
    });
  }

  /// Alias simpan destinasi
  static Future<ApiResponse<dynamic>> savePlace(String destinationId, {String? userId}) async {
    return await toggleSavedPlace(destinationId: destinationId, userId: userId);
  }

  /// Alias hapus destinasi dari simpanan
  static Future<ApiResponse<dynamic>> removeSavedPlace(String destinationId, {String? userId}) async {
    return await toggleSavedPlace(destinationId: destinationId, userId: userId);
  }

  /// Kirim pencabutan token langsung ke server menggunakan token yang diberikan.
  static Future<ApiResponse<dynamic>> revokeTokenOnServer({
    required String token,
    bool allDevices = false,
  }) async {
    final cleanToken = token.trim();
    if (cleanToken.isEmpty || ApiConfig.isRejectedFakeToken(cleanToken)) {
      return ApiResponse.success(message: 'Tidak ada token server untuk dicabut.');
    }
    final endpoint = allDevices ? '/auth/logout-all' : '/auth/logout';
    return await ApiClient.post(
      endpoint,
      body: const <String, dynamic>{},
      headers: <String, String>{'Authorization': 'Bearer $cleanToken'},
    );
  }

  /// Logout wisatawan dari server (mencabut JWT JTI di backend) lalu bersihkan sesi lokal.
  /// - `allDevices = false` -> `POST /api/v1/auth/logout` (keluar di perangkat ini saja)
  /// - `allDevices = true`  -> `POST /api/v1/auth/logout-all` (keluar di seluruh perangkat)
  static Future<ApiResponse<dynamic>> logoutFromServer({
    bool allDevices = false,
  }) async {
    final tokenToRevoke = ApiConfig.isAuthenticated ? ApiConfig.authToken : null;
    lastVerifyIsNewUser = false;
    lastVerifyProfileComplete = false;
    lastVerifyHasProfileCompleteFlag = false;
    ApiConfig.clearAuth();
    if (tokenToRevoke != null && tokenToRevoke.isNotEmpty) {
      return await revokeTokenOnServer(
        token: tokenToRevoke,
        allDevices: allDevices,
      );
    }
    return ApiResponse.success(message: 'Sesi lokal dibersihkan.');
  }

  /// Logout wisatawan (kompatibilitas pemanggil sinkron lama) — langsung bersihkan sesi lokal
  /// secara sinkron sambil tetap mencabut token di server secara asinkron.
  static void logout() {
    final tokenToRevoke = ApiConfig.isAuthenticated ? ApiConfig.authToken : null;
    lastVerifyIsNewUser = false;
    lastVerifyProfileComplete = false;
    lastVerifyHasProfileCompleteFlag = false;
    ApiConfig.clearAuth();
    if (tokenToRevoke != null && tokenToRevoke.isNotEmpty) {
      revokeTokenOnServer(token: tokenToRevoke, allDevices: false);
    }
  }

  /// Ajukan penghapusan akun dengan masa tenggang 7 hari (`POST /api/v1/auth/delete-account`)
  static Future<ApiResponse<dynamic>> requestAccountDeletion() async {
    return await ApiClient.post('/auth/delete-account', body: const {});
  }

  /// Batalkan pengajuan penghapusan akun selama masa tenggang 7 hari (`POST /api/v1/auth/cancel-delete-account`)
  static Future<ApiResponse<dynamic>> cancelAccountDeletion() async {
    return await ApiClient.post('/auth/cancel-delete-account', body: const {});
  }

  /// Cek status login saat ini
  static bool isAuthenticated() {
    return ApiConfig.isAuthenticated;
  }

  /// Ambil profil saat ini dari sesi memori
  static UserProfile? getProfile() {
    return ApiConfig.currentUser;
  }

  // ============================================================================
  // 3. KATALOG DESTINASI & SPASIAL (BE-1 · PILAR 2 & 7)
  // ============================================================================

  /// Ambil 20 destinasi prioritas Sumbar dengan filter spasial, kategori & destinasi baru
  static Future<ApiResponse<dynamic>> getDestinations({
    String? category,
    String? cityRegency,
    String? crowdLevel,
    String? signal,
    String? search,
    bool newlyApproved = false,
    int recentDays = 14,
    double? lat,
    double? lng,
    double? radiusKm,
  }) async {
    final params = <String, String>{};
    if (category != null && category.isNotEmpty) params['category'] = category;
    if (cityRegency != null && cityRegency.isNotEmpty) params['city'] = cityRegency;
    if (crowdLevel != null && crowdLevel.isNotEmpty) params['crowd'] = crowdLevel;
    if (signal != null && signal.isNotEmpty) params['signal'] = signal;
    if (search != null && search.isNotEmpty) params['q'] = search;
    if (newlyApproved) {
      params['newly_approved'] = 'true';
      params['recent_days'] = recentDays.toString();
    }
    if (lat != null && lng != null) {
      params['lat'] = lat.toString();
      params['lng'] = lng.toString();
    }
    if (radiusKm != null && radiusKm > 0) {
      params['radius_km'] = radiusKm.toString();
    }

    return await ApiClient.get('/destinations', queryParams: params);
  }

  /// Ambil setelan radius notifikasi & penemuan destinasi aktif dari server (default 100 km).
  static Future<double> getDiscoveryRadiusKm({double fallback = 100.0}) async {
    try {
      final res = await ApiClient.get('/settings/discovery-radius');
      if (res.isSuccess && res.data is Map<String, dynamic>) {
        final raw = (res.data as Map<String, dynamic>)['discovery_radius_km'];
        if (raw is num && raw.isFinite && raw > 0) {
          return raw.toDouble().clamp(10.0, 500.0).toDouble();
        }
      }
    } catch (_) {
      // Gunakan fallback saat luring atau mock tanpa endpoint settings.
    }
    return fallback;
  }

  /// Ambil detail destinasi, 5 indikator medan, tips, dan tarif Perda
  static Future<ApiResponse<dynamic>> getDestinationDetail(
    String idOrSlug, {
    double? userLat,
    double? userLng,
  }) async {
    final params = <String, String>{};
    if (userLat != null && userLng != null) {
      params['lat'] = userLat.toString();
      params['lng'] = userLng.toString();
    }
    return await ApiClient.get('/destinations/$idOrSlug', queryParams: params);
  }

  /// Unduh paket destinasi offline (Mode Zero-Signal / Offline Pocket)
  static Future<ApiResponse<dynamic>> getOfflineBundle({
    String? category,
    String? city,
  }) async {
    final params = <String, String>{};
    if (category != null) params['category'] = category;
    if (city != null) params['city'] = city;
    return await ApiClient.get('/destinations/offline-bundle', queryParams: params);
  }

  // ============================================================================
  // 4. TUR VIRTUAL 360° IMERSIF & 4 PIN INTERAKTIF (BE-1 · PILAR 1)
  // ============================================================================

  /// Ambil seluruh panorama 360° (Aerial & Ground) beserta 4 Pin untuk destinasi
  static Future<ApiResponse<dynamic>> getScenes360(String destinationId) async {
    return await ApiClient.get('/scenes-360/$destinationId');
  }

  /// Ambil detail scene 360° tertentu beserta hotspot-nya
  static Future<ApiResponse<dynamic>> getSceneDetail(String sceneId) async {
    return await ApiClient.get('/scenes-360/detail/$sceneId');
  }

  // ============================================================================
  // 5. NAVIGASI CERDAS AMAP: SHUNLU, PETA MIKRO & AUDIO GPS (BE-1 · PILAR 2)
  // ============================================================================

  /// Pencarian titik singgah searah rute ("Shunlu") dengan kalkulasi detour menit
  static Future<ApiResponse<dynamic>> searchShunlu({
    required double lat,
    required double lng,
    String? category, // rm_padang, spbu, masjid_bersih, atm, bengkel
    double radiusKm = 10.0,
  }) async {
    return await ApiClient.get('/spatial/shunlu', queryParams: {
      'lat': lat.toString(),
      'lng': lng.toString(),
      if (category != null) 'category': category,
      'radius': radiusKm.toString(),
    });
  }

  /// Ambil data peta mikro pejalan kaki kawasan (gerbang, toilet, foto, rute)
  static Future<ApiResponse<dynamic>> getMicroMap(String destinationId) async {
    return await ApiClient.get('/spatial/micro-map/$destinationId');
  }

  /// Pemicu audio narasi cerita budaya otomatis berbasis radius GPS (<= 15 meter)
  static Future<ApiResponse<dynamic>> triggerGpsAudio({
    required String destinationId,
    required double userLat,
    required double userLng,
  }) async {
    return await ApiClient.post('/spatial/audio-guide', body: {
      'destination_id': destinationId,
      'user_lat': userLat,
      'user_lng': userLng,
    });
  }

  // ============================================================================
  // 6. MITRA NAGARI MINANGKABAU (BE-2 · PILAR 5)
  // ============================================================================

  /// Ambil katalog 5 kategori mitra nagari Minang dengan filter level pedas 0–5
  static Future<ApiResponse<dynamic>> getPartners({
    String? category, // Homestay Rumah Gadang, Kuliner Halal, Transport & Perahu, dll.
    int? spicyLevel,  // 0-5
    String? nagari,
  }) async {
    final params = <String, String>{};
    if (category != null && category.isNotEmpty) params['category'] = category;
    if (spicyLevel != null) params['spicy_level'] = spicyLevel.toString();
    if (nagari != null && nagari.isNotEmpty) params['nagari'] = nagari;

    return await ApiClient.get('/partners', queryParams: params);
  }

  /// Ambil detail spesifik mitra nagari berdasarkan ID
  static Future<ApiResponse<dynamic>> getPartnerDetail(String partnerId) async {
    return await ApiClient.get('/partners/$partnerId');
  }

  // ============================================================================
  // 7. ITINERARY 7 HARI & AUTO-GENERATOR (BE-2 · PILAR 4)
  // ============================================================================

  /// Ambil daftar rencana perjalanan milik wisatawan
  static Future<ApiResponse<dynamic>> getItineraries({String userId = 'usr-001'}) async {
    return await ApiClient.get('/itineraries', queryParams: {'user_id': userId});
  }

  /// Ambil detail lengkap satu rencana perjalanan beserta rincian per jam
  static Future<ApiResponse<dynamic>> getItineraryDetail(String itineraryId) async {
    return await ApiClient.get('/itineraries/$itineraryId');
  }

  /// Buat rencana perjalanan otomatis cerdas berdasarkan preferensi rombongan
  static Future<ApiResponse<dynamic>> generateAutoItinerary({
    required int totalDays,
    required String arrivalPoint, // BIM / Darat
    required String groupProfile, // keluarga, petualang, budaya, kuliner
    String userId = 'usr-001',
  }) async {
    return await ApiClient.post('/itineraries/generate', body: {
      'total_days': totalDays,
      'arrival_point': arrivalPoint,
      'group_profile': groupProfile,
      'user_id': userId,
    });
  }

  /// Simpan atau perbarui rencana perjalanan
  static Future<ApiResponse<dynamic>> saveItinerary(Map<String, dynamic> itinerary) async {
    return await ApiClient.post('/itineraries/save', body: itinerary);
  }

  // ============================================================================
  // 8. PRIVATE GROUP ROOM, VOTING & RADAR ROMBONGAN (BE-2 · PILAR 4)
  // ============================================================================

  /// Buat ruang rombongan baru via kode/link WhatsApp
  static Future<ApiResponse<dynamic>> createGroupRoom({
    required String title,
    String leaderId = 'usr-001',
    String? leaderPhone,
    String? leaderName,
  }) async {
    return await ApiClient.post('/groups/create', body: {
      'title': title,
      'leader_id': leaderId,
      'leader_phone': leaderPhone ?? '6281211112222',
      'leader_name': leaderName ?? 'Leader Rombongan',
    });
  }

  /// Ambil data ruang rombongan & daftar anggota berdasarkan kode ruang
  static Future<ApiResponse<dynamic>> getGroupRoom(String roomCode) async {
    return await ApiClient.get('/groups/$roomCode');
  }

  /// Gabung ke ruang rombongan yang dibagikan via link WhatsApp
  static Future<ApiResponse<dynamic>> joinGroupRoom({
    required String roomCode,
    required String userId,
    required String fullName,
    required String phoneNumber,
  }) async {
    return await ApiClient.post('/groups/join', body: {
      'room_code': roomCode,
      'user_id': userId,
      'full_name': fullName,
      'phone_number': phoneNumber,
    });
  }

  /// Lakukan voting live destinasi/homestay bersama rombongan
  static Future<ApiResponse<dynamic>> submitGroupVote({
    required String roomCode,
    required String userId,
    required String destinationId,
    required String voteType, // upvote / downvote
  }) async {
    return await ApiClient.post('/groups/vote', body: {
      'room_code': roomCode,
      'user_id': userId,
      'destination_id': destinationId,
      'vote_type': voteType,
    });
  }

  /// Ambil rekapitulasi hasil voting destinasi rombongan
  static Future<ApiResponse<dynamic>> getGroupVotes(String roomCode) async {
    return await ApiClient.get('/groups/$roomCode/votes');
  }

  /// Kirim sinyal ping lokasi GPS anggota rombongan (Radar Lapangan)
  static Future<ApiResponse<dynamic>> pingGroupRadar({
    required String roomCode,
    required String userId,
    required double latitude,
    required double longitude,
    required String memberName,
  }) async {
    return await ApiClient.post('/groups/radar/ping', body: {
      'room_code': roomCode,
      'user_id': userId,
      'latitude': latitude,
      'longitude': longitude,
      'member_name': memberName,
    });
  }

  /// Ambil feed radar posisi seluruh anggota rombongan
  static Future<ApiResponse<dynamic>> getGroupRadar(String roomCode) async {
    return await ApiClient.get('/groups/$roomCode/radar');
  }

  // ============================================================================
  // 9. ESCROW, QUICK BOOKING & E-TICKET QR (BE-2 · PILAR 5)
  // ============================================================================

  /// Buat pemesanan baru (dana ditahan di Escrow Rekening Bersama)
  static Future<ApiResponse<dynamic>> createBooking({
    required String partnerId,
    String userId = 'usr-001',
    required double totalAmount,
    String currency = 'IDR', // IDR / MYR
  }) async {
    return await ApiClient.post('/escrow/bookings', body: {
      'partner_id': partnerId,
      'user_id': userId,
      'total_amount': totalAmount,
      'currency': currency,
    });
  }

  /// Buat pemesanan baru dari payload Map/Json
  static Future<ApiResponse<dynamic>> createBookingFromMap(Map<String, dynamic> payload) async {
    return await ApiClient.post('/escrow/bookings', body: payload);
  }

  /// Ambil string kode QR E-Ticket resmi setelah dikonfirmasi mitra
  static Future<ApiResponse<dynamic>> getTicketQR(String bookingId) async {
    return await ApiClient.get('/bookings/$bookingId/ticket-qr');
  }

  /// Pindai QR tiket oleh Mitra Nagari saat tamu tiba untuk mencairkan saldo Escrow
  static Future<ApiResponse<dynamic>> scanRedeemEscrow({
    required String qrCodeTicket,
    required String partnerId,
  }) async {
    return await ApiClient.post('/escrow/scan-redeem', body: {
      'qr_code_ticket': qrCodeTicket,
      'partner_id': partnerId,
    });
  }

  /// Simulasi balasan WhatsApp Mitra: '1' untuk Terima atau '0' untuk Tolak
  static Future<ApiResponse<dynamic>> simulateWaWebhook({
    required String bookingId,
    required String partnerPhone,
    required String action, // "1" = Terima & Terbitkan QR, "0" = Tolak & Refund
    String currency = 'IDR',
  }) async {
    return await ApiClient.post('/bookings/wa-webhook', body: {
      'booking_id': bookingId,
      'partner_phone': partnerPhone,
      'action': action,
      'currency': currency,
    });
  }

  // ============================================================================
  // 10. KOMUNITAS & SHARED TRIPS (BE-2 · PILAR 6)
  // ============================================================================

  /// Upload dokumen KYC Penyelenggara Open Trip (foto KTP atau Lisensi Pemandu)
  /// ke backend (`POST /api/v1/community/open-trip/kyc/upload`) yang meneruskan ke Supabase Storage / private storage.
  static Future<ApiResponse<dynamic>> uploadOpenTripKycDocument({
    required List<int> bytes,
    required String fileName,
    required String docType, // "ktp" | "license"
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.postMultipart(
      '/community/open-trip/kyc/upload',
      fileField: 'file',
      fileBytes: bytes,
      fileName: fileName,
      fields: {
        'doc_type': docType,
        if (uid.isNotEmpty) 'user_id': uid,
      },
    );
  }

  /// Pasang ajakan tebengan / patungan sewa mobil (Board Cari Barengan / Open Trip)
  static Future<ApiResponse<dynamic>> createSharedTrip({
    required String title,
    required String destinationRoute,
    required DateTime departureDate,
    required int availableSeats,
    required double costPerPerson,
    required String contactWa,
    String? destinationId,
    String? category,
    String? userId,
    String? meetingPointName,
    String? meetingPointAddress,
    double? meetingPointLat,
    double? meetingPointLng,
    String? googleMapsUrl,
    String? duration,
    String? difficultyLevel,
    String? coverUrl,
    List<String>? includes,
    List<String>? excludes,
    List<Map<String, dynamic>>? offlineRules,
    String? hostName,
    String? hostSocialMedia,
    String? hostExperience,
    String? hostLicenseNumber,
    String? ktpPhotoUrl,
    String? licensePhotoUrl,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.post('/community/shared-trips', body: {
      'user_id': uid,
      'title': title,
      if (destinationId != null && destinationId.isNotEmpty)
        'destination_id': destinationId,
      if (category != null && category.isNotEmpty) 'category': category,
      'destination_route': destinationRoute,
      'departure_date': departureDate.toUtc().toIso8601String(),
      'available_seats': availableSeats,
      'cost_per_person': costPerPerson,
      'contact_wa': contactWa,
      if (meetingPointName != null && meetingPointName.isNotEmpty)
        'meeting_point_name': meetingPointName,
      if (meetingPointAddress != null && meetingPointAddress.isNotEmpty)
        'meeting_point_address': meetingPointAddress,
      if (meetingPointLat != null) 'meeting_point_lat': meetingPointLat,
      if (meetingPointLng != null) 'meeting_point_lng': meetingPointLng,
      if (googleMapsUrl != null && googleMapsUrl.isNotEmpty)
        'google_maps_url': googleMapsUrl,
      if (duration != null && duration.isNotEmpty) 'duration': duration,
      if (difficultyLevel != null && difficultyLevel.isNotEmpty)
        'difficulty_level': difficultyLevel,
      if (coverUrl != null && coverUrl.isNotEmpty) 'cover_url': coverUrl,
      if (includes != null && includes.isNotEmpty) 'includes': includes,
      if (excludes != null && excludes.isNotEmpty) 'excludes': excludes,
      if (offlineRules != null && offlineRules.isNotEmpty)
        'offline_rules': offlineRules,
      if (hostName != null && hostName.isNotEmpty) 'host_name': hostName,
      if (hostSocialMedia != null && hostSocialMedia.isNotEmpty)
        'host_social_media': hostSocialMedia,
      if (hostExperience != null && hostExperience.isNotEmpty)
        'host_experience': hostExperience,
      if (hostLicenseNumber != null && hostLicenseNumber.isNotEmpty)
        'host_license_number': hostLicenseNumber,
      if (ktpPhotoUrl != null && ktpPhotoUrl.isNotEmpty)
        'ktp_photo_url': ktpPhotoUrl,
      if (licensePhotoUrl != null && licensePhotoUrl.isNotEmpty)
        'license_photo_url': licensePhotoUrl,
    });
  }

  /// Ambil daftar tebengan / cari barengan yang tersedia
  /// Jika pengguna sedang login (atau `userId` diberikan), kirim `?user_id=<uid>`
  /// untuk menyinkronkan status pendaftaran & E-Ticket pembayaran Escrow user.
  static Future<ApiResponse<dynamic>> getSharedTrips({String? userId}) async {
    final uid = (userId ?? (ApiConfig.isAuthenticated ? ApiConfig.currentUserId : '')).trim();
    return await ApiClient.get(
      '/community/shared-trips',
      queryParams: uid.isNotEmpty ? {'user_id': uid} : null,
    );
  }

  /// Gabung ke Open Trip dan kurangi sisa kuota kursi secara live
  static Future<ApiResponse<dynamic>> joinSharedTrip({
    required String tripId,
    String? userId,
    String? fullName,
    String? phoneNumber,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    final resolvedName = (fullName != null && fullName.trim().isNotEmpty)
        ? fullName.trim()
        : ApiConfig.currentUserName;
    final resolvedPhone = (phoneNumber != null && phoneNumber.trim().isNotEmpty)
        ? phoneNumber.trim()
        : ApiConfig.currentUserPhone;
    return await ApiClient.post(
      '/community/shared-trips/$tripId/join',
      body: {
        'user_id': uid,
        'full_name': resolvedName,
        'phone_number': resolvedPhone,
      },
    );
  }

  /// Ambil rundown resmi, usulan peserta, dan daftar peserta terdaftar untuk Open Trip
  static Future<ApiResponse<dynamic>> getOpenTripRundown(String tripId) async {
    return await ApiClient.get('/community/shared-trips/$tripId/rundown');
  }

  /// Perbarui seluruh rundown resmi Open Trip (khusus Host)
  static Future<ApiResponse<dynamic>> updateOpenTripRundown({
    required String tripId,
    required List<Map<String, dynamic>> rundown,
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.put(
      '/community/shared-trips/$tripId/rundown',
      body: {
        'user_id': uid,
        'rundown': rundown,
      },
    );
  }

  /// Ambil daftar kategori dinamis dari tabel master `categories` (module_type: destination | trip_readiness | trip_packing)
  static Future<ApiResponse<dynamic>> getCommunityCategories(String moduleType) async {
    return await ApiClient.get(
      '/community/categories?module_type=${Uri.encodeQueryComponent(moduleType)}',
    );
  }

  /// Ambil daftar nama kategori Open Trip dinamis dari tabel `categories` (`module_type=destination`).
  static Future<List<String>> getOpenTripCategories() async {
    final response = await getCommunityCategories('destination');
    if (!response.isSuccess || response.data is! Map<String, dynamic>) {
      return <String>[];
    }
    final rawList = (response.data as Map<String, dynamic>)['categories'];
    if (rawList is! List) return <String>[];
    final seen = <String>{};
    final names = <String>[];
    for (final item in rawList) {
      if (item is Map<String, dynamic>) {
        final name = (item['name'] ?? '').toString().trim();
        if (name.isNotEmpty && seen.add(name.toLowerCase())) {
          names.add(name);
        }
      }
    }
    return names;
  }

  /// Ambil daftar Kesiapan Trip resmi dari Host
  static Future<ApiResponse<dynamic>> getOpenTripReadiness(String tripId) async {
    return await ApiClient.get('/community/shared-trips/$tripId/readiness');
  }

  /// Perbarui seluruh daftar Kesiapan Trip (khusus Host)
  static Future<ApiResponse<dynamic>> updateOpenTripReadiness({
    required String tripId,
    required List<Map<String, dynamic>> items,
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.put(
      '/community/shared-trips/$tripId/readiness',
      body: {
        'user_id': uid,
        'items': items,
      },
    );
  }

  /// Ambil daftar Barang Bawaan, centang & status bukti peserta, serta rekap peserta (khusus Host)
  static Future<ApiResponse<dynamic>> getOpenTripPacking(
    String tripId, {
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    final query = uid.isNotEmpty ? '?user_id=${Uri.encodeQueryComponent(uid)}' : '';
    return await ApiClient.get('/community/shared-trips/$tripId/packing$query');
  }

  /// Perbarui daftar Barang Bawaan resmi Open Trip (khusus Host; upsert mempertahankan centang peserta lama)
  static Future<ApiResponse<dynamic>> updateOpenTripPacking({
    required String tripId,
    required List<Map<String, dynamic>> items,
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.put(
      '/community/shared-trips/$tripId/packing',
      body: {
        'user_id': uid,
        'items': items,
      },
    );
  }

  /// Centang / lepas centang 1 item barang bawaan (khusus Peserta Terdaftar)
  static Future<ApiResponse<dynamic>> toggleOpenTripPackingCheck({
    required String tripId,
    required String itemId,
    required bool isPacked,
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.put(
      '/community/shared-trips/$tripId/packing/checks',
      body: {
        'user_id': uid,
        'item_id': itemId,
        'is_packed': isPacked,
      },
    );
  }

  /// Konfirmasi & kunci bukti kelengkapan barang bawaan (khusus Peserta Terdaftar)
  static Future<ApiResponse<dynamic>> confirmOpenTripPacking({
    required String tripId,
    String? userId,
    String? fullName,
    String? disclaimerText,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    final resolvedName = (fullName != null && fullName.trim().isNotEmpty)
        ? fullName.trim()
        : ApiConfig.currentUserName;
    return await ApiClient.post(
      '/community/shared-trips/$tripId/packing/confirm',
      body: {
        'user_id': uid,
        'full_name': resolvedName,
        if (disclaimerText != null && disclaimerText.trim().isNotEmpty)
          'disclaimer_text': disclaimerText.trim(),
      },
    );
  }

  /// Ajukan usulan rundown baru oleh peserta terdaftar
  static Future<ApiResponse<dynamic>> proposeOpenTripRundown({
    required String tripId,
    required String time,
    required String activity,
    String location = '',
    String notes = '',
    String? userId,
    String? proposerName,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    final resolvedName = (proposerName != null && proposerName.trim().isNotEmpty)
        ? proposerName.trim()
        : ApiConfig.currentUserName;
    return await ApiClient.post(
      '/community/shared-trips/$tripId/rundown/proposals',
      body: {
        'user_id': uid,
        'proposer_name': resolvedName,
        'time': time,
        'activity': activity,
        'location': location,
        'notes': notes,
      },
    );
  }

  /// Setujui atau tolak usulan rundown peserta (khusus Host)
  static Future<ApiResponse<dynamic>> reviewOpenTripRundownProposal({
    required String tripId,
    required String proposalId,
    required String action,
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.post(
      '/community/shared-trips/$tripId/rundown/proposals/$proposalId/review',
      body: {
        'user_id': uid,
        'action': action,
      },
    );
  }

  /// Hapus Open Trip milik Host (pembuat trip)
  static Future<ApiResponse<dynamic>> deleteSharedTrip({
    required String tripId,
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.delete(
      '/community/shared-trips/$tripId',
      queryParams: {'user_id': uid},
      body: {'user_id': uid},
    );
  }

  /// Buat transaksi pembayaran Escrow Open Trip (Checkout -> PENDING_PAYMENT)
  static Future<ApiResponse<dynamic>> createOpenTripPayment({
    required String tripId,
    int seats = 1,
    String paymentMethod = 'QRIS',
    String? userId,
    String? fullName,
    String? phoneNumber,
    String? emergencyContact,
    String? specialNotes,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    final resolvedName = (fullName != null && fullName.trim().isNotEmpty)
        ? fullName.trim()
        : ApiConfig.currentUserName;
    final resolvedPhone = (phoneNumber != null && phoneNumber.trim().isNotEmpty)
        ? phoneNumber.trim()
        : ApiConfig.currentUserPhone;
    final trimmedEmergency = emergencyContact?.trim() ?? '';
    final trimmedNotes = specialNotes?.trim() ?? '';
    return await ApiClient.post(
      '/community/shared-trips/$tripId/payments',
      body: {
        'user_id': uid,
        'full_name': resolvedName,
        'phone_number': resolvedPhone,
        if (trimmedEmergency.isNotEmpty) 'emergency_contact': trimmedEmergency,
        if (trimmedNotes.isNotEmpty) 'special_notes': trimmedNotes,
        'seats': seats,
        'payment_method': paymentMethod,
      },
    );
  }

  /// Konfirmasi pembayaran Open Trip (Simulasi -> ESCROW_LOCKED & kurangi kursi)
  static Future<ApiResponse<dynamic>> confirmOpenTripPayment({
    required String tripId,
    required String paymentId,
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.post(
      '/community/shared-trips/$tripId/payments/$paymentId/confirm',
      body: {
        'user_id': uid,
      },
    );
  }

  /// Validasi QR E-Ticket & cairkan dana Escrow oleh Host (ESCROW_LOCKED -> RELEASED)
  static Future<ApiResponse<dynamic>> redeemOpenTripEscrow({
    required String tripId,
    required String paymentId,
    required String qrTicketCode,
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.post(
      '/community/shared-trips/$tripId/payments/$paymentId/redeem',
      body: {
        'user_id': uid,
        'qr_ticket_code': qrTicketCode.trim(),
      },
    );
  }

  /// Batalkan pembayaran & ajukan Refund Open Trip (ESCROW_LOCKED/PENDING -> REFUNDED)
  static Future<ApiResponse<dynamic>> refundOpenTripPayment({
    required String tripId,
    required String paymentId,
    String reason = '',
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.post(
      '/community/shared-trips/$tripId/payments/$paymentId/refund',
      body: {
        'user_id': uid,
        if (reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
  }

  /// Ambil daftar transaksi pembayaran & ledger Escrow Open Trip
  static Future<ApiResponse<dynamic>> getOpenTripPayments(
    String tripId, {
    String? userId,
  }) async {
    final params = <String, String>{};
    if (userId != null && userId.trim().isNotEmpty) {
      params['user_id'] = userId.trim();
    }
    return await ApiClient.get(
      '/community/shared-trips/$tripId/payments',
      queryParams: params.isNotEmpty ? params : null,
    );
  }

  /// Lapor kedatangan Host di titik lokasi wisata (GPS <= 200m) -> PENDING_PARTICIPANT_CONFIRM
  static Future<ApiResponse<dynamic>> submitHostArrivalReport({
    required String tripId,
    required double latitude,
    required double longitude,
    required String notes,
    String photoUrl = '',
    String? userId,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    return await ApiClient.post(
      '/community/shared-trips/$tripId/host-arrival',
      body: {
        'user_id': uid,
        'latitude': latitude,
        'longitude': longitude,
        'notes': notes.trim(),
        'photo_url': photoUrl.trim(),
      },
    );
  }

  /// Konfirmasi kehadiran Host oleh minimal 1 peserta ESCROW_LOCKED -> cairkan 100% dana Escrow
  static Future<ApiResponse<dynamic>> confirmHostArrival({
    required String tripId,
    String? userId,
    String? fullName,
  }) async {
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : ApiConfig.currentUserId;
    final resolvedName = (fullName != null && fullName.trim().isNotEmpty)
        ? fullName.trim()
        : ApiConfig.currentUserName;
    return await ApiClient.post(
      '/community/shared-trips/$tripId/confirm-host-arrival',
      body: {
        'user_id': uid,
        if (resolvedName.isNotEmpty) 'full_name': resolvedName,
      },
    );
  }

  /// Ambil status laporan kedatangan Host, koordinat target, dan ringkasan Escrow trip
  static Future<ApiResponse<dynamic>> getHostArrivalStatus(String tripId) async {
    return await ApiClient.get('/community/shared-trips/$tripId/host-arrival');
  }

  // ============================================================================
  // 10b. OPEN TRIP / SHARED TRIPS DETAIL & MANAGEMENT (BE-2 · PILAR 6)
  // ============================================================================

  /// Ambil detail Open Trip beserta daftar peserta terdaftar
  /// GET /api/v1/community/shared-trips/:id
  static Future<ApiResponse<dynamic>> getSharedTripDetail(String tripId) async {
    return await ApiClient.get('/community/shared-trips/$tripId');
  }

  /// Perbarui Open Trip oleh Host
  /// PUT /api/v1/community/shared-trips/:id
  static Future<ApiResponse<dynamic>> updateSharedTrip({
    required String tripId,
    required String userId,
    required String title,
    String? destinationId,
    required DateTime departureDate,
    required int availableSeats,
    double? costPerPerson,
    required String contactWa,
    String? meetingPointName,
    String? meetingPointAddress,
    double? meetingPointLat,
    double? meetingPointLng,
    String? googleMapsUrl,
    String? duration,
    String? difficultyLevel,
    List<String>? includes,
    List<String>? excludes,
  }) async {
    final cleanDestId = (destinationId ?? '').trim();
    final body = <String, dynamic>{
      'user_id': userId,
      'title': title,
      if (cleanDestId.isNotEmpty && !cleanDestId.startsWith('custom_'))
        'destination_id': cleanDestId,
      'departure_date': departureDate.toUtc().toIso8601String(),
      'available_seats': availableSeats,
      if (costPerPerson != null) 'cost_per_person': costPerPerson,
      'contact_wa': contactWa,
      if (meetingPointName != null) 'meeting_point_name': meetingPointName,
      if (meetingPointAddress != null)
        'meeting_point_address': meetingPointAddress,
      if (meetingPointLat != null) 'meeting_point_lat': meetingPointLat,
      if (meetingPointLng != null) 'meeting_point_lng': meetingPointLng,
      if (googleMapsUrl != null) 'google_maps_url': googleMapsUrl,
      if (duration != null) 'duration': duration,
      if (difficultyLevel != null) 'difficulty_level': difficultyLevel,
      if (includes != null) 'includes': includes,
      if (excludes != null) 'excludes': excludes,
    };
    return await ApiClient.put('/community/shared-trips/$tripId', body: body);
  }

  /// Kirim rating & ulasan resmi untuk Penyelenggara (Host) setelah Escrow RELEASED
  /// POST /api/v1/community/shared-trips/:id/organizer-review
  static Future<ApiResponse<dynamic>> submitOrganizerReview({
    required String tripId,
    required int rating,
    String comment = '',
    List<String> tags = const [],
    String? userId,
    String? reviewerName,
  }) async {
    final uid = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : ApiConfig.currentUserId;
    final name = (reviewerName != null && reviewerName.trim().isNotEmpty)
        ? reviewerName.trim()
        : ApiConfig.currentUserName;
    return await ApiClient.post(
      '/community/shared-trips/$tripId/organizer-review',
      body: {
        'user_id': uid,
        if (name.isNotEmpty) 'reviewer_name': name,
        'rating': rating,
        'comment': comment.trim(),
        'tags': tags,
      },
    );
  }

  /// Ambil daftar ulasan & ringkasan rating Penyelenggara (Host)
  /// GET /api/v1/community/organizers/:user_id/reviews
  static Future<ApiResponse<dynamic>> getOrganizerReviews(
    String organizerUserId,
  ) async {
    return await ApiClient.get(
      '/community/organizers/${organizerUserId.trim()}/reviews',
    );
  }

  // ============================================================================
  // 11. GAMIFIKASI: PASPOR DIGITAL MINANG & SERTIFIKAT (BE-2 · PILAR 6)
  // ============================================================================

  /// Ambil daftar spot ikonik aktif pilihan Admin untuk Paspor Digital
  static Future<ApiResponse<dynamic>> getPassportSpots() async {
    return await ApiClient.get('/gamification/spots');
  }

  /// Lakukan stempel check-in GPS valid (radius <= 200m Anti-Fake GPS)
  static Future<ApiResponse<dynamic>> checkInPassport({
    required String destinationId,
    required double latitude,
    required double longitude,
    String? userId,
  }) async {
    final effectiveUserId = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : ApiConfig.currentUserId;
    return await ApiClient.post('/gamification/checkin', body: {
      'user_id': effectiveUserId,
      'destination_id': destinationId,
      'latitude': latitude,
      'longitude': longitude,
    });
  }

  /// Ambil rekap stempel paspor digital milik wisatawan (0/10 s.d. 10/10)
  static Future<ApiResponse<dynamic>> getUserPassport({String? userId}) async {
    final effectiveUserId = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : ApiConfig.currentUserId;
    return await ApiClient.get(
      '/gamification/passport',
      queryParams: {'user_id': effectiveUserId},
    );
  }

  /// Klaim / terbitkan Sertifikat Digital Resmi Gubernur Sumatera Barat (persisten DB)
  static Future<ApiResponse<dynamic>> generateGovernorCertificate({
    String? userId,
    String? fullName,
  }) async {
    final effectiveUserId = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : ApiConfig.currentUserId;
    final effectiveName = (fullName != null && fullName.trim().isNotEmpty)
        ? fullName.trim()
        : ApiConfig.currentUserName;
    return await ApiClient.post('/gamification/certificate', body: {
      'user_id': effectiveUserId,
      'full_name': effectiveName,
    });
  }

  /// Ambil Sertifikat Digital Resmi Gubernur Sumatera Barat jika sudah terbit
  static Future<ApiResponse<dynamic>> getGovernorCertificate({String? userId}) async {
    final effectiveUserId = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : ApiConfig.currentUserId;
    return await ApiClient.get(
      '/gamification/certificate',
      queryParams: {'user_id': effectiveUserId},
    );
  }

  /// Ambil papan peringkat penjelajah Paspor Digital langsung dari database
  static Future<ApiResponse<dynamic>> getGamificationLeaderboard({int limit = 20}) async {
    return await ApiClient.get(
      '/gamification/leaderboard',
      queryParams: {'limit': limit.toString()},
    );
  }

  /// URL halaman cetak/PDF resmi Sertifikat Digital Gubernur Sumatera Barat
  static String getGovernorCertificateDownloadUrl({String? userId}) {
    final effectiveUserId = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : ApiConfig.currentUserId;
    return '${ApiConfig.baseUrl}/gamification/certificate/download?user_id=${Uri.encodeQueryComponent(effectiveUserId)}';
  }

  /// Ambil daftar riwayat Jejak WISGO milik akun wisatawan (BE-2)
  /// GET /api/v1/gamification/trips?user_id=<uid>
  static Future<ApiResponse<dynamic>> getGamificationTrips({String? userId}) async {
    final uid = userId ?? ApiConfig.currentUserId;
    return await ApiClient.get('/gamification/trips', queryParams: {'user_id': uid});
  }

  /// Catat / Generate Share Card Jejak WISGO (BE-2)
  /// POST /api/v1/gamification/share-card
  static Future<ApiResponse<dynamic>> createShareCard({
    String? userId,
    required String tripId,
    required String mode, // 'transparent_sticker' | 'full_card'
    required String caption,
  }) async {
    final uid = userId ?? ApiConfig.currentUserId;
    return await ApiClient.post('/gamification/share-card', body: {
      'user_id': uid,
      'trip_id': tripId,
      'mode': mode,
      'caption': caption,
    });
  }

  /// Ambil daftar misi tantangan (Challenges) beserta progres & status klaim user
  /// GET /api/v1/gamification/challenges?user_id=<uid>
  static Future<ApiResponse<dynamic>> getChallenges({String? userId}) async {
    final uid = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : ApiConfig.currentUserId;
    return await ApiClient.get(
      '/gamification/challenges',
      queryParams: {'user_id': uid},
    );
  }

  /// Ajukan klaim hadiah tantangan oleh wisatawan setelah progres terpenuhi
  /// POST /api/v1/gamification/challenges/:id/claim
  static Future<ApiResponse<dynamic>> claimChallengeReward({
    required String challengeId,
    String? userId,
  }) async {
    final uid = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : ApiConfig.currentUserId;
    return await ApiClient.post(
      '/gamification/challenges/${Uri.encodeComponent(challengeId)}/claim',
      body: {'user_id': uid},
    );
  }

  /// Ambil konfigurasi tingkatan (Adventurer Levels) dinamis dari server
  /// GET /api/v1/gamification/levels
  static Future<ApiResponse<dynamic>> getAdventurerLevels() async {
    return await ApiClient.get('/gamification/levels');
  }

  /// Ambil daftar template Share Card / Stiker Transparan Jejak WISGO dari server
  /// GET /api/v1/gamification/share-templates
  static Future<ApiResponse<dynamic>> getShareTemplates() async {
    return await ApiClient.get('/gamification/share-templates');
  }

  // ============================================================================
  // 12. BUDAYA, JALUR EKSTREM & ANTI-PUNGLI (BE-1 · PILAR 1, 3, 7)
  // ============================================================================

  /// Ambil leaderboard ranking destinasi berdasarkan perilaku nyata (Gaode Guide)
  static Future<ApiResponse<dynamic>> getCultureRankings() async {
    return await ApiClient.get('/culture/rankings');
  }

  /// Ambil kamus saku frasa bahasa Minang & etika tutur Kato Nan Ampek
  static Future<ApiResponse<dynamic>> getMinangPhrases() async {
    return await ApiClient.get('/culture/phrases');
  }

  /// Ambil kalender acara adat & jadwal Hari Pakan Nagari
  static Future<ApiResponse<dynamic>> getCulturalEvents() async {
    return await ApiClient.get('/culture/events');
  }

  /// Ambil status pantauan jalur ekstrem (Sitinjau Lauik, Lembah Anai, Kelok 9)
  static Future<ApiResponse<dynamic>> getHazardAlerts() async {
    return await ApiClient.get('/hazards/alerts');
  }

  /// Kirim sinyal darurat SOS GPS bergeolokasi
  static Future<ApiResponse<dynamic>> sendSosSignal({
    required double userLat,
    required double userLng,
    required String emergencyType, // medis, kecelakaan, bencana, tersesat
    required String notes,
    String userId = 'usr-001',
  }) async {
    return await ApiClient.post('/sos/signal', body: {
      'user_id': userId,
      'latitude': userLat,
      'longitude': userLng,
      'emergency_type': emergencyType,
      'notes': notes,
    });
  }

  /// Laporkan pungutan liar (pungli) / fasilitas rusak anonim ke Satgas Saber Pungli
  static Future<ApiResponse<dynamic>> reportPungli({
    required String destinationId,
    required String incidentType,
    required double officialPrice,
    required double overchargeAmount,
    required String description,
    required double latitude,
    required double longitude,
    String photoEvidence = 'https://wisgo.sumbarprov.go.id/evidence/demo.jpg',
  }) async {
    return await ApiClient.post('/pungli/report', body: {
      'destination_id': destinationId,
      'incident_type': incidentType,
      'official_perda_price_idr': officialPrice,
      'overcharge_amount_idr': overchargeAmount,
      'photo_evidence': photoEvidence,
      'latitude': latitude,
      'longitude': longitude,
      'description': description,
    });
  }

  /// Verifikasi keaslian Plang Smart QR Fisik di lokasi wisata
  static Future<ApiResponse<dynamic>> verifyQRPlacard(String qrCode) async {
    return await ApiClient.get('/pungli/verify-qr/$qrCode');
  }

  // ============================================================================
  // 13. ULASAN & KONDISI NYATA DESTINASI (BE-2 · destination_reviews)
  // ============================================================================

  /// Ambil daftar ulasan publik & kondisi lapangan untuk satu destinasi
  static Future<ApiResponse<dynamic>> getDestinationReviews(String destinationId) async {
    final cleanId = Uri.encodeComponent(destinationId.trim());
    return await ApiClient.get('/destinations/$cleanId/reviews');
  }

  /// Kirim ulasan destinasi baru (rating 1-5, min 30 karakter UTF-8, Hybrid GPS)
  static Future<ApiResponse<dynamic>> createDestinationReview({
    required String destinationId,
    required int rating,
    required String reviewComment,
    String? photoUrl,
    List<String> tags = const [],
    String? userId,
    String? userName,
  }) async {
    final cleanId = Uri.encodeComponent(destinationId.trim());
    final uid = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : ApiConfig.currentUserId;
    final resolvedName = (userName != null && userName.trim().isNotEmpty)
        ? userName.trim()
        : ApiConfig.currentUserName;

    final safeComment = InputSecurity.sanitizeMultilineText(
      reviewComment,
      maxLength: 1500,
    );
    final safeTags = tags
        .map((t) => InputSecurity.sanitizePlainText(t, maxLength: 40))
        .where((t) => t.isNotEmpty)
        .toList();

    return await ApiClient.post(
      '/destinations/$cleanId/reviews',
      body: {
        'user_id': uid,
        if (resolvedName.isNotEmpty)
          'user_name': InputSecurity.sanitizePlainText(resolvedName, maxLength: 100),
        'rating': rating.clamp(1, 5),
        'review_comment': safeComment,
        if (photoUrl != null && photoUrl.trim().isNotEmpty) 'photo_url': photoUrl.trim(),
        if (safeTags.isNotEmpty) 'tags': safeTags,
      },
    );
  }

  /// Toggle vote bermanfaat (anti-spam per user_id & review_id)
  static Future<ApiResponse<dynamic>> toggleReviewHelpful({
    required String reviewId,
    String? userId,
  }) async {
    final cleanId = Uri.encodeComponent(reviewId.trim());
    final uid = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : ApiConfig.currentUserId;
    return await ApiClient.post(
      '/reviews/$cleanId/helpful',
      body: {'user_id': uid},
    );
  }

  // ============================================================================
  // 14. NOTIFIKASI PUSH RADIUS & USULAN HIDDEN GEM (ANDROID FCM)
  // ============================================================================

  /// Daftarkan atau perbarui token FCM perangkat (guest maupun user login)
  static Future<ApiResponse<dynamic>> registerDevice({
    required String deviceId,
    required String fcmToken,
    String platform = 'android',
    double? latitude,
    double? longitude,
    bool notificationsEnabled = true,
  }) async {
    return await ApiClient.post('/devices/register', body: {
      'device_id': deviceId,
      'fcm_token': fcmToken,
      'platform': platform,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      'notifications_enabled': notificationsEnabled,
    });
  }

  /// Unggah file foto destinasi ke storage backend (multipart/form-data) agar DB hanya menyimpan URL pendek
  static Future<ApiResponse<dynamic>> uploadDestinationPhoto({
    required List<int> bytes,
    required String fileName,
  }) async {
    return await ApiClient.postMultipart(
      '/destinations/upload-photo',
      fileField: 'file',
      fileBytes: bytes,
      fileName: fileName,
    );
  }

  /// Ambil daftar kategori master destinasi beserta flag `requires_trekking` dari backend (`GET /api/v1/categories`)
  static Future<ApiResponse<dynamic>> getDestinationCategories() async {
    return await ApiClient.get('/categories');
  }

  /// Ajukan usulan destinasi wisata baru (Hidden Gem) ke antrean kurasi Admin Dispar
  static Future<ApiResponse<dynamic>> submitHiddenGem({
    required String name,
    required String cityRegency,
    required String description,
    required double latitude,
    required double longitude,
    String? coverImage,
    String? category,
    double? estimatedCost,
    String? vehicleAccess,
    String? trekkingLevel,
    String? cellularSignal,
    String? guideNeed,
    String? facilities,
    String? tipsMenjaga,
    String? tipsAdat,
    String? contributor,
    String? userId,
  }) async {
    final resolvedUserId = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : (ApiConfig.isAuthenticated ? ApiConfig.currentUserId : '');
    return await ApiClient.post('/destinations/hidden-gem', body: {
      if (resolvedUserId.isNotEmpty) 'user_id': resolvedUserId,
      'name': name,
      'city_regency': cityRegency,
      'description': description,
      'latitude': latitude,
      'longitude': longitude,
      if (coverImage != null && coverImage.trim().isNotEmpty)
        'cover_image': coverImage.trim(),
      if (category != null && category.trim().isNotEmpty)
        'category': category.trim(),
      if (estimatedCost != null) 'estimated_cost': estimatedCost,
      if (vehicleAccess != null && vehicleAccess.trim().isNotEmpty)
        'vehicle_access': vehicleAccess.trim(),
      if (trekkingLevel != null && trekkingLevel.trim().isNotEmpty)
        'trekking_level': trekkingLevel.trim(),
      if (cellularSignal != null && cellularSignal.trim().isNotEmpty)
        'cellular_signal': cellularSignal.trim(),
      if (guideNeed != null && guideNeed.trim().isNotEmpty)
        'guide_need': guideNeed.trim(),
      if (tipsMenjaga != null && tipsMenjaga.trim().isNotEmpty)
        'tips_menjaga': tipsMenjaga.trim(),
      if (tipsAdat != null && tipsAdat.trim().isNotEmpty)
        'tips_adat': tipsAdat.trim(),
      if (facilities != null && facilities.trim().isNotEmpty)
        'facilities': facilities.trim(),
      if (contributor != null && contributor.trim().isNotEmpty)
        'contributor': contributor.trim(),
    });
  }

  /// Ambil daftar usulan destinasi milik wisatawan beserta status kurasi & catatan admin
  static Future<ApiResponse<dynamic>> getMyHiddenGemSubmissions({
    String? userId,
  }) async {
    final resolvedUid = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : (ApiConfig.isAuthenticated ? ApiConfig.currentUserId.trim() : '');
    return await ApiClient.get(
      '/destinations/my-submissions',
      queryParams: resolvedUid.isNotEmpty ? {'user_id': resolvedUid} : null,
    );
  }

  /// Ambil daftar notifikasi sistem & destinasi baru berdasarkan radius lokasi
  static Future<ApiResponse<dynamic>> getNotifications({
    String? userId,
    double? lat,
    double? lng,
    double? radiusKm,
  }) async {
    final params = <String, String>{};
    if (radiusKm != null && radiusKm > 0) {
      params['radius_km'] = radiusKm.toString();
    }
    final resolvedUid = (userId != null && userId.trim().isNotEmpty)
        ? userId.trim()
        : (ApiConfig.isAuthenticated ? ApiConfig.currentUserId.trim() : '');
    if (resolvedUid.isNotEmpty) params['user_id'] = resolvedUid;
    if (lat != null && lng != null) {
      params['lat'] = lat.toString();
      params['lng'] = lng.toString();
    }
    return await ApiClient.get('/notifications', queryParams: params);
  }

  /// Ambil Berita Wisata & Bencana Sumatera Barat (sumbarkita.id & sumbar.antaranews.com)
  static Future<ApiResponse<dynamic>> getSumbarNews({
    String? portal,
    bool refresh = false,
  }) async {
    return await ApiClient.get('/spatial/news', queryParams: {
      if (portal != null && portal.isNotEmpty) 'portal': portal,
      if (refresh) 'refresh': 'true',
    });
  }

  /// Usulkan destinasi baru ke Meja Kurasi Dispar (Tabel new_tour BE-1)
  static Future<ApiResponse<dynamic>> proposeNewTour({
    required String name,
    required String category,
    required String cityRegency,
    required String description,
    required double latitude,
    required double longitude,
    required String tipsMenjaga,
    required String submitterName,
    String submitterPhone = '6281234567890',
    List<String> facilities = const ['Jalur Trekking', 'Spot Foto Alami'],
    bool isSensitive = false,
  }) async {
    return await ApiClient.post('/destinations/new-tours', body: {
      'user_id': ApiConfig.currentUserId,
      'name': name,
      'category': category,
      'city_regency': cityRegency,
      'description': description,
      'latitude': latitude,
      'longitude': longitude,
      'tips_menjaga': tipsMenjaga,
      'submitter_name': submitterName,
      'submitter_phone': submitterPhone,
      'facilities': facilities,
      'is_sensitive': isSensitive,
    });
  }
}
