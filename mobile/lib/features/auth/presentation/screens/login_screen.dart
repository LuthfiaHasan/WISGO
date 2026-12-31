import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/security/input_security.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_logo.dart';
import '../../../saved/presentation/screens/saved_places_screen.dart';
import '../../services/auth_session.dart';
import 'complete_profile_screen.dart';
import 'otp_verification_screen.dart';

/// Layar 3: Masuk (Sign In) & Daftar (Sign Up) Akun WISGO
/// - Desain Modern Frosted Glassmorphic Card (Terinspirasi Referensi Gambar 3)
/// - Background Pemandangan Alam Sumatera Barat HD
/// - Tipografi & Tombol Hijau Selaras dengan Splashscreen (AppColors.forest #193D22)
/// - Mendukung Sign In & Sign Up dengan verifikasi Kode OTP via WhatsApp & Google OAuth 2.0
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.googleIdTokenProvider,
  });

  /// Opsional untuk pengujian widget: mengganti pemanggilan native GoogleSignIn().
  final Future<String?> Function()? googleIdTokenProvider;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _phoneController = TextEditingController();
  final FocusNode _phoneFocus = FocusNode();

  bool _rememberMe = true;
  bool _showError = false;
  String _errorMessage = '';
  bool _isButtonPressed = false;
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  bool _isGoogleButtonPressed = false;
  bool _isAppleLoading = false;
  bool _isAppleButtonPressed = false;

  @override
  void initState() {
    super.initState();
    _phoneFocus.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  void _handlePhoneInput(String value) {
    String digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('62')) digits = digits.substring(2);
    if (digits.startsWith('0')) digits = digits.substring(1);
    if (digits.length > 12) digits = digits.substring(0, 12);

    String formatted = '';
    if (digits.isNotEmpty) {
      formatted += digits.substring(0, digits.length.clamp(0, 3));
    }
    if (digits.length > 3) {
      formatted += '-${digits.substring(3, digits.length.clamp(3, 7))}';
    }
    if (digits.length > 7) {
      formatted += '-${digits.substring(7, digits.length.clamp(7, 12))}';
    }

    if (_phoneController.text != formatted) {
      _phoneController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    setState(() => _showError = false);
  }

  void _clearPhoneInput() {
    _phoneController.clear();
    _phoneFocus.requestFocus();
    setState(() => _showError = false);
  }

  Future<void> _submitAuthAndSendOtp() async {
    if (_isLoading) return;

    final rawPhone = _phoneController.text.replaceAll(RegExp(r'\D'), '');

    if (rawPhone.length < 8) {
      setState(() {
        _showError = true;
        _errorMessage = AppLocale.tr(
          'Masukkan minimal 8 digit nomor WhatsApp setelah +62.',
          'Enter at least 8 digits of your WhatsApp number after +62.',
        );
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _showError = false;
    });

    try {
      final response = await ApiService.requestOtp(phoneNumber: rawPhone);

      if (!mounted) return;

      if (!response.isSuccess) {
        setState(() {
          _showError = true;
          _errorMessage = response.message;
        });
        return; // STRICT REAL-ONLY: Menolak navigasi jika backend offline/gagal
      }

      final formattedPhone = '+62 ${_phoneController.text.trim()}';
      final devOtp = (ApiConfig.allowDevOtpAssist && response.data is Map)
          ? response.data['otp_code_dev']?.toString()
          : null;
      final verified = await Navigator.of(context).push<bool>(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 380),
          pageBuilder: (_, __, ___) => OtpVerificationScreen(
            phoneNumber: formattedPhone,
            canonicalPhone: rawPhone,
            devOtpCode: (devOtp != null && devOtp.trim().isNotEmpty)
                ? devOtp.trim()
                : null,
          ),
          transitionsBuilder: (_, animation, __, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );

      if (verified == true && mounted) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(true);
        } else {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => const SavedPlacesScreen(
                initialOfflineMode: false,
                initialLoading: false,
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _showError = true;
        _errorMessage = AppLocale.tr(
          'Koneksi gagal. Periksa internet Anda lalu coba lagi.',
          'Connection failed. Please check your internet and try again.',
        );
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isGoogleLoading || _isAppleLoading || _isLoading) return;

    setState(() {
      _isGoogleLoading = true;
      _showError = false;
      _errorMessage = '';
    });

    try {
      String? idToken;
      String? accessToken;
      if (widget.googleIdTokenProvider != null) {
        idToken = await widget.googleIdTokenProvider!();
      } else {
        final configuredClientId = ApiConfig.googleServerClientId.trim();
        if (kIsWeb && configuredClientId.isEmpty) {
          _showGoogleError(
            AppLocale.tr(
              'Client ID Google Web belum diset. Jalankan Flutter dengan --dart-define=GOOGLE_SERVER_CLIENT_ID=<WEB_CLIENT_ID>.',
              'Google Web Client ID is not configured. Run Flutter with --dart-define=GOOGLE_SERVER_CLIENT_ID=<WEB_CLIENT_ID>.',
            ),
          );
          return;
        }
        final googleSignIn = GoogleSignIn(
          clientId: kIsWeb ? configuredClientId : null,
          serverClientId:
              (!kIsWeb && configuredClientId.isNotEmpty) ? configuredClientId : null,
          scopes: const ['email', 'profile'],
        );
        final account = await googleSignIn.signIn();
        if (account == null) {
          return; // Pengguna membatalkan pemilihan akun Google
        }
        final auth = await account.authentication;
        idToken = auth.idToken;
        accessToken = auth.accessToken;
      }

      if (!mounted) return;
      final cleanIdToken = (idToken ?? '').trim();
      final cleanAccessToken = (accessToken ?? '').trim();
      if (cleanIdToken.isEmpty && cleanAccessToken.isEmpty) {
        _showGoogleError(
          AppLocale.tr(
            'Token Google tidak tersedia. Pastikan Google Client ID dan SHA-1 Android sudah dikonfigurasi.',
            'Google token is unavailable. Please ensure Google Client ID and Android SHA-1 are configured.',
          ),
        );
        return;
      }

      final response = await ApiService.loginWithGoogle(
        idToken: cleanIdToken.isNotEmpty ? cleanIdToken : null,
        accessToken: cleanIdToken.isEmpty ? cleanAccessToken : null,
      );
      if (!mounted) return;

      if (!response.isSuccess) {
        if (widget.googleIdTokenProvider == null &&
            (response.statusCode == 403 || response.statusCode == 409)) {
          try {
            final configuredClientId = ApiConfig.googleServerClientId.trim();
            if (kIsWeb && configuredClientId.isNotEmpty) {
              await GoogleSignIn(clientId: configuredClientId).signOut();
            } else if (!kIsWeb) {
              await GoogleSignIn().signOut();
            }
          } catch (_) {}
        }
        _showGoogleError(
          response.message.trim().isNotEmpty
              ? response.message.trim()
              : AppLocale.tr(
                  'Gagal masuk dengan Google. Silakan coba lagi.',
                  'Google sign-in failed. Please try again.',
                ),
        );
        return;
      }

      final apiUser = ApiConfig.currentUser;
      final needsPhone = InputSecurity.normalizeIndonesianMobileNumber(
            apiUser?.phoneNumber ?? '',
          ) ==
          null;
      final needsProfileCompletion = needsPhone ||
          (ApiService.lastVerifyHasProfileCompleteFlag
              ? !ApiService.lastVerifyProfileComplete
              : !(apiUser?.isProfileComplete ?? false));

      if (apiUser != null) {
        AuthSession.instance.syncFromApiUser(
          apiUser,
          isProfileComplete: !needsProfileCompletion,
        );
      }

      if (needsProfileCompletion) {
        final canReturnToCaller = Navigator.of(context).canPop();
        if (canReturnToCaller) {
          final saved = await Navigator.of(context).push<bool>(
            MaterialPageRoute<bool>(
              builder: (_) => CompleteProfileScreen(
                phoneNumber: apiUser?.phoneNumber ?? '',
                returnResultOnFinish: true,
              ),
            ),
          );
          if (!mounted) return;
          if (needsPhone && saved != true) return;
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop(true);
          }
        } else {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (_) => CompleteProfileScreen(
                phoneNumber: apiUser?.phoneNumber ?? '',
              ),
            ),
            (route) => false,
          );
        }
        return;
      }

      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => const SavedPlacesScreen(
              isGuest: false,
              initialOfflineMode: false,
              initialLoading: false,
            ),
          ),
        );
      }
    } catch (e, st) {
      debugPrint('[GoogleSignIn ERROR] $e\n$st');
      if (!mounted) return;
      String detail = '';
      if (e is PlatformException) {
        final rawMsg = (e.message ?? '').trim();
        if (rawMsg.contains('10:')) {
          detail = AppLocale.tr(
            ' (Kode 10: cek Android Client ID / SHA-1 & pastikan GOOGLE_SERVER_CLIENT_ID memakai Web Client ID)',
            ' (Code 10: check Android Client ID / SHA-1 & ensure GOOGLE_SERVER_CLIENT_ID uses Web Client ID)',
          );
        } else if (rawMsg.contains('12500:')) {
          detail = AppLocale.tr(
            ' (Kode 12500: cek OAuth Consent Screen / Test users di Google Cloud)',
            ' (Code 12500: check OAuth Consent Screen / Test users in Google Cloud)',
          );
        } else if (rawMsg.contains('7:')) {
          detail = AppLocale.tr(
            ' (Kode 7: gangguan jaringan ke Google Play Services)',
            ' (Code 7: network error reaching Google Play Services)',
          );
        } else if (kDebugMode) {
          final raw = '${e.code}${rawMsg.isNotEmpty ? ': $rawMsg' : ''}';
          detail = ' [${raw.length > 160 ? '${raw.substring(0, 160)}…' : raw}]';
        }
      } else if (kDebugMode) {
        final raw = '$e';
        detail = ' [${raw.length > 160 ? '${raw.substring(0, 160)}…' : raw}]';
      }
      _showGoogleError(
        '${AppLocale.tr(
          'Login Google gagal diproses. Periksa koneksi internet atau konfigurasi akun Google Anda.',
          'Google sign-in failed. Please check your internet connection or Google account configuration.',
        )}$detail',
      );
    } finally {
      if (mounted) {
        setState(() => _isGoogleLoading = false);
      }
    }
  }

  void _showGoogleError(String message) {
    setState(() {
      _showError = true;
      _errorMessage = message;
    });
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.ink,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        content: Text(
          message,
          style: const TextStyle(color: Colors.white, fontSize: 12.5),
        ),
      ),
    );
  }

  void _handleAppleSignIn() {
    if (_isAppleLoading || _isGoogleLoading) return;
    _showAppleAccountPickerSheet();
  }

  void _showAppleAccountPickerSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 26),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.warmBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1D1D1F),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.apple,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocale.tr('Masuk dengan Apple ID', 'Sign in with Apple ID'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppLocale.tr(
                              'Lanjutkan ke WISGO secara aman & privat',
                              'Continue to WISGO securely & privately',
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.muted),
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1, color: AppColors.warmBorder),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.bgCard,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.warmBorder),
                  ),
                  child: Column(
                    children: [
                      _buildGoogleAccountTile(
                        name: AppLocale.tr('Bagikan Email Apple ID', 'Share Apple ID Email'),
                        email: 'wisatawan.sumbar@icloud.com',
                        initialLetter: 'A',
                        avatarColor: AppColors.ink,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _performAppleSignInProcess(
                            userName: 'Penjelajah Apple',
                            userEmail: 'wisatawan.sumbar@icloud.com',
                          );
                        },
                      ),
                      const Divider(height: 1, indent: 64, color: AppColors.warmBorder),
                      _buildGoogleAccountTile(
                        name: AppLocale.tr('Sembunyikan Email Saya', 'Hide My Email'),
                        email: 'private.relay@privaterelay.appleid.com',
                        initialLetter: 'P',
                        avatarColor: AppColors.forest,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _performAppleSignInProcess(
                            userName: 'Wisatawan WISGO',
                            userEmail: 'private.relay@privaterelay.appleid.com',
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  AppLocale.tr(
                    'Apple ID melindungi privasi Anda dan memungkinkan Anda masuk ke WISGO tanpa membagikan kata sandi.',
                    'Apple ID protects your privacy and lets you sign in to WISGO without sharing your password.',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _performAppleSignInProcess({
    required String userName,
    required String userEmail,
  }) {
    setState(() => _isAppleLoading = true);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.ink,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        content: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppLocale.tr(
                  'Masuk dengan Apple ID ($userName)…',
                  'Signing in with Apple ID ($userName)…',
                ),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
        duration: const Duration(milliseconds: 1200),
      ),
    );

    Future.delayed(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _isAppleLoading = false);
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.ink,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Text(
            AppLocale.tr(
              'Login Apple ID wajib melalui OAuth server yang aktif. Silakan masuk menggunakan nomor WhatsApp OTP.',
              'Apple ID login requires an active OAuth server. Please sign in using WhatsApp OTP.',
            ),
            style: const TextStyle(color: Colors.white, fontSize: 12.5),
          ),
        ),
      );
    });
  }

  Widget _buildGoogleAccountTile({
    required String name,
    required String email,
    required String initialLetter,
    required Color avatarColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: avatarColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: avatarColor.withValues(alpha: 0.35),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  initialLetter,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1F2937),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    email,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF6B7280),
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF9CA3AF),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: AppColors.cream,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Background Lanskap Rumah Gadang & Gunung Marapi Full-Screen (sudah direstorasi mulus)
          Positioned.fill(
            child: Image.asset(
              'assets/images/splash_bg_1.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.center, cacheWidth: 800),
          ),

          // 2. Gradiasi Ivory Ambient Halus
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.cream.withValues(alpha: 0.22),
                    AppColors.cream.withValues(alpha: 0.42),
                    AppColors.cream.withValues(alpha: 0.62),
                  ],
                  stops: const [0.0, 0.50, 1.0],
                ),
              ),
            ),
          ),

          // 3. Top Navigation Bar (Hanya tombol Kembali -> selalu kembali ke Beranda, tanpa tombol Lewati)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    // Tombol Kembali (Pill Glassmorphic Seragam FE)
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        onTap: () {
                          if (Navigator.of(context).canPop()) {
                            Navigator.of(context).pop();
                          } else {
                            AuthSession.instance.setGuestMode();
                            Navigator.of(context).pushAndRemoveUntil(
                              MaterialPageRoute(
                                builder: (_) => SavedPlacesScreen(
                                  isGuest: AuthSession.instance.isGuest,
                                ),
                              ),
                              (route) => false,
                            );
                          }
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.sageBorder.withValues(alpha: 0.9),
                              width: 1.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.ink.withValues(alpha: 0.08),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: 13,
                                color: AppColors.forest,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                AppLocale.tr('Kembali', 'Back'),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.forest,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 4. Kartu Glassmorphic Utama (Lebih Ringkas & Proporsional tanpa judul "Masuk ke Akun WISGO")
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(22, 56, 22, 24 + bottomInset),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Container(
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.82),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.90),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.forest.withValues(alpha: 0.10),
                            blurRadius: 28,
                            offset: const Offset(0, 10),
                          ),
                          BoxShadow(
                            color: AppColors.ink.withValues(alpha: 0.06),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Identitas Logo WISGO Kompak
                          const Center(
                            child: WisgoLogo(
                              width: 96,
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Subjudul ringkas FE (tanpa judul besar agar card lebih pendek & elegan)
                          Text(
                            AppLocale.tr(
                              'Masuk dengan nomor WhatsApp untuk mulai menjelajahi destinasi wisata.',
                              'Sign in with your WhatsApp number to start exploring destinations.',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.muted,
                              height: 1.4,
                            ),
                          ),

                          const SizedBox(height: 18),

                          // Input Nomor WhatsApp Aktif
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _phoneFocus.hasFocus
                                    ? AppColors.forest
                                    : AppColors.sageBorder,
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.ink.withValues(alpha: 0.03),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 14,
                                  ),
                                  decoration: const BoxDecoration(
                                    color: AppColors.sage,
                                    borderRadius: BorderRadius.only(
                                      topLeft: Radius.circular(14),
                                      bottomLeft: Radius.circular(14),
                                    ),
                                  ),
                                  child: const Row(
                                    children: [
                                      Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        size: 16,
                                        color: AppColors.forest,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        '+62',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.forest,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: TextFormField(
                                    controller: _phoneController,
                                    focusNode: _phoneFocus,
                                    keyboardType: TextInputType.number,
                                    cursorColor: AppColors.forest,
                                    onChanged: _handlePhoneInput,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.forest,
                                      letterSpacing: 0.4,
                                    ),
                                    decoration: const InputDecoration(
                                      hintText: '812-xxxx-xxxx',
                                      hintStyle: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 14,
                                      ),
                                      border: InputBorder.none,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                    ),
                                    onFieldSubmitted: (_) =>
                                        _isLoading ? null : _submitAuthAndSendOtp(),
                                  ),
                                ),
                                if (_phoneController.text.isNotEmpty)
                                  GestureDetector(
                                    onTap: _clearPhoneInput,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      child: Text(
                                        AppLocale.tr('Hapus', 'Clear'),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),

                          // Opsi Ingat Saya
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () {
                                setState(() => _rememberMe = !_rememberMe);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _rememberMe
                                          ? Icons.check_circle_rounded
                                          : Icons.circle_outlined,
                                      size: 18,
                                      color: _rememberMe
                                          ? AppColors.forest
                                          : AppColors.muted,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      AppLocale.tr('Ingat saya', 'Remember me'),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.forest,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          if (_showError) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.coralTint,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _errorMessage,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.terracotta,
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: 22),

                          // 5. Tombol Aksi Utama (Selaras dengan Card Putih & Gradasi Hijau WISGO)
                          GestureDetector(
                            onTapDown: (_) =>
                                setState(() => _isButtonPressed = true),
                            onTapUp: (_) =>
                                setState(() => _isButtonPressed = false),
                            onTapCancel: () =>
                                setState(() => _isButtonPressed = false),
                            child: AnimatedScale(
                              scale: _isButtonPressed ? 0.97 : 1.0,
                              duration: const Duration(milliseconds: 120),
                              curve: Curves.easeInOut,
                              child: Container(
                                height: 52,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  gradient: LinearGradient(
                                    colors: _isLoading
                                        ? [
                                            AppColors.brush
                                                .withValues(alpha: 0.65),
                                            AppColors.forest
                                                .withValues(alpha: 0.65),
                                          ]
                                        : const [
                                            AppColors.brush,
                                            AppColors.forest,
                                          ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  boxShadow: _isLoading
                                      ? null
                                      : [
                                          BoxShadow(
                                            color: AppColors.forest
                                                .withValues(alpha: 0.22),
                                            blurRadius: 14,
                                            offset: const Offset(0, 5),
                                          ),
                                        ],
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: _isLoading
                                        ? null
                                        : _submitAuthAndSendOtp,
                                    borderRadius: BorderRadius.circular(16),
                                    child: Center(
                                      child: _isLoading
                                          ? const SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : Text(
                                              AppLocale.tr('Kirim Kode OTP 4 Digit', 'Send 4-Digit OTP Code'),
                                              style: const TextStyle(
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                                letterSpacing: 0.2,
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Pembatas Atau
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 1,
                                  color: AppColors.sageBorder.withValues(alpha: 0.8),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                child: Text(
                                  AppLocale.tr('atau', 'or'),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  height: 1,
                                  color: AppColors.sageBorder.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 16),

                          // Tombol Masuk dengan Apple (Seragam Putih Bersih Mengikuti Card Login)
                          GestureDetector(
                            onTapDown: (_) =>
                                setState(() => _isAppleButtonPressed = true),
                            onTapUp: (_) =>
                                setState(() => _isAppleButtonPressed = false),
                            onTapCancel: () =>
                                setState(() => _isAppleButtonPressed = false),
                            child: AnimatedScale(
                              scale: _isAppleButtonPressed ? 0.97 : 1.0,
                              duration: const Duration(milliseconds: 120),
                              curve: Curves.easeInOut,
                              child: SizedBox(
                                height: 50,
                                child: OutlinedButton(
                                  onPressed: _handleAppleSignIn,
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.96),
                                    foregroundColor: AppColors.ink,
                                    elevation: 0,
                                    side: BorderSide(
                                      color: AppColors.sageBorder
                                          .withValues(alpha: 0.95),
                                      width: 1.2,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  child: _isAppleLoading
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            color: AppColors.forest,
                                          ),
                                        )
                                      : Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            const Icon(
                                              Icons.apple,
                                              size: 21,
                                              color: AppColors.ink,
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              AppLocale.tr(
                                                'Lanjutkan dengan Apple',
                                                'Continue with Apple',
                                              ),
                                              style: const TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.ink,
                                                letterSpacing: 0.1,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 10),

                          // Tombol Masuk / Daftar dengan Google (Identik 100% dengan Tombol Apple)
                          GestureDetector(
                            onTapDown: (_) =>
                                setState(() => _isGoogleButtonPressed = true),
                            onTapUp: (_) =>
                                setState(() => _isGoogleButtonPressed = false),
                            onTapCancel: () =>
                                setState(() => _isGoogleButtonPressed = false),
                            child: AnimatedScale(
                              scale: _isGoogleButtonPressed ? 0.97 : 1.0,
                              duration: const Duration(milliseconds: 120),
                              curve: Curves.easeInOut,
                              child: SizedBox(
                                height: 50,
                                child: OutlinedButton(
                                  onPressed: _handleGoogleSignIn,
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.96),
                                    foregroundColor: AppColors.ink,
                                    elevation: 0,
                                    side: BorderSide(
                                      color: AppColors.sageBorder
                                          .withValues(alpha: 0.95),
                                      width: 1.2,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  child: _isGoogleLoading
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            color: AppColors.forest,
                                          ),
                                        )
                                      : Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Image.asset(
                                              'assets/images/google_logo.png',
                                              width: 19,
                                              height: 19,
                                              fit: BoxFit.contain, cacheWidth: 800),
                                            const SizedBox(width: 10),
                                            Text(
                                              AppLocale.tr(
                                                'Lanjutkan dengan Google',
                                                'Continue with Google',
                                              ),
                                              style: const TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.ink,
                                                letterSpacing: 0.1,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // 6. Opsi Jelajah sebagai Tamu
                          Center(
                            child: TextButton(
                              onPressed: () {
                                AuthSession.instance.setGuestMode();
                                if (Navigator.of(context).canPop()) {
                                  Navigator.of(context).pop();
                                } else {
                                  Navigator.of(context).pushReplacement(
                                    MaterialPageRoute(
                                      builder: (_) => const SavedPlacesScreen(isGuest: true),
                                    ),
                                  );
                                }
                              },
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                              ),
                              child: Text(
                                AppLocale.tr(
                                  'Jelajah Langsung sebagai Tamu',
                                  'Explore Directly as Guest',
                                ),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
