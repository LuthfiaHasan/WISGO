import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

/// Header Halaman Tab Utama Seragam WISGO (Beranda, Trip Go, Check-In, Peta, Profil)
/// Mengikuti desain.md: latar AppColors.cream, border bawah AppColors.warmBorder,
/// eyebrow 11px w800 AppColors.brush, judul AppTypography.h1 (19px w800 AppColors.ink),
/// dan aksi pill/bulat seragam tinggi 34px.
class WisgoTabHeader extends StatelessWidget {
  final String? eyebrow;
  final Widget? eyebrowWidget;
  final String title;
  final Widget? leading;
  final List<Widget> actions;

  const WisgoTabHeader({
    super.key,
    this.eyebrow,
    this.eyebrowWidget,
    required this.title,
    this.leading,
    this.actions = const <Widget>[],
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 62),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        border: Border(
          bottom: BorderSide(color: AppColors.warmBorder, width: 1),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (eyebrowWidget != null)
                  eyebrowWidget!
                else if (eyebrow != null && eyebrow!.isNotEmpty)
                  Text(
                    eyebrow!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.9,
                      color: AppColors.brush,
                      height: 1.2,
                    ),
                  ),
                const SizedBox(height: 1),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.h1.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.35,
                    height: 1.18,
                  ),
                ),
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  actions[i],
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Pill aksi/status seragam di kanan header (tinggi baku 34px, radius kapsul)
  static Widget pill({
    Key? key,
    required Widget child,
    VoidCallback? onTap,
    String? tooltip,
    Color backgroundColor = AppColors.bgCard,
    Color borderColor = AppColors.warmBorder,
    EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
      horizontal: 11,
      vertical: 6,
    ),
  }) {
    Widget body = Container(
      height: 34,
      padding: padding,
      decoration: BoxDecoration(
        color: onTap == null ? backgroundColor : null,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: borderColor),
      ),
      alignment: Alignment.center,
      child: child,
    );

    if (onTap != null) {
      body = Material(
        key: key,
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: body,
        ),
      );
    } else if (key != null) {
      body = KeyedSubtree(key: key, child: body);
    }

    if (tooltip != null && tooltip.isNotEmpty) {
      return Tooltip(message: tooltip, child: body);
    }
    return body;
  }

  /// Tombol ikon bulat seragam di kanan header (34×34 visual, border warmBorder)
  static Widget circleButton({
    Key? key,
    required Widget icon,
    required VoidCallback onTap,
    String? tooltip,
    Color backgroundColor = AppColors.bgCard,
    Color borderColor = AppColors.warmBorder,
  }) {
    final btn = Material(
      key: key,
      color: backgroundColor,
      shape: const CircleBorder(),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: borderColor),
          ),
          alignment: Alignment.center,
          child: icon,
        ),
      ),
    );
    if (tooltip != null && tooltip.isNotEmpty) {
      return Tooltip(message: tooltip, child: btn);
    }
    return btn;
  }
}
