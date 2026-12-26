import 'package:flutter/material.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/models/user_profile.dart';
import '../../../../core/security/input_security.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_logo.dart';
import '../../../saved/presentation/screens/saved_places_screen.dart';
import '../../services/auth_session.dart';
import '../../services/indonesia_region_service.dart';
import '../widgets/emergency_contact_card.dart';
import '../widgets/indonesia_region_picker.dart';

/// Layar pengisian profil awal setelah masuk dengan WhatsApp atau Google.
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({
    super.key,
    required this.phoneNumber,
    this.returnResultOnFinish = false,
  });

  final String phoneNumber;
  final bool returnResultOnFinish;

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneDigitsController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _emergencyNameController = TextEditingController();
  final TextEditingController _emergencyPhoneDigitsController =
      TextEditingController();

  bool get _hasPhone =>
      InputSecurity.normalizeIndonesianMobileNumber(widget.phoneNumber) != null;

  late IndonesiaProvince _selectedProvince;
  late IndonesiaCity _selectedCity;
  List<IndonesiaProvince> _provinces = const [];
  List<IndonesiaCity> _cities = const [];
  bool _isLoadingRegions = false;

  String? _errorText;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final session = AuthSession.instance;
    final rawOrigin = session.userOrigin.trim().isNotEmpty
        ? session.userOrigin.trim()
        : 'Kota Padang, Sumatera Barat';
    final resolved =
        IndonesiaRegionService.instance.resolveInitialSelection(rawOrigin);
    _selectedProvince = resolved.province;
    _selectedCity = resolved.city;
    const placeholderNames = <String>{
      '',
      'Tamu WISGO',
      'Wisatawan',
      'Wisatawan WISGO',
      'Wisatawan Ranah Minang',
      'Vendor Event Ranah Minang',
    };
    final initialName = session.userName.trim();
    if (!placeholderNames.contains(initialName)) {
      _nameController.text = initialName;
    }
    if (session.userEmail.trim().isNotEmpty) {
      _emailController.text = session.userEmail.trim();
    }
    if (session.emergencyContactName.trim().isNotEmpty) {
      _emergencyNameController.text = session.emergencyContactName.trim();
    }
    if (session.emergencyContactPhone.trim().isNotEmpty) {
      _emergencyPhoneDigitsController.text =
          extractIndonesianLocalDigits(session.emergencyContactPhone);
    }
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

  Future<void> _openProvincePicker() async {
    final list = _provinces.isNotEmpty
        ? _provinces
        : await IndonesiaRegionService.instance.getProvinces();
    if (!mounted) return;

    final chosen = await showIndonesiaRegionPickerSheet<IndonesiaProvince>(
      context,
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

    final chosen = await showIndonesiaRegionPickerSheet<IndonesiaCity>(
      context,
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

  @override
  void dispose() {
    _nameController.dispose();
    _phoneDigitsController.dispose();
    _emailController.dispose();
    _emergencyNameController.dispose();
    _emergencyPhoneDigitsController.dispose();
    super.dispose();
  }

  Future<void> _saveAndContinue() async {
    if (_isSaving) return;
    final name = InputSecurity.sanitizePlainText(
      _nameController.text,
      maxLength: 100,
    );
    if (name.isEmpty) {
      setState(
        () => _errorText = AppLocale.tr(
          'Nama lengkap wajib diisi agar tampil di Profil & Trip Go.',
          'Full name is required to appear on Profile & Trip Go.',
        ),
      );
      return;
    }

    final resolvedOrigin = InputSecurity.sanitizePlainText(
      '${_selectedCity.name}, ${_selectedProvince.name}',
      maxLength: 120,
    );
    final resolvedEmail = InputSecurity.sanitizePlainText(
      _emailController.text,
      maxLength: 254,
    );
    if (resolvedEmail.isNotEmpty && !InputSecurity.isValidEmail(resolvedEmail)) {
      setState(
        () => _errorText = AppLocale.tr(
          'Format alamat email tidak valid.',
          'Invalid email address format.',
        ),
      );
      return;
    }
    final inputPhone = _phoneDigitsController.text.trim();
    final phoneToSave =
        _hasPhone ? null : InputSecurity.normalizeIndonesianMobileNumber(inputPhone);
    if (!_hasPhone && phoneToSave == null) {
      setState(
        () => _errorText = inputPhone.isEmpty
            ? AppLocale.tr('Nomor HP wajib diisi.', 'A mobile number is required.')
            : AppLocale.tr(
                'Masukkan nomor HP Indonesia yang valid.',
                'Enter a valid Indonesian mobile number.',
              ),
      );
      return;
    }
    final resolvedEmergencyName = InputSecurity.sanitizePlainText(
      _emergencyNameController.text,
      maxLength: 100,
    );
    final formattedEmergencyPhone = formatIndonesianPhone(
      _emergencyPhoneDigitsController.text.trim(),
      allowEmpty: true,
    );

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    final response = await ApiService.updateProfile(
      fullName: name,
      origin: resolvedOrigin,
      email: resolvedEmail,
      phoneNumber: phoneToSave,
      emergencyContactName: resolvedEmergencyName,
      emergencyContactPhone: formattedEmergencyPhone,
      isProfileComplete: true,
    );

    if (!mounted) return;
    if (!response.isSuccess) {
      setState(() {
        _isSaving = false;
        _errorText = response.message.trim().isNotEmpty
            ? response.message.trim()
            : AppLocale.tr(
                'Gagal menyimpan profil ke server. Coba lagi.',
                'Failed to save profile to server. Please try again.',
              );
      });
      return;
    }

    UserProfile? serverUser;
    if (response.data is Map<String, dynamic>) {
      final rawMap = response.data as Map<String, dynamic>;
      if (rawMap.containsKey('id') || rawMap.containsKey('full_name')) {
        serverUser = UserProfile.fromJson(rawMap);
      }
    }

    AuthSession.instance.updateProfile(
      name: (serverUser?.fullName.trim().isNotEmpty ?? false)
          ? serverUser!.fullName.trim()
          : name,
      phone: (serverUser?.phoneNumber.trim().isNotEmpty ?? false)
          ? serverUser!.phoneNumber.trim()
          : (phoneToSave ?? widget.phoneNumber),
      origin: (serverUser?.origin.trim().isNotEmpty ?? false)
          ? serverUser!.origin.trim()
          : resolvedOrigin,
      provinceId: _selectedProvince.id,
      provinceName: _selectedProvince.name,
      cityId: _selectedCity.id,
      cityName: _selectedCity.name,
      email: (serverUser?.email.trim().isNotEmpty ?? false)
          ? serverUser!.email.trim()
          : resolvedEmail,
      emergencyContactName:
          (serverUser?.emergencyContactName.trim().isNotEmpty ?? false)
              ? serverUser!.emergencyContactName.trim()
              : resolvedEmergencyName,
      emergencyContactPhone:
          (serverUser?.emergencyContactPhone.trim().isNotEmpty ?? false)
              ? serverUser!.emergencyContactPhone.trim()
              : formattedEmergencyPhone,
      isProfileComplete: true,
    );

    setState(() => _isSaving = false);
    _goToHome(saved: true);
  }

  void _skipForNow() {
    _goToHome(saved: false);
  }

  Future<void> _signOutWithoutPhone() async {
    setState(() => _isSaving = true);
    await AuthSession.instance.logoutFromServer();
    if (!mounted) return;
    _goToHome(saved: false);
  }

  void _goToHome({bool saved = true}) {
    if (widget.returnResultOnFinish) {
      Navigator.of(context).pop(saved);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => SavedPlacesScreen(
          isGuest: AuthSession.instance.isGuest,
          initialOfflineMode: false,
        ),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(canPop: _hasPhone, child: _buildPage(context));
  }

  Widget _buildPage(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: AppColors.cream,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Lengkapi nomor HP atau keluar dari akun yang belum lengkap.
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const WisgoLogo(width: 72),
                  TextButton(
                    onPressed: _isSaving
                        ? null
                        : (_hasPhone ? _skipForNow : _signOutWithoutPhone),
                    child: Text(
                      _hasPhone
                          ? AppLocale.tr('Lewati dulu', 'Skip for now')
                          : AppLocale.tr('Keluar', 'Sign out'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Header Ringkas + Tombol Info (Progressive Disclosure)
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocale.tr('LANGKAH TERAKHIR', 'FINAL STEP'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: AppColors.brush,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppLocale.tr('Lengkapi Profil', 'Complete Profile'),
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => showProfileInfoGuideDialog(
                      context,
                      title: AppLocale.tr('Kenapa Lengkapi Profil?', 'Why Complete Your Profile?'),
                      subtitle: AppLocale.tr(
                        'Kegunaan data profil Anda di WISGO',
                        'How your profile data is used in WISGO',
                      ),
                    ),
                    icon: const Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.forest,
                      size: 22,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    tooltip: AppLocale.tr('Info kegunaan data profil', 'Profile data usage info'),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Badge Identitas Terverifikasi (WhatsApp atau Google)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.successBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.successBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.verified_rounded,
                      size: 16,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _hasPhone
                            ? widget.phoneNumber
                            : (AuthSession.instance.userEmail.isNotEmpty
                                ? AuthSession.instance.userEmail
                                : AppLocale.tr('Akun Google', 'Google Account')),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _hasPhone
                          ? AppLocale.tr('WA Terverifikasi', 'WA Verified')
                          : AppLocale.tr('Google Terverifikasi', 'Google Verified'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.success,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Form Card (Ringkas & Muat 1 Layar)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildLabel(AppLocale.tr('Nama Lengkap *', 'Full Name *')),
                    const SizedBox(height: 5),
                    _buildInput(
                      controller: _nameController,
                      hint: AppLocale.tr('Masukkan nama lengkap Anda', 'Enter your full name'),
                      icon: Icons.person_outline_rounded,
                      onChanged: (_) {
                        setState(() {
                          if (_errorText != null) _errorText = null;
                        });
                      },
                    ),
                    const SizedBox(height: 12),

                    _buildLabel(AppLocale.tr('Wilayah Asal', 'Home Region')),
                    const SizedBox(height: 6),
                    RegionSelectorField(
                      label: AppLocale.tr('Provinsi', 'Province'),
                      value: _selectedProvince.name,
                      icon: Icons.map_outlined,
                      backgroundColor: AppColors.cream,
                      compact: true,
                      onTap: _openProvincePicker,
                    ),
                    const SizedBox(height: 8),
                    RegionSelectorField(
                      label: AppLocale.tr('Kota / Kabupaten', 'City / Regency'),
                      value: _selectedCity.name,
                      icon: Icons.location_city_rounded,
                      backgroundColor: AppColors.cream,
                      compact: true,
                      isLoading: _isLoadingRegions,
                      onTap: _openCityPicker,
                    ),
                    const SizedBox(height: 12),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildLabel('Email'),
                        Text(
                          AppLocale.tr('Opsional', 'Optional'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    _buildInput(
                      controller: _emailController,
                      hint: AppLocale.tr('Masukkan alamat email Anda', 'Enter your email address'),
                      icon: Icons.mail_outline_rounded,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    if (!_hasPhone) ...[
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildLabel(AppLocale.tr('Nomor WhatsApp (+62)', 'WhatsApp Number (+62)')),
                          Text(
                            AppLocale.tr('Wajib', 'Required'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.terracotta,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      _buildInput(
                        controller: _phoneDigitsController,
                        hint: AppLocale.tr('Contoh: 812-3456-7890', 'Example: 812-3456-7890'),
                        icon: Icons.phone_android_rounded,
                        keyboardType: TextInputType.phone,
                        onChanged: (_) {
                          if (_errorText != null) {
                            setState(() => _errorText = null);
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Card Kontak Darurat Simpel (Seragam 100% dengan Edit Profil + Input +62 seperti Login)
              EmergencyContactCard(
                nameController: _emergencyNameController,
                phoneDigitsController: _emergencyPhoneDigitsController,
                onInfoTap: () => showEmergencyContactInfoDialog(context),
              ),

              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.coralTint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.terracotta,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // Tombol Simpan Seragam dengan Edit Profil (Gradasi Hijau WISGO saat aktif)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 50,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: _nameController.text.trim().isNotEmpty
                      ? const LinearGradient(
                          colors: [
                            AppColors.brush,
                            AppColors.forest,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  color: _nameController.text.trim().isNotEmpty
                      ? null
                      : AppColors.muted.withValues(alpha: 0.35),
                  boxShadow: _nameController.text.trim().isNotEmpty
                      ? [
                          BoxShadow(
                            color: AppColors.forest.withValues(alpha: 0.22),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ]
                      : null,
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _isSaving ? null : _saveAndContinue,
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
                              AppLocale.tr('Simpan & Mulai Jelajah', 'Save & Start Exploring'),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    );
  }

  Widget _buildInput({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: AppColors.muted),
        prefixIcon: Icon(icon, size: 18, color: AppColors.forest),
        filled: true,
        fillColor: AppColors.cream.withValues(alpha: 0.45),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.sageBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.sageBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.forest, width: 1.5),
        ),
      ),
    );
  }
}
