import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';

/// Seksi "Akun" pada Tab Profil (tampil saat pengguna sudah masuk/login).
///
/// Berisi 2 menu berurutan dalam satu kartu rapi bertema WISGO:
/// 1. Keluar dari Akun (beralih ke Mode Tamu tanpa melempar ke SplashScreen)
/// 2. Ajukan Penghapusan Akun (Masa Tenggang 7 Hari, bisa dibatalkan sebelum jatuh tempo)
class AccountActionSection extends StatelessWidget {
  final String userName;
  final VoidCallback onConfirmLogout;
  final VoidCallback? onConfirmLogoutAllDevices;
  final VoidCallback onConfirmDeleteAccount;
  final bool isDeletionScheduled;
  final String? scheduledDeletionDate;
  final int deletionDaysRemaining;
  final VoidCallback? onCancelDeleteAccount;

  const AccountActionSection({
    super.key,
    required this.userName,
    required this.onConfirmLogout,
    this.onConfirmLogoutAllDevices,
    required this.onConfirmDeleteAccount,
    this.isDeletionScheduled = false,
    this.scheduledDeletionDate,
    this.deletionDaysRemaining = 0,
    this.onCancelDeleteAccount,
  });

  @override
  Widget build(BuildContext context) {
    final dueDateLabel = (scheduledDeletionDate ?? '').trim().isNotEmpty
        ? scheduledDeletionDate!.trim()
        : AppLocale.tr('7 hari dari sekarang', '7 days from now');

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

        // Banner Masa Tenggang 7 Hari jika pengguna sedang mengajukan penghapusan akun
        if (isDeletionScheduled) ...[
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6EC),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.45),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.hourglass_top_rounded,
                        color: AppColors.warning,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocale.tr(
                              'Penghapusan Akun Dijadwalkan',
                              'Account Deletion Scheduled',
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            AppLocale.tr(
                              'Masa tenggang tersisa ${deletionDaysRemaining > 0 ? deletionDaysRemaining : 7} hari • Jatuh tempo $dueDateLabel',
                              '${deletionDaysRemaining > 0 ? deletionDaysRemaining : 7} days grace period left • Scheduled $dueDateLabel',
                            ),
                            style: const TextStyle(
                              fontSize: 11.2,
                              fontWeight: FontWeight.w600,
                              color: AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  AppLocale.tr(
                    'Akun Anda tetap bisa diakses selama masa tenggang 7 hari. Batalkan kapan saja sebelum tanggal jatuh tempo agar akun dan data Anda tidak terhapus permanen.',
                    'Your account remains accessible during the 7-day grace period. Cancel anytime before the due date to keep your account and data.',
                  ),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 11),
                SizedBox(
                  width: double.infinity,
                  height: 40,
                  child: ElevatedButton.icon(
                    onPressed: onCancelDeleteAccount,
                    icon: const Icon(Icons.undo_rounded, size: 17),
                    label: Text(
                      AppLocale.tr(
                        'Batalkan Penghapusan Akun',
                        'Cancel Account Deletion',
                      ),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Kartu Menu Akun (Keluar di atas, Ajukan Penghapusan Akun tepat di bawahnya)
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
                icon: isDeletionScheduled
                    ? Icons.schedule_rounded
                    : Icons.person_remove_rounded,
                title: isDeletionScheduled
                    ? AppLocale.tr(
                        'Status Penghapusan Akun',
                        'Account Deletion Status',
                      )
                    : AppLocale.tr(
                        'Ajukan Penghapusan Akun',
                        'Request Account Deletion',
                      ),
                subtitle: isDeletionScheduled
                    ? AppLocale.tr(
                        'Dijadwalkan hapus $dueDateLabel (masa tenggang 7 hari)',
                        'Scheduled for $dueDateLabel (7-day grace period)',
                      )
                    : AppLocale.tr(
                        'Masa tenggang 7 hari sebelum akun dihapus permanen',
                        '7-day grace period before permanent deletion',
                      ),
                onTap: () {
                  if (isDeletionScheduled && onCancelDeleteAccount != null) {
                    _showCancelDeletionSheet(context, dueDateLabel);
                  } else {
                    _showDeleteAccountConfirmationSheet(context);
                  }
                },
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
    bool logoutAllDevices = false;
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
                        'Sesi akun $userName akan diakhiri di server dan tampilan Profil Anda langsung beralih ke Mode Tamu.',
                        'Session for $userName will be revoked on the server and your Profile will switch to Guest Mode.',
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

                    if (onConfirmLogoutAllDevices != null) ...[
                      const SizedBox(height: 12),
                      InkWell(
                        onTap: () => setModalState(
                          () => logoutAllDevices = !logoutAllDevices,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: logoutAllDevices
                                ? const Color(0xFFFAF2F3)
                                : AppColors.bgCard,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: logoutAllDevices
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
                                  value: logoutAllDevices,
                                  activeColor: AppColors.danger,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  onChanged: (v) => setModalState(
                                    () => logoutAllDevices = v ?? false,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AppLocale.tr(
                                        'Keluar dari Semua Perangkat',
                                        'Sign out from all devices',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      AppLocale.tr(
                                        'Cabut seluruh sesi login di HP lain sekaligus',
                                        'Revoke all active sessions on other devices too',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),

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
                                if (logoutAllDevices &&
                                    onConfirmLogoutAllDevices != null) {
                                  onConfirmLogoutAllDevices!();
                                } else {
                                  onConfirmLogout();
                                }
                              },
                              icon: const Icon(Icons.logout_rounded, size: 17),
                              label: Text(
                                logoutAllDevices
                                    ? AppLocale.tr('Keluar Semua', 'Sign Out All')
                                    : AppLocale.tr('Ya, Keluar', 'Sign Out'),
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
                        AppLocale.tr(
                          'MASA TENGGANG 7 HARI',
                          '7-DAY GRACE PERIOD',
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.danger,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    Text(
                      AppLocale.tr(
                        'Ajukan Penghapusan Akun?',
                        'Request Account Deletion?',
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
                        'Akun $userName akan dijadwalkan untuk dihapus permanen setelah masa tenggang 7 hari.',
                        'Account $userName will be scheduled for permanent deletion after a 7-day grace period.',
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
                            Icons.hourglass_top_rounded,
                            AppLocale.tr(
                              'Anda memiliki waktu 7 hari untuk membatalkan pengajuan langsung dari Tab Profil.',
                              'You have 7 days to cancel this request anytime from the Profile tab.',
                            ),
                          ),
                          const SizedBox(height: 9),
                          _buildWarningPoint(
                            Icons.badge_outlined,
                            AppLocale.tr(
                              'Setelah 7 hari, profil, nomor WhatsApp, & kontak darurat akan dihapus permanen.',
                              'After 7 days, your profile, WhatsApp number, & emergency contact will be permanently erased.',
                            ),
                          ),
                          const SizedBox(height: 9),
                          _buildWarningPoint(
                            Icons.workspace_premium_outlined,
                            AppLocale.tr(
                              'Progres paspor digital, XP, & destinasi tersimpan tidak dapat dipulihkan setelah jatuh tempo.',
                              'Digital passport progress, XP, & saved places cannot be recovered after the due date.',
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
                                  'Saya mengerti akun akan dihapus permanen setelah masa tenggang 7 hari jika tidak dibatalkan.',
                                  'I understand my account will be permanently deleted after 7 days unless cancelled.',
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
                              onPressed: isConfirmed
                                  ? () {
                                      Navigator.pop(sheetCtx);
                                      onConfirmDeleteAccount();
                                    }
                                  : null,
                              icon: const Icon(
                                Icons.schedule_send_rounded,
                                size: 17,
                              ),
                              label: Text(
                                AppLocale.tr('Ajukan Hapus', 'Request Delete'),
                                style: const TextStyle(
                                  fontSize: 13,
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

  void _showCancelDeletionSheet(BuildContext context, String dueDateLabel) {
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
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.warmBorder,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppColors.forest.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.verified_user_rounded,
                    color: AppColors.forest,
                    size: 30,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  AppLocale.tr(
                    'Batalkan Penghapusan Akun?',
                    'Cancel Account Deletion?',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  AppLocale.tr(
                    'Penghapusan akun $userName dijadwalkan pada $dueDateLabel. Jika dibatalkan sekarang, akun, XP, dan data tersimpan Anda tetap aktif seperti biasa.',
                    'Account $userName is scheduled for deletion on $dueDateLabel. Cancelling now keeps your account, XP, and saved data active.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(sheetCtx),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.muted,
                            backgroundColor: AppColors.bgCard,
                            side: const BorderSide(color: AppColors.warmBorder),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            AppLocale.tr('Tutup', 'Close'),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            onCancelDeleteAccount?.call();
                          },
                          icon: const Icon(Icons.undo_rounded, size: 17),
                          label: Text(
                            AppLocale.tr('Batalkan Hapus', 'Keep Account'),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.forest,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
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
