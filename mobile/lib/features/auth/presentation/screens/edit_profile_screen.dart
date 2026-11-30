import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../services/auth_session.dart';
import '../../services/indonesia_region_service.dart';
import '../widgets/profile_photo_crop_dialog.dart';

/// Halaman Penuh Ganti Profil Wisatawan WISGO
/// - Pasang/ganti foto profil langsung dari Galeri / Kamera (Crop 1:1 + Kompresi + Siap Upload BE)
/// - Input underline minimalis (Nama, Nomor HP +62 Terverifikasi, Email opsional)
/// - Card Khusus Kontak Darurat SOS yang menonjol & cepat dikenali
/// - Detail lainnya: Dropdown wilayah berjenjang (Provinsi -> Kota/Kabupaten) + Kategori Wisatawan
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    this.initialName,
    this.initialPhone,
    this.initialOrigin,
    this.initialRole,
  });

  final String? initialName;
  final String? initialPhone;
  final String? initialOrigin;
  final String? initialRole;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final ImagePicker _imagePicker = ImagePicker();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneDigitsCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _emergencyNameCtrl;
  late final TextEditingController _emergencyPhoneDigitsCtrl;

  late String _selectedAvatarMode;
  Uint8List? _customPhotoBytes;
  late String _selectedRole;
  late String _selectedEmergencyRelation;
  late IndonesiaProvince _selectedProvince;
  late IndonesiaCity _selectedCity;

  List<IndonesiaProvince> _provinces = const [];
  List<IndonesiaCity> _cities = const [];
  bool _isLoadingRegions = false;
  bool _isSaving = false;
  bool _showExtraDetails = true;

  static const List<String> _roles = [
    'Wisatawan Nusantara',
    'Wisatawan Lokal Sumbar',
    'International Traveler',
  ];

  static const List<String> _emergencyRelations = [
    'Orang Tua',
    'Pasangan',
    'Saudara',
    'Teman',
  ];

  @override
  void initState() {
    super.initState();
    final session = AuthSession.instance;

    final rawName = ApiConfig.currentUser?.fullName.isNotEmpty == true
        ? ApiConfig.currentUser!.fullName
        : (widget.initialName?.trim().isNotEmpty == true
            ? widget.initialName!.trim()
            : session.userName);

    final rawPhone = ApiConfig.currentUser?.phoneNumber.isNotEmpty == true
        ? ApiConfig.currentUser!.phoneNumber
        : (widget.initialPhone?.trim().isNotEmpty == true
            ? widget.initialPhone!.trim()
            : session.userPhone);

    _nameCtrl = TextEditingController(text: rawName);
    _phoneDigitsCtrl = TextEditingController(
      text: _extractLocalIndonesianDigits(rawPhone),
    );
    _emailCtrl = TextEditingController(text: session.userEmail);
    _emergencyNameCtrl = TextEditingController(
      text: session.emergencyContactName,
    );
    _emergencyPhoneDigitsCtrl = TextEditingController(
      text: _extractLocalIndonesianDigits(session.emergencyContactPhone),
    );

    _selectedAvatarMode = session.avatarMode;
    _customPhotoBytes = session.avatarBytes;

    final candidateRole = widget.initialRole?.trim().isNotEmpty == true
        ? widget.initialRole!.trim()
        : session.userRole;
    _selectedRole = _roles.contains(candidateRole) ? candidateRole : _roles.first;

    _selectedEmergencyRelation =
        _emergencyRelations.contains(session.emergencyContactRelation)
            ? session.emergencyContactRelation
            : _emergencyRelations.first;

    final rawOrigin = widget.initialOrigin?.trim().isNotEmpty == true
        ? widget.initialOrigin!.trim()
        : session.userOrigin;
    final resolved =
        IndonesiaRegionService.instance.resolveInitialSelection(rawOrigin);
    _selectedProvince = resolved.province;
    _selectedCity = resolved.city;

    _loadInitialRegions();
  }

  Future<void> _loadInitialRegions() async {
    setState(() => _isLoadingRegions = true);
    final provs = await IndonesiaRegionService.instance.getProvinces();
    final cities =
        await IndonesiaRegionService.instance.getCities(_selectedProvince.id);
    if (!mounted) return;
    setState(() {
      _provinces = provs;
      _cities = cities;
      if (!_cities.any((c) => c.id == _selectedCity.id) && _cities.isNotEmpty) {
        _selectedCity = _cities.first;
      }
      _isLoadingRegions = false;
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneDigitsCtrl.dispose();
    _emailCtrl.dispose();
    _emergencyNameCtrl.dispose();
    _emergencyPhoneDigitsCtrl.dispose();
    super.dispose();
  }

  /// Mengambil angka lokal Indonesia tanpa prefiks `+62`, `62`, atau `0`.
  String _extractLocalIndonesianDigits(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('62')) return digits.substring(2);
    if (digits.startsWith('0')) return digits.substring(1);
    return digits;
  }

  String _formatSavedPhone(String localDigits, {bool allowEmpty = false}) {
    final clean = localDigits.replaceAll(RegExp(r'\D'), '');
    if (clean.isEmpty) return allowEmpty ? '' : '+62 812-7578-953';
    if (clean.length <= 3) return '+62 $clean';
    if (clean.length <= 7) {
      return '+62 ${clean.substring(0, 3)}-${clean.substring(3)}';
    }
    return '+62 ${clean.substring(0, 3)}-${clean.substring(3, 7)}-${clean.substring(7)}';
  }

  String get _previewInitials {
    final text = _nameCtrl.text.trim();
    if (text.isEmpty) return 'WS';
    final parts = text
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.length > 1) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return parts.first
        .substring(0, parts.first.length >= 2 ? 2 : 1)
        .toUpperCase();
  }

  bool get _hasEmergencyFilled =>
      _emergencyNameCtrl.text.trim().isNotEmpty &&
      _emergencyPhoneDigitsCtrl.text.trim().length >= 8;

  bool get _canSave =>
      !_isSaving &&
      _nameCtrl.text.trim().isNotEmpty &&
      _phoneDigitsCtrl.text.trim().length >= 8;

  Future<void> _saveProfile() async {
    if (!_canSave) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.tr(
              'Nama dan Nomor HP (minimal 8 digit) wajib diisi.',
              'Name and phone number (min. 8 digits) are required.',
            ),
          ),
          backgroundColor: AppColors.terracotta,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    final nextName = _nameCtrl.text.trim();
    final nextPhone = _formatSavedPhone(_phoneDigitsCtrl.text.trim());
    final nextEmergencyPhone = _formatSavedPhone(
      _emergencyPhoneDigitsCtrl.text.trim(),
      allowEmpty: true,
    );
    final nextOrigin = '${_selectedCity.name}, ${_selectedProvince.name}';

    AuthSession.instance.updateProfile(
      name: nextName,
      phone: nextPhone,
      email: _emailCtrl.text.trim(),
      origin: nextOrigin,
      provinceId: _selectedProvince.id,
      provinceName: _selectedProvince.name,
      cityId: _selectedCity.id,
      cityName: _selectedCity.name,
      emergencyContactName: _emergencyNameCtrl.text.trim(),
      emergencyContactPhone: nextEmergencyPhone,
      emergencyContactRelation: _selectedEmergencyRelation,
      role: _selectedRole,
      avatarMode: _selectedAvatarMode,
      avatarBytes: _selectedAvatarMode == 'custom_photo' ? _customPhotoBytes : null,
      clearAvatarBytes: _selectedAvatarMode != 'custom_photo',
      isProfileComplete: true,
    );

    // Unggah multipart ke Backend jika pengguna memilih foto galeri/kamera
    if (_selectedAvatarMode == 'custom_photo' && _customPhotoBytes != null) {
      await AuthSession.instance.uploadAvatarMultipart(_customPhotoBytes!);
    }

    if (!mounted) return;
    setState(() => _isSaving = false);
    Navigator.pop(context, true);
  }

  Future<void> _pickProfilePhoto(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 84,
      );
      if (picked == null) return;

      final rawBytes = await picked.readAsBytes();
      if (!mounted) return;

      // Validasi batas aman ukuran file sebelum crop (maks 5 MB raw -> crop ~200 KB)
      if (rawBytes.lengthInBytes > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.terracotta,
            behavior: SnackBarBehavior.floating,
            content: Text(
              AppLocale.tr(
                'Ukuran foto terlalu besar. Pilih foto maksimal 5 MB.',
                'Photo is too large. Please choose a photo under 5 MB.',
              ),
            ),
          ),
        );
        return;
      }

      final cropped = await ProfilePhotoCropDialog.show(
        context,
        rawImageBytes: rawBytes,
      );
      if (cropped == null || !mounted) return;

      setState(() {
        _customPhotoBytes = cropped;
        _selectedAvatarMode = 'custom_photo';
      });
    } on PlatformException catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.terracotta,
          behavior: SnackBarBehavior.floating,
          content: Text(
            AppLocale.tr(
              'Izin akses galeri/kamera ditolak. Aktifkan di Pengaturan perangkat Anda.',
              'Gallery/camera permission denied. Enable it in device settings.',
            ),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.terracotta,
          behavior: SnackBarBehavior.floating,
          content: Text(
            AppLocale.tr(
              'Gagal membuka galeri/kamera pada perangkat ini.',
              'Could not open gallery/camera on this device.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _openProvincePicker() async {
    final list = _provinces.isNotEmpty
        ? _provinces
        : await IndonesiaRegionService.instance.getProvinces();
    if (!mounted) return;

    final chosen = await _showSearchablePickerSheet<IndonesiaProvince>(
      title: AppLocale.tr('Pilih Provinsi', 'Select Province'),
      searchHint: AppLocale.tr('Cari nama provinsi…', 'Search province…'),
      items: list,
      selectedId: _selectedProvince.id,
      idOf: (p) => p.id,
      labelOf: (p) => p.name,
      badgeOf: (p) => p.id == '13' ? 'WISGO' : null,
    );

    if (chosen == null || chosen.id == _selectedProvince.id || !mounted) return;

    setState(() {
      _selectedProvince = chosen;
      _isLoadingRegions = true;
    });

    final nextCities = await IndonesiaRegionService.instance.getCities(chosen.id);
    if (!mounted) return;
    setState(() {
      _cities = nextCities;
      if (nextCities.isNotEmpty) {
        _selectedCity = nextCities.first;
      }
      _isLoadingRegions = false;
    });
  }

  Future<void> _openCityPicker() async {
    final list = _cities.isNotEmpty
        ? _cities
        : await IndonesiaRegionService.instance.getCities(_selectedProvince.id);
    if (!mounted) return;

    final chosen = await _showSearchablePickerSheet<IndonesiaCity>(
      title: AppLocale.tr(
        'Pilih Kota / Kabupaten (${_selectedProvince.name})',
        'Select City / Regency (${_selectedProvince.name})',
      ),
      searchHint: AppLocale.tr('Cari kota atau kabupaten…', 'Search city or regency…'),
      items: list,
      selectedId: _selectedCity.id,
      idOf: (c) => c.id,
      labelOf: (c) => c.name,
    );

    if (chosen == null || !mounted) return;
    setState(() => _selectedCity = chosen);
  }

  Future<T?> _showSearchablePickerSheet<T>({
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
                    .where((item) => labelOf(item)
                        .toLowerCase()
                        .contains(query.trim().toLowerCase()))
                    .toList();

            return Container(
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
                          borderSide: const BorderSide(color: AppColors.warmBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.warmBorder),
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
                              separatorBuilder: (_, __) => const SizedBox(height: 6),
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
                                          ? AppColors.sage.withValues(alpha: 0.72)
                                          : AppColors.bgCard,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: active
                                            ? AppColors.forest.withValues(alpha: 0.45)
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
                                              borderRadius: BorderRadius.circular(999),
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
            );
          },
        );
      },
    );
  }

  void _showHelpDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: AppColors.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.verified_user_rounded,
                color: AppColors.brush,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                AppLocale.tr('Bantuan Profil', 'Profile Help'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          content: Text(
            AppLocale.tr(
              'Nomor HP diverifikasi melalui OTP WhatsApp sebagai identitas utama akun WISGO. Kontak Darurat dipakai otomatis saat tombol SOS ditekan, sedangkan Wilayah Asal dipakai untuk info wisata sesuai provinsi Anda.',
              'Your phone number is verified via WhatsApp OTP. Emergency Contact is used during SOS alerts, and your Home Region powers province-based tourism updates.',
            ),
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: AppColors.muted,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                AppLocale.tr('Mengerti', 'Got it'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.brush,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _openAvatarPickerSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        final options = <({String id, String label})>[
          (
            id: 'default_3d',
            label: AppLocale.tr('Avatar 3D Default', 'Default 3D Avatar'),
          ),
          (
            id: 'initials_forest',
            label: AppLocale.tr('Inisial Hijau Hutan', 'Forest Initials'),
          ),
          (
            id: 'initials_info',
            label: AppLocale.tr('Inisial Biru Samudra', 'Ocean Initials'),
          ),
          (
            id: 'initials_terracotta',
            label: AppLocale.tr('Inisial Terakota', 'Terracotta Initials'),
          ),
          (
            id: 'initials_gold',
            label: AppLocale.tr('Inisial Emas Minang', 'Minang Gold Initials'),
          ),
        ];

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.warmBorder,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  AppLocale.tr('Pasang / Ganti Foto Profil', 'Change Profile Photo'),
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppLocale.tr(
                    'Pilih foto dari galeri/kamera (crop 1:1 & kompresi otomatis) atau pakai avatar WISGO.',
                    'Choose from gallery/camera (1:1 crop & auto-compress) or use a WISGO avatar.',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 14),

                // 2 Aksi Utama: Galeri & Kamera
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickProfilePhoto(ImageSource.gallery);
                        },
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.forest,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.photo_library_rounded,
                                color: AppColors.cream,
                                size: 22,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                AppLocale.tr('Pilih dari Galeri', 'From Gallery'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.cream,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickProfilePhoto(ImageSource.camera);
                        },
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.sage.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppColors.sageBorder),
                          ),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.photo_camera_rounded,
                                color: AppColors.forest,
                                size: 22,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                AppLocale.tr('Ambil Foto', 'Take Photo'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),
                Text(
                  AppLocale.tr('Atau Pilih Avatar WISGO', 'Or Choose WISGO Avatar'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 10),

                ...options.map((opt) {
                  final active = _selectedAvatarMode == opt.id;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: () {
                        setState(() => _selectedAvatarMode = opt.id);
                        Navigator.pop(ctx);
                      },
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: active
                              ? AppColors.sage.withValues(alpha: 0.72)
                              : Colors.white.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: active
                                ? AppColors.brush.withValues(alpha: 0.45)
                                : AppColors.warmBorder,
                          ),
                        ),
                        child: Row(
                          children: [
                            WisgoProfileAvatar(
                              avatarMode: opt.id,
                              initials: _previewInitials,
                              size: 40,
                              borderRadius: 13,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                opt.label,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            if (active)
                              const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.brush,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  InputDecoration _underlineDecoration({String? hintText}) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: AppColors.muted.withValues(alpha: 0.55),
      ),
      isDense: true,
      contentPadding: const EdgeInsets.only(top: 6, bottom: 10),
      border: UnderlineInputBorder(
        borderSide: BorderSide(
          color: AppColors.warmBorder.withValues(alpha: 0.9),
          width: 1.1,
        ),
      ),
      enabledBorder: UnderlineInputBorder(
        borderSide: BorderSide(
          color: AppColors.warmBorder.withValues(alpha: 0.9),
          width: 1.1,
        ),
      ),
      focusedBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: AppColors.brush, width: 1.6),
      ),
    );
  }

  Widget _buildFrostedRolePill(String role) {
    final active = _selectedRole == role;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _selectedRole = role),
            borderRadius: BorderRadius.circular(999),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: active
                    ? AppColors.sage.withValues(alpha: 0.80)
                    : Colors.white.withValues(alpha: 0.52),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: active
                      ? AppColors.brush.withValues(alpha: 0.48)
                      : AppColors.warmBorder.withValues(alpha: 0.85),
                  width: active ? 1.2 : 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (active) ...[
                    const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: AppColors.forest,
                    ),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    role,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: active ? AppColors.forest : AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Card Khusus Kontak Darurat SOS yang Menonjol Secara Visual
  Widget _buildEmergencyContactCard() {
    final isFilled = _hasEmergencyFilled;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8F5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isFilled
              ? AppColors.forest.withValues(alpha: 0.30)
              : AppColors.terracotta.withValues(alpha: 0.42),
          width: 1.25,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.terracotta.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card Darurat + Badge Status
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.22),
                  ),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.emergency_share_rounded,
                  color: AppColors.danger,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr('Kontak Darurat SOS', 'SOS Emergency Contact'),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocale.tr(
                        'Penting untuk keselamatan di jalur wisata',
                        'Essential for safety on travel routes',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isFilled
                      ? AppColors.sage
                      : AppColors.terracotta.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isFilled
                        ? AppColors.sageBorder
                        : AppColors.terracotta.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isFilled
                          ? Icons.verified_user_rounded
                          : Icons.priority_high_rounded,
                      size: 12,
                      color: isFilled ? AppColors.forest : AppColors.terracotta,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      isFilled
                          ? AppLocale.tr('Aktif', 'Active')
                          : AppLocale.tr('Penting', 'Important'),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: isFilled ? AppColors.forest : AppColors.terracotta,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Info strip koneksi SOS
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.warmBorder.withValues(alpha: 0.85),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: AppColors.terracotta,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLocale.tr(
                      'Nomor ini otomatis menerima lokasi GPS saat Anda menekan tombol Darurat SOS.',
                      'This contact receives your GPS coordinates automatically when SOS is triggered.',
                    ),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.ink,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Hubungan Kontak Darurat
          Text(
            AppLocale.tr('Hubungan', 'Relationship'),
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: _emergencyRelations.map((rel) {
              final active = _selectedEmergencyRelation == rel;
              return InkWell(
                onTap: () => setState(() => _selectedEmergencyRelation = rel),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: active
                        ? AppColors.terracotta.withValues(alpha: 0.14)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: active
                          ? AppColors.terracotta
                          : AppColors.warmBorder,
                    ),
                  ),
                  child: Text(
                    rel,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: active ? AppColors.terracotta : AppColors.ink,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 12),

          // Nama Kontak Darurat
          TextField(
            controller: _emergencyNameCtrl,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
            decoration: InputDecoration(
              labelText: AppLocale.tr('Nama Kontak Darurat', 'Emergency Contact Name'),
              labelStyle: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              hintText: AppLocale.tr('Contoh: Ibu Siti / Kak Budi', 'e.g. Mom / Spouse'),
              hintStyle: TextStyle(
                fontSize: 13,
                color: AppColors.muted.withValues(alpha: 0.6),
              ),
              prefixIcon: const Icon(
                Icons.person_outline_rounded,
                size: 18,
                color: AppColors.terracotta,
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
                borderSide: const BorderSide(color: AppColors.warmBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.warmBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AppColors.terracotta,
                  width: 1.4,
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // Nomor HP Darurat (+62)
          TextField(
            controller: _emergencyPhoneDigitsCtrl,
            keyboardType: TextInputType.phone,
            onChanged: (_) => setState(() {}),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(13),
            ],
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              labelText: AppLocale.tr('Nomor HP Darurat', 'Emergency Phone Number'),
              labelStyle: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              hintText: '81234567890',
              hintStyle: TextStyle(
                fontSize: 13,
                color: AppColors.muted.withValues(alpha: 0.6),
              ),
              prefixIcon: Container(
                margin: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1EB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.terracotta.withValues(alpha: 0.28),
                  ),
                ),
                child: const Text(
                  '+62',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.terracotta,
                  ),
                ),
              ),
              prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.warmBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.warmBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AppColors.terracotta,
                  width: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRegionSelectorTile({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
    bool isLoading = false,
  }) {
    return InkWell(
      onTap: isLoading ? null : onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.bgCard,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: AppColors.warmBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.sage.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 17, color: AppColors.forest),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isLoading ? AppLocale.tr('Memuat wilayah…', 'Loading…') : value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: AppColors.forest,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        leadingWidth: 52,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          tooltip: AppLocale.tr('Kembali', 'Back'),
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: AppColors.ink,
            size: 24,
          ),
        ),
        titleSpacing: 4,
        title: Text(
          AppLocale.tr('Ganti profil', 'Edit profile'),
          style: const TextStyle(
            fontSize: 19.5,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: IconButton(
              onPressed: _showHelpDialog,
              tooltip: AppLocale.tr('Bantuan', 'Help'),
              icon: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.sage.withValues(alpha: 0.75),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.sageBorder.withValues(alpha: 0.9),
                  ),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.question_mark_rounded,
                  size: 15,
                  color: AppColors.forest,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          // Konten Form Bersih & Lega
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 114),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. AVATAR KOTAK MEMBULAT DI TENGAH + BADGE KAMERA + TAUTAN GANTI FOTO
                Center(
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: _openAvatarPickerSheet,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.forest.withValues(alpha: 0.10),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: WisgoProfileAvatar(
                                avatarMode: _selectedAvatarMode,
                                initials: _previewInitials,
                                customPhotoBytes: _customPhotoBytes,
                                size: 90,
                                borderRadius: 24,
                              ),
                            ),
                            Positioned(
                              right: -4,
                              bottom: -4,
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: AppColors.forest,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.cream,
                                    width: 2.2,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.photo_camera_rounded,
                                  color: AppColors.cream,
                                  size: 15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      InkWell(
                        onTap: _openAvatarPickerSheet,
                        borderRadius: BorderRadius.circular(999),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          child: Text(
                            AppLocale.tr(
                              'Pasang/ganti foto profil',
                              'Add/change profile photo',
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.brush,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.brush,
                              decorationThickness: 1.3,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),

                // 2. NAMA
                Text(
                  AppLocale.tr('Nama', 'Name'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 2),
                TextField(
                  controller: _nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                    letterSpacing: -0.2,
                  ),
                  decoration: _underlineDecoration(
                    hintText: AppLocale.tr(
                      'Masukkan nama lengkap',
                      'Enter your full name',
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // 3. NOMOR HP (PILL BENDERA +62 + INPUT + TERVERIFIKASI)
                Text(
                  AppLocale.tr('Nomor HP', 'Phone number'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.warmBorder,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 18,
                            height: 12,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(2.5),
                              border: Border.all(
                                color: AppColors.warmBorder,
                                width: 0.6,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: const Column(
                              children: [
                                Expanded(
                                  child: ColoredBox(
                                    color: AppColors.danger,
                                    child: SizedBox.expand(),
                                  ),
                                ),
                                Expanded(
                                  child: ColoredBox(
                                    color: Colors.white,
                                    child: SizedBox.expand(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            '+62',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _phoneDigitsCtrl,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(13),
                        ],
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                          letterSpacing: 0.2,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                        decoration: _underlineDecoration(
                          hintText: '81234567890',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AppLocale.tr('Terverifikasi', 'Verified'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.brush,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            size: 17,
                            color: AppColors.success,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // 4. EMAIL (OPSIONAL — TANPA BADGE TERVERIFIKASI)
                Text(
                  AppLocale.tr('Email (Opsional)', 'Email (Optional)'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 2),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                  decoration: _underlineDecoration(
                    hintText: AppLocale.tr(
                      'contoh@email.com',
                      'name@email.com',
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  AppLocale.tr(
                    'Opsional — untuk bukti transaksi & keamanan akun.',
                    'Optional — for receipts & account security.',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                  ),
                ),

                const SizedBox(height: 24),

                // 5. CARD KHUSUS KONTAK DARURAT SOS (MENONJOL & CEPAT DITEMUKAN)
                _buildEmergencyContactCard(),

                const SizedBox(height: 22),

                // 6. DETAIL LAINNYA (WILAYAH ASAL BERJENJANG + KATEGORI WISATAWAN)
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => setState(
                          () => _showExtraDetails = !_showExtraDetails,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.56),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: AppColors.warmBorder.withValues(alpha: 0.85),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.tune_rounded,
                                size: 17,
                                color: AppColors.brush,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  AppLocale.tr(
                                    'Detail lainnya (Wilayah Asal & Kategori)',
                                    'More details (Home Region & Type)',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                              Icon(
                                _showExtraDetails
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: AppColors.muted,
                                size: 21,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                AnimatedCrossFade(
                  duration: const Duration(milliseconds: 220),
                  crossFadeState: _showExtraDetails
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  firstChild: const SizedBox.shrink(),
                  secondChild: Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Dropdown Wilayah Berjenjang (Provinsi -> Kota/Kabupaten)
                        Text(
                          AppLocale.tr('Wilayah Asal', 'Home Region'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildRegionSelectorTile(
                          label: AppLocale.tr('Provinsi', 'Province'),
                          value: _selectedProvince.name,
                          icon: Icons.map_outlined,
                          onTap: _openProvincePicker,
                        ),
                        const SizedBox(height: 10),
                        _buildRegionSelectorTile(
                          label: AppLocale.tr('Kota / Kabupaten', 'City / Regency'),
                          value: _selectedCity.name,
                          icon: Icons.location_city_rounded,
                          isLoading: _isLoadingRegions,
                          onTap: _openCityPicker,
                        ),
                        const SizedBox(height: 7),
                        Text(
                          AppLocale.tr(
                            'Data wilayah terstandar untuk notifikasi destinasi baru sesuai provinsi Anda.',
                            'Standardized region data powers province-based new destination alerts.',
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                            height: 1.38,
                          ),
                        ),

                        const SizedBox(height: 22),

                        Text(
                          AppLocale.tr('Kategori Wisatawan', 'Traveler Type'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _roles.map(_buildFrostedRolePill).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 7. TOMBOL SIMPAN PIL HALUS DI ATAS BAR FROSTED-GLASS
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.cream.withValues(alpha: 0.84),
                    border: Border(
                      top: BorderSide(
                        color: AppColors.warmBorder.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 50,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: _canSave
                              ? const LinearGradient(
                                  colors: [
                                    AppColors.brush,
                                    AppColors.forest,
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                )
                              : null,
                          color: _canSave
                              ? null
                              : AppColors.muted.withValues(alpha: 0.35),
                          boxShadow: _canSave
                              ? [
                                  BoxShadow(
                                    color:
                                        AppColors.forest.withValues(alpha: 0.22),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ]
                              : null,
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _saveProfile,
                            borderRadius: BorderRadius.circular(999),
                            child: Center(
                              child: _isSaving
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: AppColors.cream,
                                      ),
                                    )
                                  : Text(
                                      AppLocale.tr('Simpan', 'Save'),
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.cream,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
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

/// Widget Avatar Profil WISGO yang dipakai konsisten di halaman Ganti Profil
/// dan kartu profil utama. Mendukung foto kustom dari galeri/kamera (lokal & URL),
/// ikon 3D clay default (`avatar_default.png`), dan inisial bergaya warna WISGO.
class WisgoProfileAvatar extends StatelessWidget {
  const WisgoProfileAvatar({
    super.key,
    required this.avatarMode,
    required this.initials,
    this.customPhotoBytes,
    this.customPhotoUrl,
    this.size = 56,
    this.borderRadius = 18,
  });

  final String avatarMode;
  final String initials;
  final Uint8List? customPhotoBytes;
  final String? customPhotoUrl;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    if (avatarMode == 'custom_photo') {
      final bytes = customPhotoBytes ?? AuthSession.instance.avatarBytes;
      final url = customPhotoUrl ?? AuthSession.instance.avatarUrl;
      if (bytes != null) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
          ),
        );
      }
      if (url != null && url.startsWith('http')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: Image.network(
            url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => _buildDefault3D(),
          ),
        );
      }
    }

    if (avatarMode == 'default_3d' || avatarMode == 'custom_photo') {
      return _buildDefault3D();
    }

    final List<Color> gradientColors;
    switch (avatarMode) {
      case 'initials_info':
        gradientColors = const [AppColors.info, Color(0xFF154360)];
        break;
      case 'initials_terracotta':
        gradientColors = const [AppColors.terracotta, Color(0xFFC24A1C)];
        break;
      case 'initials_gold':
        gradientColors = const [AppColors.goldMinang, Color(0xFF9C6D27)];
        break;
      case 'initials_forest':
      default:
        gradientColors = const [AppColors.forest, Color(0xFF214D2E)];
        break;
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
          color: AppColors.cream,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildDefault3D() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: size,
        height: size,
        color: AppColors.sage,
        child: Image.asset(
          AuthSession.defaultAvatarAsset,
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => _buildFallback3DSilhouette(),
        ),
      ),
    );
  }

  Widget _buildFallback3DSilhouette() {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.sage, Color(0xFFCDE1D2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.bottomCenter,
      child: Icon(
        Icons.person_rounded,
        size: size * 0.72,
        color: AppColors.forest,
      ),
    );
  }
}
