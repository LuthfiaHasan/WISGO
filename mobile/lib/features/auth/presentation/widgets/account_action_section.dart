import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';

/// Seksi "Akun" pada Tab Profil (tampil saat pengguna sudah masuk/login).
///
/// Berisi 2 menu berurutan dalam satu kartu rapi bertema WISGO:
/// 1. Keluar dari Akun (beralih ke Mode Tamu tanpa melempar ke SplashScreen)
/// 2. Hapus Akun (di bawah Keluar, dengan konfirmasi permanen yang aman)
class AccountActionSection extends StatelessWidget {
  final String userName;
  final VoidCallback onConfirmLogout;
  final VoidCallback onConfirmDeleteAccount;

  const AccountActionSection({
    super.key,
    required this.userName,
    required this.onConfirmLogout,
    required this.onConfirmDeleteAccount,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Seksi "| Akun" (selaras referensi dengan palet warna WISGO)
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                AppLocale.tr('Akun', 'Account'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.danger,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),

        // Kartu Menu Akun (Keluar di atas, Hapus Akun tepat di bawahnya)
        Container(
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.warmBorder),
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _buildAccountRow(
                icon: Icons.logout_rounded,
                title: AppLocale.tr('Keluar dari Akun', 'Sign Out'),
                subtitle: AppLocale.tr(
                  'Keluar sesi & lanjut jelajah sebagai Tamu',
                  'End session & continue browsing as Guest',
                ),
                onTap: () => _showLogoutConfirmationSheet(context),
              ),
              Divider(
                height: 1,
                indent: 68,
                endIndent: 16,
                color: AppColors.warmBorder.withValues(alpha: 0.85),
              ),
              _buildAccountRow(
                icon: Icons.person_remove_rounded,
                title: AppLocale.tr('Hapus Akun', 'Delete Account'),
                subtitle: AppLocale.tr(
                  'Hapus akun & seluruh data profil permanen',
                  'Permanently delete your account & profile data',
                ),
                onTap: () => _showDeleteAccountConfirmationSheet(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccountRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFFAF2F3),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.14),
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: 20,
                  color: AppColors.danger,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                        letterSpacing: -0.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.sage.withValues(alpha: 0.72),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.forest,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLogoutConfirmationSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag Handle
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.warmBorder,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 20),

                // Double-ring Emblem Icon
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF2F3),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.22),
                        width: 1.2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.logout_rounded,
                      color: AppColors.danger,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                Text(
                  AppLocale.tr('Keluar dari Akun WISGO?', 'Sign Out of WISGO?'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  AppLocale.tr(
                    'Sesi akun $userName akan diakhiri dan tampilan Profil Anda langsung beralih ke Mode Tamu.',
                    'Session for $userName will end and your Profile will switch to Guest Mode.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.muted,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),

                // Reassurance Info Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: AppColors.bgCard,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.warmBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.verified_user_outlined,
                          size: 17,
                          color: AppColors.forest,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          AppLocale.tr(
                            'Data akun, stempel paspor digital, dan XP Anda tetap tersimpan aman. Anda dapat masuk kembali kapan saja.',
                            'Your account data, digital passport stamps, and XP remain safely saved for whenever you sign back in.',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.ink,
                            height: 1.42,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // Action Buttons
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(sheetCtx),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.forest,
                            backgroundColor: AppColors.bgCard,
                            side: const BorderSide(color: AppColors.sageBorder),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: 0,
                          ),
                          child: Text(
                            AppLocale.tr('Batal', 'Cancel'),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            onConfirmLogout();
                          },
                          icon: const Icon(Icons.logout_rounded, size: 17),
                          label: Text(
                            AppLocale.tr('Ya, Keluar', 'Sign Out'),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.danger,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showDeleteAccountConfirmationSheet(BuildContext context) {
    bool isConfirmed = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Container(
              decoration: const BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Drag Handle
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.warmBorder,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Double-ring Warning Emblem
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.09),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAF2F3),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.danger.withValues(alpha: 0.28),
                            width: 1.2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.person_remove_rounded,
                          color: AppColors.danger,
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Pill Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAF2F3),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.danger.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Text(
                        AppLocale.tr('TINDAKAN PERMANEN', 'PERMANENT ACTION'),
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.danger,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    Text(
                      AppLocale.tr(
                        'Hapus Akun Secara Permanen?',
                        'Permanently Delete Account?',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppLocale.tr(
                        'Akun $userName akan dihapus dan tidak dapat dipulihkan kembali.',
                        'Account $userName will be permanently removed and cannot be recovered.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Impact List Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.bgCard,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.danger.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Column(
                        children: [
                          _buildWarningPoint(
                            Icons.badge_outlined,
                            AppLocale.tr(
                              'Profil, nomor WhatsApp, & kontak darurat akan dihapus.',
                              'Profile, WhatsApp number, & emergency contact will be erased.',
                            ),
                          ),
                          const SizedBox(height: 9),
                          _buildWarningPoint(
                            Icons.workspace_premium_outlined,
                            AppLocale.tr(
                              'Progres paspor digital, XP, & destinasi tersimpan ikut terhapus.',
                              'Digital passport progress, XP, & saved places will be cleared.',
                            ),
                          ),
                          const SizedBox(height: 9),
                          _buildWarningPoint(
                            Icons.person_outline_rounded,
                            AppLocale.tr(
                              'Anda akan langsung beralih ke Mode Tamu di Tab Profil.',
                              'You will immediately switch to Guest Mode on the Profile tab.',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Interactive Safety Confirmation Checkbox
                    InkWell(
                      onTap: () => setModalState(() => isConfirmed = !isConfirmed),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isConfirmed
                              ? const Color(0xFFFAF2F3)
                              : AppColors.bgCard,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isConfirmed
                                ? AppColors.danger.withValues(alpha: 0.35)
                                : AppColors.warmBorder,
                          ),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: Checkbox(
                                value: isConfirmed,
                                activeColor: AppColors.danger,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                onChanged: (v) => setModalState(
                                  () => isConfirmed = v ?? false,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                AppLocale.tr(
                                  'Saya mengerti akun dan seluruh data saya akan dihapus permanen.',
                                  'I understand my account and all data will be permanently deleted.',
                                ),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(sheetCtx),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.forest,
                                backgroundColor: AppColors.bgCard,
                                side: const BorderSide(
                                  color: AppColors.sageBorder,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                elevation: 0,
                              ),
                              child: Text(
                                AppLocale.tr('Batalkan', 'Cancel'),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: ElevatedButton.icon(
                              onPressed: isConfirmed
                                  ? () {
                                      Navigator.pop(sheetCtx);
                                      onConfirmDeleteAccount();
                                    }
                                  : null,
                              icon: const Icon(
                                Icons.delete_forever_rounded,
                                size: 18,
                              ),
                              label: Text(
                                AppLocale.tr('Hapus Akun', 'Delete Account'),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.danger,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor:
                                    AppColors.danger.withValues(alpha: 0.30),
                                disabledForegroundColor:
                                    Colors.white.withValues(alpha: 0.85),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildWarningPoint(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.danger),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.ink,
              height: 1.38,
            ),
          ),
        ),
      ],
    );
  }
}
