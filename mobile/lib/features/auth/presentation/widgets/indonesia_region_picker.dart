import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';

/// Kotak pilihan bergaya dropdown modern untuk memilih Wilayah Indonesia
/// (Provinsi / Kota & Kabupaten) yang dipakai bersama di Lengkapi Profil
/// dan Ganti Profil agar pengalaman pengguna konsisten 100%.
class RegionSelectorField extends StatelessWidget {
  const RegionSelectorField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.isLoading = false,
    this.backgroundColor = AppColors.bgCard,
    this.compact = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;
  final bool isLoading;
  final Color backgroundColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final radius = compact ? 14.0 : 15.0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading ? null : onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 14,
            vertical: compact ? 10 : 12,
          ),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Row(
            children: [
              Container(
                width: compact ? 32 : 34,
                height: compact ? 32 : 34,
                decoration: BoxDecoration(
                  color: AppColors.sage.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: compact ? 16 : 17,
                  color: AppColors.forest,
                ),
              ),
              SizedBox(width: compact ? 10 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isLoading
                          ? AppLocale.tr('Memuat wilayah…', 'Loading…')
                          : value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 13.5 : 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (isLoading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.forest,
                  ),
                )
              else
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: compact ? 20 : 22,
                  color: AppColors.forest,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet pencarian wilayah Indonesia (Provinsi / Kota & Kabupaten)
/// dengan pencarian langsung, highlight item aktif, dan lencana opsional.
Future<T?> showIndonesiaRegionPickerSheet<T>(
  BuildContext context, {
  required String title,
  required String searchHint,
  required List<T> items,
  required String selectedId,
  required String Function(T) idOf,
  required String Function(T) labelOf,
  String? Function(T)? badgeOf,
}) {
  String query = '';
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = query.trim().isEmpty
              ? items
              : items
                  .where(
                    (item) => labelOf(item)
                        .toLowerCase()
                        .contains(query.trim().toLowerCase()),
                  )
                  .toList();
          final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;

          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Container(
              height: MediaQuery.of(ctx).size.height * 0.72,
              decoration: const BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.warmBorder,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetCtx),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppColors.muted,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      onChanged: (v) => setModalState(() => query = v),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                      decoration: InputDecoration(
                        hintText: searchHint,
                        hintStyle: const TextStyle(
                          fontSize: 13,
                          color: AppColors.muted,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          size: 19,
                          color: AppColors.forest,
                        ),
                        filled: true,
                        fillColor: AppColors.bgCard,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: AppColors.warmBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: AppColors.warmBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: AppColors.forest,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(
                                AppLocale.tr(
                                  'Wilayah tidak ditemukan.',
                                  'Region not found.',
                                ),
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.muted,
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (_, idx) {
                                final item = filtered[idx];
                                final active = idOf(item) == selectedId;
                                final badge = badgeOf?.call(item);
                                return InkWell(
                                  onTap: () => Navigator.pop(sheetCtx, item),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? AppColors.sage
                                              .withValues(alpha: 0.72)
                                          : AppColors.bgCard,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: active
                                            ? AppColors.forest
                                                .withValues(alpha: 0.45)
                                            : AppColors.warmBorder,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            labelOf(item),
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: active
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                              color: active
                                                  ? AppColors.forest
                                                  : AppColors.ink,
                                            ),
                                          ),
                                        ),
                                        if (badge != null) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.forest,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              badge,
                                              style: const TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: AppColors.cream,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                        if (active)
                                          const Icon(
                                            Icons.check_circle_rounded,
                                            size: 18,
                                            color: AppColors.forest,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
