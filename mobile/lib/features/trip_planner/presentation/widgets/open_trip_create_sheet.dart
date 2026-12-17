import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:rancakin_mobile/core/security/input_security.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/services/auth_session.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../models/open_trip_model.dart';
import '../../utils/organizer_media_helper.dart';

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
  final bool isOfflineMode;
  final bool isVerifiedOrganizer;
  final List<SavedDestinationModel> destinations;
  final Future<({double lat, double lng})?> Function()? onFetchDeviceGps;
  final String? initialSocialMedia;
  final String? initialExperience;

  const OpenTripCreateSheet({
    super.key,
    required this.onTripCreated,
    this.isOfflineMode = false,
    this.isVerifiedOrganizer = false,
    this.destinations = const <SavedDestinationModel>[],
    this.onFetchDeviceGps,
    this.initialSocialMedia,
    this.initialExperience,
  });

  @override
  State<OpenTripCreateSheet> createState() => _OpenTripCreateSheetState();
}

class _OpenTripCreateSheetState extends State<OpenTripCreateSheet> {
  // Fallback daftar destinasi lokal jika katalog live belum dioper (mis. widget test terisolasi)
  static const List<String> _fallbackDestinations = [
    'Lembah Harau & Sarasah Bunta',
    'Jam Gadang Bukittinggi',
    'Istano Basa Pagaruyung',
    'Ekowisata Air Terjun Nyarai',
    'Kawasan Bahari Mandeh',
    'Jembatan Akar Bayang',
    'Desa Wisata Nagari Tuo Pariangan',
    'Masjid Raya Sumatera Barat',
    'Los Lambuang Nasi Kapau Pasar Ateh',
    'Danau Singkarak & Kuliner Ikan Bilih',
  ];

  late final List<String> _availableSingleDestinations;

  SavedDestinationModel? _findLiveDestination(String name) {
    final target = name.trim().toLowerCase();
    for (final d in widget.destinations) {
      if (d.title.trim().toLowerCase() == target) return d;
    }
    return null;
  }

  String _resolvedCoverUrlFor(String destName) {
    final live = _findLiveDestination(destName);
    final url = live?.imageUrl.trim() ?? '';
    if (url.isNotEmpty) return url;
    return 'https://images.unsplash.com/photo-1506744038136-46273834b3fb?w=800';
  }

  late String _selectedSingleDestination;
  late String _autoDeterminedCategory;
  final TextEditingController _destinationSearchController = TextEditingController();
  final FocusNode _destinationFocusNode = FocusNode();
  final ScrollController _destinationDropdownScrollController = ScrollController();
  bool _isDestinationDropdownOpen = false;
  String _destinationFilterQuery = '';

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _quotaMaxController = TextEditingController(text: '8');

  // Titik Kumpul Terintegrasi Google Maps
  static const Map<String, Map<String, dynamic>> _meetingPointsByDestination = {
    'Lembah Harau & Sarasah Bunta': {
      'name': 'Rest Area Simpang Harau',
      'address': 'Jl. Raya Payakumbuh-Harau KM 8, Kab. Lima Puluh Kota',
      'lat': -0.1132,
      'lng': 100.6721,
    },
    'Jam Gadang Bukittinggi': {
      'name': 'Pelataran Jam Gadang',
      'address': 'Jl. Raya Pasar Ateh, Guguk Panjang, Kota Bukittinggi',
      'lat': -0.3052,
      'lng': 100.3692,
    },
    'Istano Basa Pagaruyung': {
      'name': 'Gerbang Utama Istano Basa Pagaruyung',
      'address': 'Nagari Pagaruyung, Kec. Tanjung Emas, Kab. Tanah Datar',
      'lat': -0.4712,
      'lng': 100.6214,
    },
    'Ekowisata Air Terjun Nyarai': {
      'name': 'Posko Pokdarwis LA Nyarai',
      'address': 'Korong Gamaran, Salibutan Lubuk Alung, Kab. Padang Pariaman',
      'lat': -0.6654,
      'lng': 100.2981,
    },
    'Kawasan Bahari Mandeh': {
      'name': 'Dermaga TPI Carocok Tarusan',
      'address': 'Kawasan Wisata Mandeh, Koto XI Tarusan, Kab. Pesisir Selatan',
      'lat': -1.2135,
      'lng': 100.4158,
    },
    'Jembatan Akar Bayang': {
      'name': 'Area Parkir Jembatan Akar Pulut-Pulut',
      'address': 'Nagari Pulut-Pulut, Kec. IV Nagari Bayang Utara, Pesisir Selatan',
      'lat': -1.2491,
      'lng': 100.5944,
    },
    'Desa Wisata Nagari Tuo Pariangan': {
      'name': 'Masjid Ishlah & Balai Adat Pariangan',
      'address': 'Nagari Pariangan, Kec. Pariangan, Kab. Tanah Datar',
      'lat': -0.4534,
      'lng': 100.5112,
    },
    'Masjid Raya Sumatera Barat': {
      'name': 'Pelataran Timur Masjid Raya Sumbar',
      'address': 'Jl. Khatib Sulaiman, Alai Parak Kopi, Kota Padang',
      'lat': -0.9242,
      'lng': 100.3623,
    },
    'Los Lambuang Nasi Kapau Pasar Ateh': {
      'name': 'Pintu Masuk Pasar Ateh / Los Lambuang',
      'address': 'Jl. Pasar Atas, Benteng Pasar Atas, Kota Bukittinggi',
      'lat': -0.3046,
      'lng': 100.3698,
    },
    'Danau Singkarak & Kuliner Ikan Bilih': {
      'name': 'Dermaga Wisata Batu Taba Singkarak',
      'address': 'Jl. Lintas Sumatera Batu Taba, Kec. Batipuh Selatan, Tanah Datar',
      'lat': -0.6184,
      'lng': 100.5318,
    },
  };

  late String _meetingPointName;
  late String _meetingAddress;
  late double _meetingLat;
  late double _meetingLng;
  String? _customMeetingMapsQuery;
  String get _googleMapsUrl => _customMeetingMapsQuery != null
      ? 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(_customMeetingMapsQuery!)}'
      : 'https://www.google.com/maps/search/?api=1&query=$_meetingLat,$_meetingLng';
  final TextEditingController _hostNameController = TextEditingController();
  final TextEditingController _hostLicenseController = TextEditingController();
  final TextEditingController _hostPhoneController = TextEditingController();
  final TextEditingController _hostSocialController = TextEditingController();
  final TextEditingController _hostEmergencyNameController =
      TextEditingController();
  final TextEditingController _hostEmergencyPhoneController =
      TextEditingController();
  bool _emergencyPrefilledFromProfile = false;
  final TextEditingController _hostExperienceController = TextEditingController();

  late DateTime _departureDate;
  TimeOfDay _departureTime = const TimeOfDay(hour: 6, minute: 30);
  int _wizardStep = 0; // 0: Data Diri, 1: Upload KTP, 2: Detail Trip
  bool _hasUploadedKtp = false;
  PickedPhotoResult? _ktpPhoto;
  String _difficultyLevel = 'Medium'; // 'Easy' | 'Medium' | 'Hard'
  bool get _isHardRoute => _difficultyLevel == 'Hard';
  bool _hasUploadedLicense = false;
  PickedPhotoResult? _licensePhoto;
  String? _formErrorMessage;
  bool _isSubmitting = false;

  // Itinerary Rundown yang diisi manual oleh pembuat trip (Sistem sediakan slot jam)
  late List<TripItineraryStep> _itinerarySteps;

  // Fasilitas Include & Exclude yang diinput penyelenggara (berbeda tiap tempat)
  final List<String> _includes = [
    'Tiket masuk wisata',
    'Pemandu perjalanan',
    'Air mineral & P3K',
  ];
  final List<String> _excludes = [
    'Pengeluaran pribadi',
    'Transportasi menuju titik kumpul',
  ];

  // Peraturan / SOP Khusus Destinasi yang diinput penyelenggara
  final List<OfflineTripRule> _offlineRules = [
    const OfflineTripRule(
      title: 'Toleransi Waktu Titik Kumpul 15 Menit',
      ruleDescription: 'Peserta wajib hadir di meeting point sesuai jadwal keberangkatan.',
      iconCode: 'schedule',
    ),
    const OfflineTripRule(
      title: 'Patuhi Instruksi Pemandu & Etika Lokasi',
      ruleDescription: 'Dilarang membuang sampah sembarangan atau keluar dari jalur rombongan.',
      iconCode: 'warning',
    ),
  ];

  // Persiapan Penyelenggara (di-create oleh penyelenggara, info-only di peserta Trip Go)
  final List<TripReadinessItem> _organizerReadinessItems = [
    TripReadinessItem(
      id: 'ready_1',
      title: 'Konfirmasi Transportasi Rombongan',
      description: 'Armada wisata siap',
      isDone: true,
      category: 'Transportasi',
    ),
    TripReadinessItem(
      id: 'ready_2',
      title: 'Tiket Masuk Resmi Perda Telah Dibayar',
      description: 'Melalui sistem pembayaran terintegrasi WISGO',
      isDone: true,
      category: 'Perizinan',
    ),
  ];

  void _applyGoogleMapsPointFor(String dest) {
    final preset = _meetingPointsByDestination[dest];
    if (preset != null) {
      _meetingPointName = preset['name'] as String;
      _meetingAddress = preset['address'] as String;
      _meetingLat = preset['lat'] as double;
      _meetingLng = preset['lng'] as double;
      _customMeetingMapsQuery = null;
      return;
    }
    final live = _findLiveDestination(dest);
    if (live != null &&
        live.latitude != null &&
        live.longitude != null &&
        (live.latitude != 0 || live.longitude != 0)) {
      _meetingPointName = 'Titik Kumpul ${live.title}';
      _meetingAddress =
          live.subRegion.trim().isNotEmpty ? live.subRegion.trim() : 'Sumatera Barat';
      _meetingLat = live.latitude!;
      _meetingLng = live.longitude!;
      _customMeetingMapsQuery = null;
      return;
    }
    final fallback = _meetingPointsByDestination.values.first;
    _meetingPointName = fallback['name'] as String;
    _meetingAddress = fallback['address'] as String;
    _meetingLat = fallback['lat'] as double;
    _meetingLng = fallback['lng'] as double;
    _customMeetingMapsQuery = null;
  }

  static const Set<String> _placeholderHostNames = <String>{
    '',
    'Luthfia Hasan',
    'Wisatawan',
    'Wisatawan WISGO',
    'Wisatawan Ranah Minang',
    'Vendor Event Ranah Minang',
  };

  @override
  void initState() {
    super.initState();
    final defaultDate = DateTime.now().add(const Duration(days: 7));
    _departureDate = DateTime(defaultDate.year, defaultDate.month, defaultDate.day);
    if (widget.isVerifiedOrganizer) {
      _hasUploadedKtp = true;
    }

    // Auto-prefill Data Diri penyelenggara dari sesi login aktif & riwayat trip sebelumnya
    final session = AuthSession.instance;
    final apiUser = ApiConfig.currentUser;
    final candidateName = !session.isGuest
        ? session.userName.trim()
        : (apiUser?.fullName.trim() ?? '');
    if (!_placeholderHostNames.contains(candidateName)) {
      _hostNameController.text = candidateName;
    }
    final candidatePhone = !session.isGuest
        ? session.userPhone.trim()
        : (apiUser?.phoneNumber.trim() ?? '');
    if (candidatePhone.isNotEmpty) {
      _hostPhoneController.text = candidatePhone;
    }
    final candidateEmergencyName = !session.isGuest
        ? session.emergencyContactName.trim()
        : (apiUser?.emergencyContactName.trim() ?? '');
    if (candidateEmergencyName.isNotEmpty) {
      _hostEmergencyNameController.text = candidateEmergencyName;
    }
    final candidateEmergencyPhone = !session.isGuest
        ? session.emergencyContactPhone.trim()
        : (apiUser?.emergencyContactPhone.trim() ?? '');
    if (candidateEmergencyPhone.isNotEmpty) {
      _hostEmergencyPhoneController.text = candidateEmergencyPhone;
      _emergencyPrefilledFromProfile = true;
    }
    final initSocial = widget.initialSocialMedia?.trim() ?? '';
    if (initSocial.isNotEmpty && initSocial != '@wisgo_host') {
      _hostSocialController.text = initSocial;
    }
    final initExp = widget.initialExperience?.trim() ?? '';
    if (initExp.isNotEmpty && initExp != 'Pemandu Lokal Sumatera Barat') {
      _hostExperienceController.text = initExp;
    }

    final liveNames = widget.destinations
        .map((d) => d.title.trim())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
    _availableSingleDestinations =
        liveNames.isNotEmpty ? liveNames : List<String>.from(_fallbackDestinations);

    _selectedSingleDestination = _availableSingleDestinations.first;
    _destinationSearchController.text = _selectedSingleDestination;
    final initialLive = _findLiveDestination(_selectedSingleDestination);
    _autoDeterminedCategory = (initialLive?.categoryTag.trim().isNotEmpty ?? false)
        ? initialLive!.categoryTag.trim()
        : determineCategoryForDestination(_selectedSingleDestination);
    _titleController.text = 'Eksplorasi $_selectedSingleDestination';
    _applyGoogleMapsPointFor(_selectedSingleDestination);

    // Inisialisasi rundown default dengan jam dari sistem untuk diisi/diubah pembuat trip
    _itinerarySteps = [
      TripItineraryStep(
        time: '06.30 - 07.30 WIB',
        activity: 'Kumpul di Meeting Point & Briefing Tim',
        location: _meetingPointName,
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
        activity: 'Ishoma & Santap Kuliner Minang',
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

    String? dialogError;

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
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.forest),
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

                    // 1. JAM / WAKTU
                    const Text(
                      'PILIHAN JAM / WAKTU',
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

                    // 2. NAMA KEGIATAN
                    const Text(
                      'NAMA KEGIATAN',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: activityCtrl,
                      onChanged: (_) {
                        if (dialogError != null) {
                          setDialogState(() => dialogError = null);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'Kumpul & Briefing / Trekking Air Terjun',
                        hintStyle: const TextStyle(fontSize: 11, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        dialogError!,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.terracotta,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),

                    // 3. LOKASI KEGIATAN
                    const Text(
                      'LOKASI',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: locationCtrl,
                      decoration: InputDecoration(
                        hintText: 'Titik Kumpul Rest Area / Tebing Echo',
                        hintStyle: const TextStyle(fontSize: 11, color: AppColors.muted),
                        filled: true,
                        fillColor: AppColors.cream,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 4. CATATAN
                    const Text(
                      'CATATAN KHUSUS',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.forest),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'Wajib memakai alas kaki antiselip & jaket',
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
                      setDialogState(() => dialogError = 'Nama kegiatan wajib diisi');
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

  Future<void> _showAddFacilityDialog({required bool isInclude}) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isInclude ? 'Tambah Fasilitas Termasuk' : 'Tambah Biaya Tidak Termasuk',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: _inputDecoration(
            isInclude
                ? 'Sewa Pelampung / Makan Siang Nasi Kapau'
                : 'Sewa Baju Adat / Ojek Lokal',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            onPressed: () {
              final val = ctrl.text.trim();
              if (val.isEmpty) return;
              setState(() {
                if (isInclude) {
                  _includes.add(val);
                } else {
                  _excludes.add(val);
                }
              });
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.forest,
              foregroundColor: AppColors.cream,
            ),
            child: const Text('Tambah'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddOrEditRuleDialog({int? editIndex}) async {
    final isEditing = editIndex != null;
    final existing = isEditing ? _offlineRules[editIndex] : null;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.ruleDescription ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isEditing ? 'Ubah Peraturan / SOP Trip' : 'Tambah Peraturan / SOP Trip',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: _inputDecoration('Judul peraturan'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration: _inputDecoration('Penjelasan aturan khusus untuk destinasi ini...'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            onPressed: () {
              final title = titleCtrl.text.trim();
              final desc = descCtrl.text.trim();
              if (title.isEmpty) return;
              final rule = OfflineTripRule(
                title: title,
                ruleDescription: desc.isEmpty
                    ? 'Wajib dipatuhi seluruh peserta di lokasi.'
                    : desc,
                iconCode: 'warning',
              );
              setState(() {
                if (isEditing) {
                  _offlineRules[editIndex] = rule;
                } else {
                  _offlineRules.add(rule);
                }
              });
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.forest,
              foregroundColor: AppColors.cream,
            ),
            child: Text(isEditing ? 'Simpan' : 'Tambah'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _destinationSearchController.dispose();
    _destinationFocusNode.dispose();
    _destinationDropdownScrollController.dispose();
    _titleController.dispose();
    _priceController.dispose();
    _quotaMaxController.dispose();
    _hostNameController.dispose();
    _hostLicenseController.dispose();
    _hostPhoneController.dispose();
    _hostSocialController.dispose();
    _hostEmergencyNameController.dispose();
    _hostEmergencyPhoneController.dispose();
    _hostExperienceController.dispose();
    super.dispose();
  }

  void _showAddOrganizerReadinessDialog() {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Tambah Persiapan Penyelenggara',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.forest),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              autofocus: true,
              decoration: _inputDecoration('Judul (misal: Armada & Pemandu Lokal Siap)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              maxLines: 2,
              decoration: _inputDecoration('Keterangan untuk informasi peserta'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            onPressed: () {
              final title = titleCtrl.text.trim();
              if (title.isEmpty) return;
              final desc = descCtrl.text.trim();
              setState(() {
                _organizerReadinessItems.add(
                  TripReadinessItem(
                    id: 'ready_${DateTime.now().millisecondsSinceEpoch}',
                    title: title,
                    description: desc.isEmpty ? 'Disiapkan oleh penyelenggara' : desc,
                    isDone: true,
                    category: 'Penyelenggara',
                  ),
                );
              });
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.forest,
              foregroundColor: AppColors.cream,
            ),
            child: const Text('Tambah'),
          ),
        ],
      ),
    );
  }

  Widget _buildDestinationSearchDropdown() {
    final q = _destinationFilterQuery.trim().toLowerCase();
    final filtered = _availableSingleDestinations
        .where((dest) => q.isEmpty || dest.toLowerCase().contains(q))
        .toList();

    return TapRegion(
      onTapOutside: (_) {
        if (_isDestinationDropdownOpen || _destinationFocusNode.hasFocus) {
          setState(() {
            _isDestinationDropdownOpen = false;
            _destinationFilterQuery = '';
            _destinationSearchController.text = _selectedSingleDestination;
          });
          _destinationFocusNode.unfocus();
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isDestinationDropdownOpen ? AppColors.forest : AppColors.sageBorder,
                width: _isDestinationDropdownOpen ? 1.5 : 1.0,
              ),
            ),
            child: TextField(
              key: const Key('trip_go_destination_search_field'),
              controller: _destinationSearchController,
              focusNode: _destinationFocusNode,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.forest,
              ),
              decoration: InputDecoration(
                hintText: 'Ketik cari lokasi ($_selectedSingleDestination)',
                hintStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
                prefixIcon: const Icon(Icons.search_rounded, size: 19, color: AppColors.forest),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isDestinationDropdownOpen && _destinationSearchController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 17, color: AppColors.muted),
                        tooltip: 'Hapus pencarian',
                        onPressed: () {
                          setState(() {
                            _destinationSearchController.clear();
                            _destinationFilterQuery = '';
                          });
                        },
                      ),
                    IconButton(
                      icon: Icon(
                        _isDestinationDropdownOpen
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: AppColors.forest,
                      ),
                      onPressed: () {
                        setState(() {
                          if (_isDestinationDropdownOpen) {
                            _isDestinationDropdownOpen = false;
                            _destinationFilterQuery = '';
                            _destinationSearchController.text = _selectedSingleDestination;
                            _destinationFocusNode.unfocus();
                          } else {
                            _isDestinationDropdownOpen = true;
                            _destinationFilterQuery = '';
                            _destinationSearchController.clear();
                            _destinationFocusNode.requestFocus();
                          }
                        });
                      },
                    ),
                  ],
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              ),
              onTap: () {
                setState(() {
                  _isDestinationDropdownOpen = true;
                  _destinationFilterQuery = '';
                  _destinationSearchController.clear();
                });
              },
              onChanged: (val) {
                setState(() {
                  _isDestinationDropdownOpen = true;
                  _destinationFilterQuery = val;
                });
              },
            ),
          ),
          if (_isDestinationDropdownOpen)
            Container(
              margin: const EdgeInsets.only(top: 6),
              constraints: const BoxConstraints(maxHeight: 192), // ~4 item terlihat, selebihnya scroll
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.sageBorder),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.ink.withValues(alpha: 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'Destinasi tidak ditemukan.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    )
                  : Scrollbar(
                      controller: _destinationDropdownScrollController,
                      thumbVisibility: true,
                      child: ListView.separated(
                        controller: _destinationDropdownScrollController,
                        primary: false,
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.creamSubtle),
                        itemBuilder: (ctx, idx) {
                          final dest = filtered[idx];
                          final isSelected = dest == _selectedSingleDestination;
                          return InkWell(
                            onTap: () {
                              _onDestinationChanged(dest);
                              _destinationFocusNode.unfocus();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              color: isSelected ? AppColors.sage.withValues(alpha: 0.55) : Colors.transparent,
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.place_rounded,
                                    size: 16,
                                    color: isSelected ? AppColors.forest : AppColors.muted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      dest,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                        color: isSelected ? AppColors.forest : AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  if (isSelected)
                                    const Icon(Icons.check_rounded, size: 17, color: AppColors.forest),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
        ],
      ),
    );
  }

  bool _detectHardRoute(String dest) {
    final lower = dest.toLowerCase();
    return lower.contains('hidden gem') ||
        lower.contains('nyarai') ||
        lower.contains('gunung') ||
        lower.contains('marapi') ||
        lower.contains('singgalang') ||
        lower.contains('jembatan akar');
  }

  void _syncItineraryDefaultLocations({
    String? oldDest,
    String? newDest,
    String? oldMeeting,
    String? newMeeting,
  }) {
    for (var i = 0; i < _itinerarySteps.length; i++) {
      final step = _itinerarySteps[i];
      String nextLoc = step.location;
      if (oldMeeting != null && newMeeting != null && step.location == oldMeeting) {
        nextLoc = newMeeting;
      } else if (oldDest != null && newDest != null && step.location == oldDest) {
        nextLoc = newDest;
      }
      if (nextLoc != step.location) {
        _itinerarySteps[i] = TripItineraryStep(
          id: step.id,
          time: step.time,
          activity: step.activity,
          location: nextLoc,
          notes: step.notes,
          status: step.status,
          icon: step.icon,
        );
      }
    }
  }

  void _onDestinationChanged(String newDest) {
    final oldDest = _selectedSingleDestination;
    final oldMeeting = _meetingPointName;
    setState(() {
      _selectedSingleDestination = newDest;
      _destinationSearchController.text = newDest;
      _destinationFilterQuery = '';
      _isDestinationDropdownOpen = false;
      // Item 2: Kategori otomatis ditentukan berdasarkan destinasi yang dipilih
      final liveDest = _findLiveDestination(newDest);
      _autoDeterminedCategory = (liveDest?.categoryTag.trim().isNotEmpty ?? false)
          ? liveDest!.categoryTag.trim()
          : determineCategoryForDestination(newDest);
      _difficultyLevel = _detectHardRoute(newDest) ? 'Hard' : 'Medium';
      _titleController.text = 'Eksplorasi $newDest';
      _applyGoogleMapsPointFor(newDest);
      _syncItineraryDefaultLocations(
        oldDest: oldDest,
        newDest: newDest,
        oldMeeting: oldMeeting,
        newMeeting: _meetingPointName,
      );
    });
  }

  Future<void> _openGoogleMapsPin([String? overrideUrl]) async {
    final target = overrideUrl ?? _googleMapsUrl;
    if (!await InputSecurity.safeLaunchExternalUrl(
      target,
      mode: LaunchMode.externalApplication,
    )) {
      if (!mounted) return;
      setState(() {
        _formErrorMessage =
            'Pin Google Maps: $_meetingPointName (${_meetingLat.toStringAsFixed(4)}, ${_meetingLng.toStringAsFixed(4)})';
      });
    }
  }

  Future<void> _showPickGoogleMapsHubDialog() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _GoogleMapsMeetingPointPickerSheet(
        presets: _meetingPointsByDestination.entries.toList(),
        currentMeetingPointName: _meetingPointName,
        onOpenMapsUrl: _openGoogleMapsPin,
        onFetchDeviceGps: widget.onFetchDeviceGps,
        onSelected: ({
          required String name,
          required String address,
          required double lat,
          required double lng,
          String? customMapsQuery,
        }) {
          final oldMeeting = _meetingPointName;
          setState(() {
            _meetingPointName = name;
            _meetingAddress = address;
            _meetingLat = lat;
            _meetingLng = lng;
            _customMeetingMapsQuery = customMapsQuery;
            _syncItineraryDefaultLocations(
              oldMeeting: oldMeeting,
              newMeeting: name,
            );
          });
        },
        fallbackLat: _meetingLat,
        fallbackLng: _meetingLng,
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _departureDate.isBefore(today) ? today : _departureDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: DateTime(now.year + 3, 12, 31),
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

  Widget _buildFormErrorBanner() {
    if (_formErrorMessage == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.coralTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.terracotta),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, size: 17, color: AppColors.terracotta),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _formErrorMessage!,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.terracotta,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickKtpPhoto() async {
    final result = await pickOrganizerPhotoMax250Kb(
      defaultFileName: 'foto_ktp_penyelenggara.jpg',
    );
    if (!mounted || result.cancelled) return;
    if (result.errorMessage != null) {
      setState(() => _formErrorMessage = result.errorMessage);
      return;
    }
    if (result.bytes == null || result.bytes!.isEmpty) {
      setState(() {
        _formErrorMessage =
            'Foto e-KTP tidak dapat dibaca. Silakan pilih foto lain.';
      });
      return;
    }
    setState(() {
      _formErrorMessage = null;
      _ktpPhoto = result;
      _hasUploadedKtp = true;
    });
  }

  Future<void> _pickLicensePhoto() async {
    final result = await pickOrganizerPhotoMax250Kb(
      defaultFileName: 'lisensi_pemandu.jpg',
    );
    if (!mounted || result.cancelled) return;
    if (result.errorMessage != null) {
      setState(() => _formErrorMessage = result.errorMessage);
      return;
    }
    if (result.bytes == null || result.bytes!.isEmpty) {
      setState(() {
        _formErrorMessage =
            'Foto lisensi pemandu tidak dapat dibaca. Silakan pilih foto lain.';
      });
      return;
    }
    setState(() {
      _formErrorMessage = null;
      _licensePhoto = result;
      _hasUploadedLicense = true;
    });
  }

  String? _validateStep1() {
    final name = _hostNameController.text.trim();
    final rawPhone = _hostPhoneController.text.trim();
    final rawSocial = _hostSocialController.text.trim();

    if (name.isEmpty || rawPhone.isEmpty || rawSocial.isEmpty) {
      return 'Lengkapi Nama, Nomor WhatsApp, dan Instagram terlebih dahulu.';
    }
    if (name.length < 3 || _placeholderHostNames.contains(name)) {
      return 'Nama lengkap penyelenggara minimal 3 karakter valid.';
    }
    final digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 9 || digits.length > 15) {
      return 'Nomor WhatsApp harus terdiri dari 9–15 digit angka.';
    }
    final normalizedHandle = rawSocial.replaceFirst(RegExp(r'^@+'), '').trim();
    if (!RegExp(r'^[a-zA-Z0-9._]{2,30}$').hasMatch(normalizedHandle)) {
      return 'Username Instagram hanya boleh huruf, angka, titik, atau underscore (2–30 karakter).';
    }
    final formattedSocial = '@$normalizedHandle';
    if (_hostSocialController.text != formattedSocial) {
      _hostSocialController.text = formattedSocial;
    }
    final emergencyPhone = _hostEmergencyPhoneController.text.trim();
    final emergencyDigits = emergencyPhone.replaceAll(RegExp(r'\D'), '');
    if (emergencyPhone.isEmpty ||
        emergencyDigits.length < 8 ||
        emergencyDigits.length > 15) {
      return 'Kontak Darurat wajib diisi dengan nomor aktif (8–15 digit angka).';
    }
    final emergencyName = _hostEmergencyNameController.text.trim().isNotEmpty
        ? _hostEmergencyNameController.text.trim()
        : (AuthSession.instance.emergencyContactName.trim().isNotEmpty
            ? AuthSession.instance.emergencyContactName.trim()
            : 'Kontak Darurat Penyelenggara');
    AuthSession.instance.updateProfile(
      emergencyContactName: emergencyName,
      emergencyContactPhone: emergencyPhone,
    );
    return null;
  }

  Future<void> _submitTrip() async {
    final step1Error = _validateStep1();
    if (step1Error != null) {
      setState(() => _formErrorMessage = step1Error);
      return;
    }

    if (!_hasUploadedKtp) {
      setState(() {
        _formErrorMessage = 'Selesaikan Upload KTP di Langkah 2 terlebih dahulu.';
      });
      return;
    }

    if (_titleController.text.trim().isEmpty || _priceController.text.trim().isEmpty) {
      setState(() {
        _formErrorMessage = 'Lengkapi Judul Trip Go dan Tarif Peserta terlebih dahulu.';
      });
      return;
    }

    final parsedPrice = int.tryParse(_priceController.text.replaceAll(RegExp(r'\D'), ''));
    if (parsedPrice == null || parsedPrice < 0) {
      setState(() {
        _formErrorMessage = 'Tarif Peserta harus berupa angka yang valid (minimal Rp 0).';
      });
      return;
    }

    final parsedQuota = int.tryParse(_quotaMaxController.text.replaceAll(RegExp(r'\D'), ''));
    if (parsedQuota == null || parsedQuota < 1) {
      setState(() {
        _formErrorMessage = 'Kuota Maksimal wajib diisi minimal 1 peserta.';
      });
      return;
    }

    if (_isHardRoute && (!_hasUploadedLicense || _hostLicenseController.text.trim().isEmpty)) {
      setState(() {
        _formErrorMessage = 'Rute Level Hard wajib Upload Lisensi dan mengisi Keterangan Lisensi di bagian atas Detail Trip.';
      });
      return;
    }

    setState(() => _formErrorMessage = null);

    final price = parsedPrice;
    final quota = parsedQuota;

    var tripId = 'TRIP-${DateTime.now().millisecondsSinceEpoch}';
    var hostId = ApiConfig.currentUserId.isNotEmpty
        ? ApiConfig.currentUserId
        : 'ORG-USER';
    var isLiveTrip = false;

    if (!widget.isOfflineMode && ApiConfig.isAuthenticated) {
      if (_isSubmitting) return;
      setState(() => _isSubmitting = true);
      try {
        String? ktpPhotoUrl;
        if (!widget.isVerifiedOrganizer &&
            (_ktpPhoto?.bytes == null || _ktpPhoto!.bytes!.isEmpty)) {
          setState(() {
            _isSubmitting = false;
            _formErrorMessage =
                'Foto e-KTP belum terbaca dengan valid. Silakan pilih ulang foto e-KTP di Langkah 2.';
          });
          return;
        }
        if (_ktpPhoto?.bytes != null && _ktpPhoto!.bytes!.isNotEmpty) {
          final ktpRes = await ApiService.uploadOpenTripKycDocument(
            bytes: _ktpPhoto!.bytes!,
            fileName: _ktpPhoto!.name?.isNotEmpty == true
                ? _ktpPhoto!.name!
                : 'foto_ktp_penyelenggara.jpg',
            docType: 'ktp',
            userId: ApiConfig.currentUserId,
          );
          if (!mounted) return;
          if (!ktpRes.isSuccess) {
            setState(() {
              _isSubmitting = false;
              _formErrorMessage = ktpRes.message.trim().isNotEmpty
                  ? ktpRes.message
                  : 'Gagal mengunggah foto KTP ke server.';
            });
            return;
          }
          if (ktpRes.data is Map) {
            final url = (ktpRes.data['url'] ?? '').toString().trim();
            if (url.isNotEmpty) ktpPhotoUrl = url;
          }
          if (ktpPhotoUrl == null || ktpPhotoUrl.isEmpty) {
            setState(() {
              _isSubmitting = false;
              _formErrorMessage =
                  'Server tidak mengembalikan URL foto e-KTP. Silakan coba unggah ulang.';
            });
            return;
          }
        }

        String? licensePhotoUrl;
        if (_isHardRoute &&
            (_licensePhoto?.bytes == null || _licensePhoto!.bytes!.isEmpty)) {
          setState(() {
            _isSubmitting = false;
            _formErrorMessage =
                'Foto lisensi pemandu belum terbaca dengan valid untuk rute Hard.';
          });
          return;
        }
        if (_isHardRoute &&
            _licensePhoto?.bytes != null &&
            _licensePhoto!.bytes!.isNotEmpty) {
          final licRes = await ApiService.uploadOpenTripKycDocument(
            bytes: _licensePhoto!.bytes!,
            fileName: _licensePhoto!.name?.isNotEmpty == true
                ? _licensePhoto!.name!
                : 'lisensi_pemandu.jpg',
            docType: 'license',
            userId: ApiConfig.currentUserId,
          );
          if (!mounted) return;
          if (!licRes.isSuccess) {
            setState(() {
              _isSubmitting = false;
              _formErrorMessage = licRes.message.trim().isNotEmpty
                  ? licRes.message
                  : 'Gagal mengunggah foto lisensi pemandu ke server.';
            });
            return;
          }
          if (licRes.data is Map) {
            final url = (licRes.data['url'] ?? '').toString().trim();
            if (url.isNotEmpty) licensePhotoUrl = url;
          }
          if (licensePhotoUrl == null || licensePhotoUrl.isEmpty) {
            setState(() {
              _isSubmitting = false;
              _formErrorMessage =
                  'Server tidak mengembalikan URL foto lisensi pemandu. Silakan coba unggah ulang.';
            });
            return;
          }
        }

        final departureDateTime = DateTime(
          _departureDate.year,
          _departureDate.month,
          _departureDate.day,
          _departureTime.hour,
          _departureTime.minute,
        );
        final selectedLiveDest = _findLiveDestination(_selectedSingleDestination);
        final resolvedDestId =
            (selectedLiveDest?.backendId?.trim().isNotEmpty ?? false)
                ? selectedLiveDest!.backendId!.trim()
                : selectedLiveDest?.id;
        final resolvedCoverUrl = _resolvedCoverUrlFor(_selectedSingleDestination);
        final res = await ApiService.createSharedTrip(
          title: _titleController.text.trim(),
          destinationId: resolvedDestId,
          destinationRoute: _selectedSingleDestination,
          departureDate: departureDateTime,
          availableSeats: quota,
          costPerPerson: price.toDouble(),
          contactWa: _hostPhoneController.text.trim(),
          category: _autoDeterminedCategory,
          userId: ApiConfig.currentUserId,
          meetingPointName: _meetingPointName,
          meetingPointAddress: _meetingAddress,
          meetingPointLat: _meetingLat,
          meetingPointLng: _meetingLng,
          googleMapsUrl: _googleMapsUrl,
          duration: '1 Hari (Day Trip)',
          difficultyLevel: _difficultyLevel,
          coverUrl: resolvedCoverUrl,
          includes: List<String>.from(_includes),
          excludes: List<String>.from(_excludes),
          offlineRules: _offlineRules
              .map((r) => {
                    'title': r.title,
                    'rule_description': r.ruleDescription,
                    'icon_code': r.iconCode,
                  })
              .toList(),
          hostName: _hostNameController.text.trim(),
          hostSocialMedia: _hostSocialController.text.trim(),
          hostExperience: _hostExperienceController.text.trim(),
          hostLicenseNumber: _hostLicenseController.text.trim(),
          ktpPhotoUrl: ktpPhotoUrl,
          licensePhotoUrl: licensePhotoUrl,
        );
        if (!mounted) return;
        if (!res.isSuccess) {
          setState(() {
            _isSubmitting = false;
            _formErrorMessage = res.message.trim().isNotEmpty
                ? res.message
                : 'Gagal mengajukan Open Trip ke server.';
          });
          return;
        }
        final rawData = res.data;
        Map<String, dynamic> tripMap = const {};
        if (rawData is Map) {
          final coerced = Map<String, dynamic>.from(rawData);
          final nested = coerced['trip'];
          tripMap = nested is Map ? Map<String, dynamic>.from(nested) : coerced;
        }
        final srvId = (tripMap['id'] ?? '').toString().trim();
        final srvHostId = (tripMap['user_id'] ?? '').toString().trim();
        if (srvId.isNotEmpty) {
          tripId = srvId;
        }
        if (srvHostId.isNotEmpty) {
          hostId = srvHostId;
        }
        isLiveTrip = true;
        if (srvId.isNotEmpty && _itinerarySteps.isNotEmpty) {
          final rundownPayload = [
            for (var i = 0; i < _itinerarySteps.length; i++)
              _itinerarySteps[i].toBackendJson(sortOrder: i),
          ];
          final rundownRes = await ApiService.updateOpenTripRundown(
            tripId: tripId,
            rundown: rundownPayload,
            userId: hostId,
          );
          if (!mounted) return;
          if (!rundownRes.isSuccess) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                backgroundColor: AppColors.terracotta,
                content: Text(
                  'Trip dibuat, namun gagal menyimpan rundown awal. Silakan simpan dari Atur Rencana.',
                ),
              ),
            );
          }
        }
        if (srvId.isNotEmpty && _organizerReadinessItems.isNotEmpty) {
          final readinessPayload = [
            for (var i = 0; i < _organizerReadinessItems.length; i++)
              _organizerReadinessItems[i].toBackendJson(sortOrder: i),
          ];
          final readinessRes = await ApiService.updateOpenTripReadiness(
            tripId: tripId,
            items: readinessPayload,
            userId: hostId,
          );
          if (!mounted) return;
          if (!readinessRes.isSuccess) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                backgroundColor: AppColors.terracotta,
                content: Text(
                  'Trip dibuat, namun gagal menyimpan daftar kesiapan awal.',
                ),
              ),
            );
          }
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _formErrorMessage = 'Gagal mengajukan Open Trip: $e';
        });
        return;
      }
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }

    final selectedDestForModel = _findLiveDestination(_selectedSingleDestination);
    final newTrip = OpenTripItem(
      id: tripId,
      hostUserId: hostId,
      destinationId: selectedDestForModel?.id ?? '',
      contactWa: _hostPhoneController.text.trim(),
      isLive: isLiveTrip,
      title: _titleController.text.trim(),
      singleDestination: _selectedSingleDestination, // ATURAN 1: 1 Destinasi Tunggal
      category: _autoDeterminedCategory, // ATURAN 2: Kategori Otomatis
      coverUrl: _resolvedCoverUrlFor(_selectedSingleDestination),
      departureDate:
          '${_departureDate.day}/${_departureDate.month}/${_departureDate.year}',
      returnDate:
          '${_departureDate.day}/${_departureDate.month}/${_departureDate.year}',
      departureTime:
          '${_departureTime.hour.toString().padLeft(2, '0')}.${_departureTime.minute.toString().padLeft(2, '0')} WIB',
      duration: '1 Hari (Day Trip)',
      meetingPointName: _meetingPointName,
      meetingPointAddress: _meetingAddress,
      meetingPointLat: _meetingLat,
      meetingPointLng: _meetingLng,
      googleMapsUrl: _googleMapsUrl,
      pricePerPerson: price,
      includes: List<String>.from(_includes),
      excludes: List<String>.from(_excludes),
      quotaMax: quota,
      quotaFilled: 0,
      verificationStatus: TripVerificationStatus.pendingAdmin,
      difficultyLevel: _difficultyLevel,
      isCreatedByCurrentUser: true,
      organizer: VerifiedOrganizer(
        id: hostId,
        name: _hostNameController.text.trim(),
        isVerified: widget.isVerifiedOrganizer,
        licenseNumber: _hostLicenseController.text.trim(),
        ktpStatus: widget.isVerifiedOrganizer
            ? 'Terverifikasi e-KTP Dukcapil RI'
            : 'Menunggu Verifikasi Admin WISGO',
        phone: _hostPhoneController.text.trim(),
        socialMedia: _hostSocialController.text.trim().isEmpty
            ? '@wisgo_host'
            : _hostSocialController.text.trim(),
        experienceYears: _hostExperienceController.text.trim().isEmpty
            ? 'Pemandu Lokal Sumatera Barat'
            : _hostExperienceController.text.trim(),
        organizationName: 'Penyelenggara Trip Go WISGO',
      ),
      offlineRules: List<OfflineTripRule>.from(_offlineRules),
      readinessChecklist: List<TripReadinessItem>.from(_organizerReadinessItems),
      jobdeskList: const <TripJobdeskItem>[],
      packingList: const <TripPackingItem>[],
      itinerary: List<TripItineraryStep>.from(_itinerarySteps),
      messages: const <TripChatMessage>[],
      whatsappGroupLink: '',
    );

    widget.onTripCreated(newTrip);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.92),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(18, 12, 18, 20 + bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Header Modern + Tombol Tutup
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.sage,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.explore_outlined,
                      color: AppColors.forest,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PENGAJUAN PENYELENGGARA',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: AppColors.forest,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Daftar Host Trip Go',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Tutup',
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(11),
                      child: InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(11),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: AppColors.warmBorder),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Ikuti 3 langkah pendaftaran penyelenggara sebelum verifikasi Admin WISGO.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.muted,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),

              // Indikator 3 Halaman Bertahap (Segmented Track Modern)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.creamSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Row(
                  children: [
                    _wizardPill(0, '1. Data Diri'),
                    const SizedBox(width: 4),
                    _wizardPill(1, '2. Upload KTP'),
                    const SizedBox(width: 4),
                    _wizardPill(2, '3. Detail Trip'),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (_wizardStep == 0) ...[
                // Card Data Diri Penyelenggara
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.warmBorder),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.ink.withValues(alpha: 0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFieldLabel('DATA DIRI PENYELENGGARA'),
                      const SizedBox(height: 8),
                      const Text(
                        'Nama',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: _hostNameController,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                        decoration: _inputDecoration(
                          'Nama',
                          Icons.person_outline_rounded,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Nomor WhatsApp',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: _hostPhoneController,
                        keyboardType: TextInputType.phone,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                        decoration: _inputDecoration(
                          '08xxxxxxxxxx',
                          Icons.phone_outlined,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Instagram',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: _hostSocialController,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                        decoration: _inputDecoration(
                          '@username',
                          Icons.alternate_email_rounded,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Card Kontak Darurat Penyelenggara (Wajib & Sinkron 2-Arah ke Profil)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: _emergencyPrefilledFromProfile
                          ? AppColors.sageBorder
                          : AppColors.warning.withValues(alpha: 0.45),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.ink.withValues(alpha: 0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: _emergencyPrefilledFromProfile
                                  ? AppColors.sage
                                  : AppColors.warningBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              _emergencyPrefilledFromProfile
                                  ? Icons.verified_user_rounded
                                  : Icons.health_and_safety_outlined,
                              size: 17,
                              color: _emergencyPrefilledFromProfile
                                  ? AppColors.forest
                                  : AppColors.warningDark,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Kontak Darurat (Wajib) *',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: _emergencyPrefilledFromProfile
                                        ? AppColors.forest
                                        : AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _emergencyPrefilledFromProfile
                                      ? 'Terisi otomatis dari Profil Kontak Darurat Anda.'
                                      : 'Wajib diisi & otomatis tersimpan ke Profil Kontak Darurat.',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('field_host_emergency_name'),
                              controller: _hostEmergencyNameController,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                              ),
                              decoration:
                                  _inputDecoration('Nama keluarga/kerabat'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              key: const Key('field_host_emergency_phone'),
                              controller: _hostEmergencyPhoneController,
                              keyboardType: TextInputType.phone,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                              ),
                              decoration: _inputDecoration('No. HP Darurat *'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _buildFormErrorBanner(),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      final step1Error = _validateStep1();
                      if (step1Error != null) {
                        setState(() => _formErrorMessage = step1Error);
                        return;
                      }
                      setState(() {
                        _formErrorMessage = null;
                        _wizardStep = 1;
                      });
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: AppColors.cream,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Lanjut ke Upload KTP →',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ] else if (_wizardStep == 1) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: _hasUploadedKtp ? AppColors.successBorder : AppColors.warmBorder,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.ink.withValues(alpha: 0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildFieldLabel('UPLOAD KTP PENYELENGGARA'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: _hasUploadedKtp ? AppColors.successBg : AppColors.sage,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              _hasUploadedKtp ? Icons.check_circle_rounded : Icons.badge_outlined,
                              size: 20,
                              color: _hasUploadedKtp ? AppColors.success : AppColors.forest,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.isVerifiedOrganizer && _ktpPhoto == null
                                      ? 'e-KTP Sudah Terverifikasi & Tersimpan'
                                      : 'Upload KTP',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ink),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _hasUploadedKtp && _ktpPhoto != null
                                      ? '${_ktpPhoto!.name} • ${_ktpPhoto!.formattedSizeKb}'
                                      : (widget.isVerifiedOrganizer
                                          ? 'e-KTP dari verifikasi sebelumnya otomatis digunakan untuk Open Trip ini.'
                                          : 'Foto JPG, PNG, atau WEBP, maksimal 5 MB (otomatis dikompresi)'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: _hasUploadedKtp ? AppColors.success : AppColors.muted,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: _pickKtpPhoto,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.forest,
                              backgroundColor: AppColors.sage.withValues(alpha: 0.4),
                              side: const BorderSide(color: AppColors.sageBorder),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(
                              widget.isVerifiedOrganizer && _ktpPhoto == null
                                  ? 'Perbarui'
                                  : (_hasUploadedKtp ? 'Ganti' : 'Upload KTP'),
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      if (_hasUploadedKtp && _ktpPhoto?.bytes != null) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(
                            _ktpPhoto!.bytes!,
                            height: 120,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _buildFormErrorBanner(),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          onPressed: () => setState(() {
                            _formErrorMessage = null;
                            _wizardStep = 0;
                          }),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.forest,
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: AppColors.warmBorder),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text('← Kembali', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () {
                            if (!_hasUploadedKtp) {
                              setState(() {
                                _formErrorMessage = 'Selesaikan Upload KTP terlebih dahulu.';
                              });
                              return;
                            }
                            setState(() {
                              _formErrorMessage = null;
                              _wizardStep = 2;
                            });
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.forest,
                            foregroundColor: AppColors.cream,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text('Lanjut ke Detail Trip →', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
              // LANGKAH 3: DETAIL TRIP & LISENSI
              _buildFieldLabel('DETAIL TRIP'),
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: ['Easy', 'Medium', 'Hard'].map((lvl) {
                        final selected = _difficultyLevel == lvl;
                        final isHard = lvl == 'Hard';
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(right: lvl == 'Hard' ? 0 : 6),
                            child: ChoiceChip(
                              selected: selected,
                              label: Center(
                                child: Text(
                                  lvl,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: selected
                                        ? Colors.white
                                        : (isHard ? AppColors.terracotta : AppColors.forest),
                                  ),
                                ),
                              ),
                              selectedColor: isHard ? AppColors.terracotta : AppColors.forest,
                              backgroundColor: isHard ? AppColors.coralTint : AppColors.creamSubtle,
                              showCheckmark: false,
                              side: BorderSide(
                                color: selected
                                    ? (isHard ? AppColors.terracotta : AppColors.forest)
                                    : AppColors.sageBorder,
                              ),
                              onSelected: (_) => setState(() => _difficultyLevel = lvl),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    if (_isHardRoute) ...[
                      Container(
                        padding: const EdgeInsets.all(9),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: AppColors.coralTint,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.warning_amber_rounded, size: 16, color: AppColors.terracotta),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Level Hard wajib mengupload lisensi pemandu resmi.',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.terracotta),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _hasUploadedLicense && _licensePhoto != null
                                  ? '${_licensePhoto!.name} • ${_licensePhoto!.formattedSizeKb}'
                                  : 'Belum ada foto lisensi diunggah',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _hasUploadedLicense ? AppColors.success : AppColors.muted,
                              ),
                            ),
                          ),
                          OutlinedButton(
                            onPressed: _pickLicensePhoto,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.forest,
                              side: const BorderSide(color: AppColors.sageBorder),
                            ),
                            child: Text(_hasUploadedLicense ? 'Ganti' : 'Upload Lisensi', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Keterangan Lisensi',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink),
                      ),
                      const SizedBox(height: 4),
                      TextField(
                        controller: _hostLicenseController,
                        maxLines: 2,
                        decoration: _inputDecoration('Masukkan nomor dan keterangan lisensi'),
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(9),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: AppColors.sage.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline_rounded, size: 15, color: AppColors.forest),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Level $_difficultyLevel tidak wajib upload lisensi, cukup sertakan keterangan pengalaman.',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.forest),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Text(
                        'Keterangan Pengalaman',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink),
                      ),
                      const SizedBox(height: 4),
                      TextField(
                        controller: _hostExperienceController,
                        maxLines: 2,
                        decoration: _inputDecoration('Masukkan pengalaman memandu atau keterangan lisensi'),
                      ),
                    ],
                  ],
                ),
              ),

              // Tujuan Destinasi (Drop Down Scroll + Search langsung di lokasi)
              _buildFieldLabel('TUJUAN DESTINASI'),
              _buildDestinationSearchDropdown(),
              const SizedBox(height: 10),

              // 2. ATURAN 2: KATEGORI OTOMATIS (Auto Category Detection)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.successBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome_rounded, color: AppColors.success, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Kategori Otomatis Terdeteksi:',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.forest),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _autoDeterminedCategory,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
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

              // Titik Kumpul
              _buildFieldLabel('TITIK KUMPUL'),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.sageBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.dangerBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.location_on_rounded,
                            size: 18,
                            color: AppColors.danger,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _meetingPointName,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _meetingAddress,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.muted,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _customMeetingMapsQuery != null
                                    ? 'Pin Google Maps: $_customMeetingMapsQuery'
                                    : 'Pin GPS: ${_meetingLat.toStringAsFixed(4)}, ${_meetingLng.toStringAsFixed(4)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.forest,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _showPickGoogleMapsHubDialog,
                            icon: const Icon(Icons.edit_location_alt_rounded, size: 15),
                            label: const Text(
                              'Ganti Titik',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.forest,
                              side: const BorderSide(color: AppColors.sageBorder),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _openGoogleMapsPin,
                            icon: const Icon(Icons.map_rounded, size: 15),
                            label: const Text(
                              'Buka Google Maps ↗',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.forest,
                              foregroundColor: AppColors.cream,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Tarif & Kuota
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildFieldLabel('TARIF PESERTA'),
                        TextField(
                          key: const Key('trip_go_price_field'),
                          controller: _priceController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            _RupiahThousandsInputFormatter(),
                          ],
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                          decoration: _inputDecoration('0').copyWith(
                            hintStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.muted,
                            ),
                            prefixIcon: const Padding(
                              padding: EdgeInsets.only(left: 14, right: 6),
                              child: Text(
                                'Rp',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 0,
                              minHeight: 0,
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
                        _buildFieldLabel('KUOTA MAKSIMAL'),
                        TextField(
                          controller: _quotaMaxController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: _inputDecoration('8'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // RUNDOWN & ITINERARY PERJALANAN
              _buildFieldLabel('RUNDOWN ITINERARY'),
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

              // Detail Fasilitas & Layanan
              _buildFieldLabel('DETAIL FASILITAS'),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Termasuk dalam Harga',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.success),
                        ),
                        TextButton.icon(
                          onPressed: () => _showAddFacilityDialog(isInclude: true),
                          icon: const Icon(Icons.add_rounded, size: 14),
                          label: const Text('Tambah', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.forest,
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ..._includes.asMap().entries.map((entry) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_rounded, size: 15, color: AppColors.success),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(entry.value, style: const TextStyle(fontSize: 12, color: AppColors.ink)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close_rounded, size: 15, color: AppColors.muted),
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () => setState(() => _includes.removeAt(entry.key)),
                              ),
                            ],
                          ),
                        )),
                    const Divider(height: 18, color: AppColors.divider),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Tidak Termasuk',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.danger),
                        ),
                        TextButton.icon(
                          onPressed: () => _showAddFacilityDialog(isInclude: false),
                          icon: const Icon(Icons.add_rounded, size: 14),
                          label: const Text('Tambah', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.forest,
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ..._excludes.asMap().entries.map((entry) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              const Icon(Icons.cancel_rounded, size: 15, color: AppColors.danger),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(entry.value, style: const TextStyle(fontSize: 12, color: AppColors.ink)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close_rounded, size: 15, color: AppColors.muted),
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () => setState(() => _excludes.removeAt(entry.key)),
                              ),
                            ],
                          ),
                        )),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Peraturan & SOP Perjalanan
              _buildFieldLabel('PERATURAN & SOP PERJALANAN'),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Aturan ini akan tampil ke peserta di tombol SOP Perjalanan sebelum mereka mendaftar.',
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                    const SizedBox(height: 8),
                    ..._offlineRules.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final rule = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.creamSubtle,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.rule_folder_rounded, size: 16, color: AppColors.forest),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    rule.title,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ink),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    rule.ruleDescription,
                                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_rounded, size: 15, color: AppColors.forest),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => _showAddOrEditRuleDialog(editIndex: idx),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, size: 15, color: AppColors.danger),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => setState(() => _offlineRules.removeAt(idx)),
                            ),
                          ],
                        ),
                      );
                    }),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _showAddOrEditRuleDialog(),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Tambah Peraturan / SOP Lokasi', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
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

              // Persiapan Penyelenggara (di-create penyelenggara, hanya informasi di peserta)
              _buildFieldLabel('PERSIAPAN PENYELENGGARA'),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Dibuat oleh penyelenggara dan tampil sebagai informasi di bagian Persiapan peserta Trip Go.',
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                    const SizedBox(height: 8),
                    ..._organizerReadinessItems.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final item = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.creamSubtle,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.fact_check_rounded, size: 16, color: AppColors.forest),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ink),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.description,
                                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, size: 15, color: AppColors.danger),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => setState(() => _organizerReadinessItems.removeAt(idx)),
                            ),
                          ],
                        ),
                      );
                    }),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _showAddOrganizerReadinessDialog,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Tambah Info Persiapan Penyelenggara', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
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

              // Tombol Navigasi & Ajukan Verifikasi Admin
              _buildFormErrorBanner(),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      onPressed: () => setState(() {
                        _formErrorMessage = null;
                        _wizardStep = 1;
                      }),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.forest,
                        side: const BorderSide(color: AppColors.sageBorder),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('← Kembali', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _submitTrip,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _isSubmitting
                          ? const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Mengajukan...',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                                ),
                              ],
                            )
                          : const Text(
                              'Ajukan Verifikasi Admin',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                            ),
                    ),
                  ),
                ],
              ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _wizardPill(int stepIdx, String label) {
    final isActive = _wizardStep == stepIdx;
    final isDone = _wizardStep > stepIdx;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: isActive
              ? AppColors.forest
              : (isDone ? AppColors.successBg : Colors.transparent),
          borderRadius: BorderRadius.circular(10),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: AppColors.forest.withValues(alpha: 0.22),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          isDone ? '$label ✓' : label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: isActive
                ? AppColors.cream
                : (isDone ? AppColors.success : AppColors.muted),
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: AppColors.forest,
        ),
      ),
    );
  }

  InputDecoration _inputDecoration([String? hint, IconData? prefixIcon]) {
    return InputDecoration(
      hintText: (hint == null || hint.isEmpty) ? null : hint,
      hintStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        color: AppColors.muted.withValues(alpha: 0.8),
      ),
      prefixIcon: prefixIcon != null
          ? Icon(prefixIcon, size: 18, color: AppColors.forest.withValues(alpha: 0.72))
          : null,
      prefixIconConstraints: prefixIcon != null
          ? const BoxConstraints(minWidth: 40, minHeight: 40)
          : null,
      filled: true,
      fillColor: AppColors.creamSubtle,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.warmBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.forest, width: 1.5),
      ),
    );
  }
}

/// Memformat angka nominal tarif peserta dengan pemisah ribuan titik (misal `150.000`).
class _RupiahThousandsInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitsOnly = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digitsOnly.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final normalized = digitsOnly.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final buf = StringBuffer();
    for (int i = 0; i < normalized.length; i++) {
      final posFromEnd = normalized.length - i;
      buf.write(normalized[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buf.write('.');
      }
    }

    final formatted = buf.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

/// Ekstrak pasangan koordinat `(lat, lng)` dari tautan Google Maps atau input koordinat mentah.
({double lat, double lng})? extractMeetingPointCoordinates(String raw) {
  final decoded = Uri.decodeFull(raw.trim());
  if (decoded.isEmpty) return null;

  final patterns = <RegExp>[
    RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)'),
    RegExp(
      r'(?:@|[?&](?:q|query|ll|center)=|geo:)(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)',
    ),
    RegExp(r'(-?\d+\.\d+)\s*[,\s]\s*(-?\d+\.\d+)'),
  ];

  for (final regex in patterns) {
    final match = regex.firstMatch(decoded);
    if (match == null) continue;
    final lat = double.tryParse(match.group(1) ?? '');
    final lng = double.tryParse(match.group(2) ?? '');
    if (lat != null &&
        lng != null &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180 &&
        !(lat == 0 && lng == 0)) {
      return (lat: lat, lng: lng);
    }
  }
  return null;
}

class _GoogleMapsMeetingPointPickerSheet extends StatefulWidget {
  final List<MapEntry<String, Map<String, dynamic>>> presets;
  final String currentMeetingPointName;
  final double fallbackLat;
  final double fallbackLng;
  final Future<void> Function([String? overrideUrl]) onOpenMapsUrl;
  final Future<({double lat, double lng})?> Function()? onFetchDeviceGps;
  final void Function({
    required String name,
    required String address,
    required double lat,
    required double lng,
    String? customMapsQuery,
  }) onSelected;

  const _GoogleMapsMeetingPointPickerSheet({
    required this.presets,
    required this.currentMeetingPointName,
    required this.fallbackLat,
    required this.fallbackLng,
    required this.onOpenMapsUrl,
    this.onFetchDeviceGps,
    required this.onSelected,
  });

  @override
  State<_GoogleMapsMeetingPointPickerSheet> createState() =>
      _GoogleMapsMeetingPointPickerSheetState();
}

class _GoogleMapsMeetingPointPickerSheetState
    extends State<_GoogleMapsMeetingPointPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  bool _isDetectingGps = false;
  String? _gpsError;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _useCurrentGps() async {
    if (_isDetectingGps) return;
    setState(() {
      _isDetectingGps = true;
      _gpsError = null;
    });
    try {
      ({double lat, double lng})? coords;
      if (widget.onFetchDeviceGps != null) {
        coords = await widget.onFetchDeviceGps!();
      } else {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission != LocationPermission.denied &&
            permission != LocationPermission.deniedForever) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 10),
            ),
          );
          coords = (lat: pos.latitude, lng: pos.longitude);
        }
      }
      if (!mounted) return;
      if (coords == null || (coords.lat == 0 && coords.lng == 0)) {
        setState(() {
          _isDetectingGps = false;
          _gpsError = 'Lokasi GPS tidak tersedia. Aktifkan izin lokasi atau tempel link Google Maps.';
        });
        return;
      }
      widget.onSelected(
        name: 'Lokasi GPS Penyelenggara',
        address:
            'Koordinat GPS perangkat (${coords.lat.toStringAsFixed(5)}, ${coords.lng.toStringAsFixed(5)})',
        lat: coords.lat,
        lng: coords.lng,
        customMapsQuery: null,
      );
      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isDetectingGps = false;
        _gpsError = 'Gagal membaca GPS perangkat. Tempel tautan Google Maps sebagai alternatif.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchQuery.trim().toLowerCase();
    final entries = widget.presets.where((entry) {
      if (q.isEmpty) return true;
      final destName = entry.key.toLowerCase();
      final name = (entry.value['name'] as String).toLowerCase();
      final address = (entry.value['address'] as String).toLowerCase();
      return destName.contains(q) || name.contains(q) || address.contains(q);
    }).toList();

    final rawQuery = _searchQuery.trim();
    final extractedCoords = extractMeetingPointCoordinates(rawQuery);
    final hasExactPresetMatch = entries.any(
      (e) => (e.value['name'] as String).toLowerCase() == rawQuery.toLowerCase(),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Material(
        color: AppColors.cream,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.78,
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AppColors.warmBorder,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const Text(
                    'Pilih Titik Kumpul Google Maps',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: TextField(
                      key: const Key('meeting_point_search_field'),
                      controller: _searchCtrl,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Cari titik kumpul atau tempel link/koordinat Maps...',
                        hintStyle: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          size: 19,
                          color: AppColors.forest,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: AppColors.muted,
                                ),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                      onChanged: (val) => setState(() => _searchQuery = val),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('btn_meeting_point_use_gps'),
                      onPressed: _isDetectingGps ? null : _useCurrentGps,
                      icon: _isDetectingGps
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.forest,
                              ),
                            )
                          : const Icon(Icons.my_location_rounded, size: 16),
                      label: Text(
                        _isDetectingGps
                            ? 'Mendeteksi Lokasi GPS...'
                            : 'Gunakan Lokasi GPS Saya',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.forest,
                        side: const BorderSide(color: AppColors.sageBorder),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                    ),
                  ),
                  if (_gpsError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _gpsError!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.terracotta,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        if (extractedCoords != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: AppColors.successBg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(
                                  color: AppColors.successBorder,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                key: const Key('tile_meeting_point_extracted_coords'),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 2,
                                ),
                                leading: const Icon(
                                  Icons.pin_drop_rounded,
                                  color: AppColors.success,
                                ),
                                title: Text(
                                  'Gunakan Koordinat Maps (${extractedCoords.lat.toStringAsFixed(5)}, ${extractedCoords.lng.toStringAsFixed(5)})',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.forest,
                                  ),
                                ),
                                subtitle: const Text(
                                  'Koordinat akurat terdeteksi dari tautan/input Google Maps',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                                onTap: () {
                                  widget.onSelected(
                                    name:
                                        'Pin Google Maps (${extractedCoords.lat.toStringAsFixed(4)}, ${extractedCoords.lng.toStringAsFixed(4)})',
                                    address: 'Koordinat dari tautan Google Maps',
                                    lat: extractedCoords.lat,
                                    lng: extractedCoords.lng,
                                    customMapsQuery: null,
                                  );
                                  Navigator.pop(context);
                                },
                              ),
                            ),
                          ),
                        if (rawQuery.isNotEmpty &&
                            extractedCoords == null &&
                            !hasExactPresetMatch)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: AppColors.sage.withValues(alpha: 0.65),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(
                                  color: AppColors.sageBorder,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 2,
                                ),
                                leading: const Icon(
                                  Icons.add_location_alt_rounded,
                                  color: AppColors.forest,
                                ),
                                title: Text(
                                  'Gunakan "$rawQuery"',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.forest,
                                  ),
                                ),
                                subtitle: const Text(
                                  'Titik kumpul kustom • otomatis diarahkan via Google Maps',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                                trailing: IconButton(
                                  tooltip: 'Cari di Google Maps',
                                  icon: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 18,
                                    color: AppColors.forest,
                                  ),
                                  onPressed: () => widget.onOpenMapsUrl(
                                    'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('$rawQuery Sumatera Barat')}',
                                  ),
                                ),
                                onTap: () {
                                  widget.onSelected(
                                    name: rawQuery,
                                    address:
                                        'Titik kumpul pilihan penyelenggara • Sumatera Barat',
                                    lat: 0.0,
                                    lng: 0.0,
                                    customMapsQuery: '$rawQuery Sumatera Barat',
                                  );
                                  Navigator.pop(context);
                                },
                              ),
                            ),
                          ),
                        if (entries.isEmpty && rawQuery.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text(
                              'Belum ada titik kumpul tersedia.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          )
                        else
                          ...entries.map((entry) {
                            final preset = entry.value;
                            final name = preset['name'] as String;
                            final address = preset['address'] as String;
                            final lat = preset['lat'] as double;
                            final lng = preset['lng'] as double;
                            final isCurrent =
                                name == widget.currentMeetingPointName;
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              leading: Icon(
                                Icons.location_on_rounded,
                                color: isCurrent
                                    ? AppColors.forest
                                    : AppColors.danger,
                              ),
                              title: Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              subtitle: Text(
                                address,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.muted,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Lihat di Google Maps',
                                    icon: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 17,
                                      color: AppColors.forest,
                                    ),
                                    onPressed: () => widget.onOpenMapsUrl(
                                      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
                                    ),
                                  ),
                                  if (isCurrent)
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: AppColors.forest,
                                    ),
                                ],
                              ),
                              onTap: () {
                                widget.onSelected(
                                  name: name,
                                  address: address,
                                  lat: lat,
                                  lng: lng,
                                );
                                Navigator.pop(context);
                              },
                            );
                          }),
                      ],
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
}
