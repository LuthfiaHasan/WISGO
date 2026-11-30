import 'dart:async';
import 'dart:math';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_service.dart';

/// Top-level background handler FCM untuk pesan masuk saat aplikasi Android di background/terminated.
@pragma('vm:entry-point')
Future<void> wisgoFirebaseBackgroundHandler(RemoteMessage message) async {}

/// Layanan Android FCM Push Notification & Deduplikasi Pop-up Destinasi Baru WISGO.
///
/// - Hanya mengaktifkan Firebase Messaging pada Android (`!kIsWeb && defaultTargetPlatform == TargetPlatform.android`).
/// - Platform lain (iOS, Web Chrome, Windows Desktop) dilewati dengan aman tanpa crash.
/// - Jika `google-services.json` tidak tersedia, `Firebase.initializeApp()` gagal secara aman tanpa memutus app.
class PushNotificationService {
  static const String androidChannelId = 'wisgo_new_destinations';
  static const String _androidChannelName = 'Destinasi Wisata Baru WISGO';
  static const String _androidChannelDescription =
      'Notifikasi destinasi wisata baru terverifikasi di sekitar lokasi Anda.';
  static const String _deviceIdPrefKey = 'wisgo_device_id';
  static const String _seenDestIdsPrefKey = 'wisgo_seen_new_dest_ids';

  static final PushNotificationService instance = PushNotificationService._();

  final bool? _isAndroidOverride;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _isPushActive = false;
  bool _initialized = false;
  String? _cachedFcmToken;
  double? _lastLat;
  double? _lastLng;
  void Function(String destinationId)? _onOpenDestination;
  Future<void> Function()? _onForegroundNewDestination;

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;

  PushNotificationService._() : _isAndroidOverride = null;

  @visibleForTesting
  PushNotificationService({bool? isAndroidOverride})
      : _isAndroidOverride = isAndroidOverride;

  bool get _isAndroid =>
      _isAndroidOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  bool get isPushActive => _isPushActive;

  Future<String> _getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdPrefKey)?.trim();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final rng = Random.secure();
    final bytes = List<int>.generate(12, (_) => rng.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final generated = 'wisgo-android-$hex';
    await prefs.setString(_deviceIdPrefKey, generated);
    return generated;
  }

  /// Inisialisasi Android FCM, channel notifikasi lokal, registrasi token, dan listener tap/foreground.
  Future<void> initialize({
    required void Function(String destinationId) onOpenDestination,
    Future<void> Function()? onForegroundNewDestination,
  }) async {
    _onOpenDestination = onOpenDestination;
    _onForegroundNewDestination = onForegroundNewDestination;

    if (!_isAndroid) {
      _isPushActive = false;
      return;
    }

    if (_initialized) {
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
    } catch (_) {
      _isPushActive = false;
      return;
    }

    try {
      FirebaseMessaging.onBackgroundMessage(wisgoFirebaseBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      try {
        await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
      } catch (_) {
        // Lanjutkan jika prompt izin notifikasi gagal atau ditolak pada level OS.
      }

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (details) {
          final destId = details.payload?.trim() ?? '';
          if (destId.isNotEmpty) {
            _onOpenDestination?.call(destId);
          }
        },
      );

      const channel = AndroidNotificationChannel(
        androidChannelId,
        _androidChannelName,
        description: _androidChannelDescription,
        importance: Importance.high,
      );
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);

      try {
        final token = await messaging.getToken();
        if (token != null && token.trim().isNotEmpty) {
          _cachedFcmToken = token.trim();
          await _registerCurrentToken(lat: _lastLat, lng: _lastLng);
        }
      } catch (_) {
        // Token akan dicoba lagi via onTokenRefresh atau syncDeviceLocation.
      }

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) async {
        final trimmed = newToken.trim();
        if (trimmed.isEmpty) return;
        _cachedFcmToken = trimmed;
        await _registerCurrentToken(lat: _lastLat, lng: _lastLng);
      });

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleMessageTap(initialMessage);
      }

      await _onMessageOpenedSub?.cancel();
      _onMessageOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen(
        _handleMessageTap,
      );

      await _onMessageSub?.cancel();
      _onMessageSub = FirebaseMessaging.onMessage.listen((message) async {
        try {
          await _showForegroundNotification(message);
        } catch (_) {
          // Tetap panggil callback foreground meski notifikasi lokal gagal ditampilkan.
        }
        final callback = _onForegroundNewDestination;
        if (callback != null) {
          await callback();
        }
      });

      _isPushActive = true;
      _initialized = true;
    } catch (_) {
      _isPushActive = false;
    }
  }

  void _handleMessageTap(RemoteMessage message) {
    final destId = message.data['destination_id']?.toString().trim() ?? '';
    if (destId.isNotEmpty) {
      _onOpenDestination?.call(destId);
    }
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'Destinasi Baru di WISGO';
    final body = message.notification?.body ??
        message.data['body']?.toString() ??
        'Ada destinasi wisata baru terverifikasi di sekitar lokasi Anda!';
    final destId = message.data['destination_id']?.toString().trim() ?? '';

    const androidDetails = AndroidNotificationDetails(
      androidChannelId,
      _androidChannelName,
      channelDescription: _androidChannelDescription,
      importance: Importance.high,
      priority: Priority.high,
    );
    const details = NotificationDetails(android: androidDetails);

    await _localNotifications.show(
      destId.isNotEmpty
          ? destId.hashCode
          : DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
      title,
      body,
      details,
      payload: destId,
    );
  }

  Future<void> _registerCurrentToken({double? lat, double? lng}) async {
    final token = _cachedFcmToken?.trim() ?? '';
    if (token.isEmpty) return;

    final deviceId = await _getOrCreateDeviceId();
    await ApiService.registerDevice(
      deviceId: deviceId,
      fcmToken: token,
      platform: 'android',
      latitude: lat,
      longitude: lng,
      notificationsEnabled: true,
    );
  }

  /// Sinkronkan koordinat GPS terbaru (serta relasi user_id saat login/logout) ke backend.
  Future<void> syncDeviceLocation({double? lat, double? lng}) async {
    if (lat != null && lng != null) {
      _lastLat = lat;
      _lastLng = lng;
    }

    if (!_isAndroid || !_isPushActive) {
      return;
    }

    if (_cachedFcmToken == null || _cachedFcmToken!.isEmpty) {
      try {
        final token = await FirebaseMessaging.instance.getToken();
        if (token != null && token.trim().isNotEmpty) {
          _cachedFcmToken = token.trim();
        }
      } catch (_) {
        return;
      }
    }

    await _registerCurrentToken(
      lat: lat ?? _lastLat,
      lng: lng ?? _lastLng,
    );
  }

  /// Cek apakah destinasi baru ini sudah pernah ditampilkan pada Pop-up In-App perangkat ini.
  Future<bool> hasSeenNewDestination(String destinationId) async {
    final id = destinationId.trim();
    if (id.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getStringList(_seenDestIdsPrefKey) ?? const <String>[];
    return seen.contains(id);
  }

  /// Tandai destinasi baru sebagai sudah dilihat agar tidak memicu Pop-up In-App berulang.
  Future<void> markNewDestinationSeen(String destinationId) async {
    final id = destinationId.trim();
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final seen = List<String>.from(
      prefs.getStringList(_seenDestIdsPrefKey) ?? const <String>[],
    );
    if (!seen.contains(id)) {
      seen.add(id);
      await prefs.setStringList(_seenDestIdsPrefKey, seen);
    }
  }

  /// Helper khusus unit/widget test untuk memicu alur deep-link notifikasi secara langsung.
  @visibleForTesting
  void triggerDeepLinkForTesting(String destinationId) {
    final id = destinationId.trim();
    if (id.isNotEmpty) {
      _onOpenDestination?.call(id);
    }
  }
}
