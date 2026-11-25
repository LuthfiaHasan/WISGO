import 'package:flutter/material.dart';
import '../network/api_config.dart';
import '../theme/app_colors.dart';
import '../../features/auth/presentation/screens/login_screen.dart';

/// Helper terpusat untuk memagari fitur yang memerlukan akun terautentikasi (Auth Guard)
/// - Menjalankan callback langsung jika pengguna sudah login (`ApiConfig.isAuthenticated == true`)
/// - Menampilkan bottom sheet bernuansa Minangkabau jika pengguna masih dalam Mode Tamu
class AuthGuard {
  /// Periksa status autentikasi sebelum mengeksekusi aksi
  static void check(
    BuildContext context, {
    required String featureName,
    required VoidCallback onAuthenticated,
  }) {
    if (ApiConfig.isAuthenticated) {
      onAuthenticated();
      return;
    }

    showAuthGuardDialog(
      context,
      featureName: featureName,
      onAuthenticated: onAuthenticated,
    );
  }

  /// Buka modal bottom sheet Auth Guard secara eksplisit
  static Future<void> show(
    BuildContext context, {
    required String featureName,
    VoidCallback? onAuthenticated,
  }) {
    return showAuthGuardDialog(
      context,
      featureName: featureName,
      onAuthenticated: onAuthenticated,
    );
  }
}

/// Menampilkan modal bottom sheet Minangkabau Auth Guard
Future<void> showAuthGuardDialog(
  BuildContext context, {
  required String featureName,
  VoidCallback? onAuthenticated,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withOpacity(0.55),
    builder: (sheetContext) => AuthGuardDialog(
      featureName: featureName,
      onAuthenticated: onAuthenticated,
    ),
  );
}

/// Komponen Bottom Sheet Elegan dengan Palet Minangkabau Resmi
/// (Forest #193D22, Cream #FAF3E6, Terracotta #E65F2B, Radius 28px)
class AuthGuardDialog extends StatelessWidget {
  final String featureName;
  final VoidCallback? onAuthenticated;

  const AuthGuardDialog({
    super.key,
    required this.featureName,
    this.onAuthenticated,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(
          top: BorderSide(color: AppColors.sageBorder, width: 1.5),
          left: BorderSide(color: AppColors.sageBorder, width: 1.5),
          right: BorderSide(color: AppColors.sageBorder, width: 1.5),
        ),
      ),
      padding: EdgeInsets.only(
        top: 14,
        left: 24,
        right: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle Minang
          Center(
            child: Container(
              width: 44,
              height: 4.5,
              decoration: BoxDecoration(
                color: AppColors.sageBorder,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 22),

          // Lencana Khas Minang (Rumah Gadang / Shield Icon)
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: AppColors.coralTint,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.terracotta.withOpacity(0.35), width: 2),
            ),
            child: const Center(
              child: Icon(
                Icons.lock_person_rounded,
                color: AppColors.terracotta,
                size: 34,
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Judul Utama
          const Text(
            'Masuk Terlebih Dahulu',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 10),

          // Deskripsi Kontekstual Fitur
          Text(
            'Fitur $featureName memerlukan akun WhatsApp terverifikasi agar data dan stempel tersimpan aman ke cloud.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              height: 1.45,
              fontWeight: FontWeight.w400,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 20),

          // Manfaat Akun Terverifikasi
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.creamSubtle,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Column(
              children: [
                _buildBenefitRow(
                  icon: Icons.cloud_done_rounded,
                  text: 'Sinkronisasi cloud otomatis ke database Supabase',
                ),
                const SizedBox(height: 8),
                _buildBenefitRow(
                  icon: Icons.verified_user_rounded,
                  text: 'Stempel Paspor Minang & Sertifikat atas nama pribadi',
                ),
                const SizedBox(height: 8),
                _buildBenefitRow(
                  icon: Icons.shield_rounded,
                  text: 'Pemberdayaan destinasi resmi & aman anti-pemalsuan',
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Tombol Aksi 1: Masuk dengan WhatsApp (Hijau Hutan Minang #193D22)
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              key: const Key('btn_auth_guard_login'),
              onPressed: () {
                final navigator = Navigator.of(context);
                final onAuth = onAuthenticated;
                navigator.pop();
                navigator
                    .push<bool>(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                )
                    .then((_) {
                  if (ApiConfig.isAuthenticated && onAuth != null) {
                    onAuth();
                  }
                });
              },
              icon: const Icon(Icons.chat_bubble_rounded, size: 20, color: Colors.white),
              label: const Text(
                'Masuk dengan WhatsApp',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: 0.2,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Tombol Aksi 2: Lanjutkan sebagai Tamu / Nanti Saja (Outlined)
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton(
              key: const Key('btn_auth_guard_guest'),
              onPressed: () {
                Navigator.of(context).pop();
              },
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.sageBorder, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Lanjutkan sebagai Tamu',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBenefitRow({required IconData icon, required String text}) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.brush),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}
