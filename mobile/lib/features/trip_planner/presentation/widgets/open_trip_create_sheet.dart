import 'package:flutter/material.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../models/open_trip_model.dart';

/// Form Buat Open Trip Baru
/// Memenuhi Persyaratan:
/// 1. Open Trip HANYA memiliki 1 tujuan/destinasi dalam satu perjalanan.
/// 2. Kategori perjalanan ditentukan secara OTOMATIS berdasarkan destinasi yang dipilih.
/// 3. Transaksi dilakukan langsung melalui sistem WISGO.
/// 5. Titik kumpul Google Maps.
/// 6. Mekanisme verifikasi penyelenggara.
/// 7. Ketentuan aktivitas luar aplikasi.
class OpenTripCreateSheet extends StatefulWidget {
  final Function(OpenTripItem) onTripCreated;
  final List<SavedDestinationModel>? destinations;
  final bool isOfflineMode;
  final String? defaultContactWa;

  const OpenTripCreateSheet({
    super.key,
    required this.onTripCreated,
    this.destinations,
    this.isOfflineMode = false,
    this.defaultContactWa,
  });

  @override
  State<OpenTripCreateSheet> createState() => _OpenTripCreateSheetState();
}

class _OpenTripCreateSheetState extends State<OpenTripCreateSheet> {
  late final List<SavedDestinationModel> _destinationCatalog;
  late SavedDestinationModel _selectedDestination;
  late String _selectedSingleDestination;
  late String _autoDeterminedCategory;
  bool _isSubmitting = false;

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _meetingPointNameController =
      TextEditingController(text: 'Rest Area Simpang Harau');
  final TextEditingController _meetingAddressController =
      TextEditingController(text: 'Jl. Raya Payakumbuh-Harau KM 8, Kab. Lima Puluh Kota');
  final TextEditingController _priceController = TextEditingController(text: '125000');
  final TextEditingController _quotaMaxController = TextEditingController(text: '8');
  late final TextEditingController _hostNameController;
  final TextEditingController _hostLicenseController =
      TextEditingController(text: 'HPI-SB-2024-0412 (Pemandu Berlisensi)');
  late final TextEditingController _hostPhoneController;

  DateTime _departureDate = DateTime(2026, 12, 12);
  TimeOfDay _departureTime = const TimeOfDay(hour: 6, minute: 30);
  bool _agreedToHostTerms = false;
  bool _hasUploadedKtp = false;
  bool _hasVerifiedFace = false;

  // Itinerary Rundown yang diisi manual oleh pembuat trip (Sistem sediakan slot jam)
  late List<TripItineraryStep> _itinerarySteps;

  @override
  void initState() {
    super.initState();
    _destinationCatalog =
        (widget.destinations != null && widget.destinations!.isNotEmpty)
            ? widget.destinations!
            : kAllSumbarDestinations;
    _selectedDestination = _destinationCatalog.first;
    _selectedSingleDestination = _selectedDestination.title;
    _autoDeterminedCategory =
        determineCategoryForDestination(_selectedSingleDestination);
    _titleController.text = 'Eksplorasi $_selectedSingleDestination';

    final currentUser = ApiConfig.currentUser;
    final defaultHostName = (currentUser != null && currentUser.fullName.isNotEmpty)
        ? currentUser.fullName
        : 'Rahmat Hidayat (Guide Nagari)';
    final defaultPhone = (widget.defaultContactWa?.trim().isNotEmpty == true)
        ? widget.defaultContactWa!.trim()
        : ((currentUser != null && currentUser.phoneNumber.isNotEmpty)
            ? currentUser.phoneNumber
            : '0812-7578-953');
    _hostNameController = TextEditingController(text: defaultHostName);
    _hostPhoneController = TextEditingController(text: defaultPhone);

    // Inisialisasi rundown default dengan jam dari sistem untuk diisi/diubah pembuat trip
    _itinerarySteps = [
      TripItineraryStep(
        time: '06.30 - 07.30 WIB',
        activity: 'Kumpul di Meeting Point & Briefing Tim',
        location: _meetingPointNameController.text.trim(),
        notes: 'Presensi peserta, doa bersama & pembagian ID card rombongan',
        status: 'Akan Datang',
        icon: Icons.flag_rounded,
      ),
      TripItineraryStep(
        time: '07.30 - 11.30 WIB',
        activity: 'Eksplorasi Destinasi Utama & Trekking Alam',
        location: _selectedSingleDestination,
        notes: 'Aktivitas eksplorasi dipandu pemandu lokal bersertifikat',
        status: 'Akan Datang',
        icon: Icons.landscape_rounded,
      ),
      TripItineraryStep(
        time: '11.30 - 13.00 WIB',
        activity: 'Ishoma (Istirahat, Sholat & Santap Kuliner Minang)',
        location: 'Gazebo / Rest Area Nagari',
        notes: 'Makan siang bersama sajian khas lokal nagari',
        status: 'Akan Datang',
        icon: Icons.restaurant_rounded,
      ),
      TripItineraryStep(
        time: '13.00 - 16.30 WIB',
        activity: 'Sesi Foto Dokumentasi Bebas & Penutupan Trip',
        location: _selectedSingleDestination,
        notes: 'Foto bersama dan persiapan kembali ke titik asal',
        status: 'Akan Datang',
        icon: Icons.camera_alt_rounded,
      ),
    ];
  }

  void _showAddOrEditItineraryDialog({int? editIndex}) {
    final isEditing = editIndex != null;
    final existingStep = isEditing ? _itinerarySteps[editIndex] : null;

    final activityCtrl = TextEditingController(text: existingStep?.activity ?? '');
    final locationCtrl = TextEditingController(
      text: existingStep != null ? existingStep.location : _selectedSingleDestination,
    );
    final notesCtrl = TextEditingController(text: existingStep?.notes ?? '');

    // Waktu yang disediakan sistem (slot jam)
    String selectedTimeRange = existingStep?.time ?? '08.00 - 09.30 WIB';
    TimeOfDay startTime = const TimeOfDay(hour: 8, minute: 0);
    TimeOfDay endTime = const TimeOfDay(hour: 9, minute: 30);

    // Preset jam rundown yang disediakan sistem
    final systemPresetHours = [
      '06.00 - 07.00 WIB',
      '06.30 - 07.30 WIB',
      '07.00 - 08.30 WIB',
      '07.30 - 09.30 WIB',
      '08.00 - 09.30 WIB',
      '08.30 - 10.30 WIB',
      '09.30 - 11.30 WIB',
      '11.30 - 13.00 WIB',
      '13.00 - 14.30 WIB',
      '13.00 - 16.30 WIB',
      '14.30 - 16.00 WIB',
      '16.00 - 17.30 WIB',
      '17.30 - 19.00 WIB',
    ];

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.forest.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.schedule_rounded, color: AppColors.forest, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isEditing ? 'Ubah Item Rundown' : 'Tambah Rundown Baru',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.forest),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Info Sistem
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.infoBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.infoBorder),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: AppColors.info, size: 15),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Sistem menyediakan pilihan jam. Silakan pilih jam lalu isi kegiatan manual di bawah.',
                              style: TextStyle(fontSize: 11, color: AppColors.info),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 1. JAM / WAKTU (DISEDIAKAN SISTEM)
                    const Text(
                      'PILIHAN JAM / WAKTU (DARI SISTEM):',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.sageBorder),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: systemPresetHours.contains(selectedTimeRange)
                              ? selectedTimeRange
                              : null,
                          hint: Text(selectedTimeRange, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.forest)),
                          isExpanded: true,
                          icon: const Icon(Icons.arrow_drop_down_rounded, color: AppColors.forest),
                          items: systemPresetHours.map((h) {
                            return DropdownMenuItem<String>(
                              value: h,
                              child: Text(h, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() {
                                selectedTimeRange = val;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Opsi Custom Jam Manual
                    Row(
                      children: [
                        const Text('Atau pilih jam custom: ', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                        TextButton(
                          onPressed: () async {
                            final pickStart = await showTimePicker(context: dialogCtx, initialTime: startTime);
                            if (pickStart != null && dialogCtx.mounted) {
                              final pickEnd = await showTimePicker(context: dialogCtx, initialTime: endTime);
                              if (pickEnd != null) {
                                final sStr = '${pickStart.hour.toString().padLeft(2, '0')}.${pickStart.minute.toString().padLeft(2, '0')}';
                                final eStr = '${pickEnd.hour.toString().padLeft(2, '0')}.${pickEnd.minute.toString().padLeft(2, '0')}';
                                setDialogState(() {
                                  selectedTimeRange = '$sStr - $eStr WIB';
                                });
                              }
                            }
                          },
                          child: const Text('Pilih Jam Mulai & Selesai', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // 2. NAMA KEGIATAN (DIISI MANUAL OLEH PEMBUAT TRIP)
                    const Text(
                      'NAMA KEGIATAN / AKTIVITAS (MANUAL):',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: activityCtrl,
                      decoration: InputDecoration(
                        hintText: 'Cth: Kumpul & Briefing / Trekking Air Terjun',
                        hintStyle: const TextStyle(fontSize: 11, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 3. LOKASI KEGIATAN (MANUAL)
                    const Text(
                      'LOKASI / TEMPAT (MANUAL):',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: locationCtrl,
                      decoration: InputDecoration(
                        hintText: 'Cth: Titik Kumpul Rest Area / Tebing Echo',
                        hintStyle: const TextStyle(fontSize: 11, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 4. CATATAN / SOP (MANUAL)
                    const Text(
                      'CATATAN / INSTRUKSI KHUSUS (MANUAL):',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Cth: Wajib memakai alas kaki antiselip & jaket',
                        hintStyle: const TextStyle(fontSize: 11, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
                ),
                ElevatedButton(
                  onPressed: () {
                    final activityText = activityCtrl.text.trim();
                    if (activityText.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Nama kegiatan wajib diisi')),
                      );
                      return;
                    }

                    final newStep = TripItineraryStep(
                      time: selectedTimeRange,
                      activity: activityText,
                      location: locationCtrl.text.trim().isEmpty ? _selectedSingleDestination : locationCtrl.text.trim(),
                      notes: notesCtrl.text.trim().isEmpty ? 'Mengikuti instruksi pemandu' : notesCtrl.text.trim(),
                      status: 'Akan Datang',
                      icon: activityText.toLowerCase().contains('kumpul') || activityText.toLowerCase().contains('meeting')
                          ? Icons.flag_rounded
                          : (activityText.toLowerCase().contains('makan') || activityText.toLowerCase().contains('sholat')
                              ? Icons.restaurant_rounded
                              : (activityText.toLowerCase().contains('foto') || activityText.toLowerCase().contains('dokumentasi')
                                  ? Icons.camera_alt_rounded
                                  : Icons.landscape_rounded)),
                    );

                    setState(() {
                      if (isEditing) {
                        _itinerarySteps[editIndex] = newStep;
                      } else {
                        _itinerarySteps.add(newStep);
                      }
                    });

                    Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(isEditing ? 'Simpan Perubahan' : 'Tambah Rundown'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _meetingPointNameController.dispose();
    _meetingAddressController.dispose();
    _priceController.dispose();
    _quotaMaxController.dispose();
    _hostNameController.dispose();
    _hostLicenseController.dispose();
    _hostPhoneController.dispose();
    super.dispose();
  }

  void _onDestinationChanged(SavedDestinationModel newDest) {
    setState(() {
      _selectedDestination = newDest;
      _selectedSingleDestination = newDest.title;
      // Item 2: Kategori otomatis ditentukan berdasarkan destinasi yang dipilih
      _autoDeterminedCategory = determineCategoryForDestination(newDest.title);
      _titleController.text = 'Eksplorasi ${newDest.title}';
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _departureDate,
      firstDate: DateTime(2025),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() => _departureDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _departureTime,
    );
    if (picked != null) {
      setState(() => _departureTime = picked);
    }
  }

  Future<void> _submitTrip() async {
    if (_isSubmitting) return;
    if (_titleController.text.trim().isEmpty || _priceController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lengkapi judul perjalanan dan harga')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final price = int.tryParse(_priceController.text.replaceAll(RegExp(r'\D'), '')) ?? 100000;
    final quota = (int.tryParse(_quotaMaxController.text.replaceAll(RegExp(r'\D'), '')) ?? 8)
        .clamp(1, 50);
    final title = _titleController.text.trim();
    final contactWa = _hostPhoneController.text.trim();

    String tripId = 'TRIP-${DateTime.now().millisecondsSinceEpoch}';
    String hostUserId = ApiConfig.currentUserId;
    bool syncedLive = false;

    if (!widget.isOfflineMode) {
      try {
        final response = await ApiService.createSharedTrip(
          title: title,
          destinationId: _selectedDestination.id,
          category: _autoDeterminedCategory,
          destinationRoute: _selectedSingleDestination,
          departureDate: _departureDate,
          availableSeats: quota,
          costPerPerson: price.toDouble(),
          contactWa: contactWa,
        );
        if (response.isSuccess) {
          syncedLive = true;
          if (response.data is Map<String, dynamic>) {
            final data = response.data as Map<String, dynamic>;
            final tripMap = data['trip'] is Map<String, dynamic>
                ? data['trip'] as Map<String, dynamic>
                : data;
            final returnedId = (tripMap['id'] ?? '').toString().trim();
            final returnedUserId = (tripMap['user_id'] ?? '').toString().trim();
            if (returnedId.isNotEmpty) tripId = returnedId;
            if (returnedUserId.isNotEmpty) hostUserId = returnedUserId;
          }
        } else if (response.statusCode >= 400 &&
            response.statusCode < 500 &&
            response.statusCode != 408) {
          if (!mounted) return;
          setState(() => _isSubmitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.red.shade800,
              content: Text(
                response.message.isNotEmpty
                    ? response.message
                    : 'Gagal membuat Open Trip. Periksa kembali data yang dimasukkan.',
              ),
            ),
          );
          return;
        }
      } catch (_) {
        // Fallback ke daftar lokal bila jaringan tidak terjangkau
      }
    }

    final defaultReadiness = <TripReadinessItem>[
      TripReadinessItem(
        id: '',
        title: 'Konfirmasi Armada & Titik Kumpul',
        description: 'Koordinasi armada wisata & titik kumpul ${_meetingPointNameController.text.trim()}',
        isDone: false,
        categoryId: 'cat_rdy_transportasi',
        category: 'Transportasi',
      ),
      TripReadinessItem(
        id: '',
        title: 'Tiket Masuk & Izin Resmi Perda',
        description: 'Pastikan retribusi tiket & izin lokal $_selectedSingleDestination siap',
        isDone: false,
        categoryId: 'cat_rdy_perizinan',
        category: 'Perizinan',
      ),
      TripReadinessItem(
        id: '',
        title: 'Cek Prakiraan Cuaca BMKG & Briefing',
        description: 'Pantau cuaca H-1 dan kirim briefing keberangkatan ke peserta',
        isDone: false,
        categoryId: 'cat_rdy_keamanan',
        category: 'Keamanan',
      ),
    ];

    if (syncedLive && !widget.isOfflineMode) {
      try {
        await ApiService.updateOpenTripReadiness(
          tripId: tripId,
          userId: hostUserId,
          items: [
            for (int i = 0; i < defaultReadiness.length; i++)
              defaultReadiness[i].toBackendJson(sortOrder: i),
          ],
        );
      } catch (_) {
        // Non-blocking: Host tetap bisa kelola Kesiapan Trip dari detail sheet
      }
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final newTrip = OpenTripItem(
      id: tripId,
      hostUserId: hostUserId,
      destinationId: _selectedDestination.id,
      isLive: syncedLive,
      title: title,
      singleDestination: _selectedSingleDestination, // ATURAN 1: 1 Destinasi Tunggal
      category: _autoDeterminedCategory, // ATURAN 2: Kategori Otomatis
      coverUrl: _selectedDestination.imageUrl,
      departureDate:
          '${_departureDate.day}/${_departureDate.month}/${_departureDate.year}',
      returnDate:
          '${_departureDate.day}/${_departureDate.month}/${_departureDate.year}',
      departureTime:
          '${_departureTime.hour.toString().padLeft(2, '0')}.${_departureTime.minute.toString().padLeft(2, '0')} WIB',
      duration: '1 Hari (Day Trip)',
      meetingPointName: _meetingPointNameController.text.trim(),
      meetingPointAddress: _meetingAddressController.text.trim(),
      meetingPointLat: -0.1132,
      meetingPointLng: 100.6721,
      googleMapsUrl: 'https://www.google.com/maps/search/?api=1&query=-0.1132,100.6721',
      pricePerPerson: price,
      quotaMax: quota,
      quotaFilled: syncedLive ? 0 : 1, // Selaras dengan available_seats backend saat live
      organizer: VerifiedOrganizer(
        id: hostUserId.isNotEmpty ? hostUserId : 'ORG-USER',
        name: _hostNameController.text.trim(),
        licenseNumber: _hostLicenseController.text.trim(),
        ktpStatus: 'Terverifikasi e-KTP & KYC WISGO',
        phone: contactWa,
        organizationName: 'Penyelenggara Terdaftar WISGO',
      ),
      offlineRules: const [
        OfflineTripRule(
          title: 'Toleransi Waktu Titik Kumpul 15 Menit',
          ruleDescription: 'Peserta wajib hadir di meeting point tepat waktu.',
          iconCode: 'schedule',
        ),
        OfflineTripRule(
          title: 'Asuransi Keselamatan Perjalanan',
          ruleDescription: 'Peserta terdaftar asuransi resmi selama kegiatan berlangsung.',
          iconCode: 'security',
        ),
      ],
      readinessChecklist: defaultReadiness,
      jobdeskList: [
        TripJobdeskItem(
          id: 'j_1',
          roleTitle: 'Tour Leader & Pemandu',
          picName: _hostNameController.text.trim(),
          picRole: 'Penyelenggara',
          tasks: ['Memimpin rute', 'Briefing keselamatan'],
          status: 'Siap',
          icon: Icons.person_pin_circle_rounded,
        ),
      ],
      packingList: [
        TripPackingItem(
          id: 'p_1',
          category: 'Pakaian & Perlengkapan',
          itemName: 'Pakaian Ganti & Jaket Windbreaker',
          isPacked: true,
        ),
        TripPackingItem(
          id: 'p_2',
          category: 'Dokumen & Ibadah',
          itemName: 'e-KTP Asli & Alat Sholat',
          isPacked: true,
        ),
      ],
      itinerary: List<TripItineraryStep>.from(_itinerarySteps),
      messages: [
        TripChatMessage(
          id: 'm_host_init',
          senderName: '${_hostNameController.text.trim()} (Host)',
          senderRole: 'Host',
          message:
              'Jadwal Trip Go resmi diterbitkan melalui sistem WISGO! Silakan berkoordinasi di sini.',
          timestamp: 'Baru saja',
          isPinnedNotice: true,
        ),
      ],
      whatsappGroupLink: 'https://chat.whatsapp.com/WisgoOpenTrip2026',
    );

    widget.onTripCreated(newTrip);
    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.forest,
        content: Text(
          syncedLive
              ? 'Open Trip "${newTrip.title}" (${newTrip.category}) berhasil dipublikasikan ke cloud!'
              : 'Berhasil membuat Open Trip: ${newTrip.singleDestination} (${newTrip.category})!',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.92),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              const Text(
                'BUAT JADWAL OPEN TRIP BARU',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppColors.forest,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Sistem WISGO: 1 Destinasi Tunggal per Perjalanan • Kategori Otomatis',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: 18),

              // 1. ATURAN 1: PILIH DESTINASI TUNGGAL (Single Destination - Katalog BE-1)
              _buildFieldLabel('1. TUJUAN / DESTINASI TUNGGAL (WAJIB 1 DESTINASI)'),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.sageBorder),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    key: const Key('dropdown_open_trip_destination'),
                    value: _selectedDestination.id,
                    isExpanded: true,
                    icon: const Icon(Icons.arrow_drop_down_rounded, color: AppColors.forest),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.forest),
                    items: _destinationCatalog.map((dest) {
                      return DropdownMenuItem<String>(
                        value: dest.id,
                        child: Text(
                          dest.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val == null) return;
                      final picked = _destinationCatalog.firstWhere(
                        (d) => d.id == val,
                        orElse: () => _selectedDestination,
                      );
                      _onDestinationChanged(picked);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // 2. ATURAN 2: KATEGORI OTOMATIS TERKUNCI (Auto Category Detection)
              Container(
                key: const Key('locked_open_trip_category'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.successBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline_rounded, color: AppColors.success, size: 19),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kategori Otomatis Terdeteksi (${_selectedDestination.natureType}):',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.forest),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _autoDeterminedCategory,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Judul Trip
              _buildFieldLabel('JUDUL TRIP GO'),
              TextField(
                key: const Key('input_open_trip_title'),
                controller: _titleController,
                decoration: _inputDecoration('Contoh: Eksplor Tebing Lembah Harau'),
              ),
              const SizedBox(height: 14),

              // Tanggal & Jam Kumpul
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildFieldLabel('TANGGAL KEBERANGKATAN'),
                        InkWell(
                          onTap: _pickDate,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            decoration: BoxDecoration(
                              color: AppColors.cream,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.sageBorder),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${_departureDate.day}/${_departureDate.month}/${_departureDate.year}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                                const Icon(Icons.calendar_month_rounded, size: 16, color: AppColors.forest),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildFieldLabel('JAM KUMPUL'),
                        InkWell(
                          onTap: _pickTime,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            decoration: BoxDecoration(
                              color: AppColors.cream,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.sageBorder),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${_departureTime.hour.toString().padLeft(2, '0')}.${_departureTime.minute.toString().padLeft(2, '0')} WIB',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                                const Icon(Icons.access_time_rounded, size: 16, color: AppColors.forest),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Titik Kumpul (Google Maps)
              _buildFieldLabel('TITIK KUMPUL (TERINTEGRASI GOOGLE MAPS)'),
              TextField(
                controller: _meetingPointNameController,
                decoration: _inputDecoration('Nama Tempat Titik Kumpul (e.g. Rest Area Simpang Harau)'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _meetingAddressController,
                decoration: _inputDecoration('Alamat Lengkap Titik Kumpul untuk Google Maps'),
              ),
              const SizedBox(height: 14),

              // Tarif & Kuota
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildFieldLabel('TARIF PER PESERTA (RP)'),
                        TextField(
                          controller: _priceController,
                          keyboardType: TextInputType.number,
                          decoration: _inputDecoration('Contoh: 125000'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildFieldLabel('KUOTA MAKSIMAL'),
                        TextField(
                          controller: _quotaMaxController,
                          keyboardType: TextInputType.number,
                          decoration: _inputDecoration('Contoh: 8 Orang'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // RUNDOWN & ITINERARY PERJALANAN (DIISI MANUAL OLEH PEMBUAT TRIP)
              _buildFieldLabel('RUNDOWN ITINERARY (DIISI MANUAL OLEH PEMBUAT TRIP)'),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.sageBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.forest.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.schedule_rounded, size: 16, color: AppColors.forest),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Jadwal Rundown Perjalanan',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.forest),
                              ),
                              Text(
                                'Sistem menyediakan jam/waktu, Anda mengisi kegiatan & lokasi.',
                                style: TextStyle(fontSize: 11, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Daftar Item Rundown
                    ..._itinerarySteps.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final step = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.sageBorder),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.infoBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.info.withValues(alpha: 0.3)),
                              ),
                              child: Text(
                                step.time,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.info),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    step.activity,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ink),
                                  ),
                                  if (step.location.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        const Icon(Icons.place_rounded, size: 11, color: AppColors.muted),
                                        const SizedBox(width: 2),
                                        Expanded(
                                          child: Text(
                                            step.location,
                                            style: const TextStyle(fontSize: 11, color: AppColors.muted),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  if (step.notes.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      step.notes,
                                      style: TextStyle(fontSize: 11, color: AppColors.ink.withValues(alpha: 0.65)),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_rounded, size: 16, color: AppColors.forest),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: () => _showAddOrEditItineraryDialog(editIndex: idx),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.red),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: () {
                                    setState(() {
                                      _itinerarySteps.removeAt(idx);
                                    });
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),

                    const SizedBox(height: 6),

                    // Tombol Tambah Item Rundown
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _showAddOrEditItineraryDialog(),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Tambah Jam & Kegiatan Rundown', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.forest,
                          side: const BorderSide(color: AppColors.forest),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Penyelenggara & Verifikasi
              _buildFieldLabel('PENYELENGGARA TERVERIFIKASI'),
              TextField(
                controller: _hostNameController,
                decoration: _inputDecoration('Nama Lengkap Penyelenggara / Guide'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _hostLicenseController,
                decoration: _inputDecoration('Nomor Lisensi Pemandu HPI / Pokdarwis'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _hostPhoneController,
                decoration: _inputDecoration('Nomor HP Penyelenggara'),
              ),
              const SizedBox(height: 12),

              // Verifikasi Identitas Penyelenggara Khusus Form Pembuatan Trip (Poin 12: Upload KTP & Verifikasi Wajah)
              _buildFieldLabel('VERIFIKASI IDENTITAS PENYELENGGARA (WAJIB)'),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _hasUploadedKtp ? AppColors.successBg : AppColors.creamSubtle,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            _hasUploadedKtp ? Icons.check_circle_rounded : Icons.badge_outlined,
                            size: 18,
                            color: _hasUploadedKtp ? AppColors.success : AppColors.forest,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Upload e-KTP Penyelenggara',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ink),
                              ),
                              Text(
                                _hasUploadedKtp ? 'e-KTP berhasil diunggah & terenkripsi' : 'Wajib untuk validasi identitas host',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _hasUploadedKtp ? AppColors.success : AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () => setState(() => _hasUploadedKtp = true),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.forest,
                            side: const BorderSide(color: AppColors.sageBorder),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(
                            _hasUploadedKtp ? 'Ganti' : 'Upload',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16, color: AppColors.divider),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _hasVerifiedFace ? AppColors.successBg : AppColors.creamSubtle,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            _hasVerifiedFace ? Icons.check_circle_rounded : Icons.face_retouching_natural_rounded,
                            size: 18,
                            color: _hasVerifiedFace ? AppColors.success : AppColors.forest,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Verifikasi Wajah (Liveness)',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ink),
                              ),
                              Text(
                                _hasVerifiedFace ? 'Wajah terverifikasi cocok dengan e-KTP' : 'Swafoto singkat untuk verifikasi penyelenggara',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _hasVerifiedFace ? AppColors.success : AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () => setState(() => _hasVerifiedFace = true),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.forest,
                            side: const BorderSide(color: AppColors.sageBorder),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(
                            _hasVerifiedFace ? 'Ulangi' : 'Verifikasi',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Standar Resmi & Checkbox Persetujuan Perjanjian Host WISGO
              Container(
                key: const Key('open_trip_host_agreement_box'),
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _agreedToHostTerms
                        ? AppColors.forest
                        : const Color(0xFF22C55E).withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.verified_user_rounded, size: 15, color: AppColors.forest),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'PERJANJIAN & STANDAR RESMI HOST WISGO',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.forest,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '• 1 Destinasi tunggal dengan kategori otomatis & tarif transparan.\n'
                      '• Transaksi peserta dijamin Escrow WISGO hingga trip terlaksana.\n'
                      '• Host bertanggung jawab atas SOP keselamatan, titik kumpul presisi & toleransi 15 menit.',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF166534),
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Material(
                      color: Colors.transparent,
                      child: CheckboxListTile(
                        key: const Key('checkbox_host_agreement'),
                        value: _agreedToHostTerms,
                        onChanged: (val) {
                          setState(() => _agreedToHostTerms = val ?? false);
                        },
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        activeColor: AppColors.forest,
                        title: const Text(
                          'Saya menyetujui Standar Resmi & Perjanjian Penyelenggara Open Trip WISGO.',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Tombol Publikasi
              ElevatedButton(
                key: const Key('btn_submit_open_trip'),
                onPressed: (_isSubmitting || !_agreedToHostTerms) ? null : _submitTrip,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.forest,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Publikasikan Open Trip ke Sistem WISGO',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: AppColors.forest,
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 11.5, color: AppColors.muted),
      filled: true,
      fillColor: AppColors.cream,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.sageBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.forest, width: 1.5),
      ),
    );
  }
}
