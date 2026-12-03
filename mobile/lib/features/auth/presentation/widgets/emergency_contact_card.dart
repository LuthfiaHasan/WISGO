import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/theme/app_colors.dart';

/// Daftar standar Kategori Wisatawan yang konsisten di Lengkapi Profil & Edit Profil.
const List<String> kWisgoTravelerRoles = [
  'Wisatawan Nusantara',
  'Wisatawan Lokal Sumbar',
  'International Traveler',
];

/// Daftar standar Hubungan Kontak Darurat di Lengkapi Profil & Edit Profil.
const List<String> kWisgoEmergencyRelations = [
  'Orang Tua',
  'Pasangan',
  'Saudara',
  'Teman',
];

/// Mengambil angka lokal Indonesia tanpa prefiks `+62`, `62`, atau `0`.
String extractIndonesianLocalDigits(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return '';
  if (digits.startsWith('62')) return digits.substring(2);
  if (digits.startsWith('0')) return digits.substring(1);
  return digits;
}

/// Memformat angka lokal Indonesia menjadi format seragam `+62 812-xxxx-xxxx`.
String formatIndonesianPhone(String localDigits, {bool allowEmpty = false}) {
  final clean = localDigits.replaceAll(RegExp(r'\D'), '');
  if (clean.isEmpty) return allowEmpty ? '' : '+62 812-7578-953';
  if (clean.length <= 3) return '+62 $clean';
  if (clean.length <= 7) {
    return '+62 ${clean.substring(0, 3)}-${clean.substring(3)}';
  }
  return '+62 ${clean.substring(0, 3)}-${clean.substring(3, 7)}-${clean.substring(7)}';
}

/// Card Kontak Darurat yang simpel, bersih, dan seragam antara
/// layar **Lengkapi Profil** (setelah Login) dan **Edit Profil**.
/// Input nomor telepon dibuat bergaya persis seperti input nomor di halaman Login (`+62`).
class EmergencyContactCard extends StatefulWidget {
  const EmergencyContactCard({
    super.key,
    required this.nameController,
    required this.phoneDigitsController,
    required this.selectedRelation,
    required this.onRelationChanged,
    this.onChanged,
    this.onInfoTap,
  });

  final TextEditingController nameController;
  final TextEditingController phoneDigitsController;
  final String selectedRelation;
  final ValueChanged<String> onRelationChanged;
  final VoidCallback? onChanged;
  final VoidCallback? onInfoTap;

  @override
  State<EmergencyContactCard> createState() => _EmergencyContactCardState();
}

class _EmergencyContactCardState extends State<EmergencyContactCard> {
  final FocusNode _phoneFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _phoneFocus.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _phoneFocus.removeListener(_onFocusChanged);
    _phoneFocus.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  bool get _isFilled =>
      widget.nameController.text.trim().isNotEmpty &&
      widget.phoneDigitsController.text.trim().length >= 8;

  void _handlePhoneChanged(String raw) {
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('62')) {
      digits = digits.substring(2);
    } else if (digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    if (digits.length > 13) {
      digits = digits.substring(0, 13);
    }
    if (digits != widget.phoneDigitsController.text) {
      widget.phoneDigitsController.value = TextEditingValue(
        text: digits,
        selection: TextSelection.collapsed(offset: digits.length),
      );
    }
    setState(() {});
    widget.onChanged?.call();
  }

  void _clearPhone() {
    widget.phoneDigitsController.clear();
    setState(() {});
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isFilled = _isFilled;
    final phoneFocused = _phoneFocus.hasFocus;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.creamSubtle,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFEF4444).withValues(alpha: 0.72),
          width: 1.35,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header ringkas 1 baris (tepi card merah, isi putih & krem bersih)
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.health_and_safety_rounded,
                  size: 16,
                  color: Color(0xFFDC2626),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  AppLocale.tr('Kontak Darurat', 'Emergency Contact'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isFilled ? AppColors.sage : AppColors.cream,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isFilled
                        ? AppColors.sageBorder
                        : AppColors.warmBorder,
                  ),
                ),
                child: Text(
                  isFilled
                      ? AppLocale.tr('Aktif', 'Active')
                      : AppLocale.tr('Opsional', 'Optional'),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: isFilled ? AppColors.forest : AppColors.muted,
                  ),
                ),
              ),
              if (widget.onInfoTap != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  onTap: widget.onInfoTap,
                  borderRadius: BorderRadius.circular(999),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 11),

          // Hubungan (ringkas 1 wrap — krem & hijau selaras dengan card di atasnya)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: kWisgoEmergencyRelations.map((rel) {
              final active = widget.selectedRelation == rel;
              return InkWell(
                onTap: () {
                  widget.onRelationChanged(rel);
                  widget.onChanged?.call();
                },
                borderRadius: BorderRadius.circular(999),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5.5,
                  ),
                  decoration: BoxDecoration(
                    color: active ? AppColors.forest : Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: active ? AppColors.forest : AppColors.warmBorder,
                    ),
                  ),
                  child: Text(
                    rel,
                    style: TextStyle(
                      fontSize: 11.2,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: active ? Colors.white : AppColors.ink,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 11),

          // Input Nama Kontak Darurat (tanpa contoh nama, selaras krem-putih)
          TextField(
            controller: widget.nameController,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) {
              setState(() {});
              widget.onChanged?.call();
            },
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
            decoration: InputDecoration(
              hintText: AppLocale.tr(
                'Masukkan nama keluarga / kerabat',
                'Enter family / relative name',
              ),
              hintStyle: const TextStyle(
                fontSize: 13,
                color: AppColors.muted,
              ),
              prefixIcon: const Icon(
                Icons.person_outline_rounded,
                size: 18,
                color: AppColors.forest,
              ),
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.sageBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.sageBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AppColors.forest,
                  width: 1.5,
                ),
              ),
            ),
          ),

          const SizedBox(height: 9),

          // Input Nomor Kontak Darurat (Gaya persis seperti input +62 di halaman Login)
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: phoneFocused ? AppColors.forest : AppColors.sageBorder,
                width: phoneFocused ? 1.5 : 1.1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(12.5),
                      bottomLeft: Radius.circular(12.5),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.phone_outlined,
                        size: 15,
                        color: AppColors.forest,
                      ),
                      SizedBox(width: 5),
                      Text(
                        '+62',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.forest,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: widget.phoneDigitsController,
                    focusNode: _phoneFocus,
                    keyboardType: TextInputType.number,
                    cursorColor: AppColors.forest,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(13),
                    ],
                    onChanged: _handlePhoneChanged,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.forest,
                      letterSpacing: 0.3,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                    decoration: const InputDecoration(
                      hintText: '812-xxxx-xxxx',
                      hintStyle: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                    ),
                  ),
                ),
                if (widget.phoneDigitsController.text.isNotEmpty)
                  GestureDetector(
                    onTap: _clearPhone,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        AppLocale.tr('Hapus', 'Clear'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pemilih Kategori Wisatawan yang simpel (1 baris 3 segmen rapi)
/// dan seragam di Lengkapi Profil & Edit Profil.
class TravelerRoleSelector extends StatelessWidget {
  const TravelerRoleSelector({
    super.key,
    required this.selectedRole,
    required this.onSelected,
  });

  final String selectedRole;
  final ValueChanged<String> onSelected;

  static const List<({String value, String shortLabel})> _items = [
    (value: 'Wisatawan Lokal Sumbar', shortLabel: 'Lokal Sumbar'),
    (value: 'Wisatawan Nusantara', shortLabel: 'Nusantara'),
    (value: 'International Traveler', shortLabel: 'Mancanegara'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.cream.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warmBorder),
      ),
      child: Row(
        children: _items.map((item) {
          final active = selectedRole == item.value;
          return Expanded(
            child: InkWell(
              onTap: () => onSelected(item.value),
              borderRadius: BorderRadius.circular(10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 170),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                decoration: BoxDecoration(
                  color: active ? AppColors.forest : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  item.shortLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: active ? Colors.white : AppColors.ink,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Dialog panduan profil terstruktur & informatif yang seragam antara
/// "Kenapa Lengkapi Profil?" (Lengkapi Profil) dan "Bantuan Profil" (Edit Profil).
Future<void> showProfileInfoGuideDialog(
  BuildContext context, {
  required String title,
  required String subtitle,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.warmBorder),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // HEADER JELAS TERPISAH (Latar Sage Lembut + Garis Pemisah Bawah)
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
              decoration: BoxDecoration(
                color: AppColors.sage.withValues(alpha: 0.55),
                border: const Border(
                  bottom: BorderSide(color: AppColors.sageBorder, width: 1.0),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.forest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.verified_user_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 1.5),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.forest,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),

            // ISI PEMBERITAHUAN (Latar Putih Bersih + Pembatas Halus Antar Poin)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ProfileGuideRow(
                    icon: Icons.badge_outlined,
                    iconBg: AppColors.sage,
                    iconColor: AppColors.forest,
                    title: AppLocale.tr(
                      'Identitas, WA & Kategori',
                      'Identity, WA & Category',
                    ),
                    desc: AppLocale.tr(
                      'Digunakan untuk koordinasi Trip Go, ulasan destinasi, dan Paspor Digital WISGO.',
                      'Used for Trip Go coordination, reviews, and your WISGO Digital Passport.',
                    ),
                  ),
                  const Divider(height: 18, color: AppColors.warmBorder),
                  _ProfileGuideRow(
                    icon: Icons.location_on_outlined,
                    iconBg: AppColors.sage,
                    iconColor: AppColors.forest,
                    title: AppLocale.tr(
                      'Wilayah Asal',
                      'Home Region',
                    ),
                    desc: AppLocale.tr(
                      'Menyesuaikan rekomendasi destinasi baru dan info wisata di sekitarmu.',
                      'Tailors nearby destination alerts and regional travel updates.',
                    ),
                  ),
                  const Divider(height: 18, color: AppColors.warmBorder),
                  _ProfileGuideRow(
                    icon: Icons.mail_outline_rounded,
                    iconBg: AppColors.sage,
                    iconColor: AppColors.forest,
                    title: AppLocale.tr(
                      'Email (Opsional)',
                      'Email (Optional)',
                    ),
                    desc: AppLocale.tr(
                      'Untuk salinan e-tiket, bukti transaksi, serta keamanan pemulihan akun.',
                      'For e-ticket copies, receipts, and account recovery.',
                    ),
                  ),
                  const Divider(height: 18, color: AppColors.warmBorder),
                  _ProfileGuideRow(
                    icon: Icons.health_and_safety_rounded,
                    iconBg: const Color(0xFFFEF2F2),
                    iconColor: const Color(0xFFDC2626),
                    title: AppLocale.tr(
                      'Kontak Darurat SOS',
                      'SOS Emergency Contact',
                    ),
                    desc: AppLocale.tr(
                      'Nomor keluarga/kerabat penerima titik GPS saat tombol Darurat SOS ditekan.',
                      'Family/relative number that receives your GPS coordinates during SOS.',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.creamSubtle,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Text(
                      AppLocale.tr(
                        'Data bersifat privat dan dapat diubah kapan saja di menu Edit Profil.',
                        'Your data stays private and can be updated anytime in Edit Profile.',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 42,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        AppLocale.tr('Mengerti', 'Got it'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Dialog informasi khusus untuk ikon info di dalam Card Kontak Darurat.
Future<void> showEmergencyContactInfoDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 26),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // HEADER MERAH LEMBUT TERPISAH + GARIS PEMISAH BAWAH
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
              decoration: const BoxDecoration(
                color: Color(0xFFFEF2F2),
                border: Border(
                  bottom: BorderSide(color: Color(0xFFFECACA), width: 1.0),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.health_and_safety_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocale.tr(
                            'Kontak Darurat SOS',
                            'SOS Emergency Contact',
                          ),
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF991B1B),
                          ),
                        ),
                        const SizedBox(height: 1.5),
                        Text(
                          AppLocale.tr(
                            'Perlindungan ekstra di jalur wisata',
                            'Extra safety on travel routes',
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 19,
                      color: Color(0xFFB91C1C),
                    ),
                  ),
                ],
              ),
            ),

            // ISI PEMBERITAHUAN (Latar Putih Bersih + Garis Pemisah Halus)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ProfileGuideRow(
                    icon: Icons.sos_rounded,
                    iconBg: const Color(0xFFFEF2F2),
                    iconColor: const Color(0xFFDC2626),
                    title: AppLocale.tr(
                      'Terhubung Otomatis ke SOS',
                      'Auto-Linked to SOS',
                    ),
                    desc: AppLocale.tr(
                      'Saat tombol Darurat SOS ditekan, nomor ini disiapkan sebagai penerima lokasi GPS Anda.',
                      'When SOS is triggered, this number is pre-filled to receive your GPS location.',
                    ),
                  ),
                  const Divider(height: 18, color: AppColors.warmBorder),
                  _ProfileGuideRow(
                    icon: Icons.satellite_alt_rounded,
                    iconBg: AppColors.sage,
                    iconColor: AppColors.forest,
                    title: AppLocale.tr(
                      'Tetap Aktif Saat Blank Spot',
                      'Works in Blank Spots',
                    ),
                    desc: AppLocale.tr(
                      'Koordinat GPS satelit dapat disalin atau dikirim via SMS walau internet terputus.',
                      'Satellite GPS coordinates can still be shared via SMS even without internet.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 42,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        AppLocale.tr('Mengerti', 'Got it'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ProfileGuideRow extends StatelessWidget {
  const _ProfileGuideRow({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.desc,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String desc;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 16, color: iconColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 1.5),
              Text(
                desc,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                  height: 1.38,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
