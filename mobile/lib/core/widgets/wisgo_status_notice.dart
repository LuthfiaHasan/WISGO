import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Varian tampilan pemberitahuan / peringatan status di seluruh aplikasi WISGO.
enum WisgoNoticeVariant {
  /// Data kosong (misalnya belum ada Trip Go, belum ada berita, atau filter tidak cocok).
  empty,

  /// Halaman atau fitur sedang dalam perbaikan / pemeliharaan (maintenance).
  maintenance,

  /// Gangguan koneksi atau layanan sementara tidak terjangkau.
  warning,

  /// Informasi umum.
  info,
}

class _NoticePalette {
  final Color accent;
  final Color iconBg;
  final Color cardBg;
  final Color border;
  final IconData defaultIcon;
  final String defaultBadge;

  const _NoticePalette({
    required this.accent,
    required this.iconBg,
    required this.cardBg,
    required this.border,
    required this.defaultIcon,
    required this.defaultBadge,
  });
}

_NoticePalette _paletteFor(WisgoNoticeVariant variant) {
  switch (variant) {
    case WisgoNoticeVariant.maintenance:
      return const _NoticePalette(
        accent: AppColors.warningDark,
        iconBg: AppColors.warningBg,
        cardBg: Color(0xFFFFFCF5),
        border: Color(0xFFF2DFB4),
        defaultIcon: Icons.build_circle_outlined,
        defaultBadge: 'Sedang Dalam Perbaikan',
      );
    case WisgoNoticeVariant.warning:
      return const _NoticePalette(
        accent: AppColors.terracotta,
        iconBg: Color(0xFFFDEDE8),
        cardBg: Color(0xFFFFFAF8),
        border: Color(0xFFF3C8BA),
        defaultIcon: Icons.cloud_off_rounded,
        defaultBadge: 'Gangguan Layanan',
      );
    case WisgoNoticeVariant.info:
      return const _NoticePalette(
        accent: AppColors.forest,
        iconBg: AppColors.sage,
        cardBg: AppColors.bgCard,
        border: AppColors.sageBorder,
        defaultIcon: Icons.info_outline_rounded,
        defaultBadge: 'Informasi',
      );
    case WisgoNoticeVariant.empty:
      return const _NoticePalette(
        accent: AppColors.forest,
        iconBg: AppColors.sage,
        cardBg: AppColors.bgCard,
        border: AppColors.warmBorder,
        defaultIcon: Icons.explore_outlined,
        defaultBadge: 'Belum Tersedia',
      );
  }
}

/// Kartu status inline seragam untuk halaman kosong, sedang dalam perbaikan,
/// atau gangguan koneksi/server.
class WisgoStatusNoticeCard extends StatelessWidget {
  final WisgoNoticeVariant variant;
  final String title;
  final String message;
  final String? badgeLabel;
  final IconData? icon;
  final String? primaryActionLabel;
  final VoidCallback? onPrimaryAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  const WisgoStatusNoticeCard({
    super.key,
    required this.variant,
    required this.title,
    required this.message,
    this.badgeLabel,
    this.icon,
    this.primaryActionLabel,
    this.onPrimaryAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  @override
  Widget build(BuildContext context) {
    final p = _paletteFor(variant);
    final effectiveBadge =
        (badgeLabel != null && badgeLabel!.trim().isNotEmpty)
            ? badgeLabel!.trim()
            : p.defaultBadge;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      decoration: BoxDecoration(
        color: p.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: p.iconBg,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              icon ?? p.defaultIcon,
              size: 26,
              color: p.accent,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: p.iconBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              effectiveBadge,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: p.accent,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppColors.muted,
              height: 1.5,
            ),
          ),
          if (primaryActionLabel != null && onPrimaryAction != null ||
              secondaryActionLabel != null && onSecondaryAction != null) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (primaryActionLabel != null && onPrimaryAction != null)
                  ElevatedButton(
                    onPressed: onPrimaryAction,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      primaryActionLabel!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (secondaryActionLabel != null && onSecondaryAction != null)
                  OutlinedButton(
                    onPressed: onSecondaryAction,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.forest,
                      side: const BorderSide(color: AppColors.sageBorder),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      secondaryActionLabel!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Pop-up pemberitahuan / peringatan seragam WISGO.
/// Cocok dipakai saat Trip Go kosong, halaman sedang dalam perbaikan (maintenance),
/// atau layanan sedang mengalami gangguan sementara.
Future<void> showWisgoNoticeDialog(
  BuildContext context, {
  required WisgoNoticeVariant variant,
  required String title,
  required String message,
  String? badgeLabel,
  IconData? icon,
  String dismissLabel = 'Mengerti',
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final p = _paletteFor(variant);
  final effectiveBadge =
      (badgeLabel != null && badgeLabel.trim().isNotEmpty)
          ? badgeLabel.trim()
          : p.defaultBadge;

  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: p.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: p.iconBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon ?? p.defaultIcon,
                  size: 28,
                  color: p.accent,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: p.iconBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  effectiveBadge,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: p.accent,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.muted,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  if (actionLabel != null && onAction != null) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.muted,
                          side: const BorderSide(color: AppColors.warmBorder),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        child: Text(
                          dismissLabel,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(dialogContext).pop();
                          onAction();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        child: Text(
                          actionLabel,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ] else
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        child: Text(
                          dismissLabel,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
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
