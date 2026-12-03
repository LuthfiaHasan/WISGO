import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/wisgo_logo.dart';
import '../../../saved/presentation/screens/saved_places_screen.dart';
import '../../services/auth_session.dart';
import '../widgets/emergency_contact_card.dart';

/// Layar Lengkapi Profil Awal setelah OTP berhasil (Seragam dengan Edit Profil)
/// Field: Nama Lengkap (wajib), Kota Asal, Email (opsional), Kategori Wisatawan, & Card Kontak Darurat (+62).
/// Pengguna juga dapat memilih "Lewati dulu" dan melengkapinya sendiri di Tab Profil.
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({
    super.key,
    required this.phoneNumber,
  });

  final String phoneNumber;

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _originController = TextEditingController(
    text: 'Padang, Sumatera Barat',
  );
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _emergencyNameController = TextEditingController();
  final TextEditingController _emergencyPhoneDigitsController =
      TextEditingController();

  String _selectedRole = kWisgoTravelerRoles.first;
  String _selectedEmergencyRelation = kWisgoEmergencyRelations.first;
  String? _errorText;

  @override
  void dispose() {
    _nameController.dispose();
    _originController.dispose();
    _emailController.dispose();
    _emergencyNameController.dispose();
    _emergencyPhoneDigitsController.dispose();
    super.dispose();
  }

  void _saveAndContinue() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Nama lengkap wajib diisi agar tampil di Profil & Trip Go.');
      return;
    }

    final formattedEmergencyPhone = formatIndonesianPhone(
      _emergencyPhoneDigitsController.text.trim(),
      allowEmpty: true,
    );

    AuthSession.instance.updateProfile(
      name: name,
      phone: widget.phoneNumber,
      origin: _originController.text.trim().isEmpty
          ? 'Padang, Sumatera Barat'
          : _originController.text.trim(),
      email: _emailController.text.trim(),
      role: _selectedRole,
      emergencyContactName: _emergencyNameController.text.trim(),
      emergencyContactPhone: formattedEmergencyPhone,
      emergencyContactRelation: _selectedEmergencyRelation,
      isProfileComplete: true,
    );

    _goToHome();
  }

  void _skipForNow() {
    _goToHome();
  }

  void _goToHome() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const SavedPlacesScreen(isGuest: false),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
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
              // Top bar dengan tombol Lewati
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const WisgoLogo(width: 72),
                  TextButton(
                    onPressed: _skipForNow,
                    child: const Text(
                      'Lewati dulu',
                      style: TextStyle(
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
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'LANGKAH TERAKHIR',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: AppColors.brush,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Lengkapi Profil',
                          style: TextStyle(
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
                      title: 'Kenapa Lengkapi Profil?',
                      subtitle: 'Kegunaan data profil Anda di WISGO',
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
                    tooltip: 'Info kegunaan data profil',
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Badge Nomor WhatsApp Terverifikasi (Ringkas 1 Baris)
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
                        widget.phoneNumber,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const Text(
                      'WA Terverifikasi',
                      style: TextStyle(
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
                    _buildLabel('Nama Lengkap *'),
                    const SizedBox(height: 5),
                    _buildInput(
                      controller: _nameController,
                      hint: 'Masukkan nama lengkap Anda',
                      icon: Icons.person_outline_rounded,
                      onChanged: (_) {
                        setState(() {
                          if (_errorText != null) _errorText = null;
                        });
                      },
                    ),
                    const SizedBox(height: 12),

                    _buildLabel('Kota Asal'),
                    const SizedBox(height: 5),
                    _buildInput(
                      controller: _originController,
                      hint: 'Masukkan kota asal Anda',
                      icon: Icons.location_on_outlined,
                    ),
                    const SizedBox(height: 12),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildLabel('Email'),
                        const Text(
                          'Opsional',
                          style: TextStyle(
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
                      hint: 'Masukkan alamat email Anda',
                      icon: Icons.mail_outline_rounded,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 14),

                    _buildLabel('Kategori Wisatawan'),
                    const SizedBox(height: 8),
                    TravelerRoleSelector(
                      selectedRole: _selectedRole,
                      onSelected: (role) => setState(() => _selectedRole = role),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Card Kontak Darurat Simpel (Seragam 100% dengan Edit Profil + Input +62 seperti Login)
              EmergencyContactCard(
                nameController: _emergencyNameController,
                phoneDigitsController: _emergencyPhoneDigitsController,
                selectedRelation: _selectedEmergencyRelation,
                onRelationChanged: (rel) =>
                    setState(() => _selectedEmergencyRelation = rel),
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
                    onTap: _saveAndContinue,
                    borderRadius: BorderRadius.circular(999),
                    child: const Center(
                      child: Text(
                        'Simpan & Mulai Jelajah',
                        style: TextStyle(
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
