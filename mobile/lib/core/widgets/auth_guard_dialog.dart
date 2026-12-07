import 'package:flutter/material.dart';
import '../network/api_config.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../../features/auth/presentation/screens/complete_profile_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/services/auth_session.dart';
import 'wisgo_button.dart';

/// AuthGuard - Pelindung Aksi Interaktif Pengguna (desain.md Section 07.1)
/// Menggunakan tampilan resmi FE (`origin/dev`) sambil terhubung langsung ke sesi
/// live `ApiConfig.isAuthenticated` & callback `onAuthenticated` milik BE-2.
class AuthGuard {
  static bool _isCurrentProfileComplete() {
    if (!AuthSession.instance.isGuest) {
      return AuthSession.instance.isProfileComplete;
    }
    final user = ApiConfig.currentUser;
    if (user == null) return false;
    if (user.isProfileComplete) return true;
    const placeholders = <String>{
      '',
      'Wisatawan',
      'Wisatawan WISGO',
      'Wisatawan Ranah Minang',
      'Vendor Event Ranah Minang',
    };
    return !placeholders.contains(user.fullName.trim());
  }

  /// Pastikan profil wisatawan yang sudah login telah dilengkapi sebelum aksi beridentitas.
  /// Mengembalikan `true` jika profil sudah lengkap atau berhasil dilengkapi.
  static Future<bool> ensureProfileComplete(
    BuildContext context, {
    required String featureName,
  }) async {
    if (!ApiConfig.isAuthenticated) return false;
    if (_isCurrentProfileComplete()) return true;

    final shouldComplete = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (sheetContext) => _ProfileGateSheet(featureName: featureName),
    );
    if (shouldComplete != true || !context.mounted) return false;

    final phone = AuthSession.instance.userPhone.trim().isNotEmpty
        ? AuthSession.instance.userPhone.trim()
        : (ApiConfig.currentUser?.phoneNumber.trim() ?? '');
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CompleteProfileScreen(
          phoneNumber: phone,
          returnResultOnFinish: true,
        ),
      ),
    );
    return _isCurrentProfileComplete();
  }

  /// Periksa status autentikasi (dan opsional kelengkapan profil) sebelum mengeksekusi aksi
  static void check(
    BuildContext context, {
    required String featureName,
    String? actionTitle,
    String? actionDescription,
    bool requireCompleteProfile = false,
    required VoidCallback onAuthenticated,
  }) {
    if (ApiConfig.isAuthenticated) {
      if (!requireCompleteProfile || _isCurrentProfileComplete()) {
        onAuthenticated();
        return;
      }
      ensureProfileComplete(context, featureName: featureName).then((ok) {
        if (ok && context.mounted) {
          onAuthenticated();
        }
      });
      return;
    }

    showAuthGuardDialog(
      context,
      featureName: featureName,
      actionTitle: actionTitle,
      actionDescription: actionDescription,
      requireCompleteProfile: requireCompleteProfile,
      onAuthenticated: onAuthenticated,
    );
  }

  /// Buka modal bottom sheet Auth Guard secara eksplisit
  static Future<void> show(
    BuildContext context, {
    required String featureName,
    String? actionTitle,
    String? actionDescription,
    bool requireCompleteProfile = false,
    VoidCallback? onAuthenticated,
  }) {
    return showAuthGuardDialog(
      context,
      featureName: featureName,
      actionTitle: actionTitle,
      actionDescription: actionDescription,
      requireCompleteProfile: requireCompleteProfile,
      onAuthenticated: onAuthenticated,
    );
  }
}

/// Menampilkan modal bottom sheet Auth Guard bertema resmi FE (`origin/dev`)
Future<void> showAuthGuardDialog(
  BuildContext context, {
  required String featureName,
  String? actionTitle,
  String? actionDescription,
  bool requireCompleteProfile = false,
  VoidCallback? onAuthenticated,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (sheetContext) => AuthGuardDialog(
      featureName: featureName,
      actionTitle: actionTitle,
      actionDescription: actionDescription,
      requireCompleteProfile: requireCompleteProfile,
      onAuthenticated: onAuthenticated,
    ),
  );
}

/// Komponen Bottom Sheet Auth Guard 100% selaras desain FE (`origin/dev`)
/// dengan hook navigasi `LoginScreen` + `onAuthenticated` milik BE-2.
class AuthGuardDialog extends StatelessWidget {
  final String featureName;
  final String? actionTitle;
  final String? actionDescription;
  final bool requireCompleteProfile;
  final VoidCallback? onAuthenticated;

  const AuthGuardDialog({
    super.key,
    required this.featureName,
    this.actionTitle,
    this.actionDescription,
    this.requireCompleteProfile = false,
    this.onAuthenticated,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedTitle = (actionTitle != null && actionTitle!.trim().isNotEmpty)
        ? actionTitle!.trim()
        : 'Masuk Terlebih Dahulu';
    final resolvedDescription =
        (actionDescription != null && actionDescription!.trim().isNotEmpty)
            ? actionDescription!.trim()
            : 'Fitur $featureName memerlukan akun WhatsApp terverifikasi agar data dan stempel tersimpan aman ke cloud.';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: AppRadius.brSheet,
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                decoration: BoxDecoration(
                  color: AppColors.warmBorder,
                  borderRadius: AppRadius.brPill,
                ),
              ),
            ),

            // Icon Shield (desain FE)
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: AppColors.sage,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_person_rounded,
                  color: AppColors.forest,
                  size: 28,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Judul & Deskripsi
            Text(
              resolvedTitle,
              style: AppTypography.h2,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              resolvedDescription,
              style: AppTypography.bodySmall.copyWith(color: AppColors.muted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.md),

            // Pill Metode Login (desain FE)
            Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.sage.withValues(alpha: 0.65),
                  borderRadius: AppRadius.brPill,
                  border: Border.all(
                    color: AppColors.sageBorder.withValues(alpha: 0.7),
                  ),
                ),
                child: Text(
                  'Tersedia via WhatsApp OTP  •  Google  •  Apple',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.forest,
                    fontWeight: FontWeight.w600,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Tombol Masuk / Daftar Akun WISGO (buka LoginScreen + callback BE-2)
            WisgoButton(
              key: const Key('btn_auth_guard_login'),
              label: 'Masuk / Daftar Akun WISGO',
              icon: const Icon(Icons.login_rounded, size: 19),
              variant: WisgoButtonVariant.primary,
              onPressed: () {
                final navigator = Navigator.of(context);
                final onAuth = onAuthenticated;
                navigator.pop();
                navigator
                    .push<bool>(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                )
                    .then((_) {
                  if (ApiConfig.isAuthenticated &&
                      (!requireCompleteProfile ||
                          AuthGuard._isCurrentProfileComplete()) &&
                      onAuth != null) {
                    onAuth();
                  }
                });
              },
            ),
            const SizedBox(height: AppSpacing.sm),

            // Tombol Nanti Saja / Mode Tamu
            WisgoButton(
              key: const Key('btn_auth_guard_guest'),
              label: 'Lanjutkan Jelajah sebagai Tamu',
              variant: WisgoButtonVariant.outline,
              size: WisgoButtonSize.medium,
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileGateSheet extends StatelessWidget {
  final String featureName;

  const _ProfileGateSheet({required this.featureName});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        14,
        24,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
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
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.sage,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.badge_outlined,
                  color: AppColors.forest,
                  size: 28,
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Lengkapi Data Diri Dulu',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Untuk menggunakan fitur $featureName, lengkapi nama dan kontak Anda terlebih dahulu agar identitas peserta tercatat dengan benar.',
              style: AppTypography.bodySmall.copyWith(color: AppColors.muted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            WisgoButton(
              key: const Key('btn_profile_gate_complete'),
              label: 'Lengkapi Sekarang',
              icon: const Icon(Icons.edit_note_rounded, size: 19),
              variant: WisgoButtonVariant.primary,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 10),
            WisgoButton(
              key: const Key('btn_profile_gate_later'),
              label: 'Nanti Saja',
              variant: WisgoButtonVariant.outline,
              size: WisgoButtonSize.medium,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}
