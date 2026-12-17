import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:panorama_viewer/panorama_viewer.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/network_gps_monitor_service.dart';
import '../../../../core/services/new_destination_alert_service.dart';
import '../../../../core/models/user_profile.dart';
import '../../../../core/localization/app_locale.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/push_notification_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../gamification/models/gamification_model.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../../core/widgets/wisgo_destination_image.dart';
import '../../../../core/widgets/wisgo_status_notice.dart';
import '../../../auth/presentation/screens/complete_profile_screen.dart';
import '../../../auth/presentation/screens/edit_profile_screen.dart';
import '../../../auth/presentation/screens/login_screen.dart';
import '../../../auth/presentation/widgets/account_action_section.dart';
import '../../../auth/services/auth_session.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';
import '../../../proposal/presentation/widgets/usul_destinasi_sheet.dart';
import '../../../qr_scanner/presentation/widgets/qr_scanner_sheet.dart';
import '../../../trip_planner/models/open_trip_model.dart';
import '../../../trip_planner/presentation/widgets/open_trip_card.dart';
import '../../../trip_planner/presentation/widgets/open_trip_organizer_hub_sheet.dart';
import '../../../trip_planner/presentation/widgets/trip_go_agreement_dialog.dart';
import '../../../trip_planner/presentation/widgets/trip_eticket_sheet.dart';
import '../../../trip_planner/presentation/widgets/trip_planner_detail_sheet.dart';
import '../../../trip_planner/services/trip_eticket_store.dart';
import '../../../reports/services/destination_closure_report_service.dart';
import '../../../fe1_visual_map/audio_guide_culture/audio_culture_screen.dart';
import '../../../fe1_visual_map/audio_guide_culture/modals/cultural_calendar_sheet.dart';
import '../../../fe1_visual_map/destination_detail/destination_detail_screen.dart';
import '../../../fe1_visual_map/destination_detail/widgets/destination_share_poster_sheet.dart';
import '../../../fe1_visual_map/destination_detail/widgets/jejak_petualang_map_view.dart';
import '../../../fe1_visual_map/destination_detail/widgets/new_destination_popup_dialog.dart';
import '../../../fe1_visual_map/hazard_alert_sos/hazard_sos_screen.dart';
import '../../../fe1_visual_map/hazard_alert_sos/widgets/sumbar_news_section.dart';
import 'all_destinations_screen.dart';
import '../../../fe1_visual_map/map_explore_shunlu/map_explore_screen.dart';
import '../../../fe1_visual_map/map_explore_shunlu/widgets/sumbar_real_map_widget.dart';
import '../../../fe1_visual_map/models/destination_model.dart';
import '../../../fe1_visual_map/offline_pocket/offline_pocket_screen.dart';
import '../../../fe1_visual_map/offline_pocket/services/offline_map_tile_service.dart';
import '../../../fe1_visual_map/offline_pocket/widgets/downloaded_offline_maps_section.dart';
import '../../../fe1_visual_map/offline_pocket/widgets/offline_area_map_viewer_screen.dart';
import '../../../fe1_visual_map/virtual_tour_360/virtual_tour_360_gallery_screen.dart';
import '../../../fe1_visual_map/virtual_tour_360/virtual_tour_360_screen.dart';
import '../../../booking/presentation/widgets/quick_booking_panel.dart';
import '../../../passport/presentation/widgets/digital_passport_sheet.dart';
import '../../../gamification/presentation/screens/activity_history_screen.dart';
import '../../../gamification/services/gamification_service.dart';
import '../../../gamification/widgets/challenges_list_sheet.dart';
import '../../../trip_planner/models/travel_experience_model.dart';
import '../../../trip_planner/presentation/widgets/travel_experience_sheet.dart';
import '../../../trip_planner/presentation/widgets/travel_share_card_sheet.dart';
import '../widgets/beranda_weather_bmkg_section.dart';
import '../widgets/destination_filter_sort_sheets.dart';
import '../widgets/newly_added_destinations_section.dart';
import '../widgets/profile_achievement_share_sheet.dart';
import '../widgets/offline_banner.dart';
import '../widgets/review_photo_helper.dart';
import '../widgets/wisgo_hero_slider.dart';

/// Extension untuk menjembatani model FE-2 dengan layar detail FE-1
extension SavedDestinationModelFe1Bridge on SavedDestinationModel {
  DestinationModel toFe1Destination() {
    final hasCoords = latitude != null &&
        longitude != null &&
        latitude!.isFinite &&
        longitude!.isFinite &&
        !(latitude == 0 && longitude == 0);
    final resolvedDescription = description.trim().isNotEmpty
        ? description.trim()
        : '';
    final resolvedFacilitiesSummary = facilities.length > 2
        ? '${facilities.take(2).join(', ')}, +${facilities.length - 2} lainnya'
        : (facilities.isNotEmpty ? facilities.join(', ') : '-');
    return DestinationModel(
      id: (backendId != null && backendId!.trim().isNotEmpty)
          ? backendId!.trim()
          : id,
      name: title,
      category: natureType == 'ALL' ? 'Alam' : natureType,
      cityRegency: subRegion,
      description: resolvedDescription,
      latitude: hasCoords ? latitude! : -0.95,
      longitude: hasCoords ? longitude! : 100.35,
      coverImage: imageUrl,
      crowdLevel: 'Sedang',
      distanceKm:
          '${distanceKm.toStringAsFixed(distanceKm.truncateToDouble() == distanceKm ? 0 : 1)} km',
      travelTime: duration,
      entryFee: 'Rp ${calcRates.tiket}',
      medanIndicator: MedanIndicatorModel(
        id: 'medan-$id',
        destinationId: id,
        vehicleAccess: vehicleAccess.trim().isNotEmpty ? vehicleAccess.trim() : '-',
        trekkingLevel: trekkingLevel.trim().isNotEmpty ? trekkingLevel.trim() : '-',
        cellularSignal:
            cellularSignal.trim().isNotEmpty ? cellularSignal.trim() : '-',
        facilities: resolvedFacilitiesSummary,
        guideNeed: guideNeed.trim().isNotEmpty ? guideNeed.trim() : '-',
      ),
      tips: tips
          .asMap()
          .entries
          .map(
            (entry) => LocalTipModel(
              id: 'tip-$id-${entry.key + 1}',
              destinationId: id,
              content: entry.value,
              isImportant: entry.key == 0,
            ),
          )
          .toList(),
      tariffs: tariffs
          .map((t) => OfficialTariffModel(
                id: '$id-${t.name}',
                destinationId: id,
                itemName: t.name,
                price: (int.tryParse(t.official.replaceAll(RegExp(r'\D'), '')) ??
                        10000)
                    .toDouble(),
                unit: t.note.isNotEmpty ? t.note : 'per orang/kendaraan',
                regulationRef: perdaRef,
              ))
          .toList(),
    );
  }
}

/// Layar Utama WISGO (1:1 dari `wisgo_interactive_3d_prototype (1).html`):
/// - Minimal Editorial Status Bar (`09:41 | WISGO SUMBAR | Daring / Tanpa Sinyal`)
/// - Global Static Offline Notification Banner (`Mode Tanpa Koneksi Internet`)
/// - View 0: Jelajah Daerah Sumbar (`Semua Daerah`, `Padang`, `Payakumbuh & 50 Kota`, `Bukittinggi & Agam`, `Daerah Terpencil` + Sub-kategori Alam)
/// - View 1: Layar 04 Destinasi Tersimpan (`Daftar`, `Efek Memuat`, `Kosong`, `Luring` + Filter Wilayah + Kartu Bergambar & Biaya Vertikal)
/// - View 2: Pilar 3 Rincian Biaya Resmi & Kalkulator Simulasi Vertikal
/// - Clean 4-Button Bottom Navigation Bar (`Daerah`, `Tersimpan`, `Tarif Resmi`, `Alur Awal`)
class SavedPlacesScreen extends StatefulWidget {
  final bool initialOfflineMode;
  final bool initialLoading;
  final int initialTabIndex;
  final bool isGuest;
  final Future<List<String>> Function()? onLoadOpenTripCategories;
  @visibleForTesting
  final Future<({double lat, double lng})?> Function()? onFetchDeviceGps;
  @visibleForTesting
  final DateTime Function()? berandaRefreshClock;

  const SavedPlacesScreen({
    super.key,
    this.initialOfflineMode = false,
    this.initialLoading = false,
    this.initialTabIndex = 0,
    this.isGuest = false,
    this.onLoadOpenTripCategories,
    this.onFetchDeviceGps,
    this.berandaRefreshClock,
  });

  @override
  State<SavedPlacesScreen> createState() => _SavedPlacesScreenState();
}

class _SavedPlacesScreenState extends State<SavedPlacesScreen>
    with WidgetsBindingObserver {
  // 0 = Daerah (Explore), 1 = Tersimpan (Saved), 2 = Tarif Resmi (Barometer)
  late int _activeTabIndex;
  int _profileSubTabIndex = 0;
  final Set<int> _mountedTabs = <int>{};
  late bool _isOfflineMode;

  // View 0: Explore Region, Nature Type, Search & Sort
  List<SavedDestinationModel> _destinations =
      List<SavedDestinationModel>.from(kAllSumbarDestinations);
  List<SavedDestinationModel> _newDestinations = <SavedDestinationModel>[];
  bool _hasSyncedNewDestinationsFromBackend = false;
  bool _isDiscoveryPopupVisible = false;
  DateTime? _lastBerandaRefreshAt;
  double? _userLat;
  double? _userLng;
  double _activeDiscoveryRadiusKm = 100.0;
  String _currentExploreRegion = 'ALL';
  String _currentExploreType = 'ALL';
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _sortMode = 'default'; // 'default' | 'distance' | 'rating'

  // View 1: Saved Places State
  late List<String> _savedIds;
  String _savedViewState = 'loaded'; // 'loaded' | 'shimmer' | 'empty'

  // View 2: Real Interactive Sumbar Map State & Google Maps Hub
  String? _selectedPetaDestinationId;
  SumbarMapCategory _selectedPetaCategory = SumbarMapCategory.semua;
  final ScrollController _petaScrollController = ScrollController();
  bool _petaMapInteracting = false;

  // Navigation Items (5 Tabs: Beranda, Trip Go, Check-In, Peta, Profil)
  static const List<Map<String, dynamic>> _navItems = [
    {
      'label': 'Beranda',
      'labelEn': 'Home',
      'icon': Icons.home_outlined,
      'activeIcon': Icons.home_rounded,
    },
    {
      'label': 'Trip Go',
      'labelEn': 'Trip Go',
      'icon': Icons.groups_outlined,
      'activeIcon': Icons.groups_rounded,
    },
    {
      'label': 'Check-In',
      'labelEn': 'Check-In',
      'icon': Icons.where_to_vote_outlined,
      'activeIcon': Icons.where_to_vote_rounded,
    },
    {
      'label': 'Peta',
      'labelEn': 'Map',
      'icon': Icons.map_outlined,
      'activeIcon': Icons.map_rounded,
    },
    {
      'label': 'Profil',
      'labelEn': 'Profile',
      'icon': Icons.account_circle_outlined,
      'activeIcon': Icons.account_circle_rounded,
    },
  ];

  // Wilayah & kategori terpadu dikelola di destination_filter_sort_sheets.dart

  // Notifikasi & Pengingat Festival Budaya
  static const Set<String> _staticPlaceholderNotifIds = {
    'notif_1',
    'notif_2',
    'notif_3',
    'notif_4',
  };
  final Set<String> _readNotificationIds = <String>{};
  final Set<String> _remindedFestivalIds = {'ev_harau'};
  final List<Map<String, dynamic>> _appNotifications = [
    {
      'id': 'notif_1',
      'title': 'Pengingat Festival: Festival Pasa Harau 2026',
      'message': 'Acara kebudayaan akbar di Lembah Harau segera berlangsung pada 18 – 20 Desember 2026. Ketuk untuk panduan rute GPS.',
      'time': 'Hari ini, 08:00 WIB',
      'isRead': false,
      'type': 'festival',
      'eventId': 'ev_harau',
    },
    {
      'id': 'notif_3',
      'title': 'Lencana Paspor Digital Terbuka',
      'message': 'Selamat! Anda telah melakukan check-in GPS di Nagari Pariangan dan mendapatkan Lencana Resmi.',
      'time': 'Kemarin',
      'isRead': true,
      'type': 'passport',
    },
    {
      'id': 'notif_4',
      'title': 'Peringatan Jalur & Cuaca Nagari',
      'message': 'Kondisi jalur Lembah Anai terpantau cerah berawan dan lancar untuk dilalui rombongan wisata.',
      'time': '2 hari lalu',
      'isRead': true,
      'type': 'weather',
    },
  ];

  int get _unreadNotificationCount => _appNotifications.where((n) => n['isRead'] == false).length;

  // Open Trip & Trip Planner State
  String _openTripFilterCategory = 'Semua';
  List<String> _openTripCategories =
      kStandardTravelCategories.map((c) => c.name).toList();
  List<OpenTripItem> _activeOpenTrips = <OpenTripItem>[];
  final Set<String> _joinedOpenTripIds = <String>{};
  final Map<String, OpenTripPaymentItem> _userOpenTripPayments =
      <String, OpenTripPaymentItem>{};
  String _tripGoSearchQuery = '';
  String? _openTripServiceError;
  bool _isOpenTripMaintenance = false;
  bool _hasFetchedOpenTripsOnce = false;
  bool _hasShownTripGoEmptyPopup = false;
  bool _hasShownTripGoServicePopup = false;

  // Profile Editable State (nullable agar aman saat Hot Reload)
  bool _isGuestMode = false;
  String? _profileName = 'Ahmad Fauzi';
  String? _profilePhone = '+62 812-7578-953';
  String? _profileRole = 'Wisatawan Nusantara';
  String? _profileOrigin = 'Padang, Sumatera Barat';

  bool get _isCurrentGuest => !ApiConfig.isAuthenticated || _isGuestMode;

  String get _safeProfileName =>
      _isCurrentGuest
          ? 'Tamu (Guest)'
          : ((_profileName?.trim().isNotEmpty ?? false) ? _profileName!.trim() : 'Ahmad Fauzi');
  String get _safeProfilePhone =>
      _isCurrentGuest
          ? ''
          : ((_profilePhone?.trim().isNotEmpty ?? false) ? _profilePhone!.trim() : '+62 812-7578-953');
  String get _safeProfileRole =>
      _isCurrentGuest
          ? 'Mode Tamu'
          : ((_profileRole?.trim().isNotEmpty ?? false) ? _profileRole!.trim() : 'Wisatawan Nusantara');
  String get _safeProfileOrigin =>
      _isCurrentGuest
          ? 'Sumatera Barat'
          : ((_profileOrigin?.trim().isNotEmpty ?? false) ? _profileOrigin!.trim() : 'Padang, Sumatera Barat');

  String get _safeProfileInitials {
    if (_isCurrentGuest) return 'TG';
    final parts = _safeProfileName.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'AF';
    if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  // Explore Scroll State (nullable & lazy-init agar aman saat Hot Reload)
  ScrollController? _exploreScrollController;
  GlobalKey? _wisataSectionKey;
  List<SavedDestinationModel>? _cachedHeroLandmarks;
  void _openAllDestinationsScreen({
    String? initialRegion,
    String? initialType,
    String? initialQuery,
    String? initialSortMode,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AllDestinationsScreen(
          destinations: kAllSumbarDestinations,
          isBookmarkedResolver: (id) => _savedIds.contains(id),
          onToggleBookmark: (id) {
            _toggleBookmark(id);
          },
          onOpenDestination: (place) {
            _openDestinationDetailModal(place);
          },
          initialRegion: initialRegion ?? _currentExploreRegion,
          initialType: initialType ?? _currentExploreType,
          initialSearchQuery: initialQuery ?? _searchQuery,
          initialSortMode: initialSortMode ?? _sortMode,
        ),
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  ScrollController get _safeExploreScrollController =>
      _exploreScrollController ??= ScrollController();

  GlobalKey get _safeWisataSectionKey => _wisataSectionKey ??= GlobalKey();

  void _scrollToWisataSection() {
    setState(() {
      _activeTabIndex = 0;
      _currentExploreRegion = 'ALL';
      _currentExploreType = 'ALL';
      _searchQuery = '';
      _searchController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final targetCtx = _safeWisataSectionKey.currentContext;
      if (targetCtx != null) {
        Scrollable.ensureVisible(
          targetCtx,
          duration: const Duration(milliseconds: 480),
          curve: Curves.easeOutCubic,
          alignment: 0.02,
        );
      } else if (_safeExploreScrollController.hasClients) {
        _safeExploreScrollController.animateTo(
          520,
          duration: const Duration(milliseconds: 480),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  List<SavedDestinationModel> get _heroLandmarks {
    if (_cachedHeroLandmarks != null) return _cachedHeroLandmarks!;
    const heroIds = [
      'gunung-padang',
      'lembah-harau',
      'jam-gadang-ngarai',
      'kawasan-mandeh',
      'istano-basa-pagaruyung',
    ];
    final picked = <SavedDestinationModel>[];
    for (final id in heroIds) {
      for (final item in _destinations) {
        if (item.id == id) {
          picked.add(item);
          break;
        }
      }
    }
    _cachedHeroLandmarks =
        picked.isNotEmpty ? picked : _destinations.take(5).toList();
    return _cachedHeroLandmarks!;
  }

  DateTime _now() => (widget.berandaRefreshClock ?? DateTime.now)();

  int _lastHandledOfflineTick = 0;
  bool _isApprovedDestinationPopupOpen = false;

  bool get _isAutomatedWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  void _handleNewDestinationAlertChanged() {
    if (!mounted) return;
    setState(() {});
  }

  SavedDestinationModel? _findSavedForAnnouncement(
    ApprovedDestinationAnnouncement ann,
  ) {
    final lowerName = ann.name.toLowerCase();
    for (final item in _destinations) {
      if (item.id == ann.destinationId ||
          item.title.toLowerCase() == lowerName ||
          lowerName.contains(item.title.toLowerCase().split(' ').first)) {
        return item;
      }
    }
    return null;
  }

  DestinationModel _destinationModelForAnnouncement(
    ApprovedDestinationAnnouncement ann,
  ) {
    final matched = _findSavedForAnnouncement(ann);
    if (matched != null) return matched.toFe1Destination();
    final dist = NewDestinationAlertService.instance
            .distanceFromCurrentUserKm(ann) ??
        28.0;
    return DestinationModel(
      id: ann.destinationId,
      name: ann.name,
      category: ann.category,
      cityRegency: ann.regency,
      description: ann.highlightNote,
      latitude: ann.latitude,
      longitude: ann.longitude,
      coverImage: ann.imageUrl,
      crowdLevel: 'Sepi',
      distanceKm: '${dist.toStringAsFixed(0)} km',
      travelTime: '45 mnt',
      entryFee: ann.ticketLabel,
    );
  }

  void _openApprovedDestinationPopup(ApprovedDestinationAnnouncement ann) {
    if (!mounted || _isApprovedDestinationPopupOpen) return;
    _isApprovedDestinationPopupOpen = true;
    NewDestinationAlertService.instance.markAsSeen(ann.id);

    // Masukkan juga ke pusat notifikasi agar tersimpan di riwayat
    final notifId = 'approved_${ann.id}';
    if (!_appNotifications.any((n) => n['id'] == notifId)) {
      setState(() {
        _appNotifications.insert(0, {
          'id': notifId,
          'title': 'Lokasi Baru Disetujui: ${ann.name}',
          'message':
              '${ann.regency}, ${ann.provinceName} — ${ann.highlightNote}',
          'time': 'Baru saja',
          'isRead': false,
          'type': 'festival',
        });
      });
    }

    final matchedForBookmark = _findSavedForAnnouncement(ann);
    final bookmarkKey = matchedForBookmark?.id ?? ann.destinationId;

    showNewDestinationPopupDialog(
      context,
      announcement: ann,
      initialIsSaved: _savedIds.contains(bookmarkKey),
      onToggleBookmark: () async {
        _toggleBookmark(bookmarkKey);
        return _savedIds.contains(bookmarkKey);
      },
      onExplorePressed: () {
        final matched = _findSavedForAnnouncement(ann);
        if (matched != null) {
          _openDestinationDetailModal(matched);
        } else {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => DestinationDetailScreen(
                destination: _destinationModelForAnnouncement(ann),
              ),
            ),
          );
        }
      },
      onSharePosterPressed: () {
        final matched = _findSavedForAnnouncement(ann);
        showDestinationSharePosterSheet(
          context,
          destination: _destinationModelForAnnouncement(ann),
          provinceName: ann.provinceName,
          rating: matched?.rating ?? ann.rating,
          facilities: matched?.facilities ??
              const ['Area Parkir', 'Spot Foto', 'Pemandu Lokal'],
        );
      },
    ).whenComplete(() {
      _isApprovedDestinationPopupOpen = false;
    });
  }

  final Set<String> _dismissedBlankSpotPromptIds = <String>{};
  bool _isBlankSpotPromptOpen = false;

  void _maybeShowNearbyBlankSpotPrompt() {
    if (!mounted || _isAutomatedWidgetTest || _isBlankSpotPromptOpen) return;
    final monitor = NetworkGpsMonitorService.instance;
    if (monitor.isOffline || !monitor.hasRealOrCachedFix) return;

    final tileService = OfflineMapTileService.instance;
    if (!tileService.blankSpotPrefetchEnabled || tileService.isDownloading) {
      return;
    }

    final triggerKm = tileService.blankSpotTriggerRadiusKm;
    final match = tileService.findNearbyUndownloadedBlankSpot(
      monitor.currentPosition,
      triggerRadiusKm: triggerKm,
      dismissedAreaIds: _dismissedBlankSpotPromptIds,
    );
    if (match == null) return;

    final preset = match.preset;
    final distKm = match.distanceKm;
    final preferredDownloadKm = tileService.blankSpotDefaultDownloadRadiusKm;

    // Jika user mengaktifkan "Unduh Otomatis Langsung", unduh otomatis sesuai radius pilihannya!
    if (tileService.blankSpotAutoDownloadSilent) {
      _dismissedBlankSpotPromptIds.add(preset.id);
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.forest,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          content: Text(
            '${distKm.toStringAsFixed(1)} km lagi menuju ${preset.name} (${preset.signalStatus}) — Mengunduh peta offline otomatis (${preferredDownloadKm.toStringAsFixed(0)} km)…',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      );
      unawaited(
        tileService
            .downloadRegionTiles(
          areaId: preset.id,
          areaName: preset.name,
          regency: preset.regency,
          category: preset.category,
          description: preset.description,
          imageUrl: preset.imageUrl,
          entryFee: preset.entryFee,
          center: preset.center,
          radiusKm: preferredDownloadKm,
        )
            .then((savedTiles) {
          if (!mounted || savedTiles <= 0) return;
          final savedArea =
              tileService.findArea(preset.id, areaName: preset.name);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppColors.forest,
              behavior: SnackBarBehavior.floating,
              content: Text(
                'Peta offline "${preset.name}" (${preferredDownloadKm.toStringAsFixed(0)} km) siap dipakai tanpa sinyal!',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              action: savedArea == null
                  ? null
                  : SnackBarAction(
                      label: 'Buka Peta',
                      textColor: AppColors.cream,
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                OfflineAreaMapViewerScreen(area: savedArea),
                          ),
                        );
                      },
                    ),
            ),
          );
        }),
      );
      return;
    }

    final hasTrail = OfflineMapTileService.fallbackCuratedTrail(
          preset.id,
          preset.name,
        ) !=
        null;
    double selectedRadiusKm = OfflineMapTileService.supportedRadiusOptionsKm
            .contains(preferredDownloadKm)
        ? preferredDownloadKm
        : 15.0;

    _dismissedBlankSpotPromptIds.add(preset.id);
    _isBlankSpotPromptOpen = true;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (stateCtx, setSheetState) {
            return ListenableBuilder(
              listenable: tileService,
              builder: (sheetCtx, _) {
                final isDownloading = tileService.isDownloading;
                final alreadyReady = tileService.isAreaDownloaded(
                  preset.id,
                  areaName: preset.name,
                );
                final savedArea = tileService.findArea(
                  preset.id,
                  areaName: preset.name,
                );
                final estimate = tileService.estimateDownload(
                  center: preset.center,
                  radiusKm: selectedRadiusKm,
                );

                return Container(
                  decoration: const BoxDecoration(
                    color: AppColors.cream,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(26)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: AppColors.warmBorder,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.signal_cellular_nodata_rounded,
                                      size: 13,
                                      color: Color(0xFFB45309),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${distKm.toStringAsFixed(1)} km lagi • ${preset.signalStatus}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFFB45309),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                onPressed: () => Navigator.pop(ctx),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: AppColors.muted,
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                                padding: EdgeInsets.zero,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Unduh Peta Offline ${preset.name}?',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            hasTrail
                                ? 'Sinyal seluler biasanya mulai hilang di sekitar area ini. Pilih radius cakupan peta offline (sudah termasuk Rute ke Posko + Jalur Trekking Jalan Kaki):'
                                : 'Sinyal seluler di sekitar area ini sering lemah/hilang. Pilih radius cakupan peta offline yang ingin diunduh mumpung masih ada sinyal:',
                            style: const TextStyle(
                              fontSize: 12.2,
                              color: AppColors.muted,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 7,
                            runSpacing: 7,
                            children: OfflineMapTileService
                                .supportedRadiusOptionsKm
                                .map((km) {
                              final active = selectedRadiusKm == km;
                              return InkWell(
                                onTap: isDownloading
                                    ? null
                                    : () => setSheetState(
                                          () => selectedRadiusKm = km,
                                        ),
                                borderRadius: BorderRadius.circular(10),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? AppColors.forest
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: active
                                          ? AppColors.forest
                                          : AppColors.warmBorder,
                                    ),
                                  ),
                                  child: Text(
                                    '${km.toStringAsFixed(0)} km',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color:
                                          active ? Colors.white : AppColors.ink,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${OfflineMapTileService.radiusScopeLabel(selectedRadiusKm)} • ±${estimate.tileCount} tile • Estimasi ${estimate.estimatedMb.toStringAsFixed(1)} MB',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                          if (isDownloading) ...[
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value:
                                    tileService.downloadProgress.clamp(0.0, 1.0),
                                minHeight: 8,
                                backgroundColor: AppColors.sage,
                                color: AppColors.forest,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Mengunduh ${(tileService.downloadProgress * 100).round()}% (${tileService.downloadedInSession}/${tileService.totalInSession} ubin)…',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.forest,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 44,
                                  child: OutlinedButton(
                                    onPressed: () {
                                      if (isDownloading) {
                                        tileService.cancelActiveDownload();
                                      }
                                      Navigator.pop(ctx);
                                    },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.muted,
                                      side: const BorderSide(
                                        color: AppColors.warmBorder,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    child: Text(
                                      isDownloading ? 'Batalkan' : 'Nanti',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: SizedBox(
                                  height: 44,
                                  child: ElevatedButton.icon(
                                    onPressed: isDownloading
                                        ? null
                                        : () async {
                                            if (alreadyReady &&
                                                savedArea != null) {
                                              Navigator.pop(ctx);
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      OfflineAreaMapViewerScreen(
                                                    area: savedArea,
                                                  ),
                                                ),
                                              );
                                              return;
                                            }
                                            await tileService
                                                .downloadRegionTiles(
                                              areaId: preset.id,
                                              areaName: preset.name,
                                              regency: preset.regency,
                                              category: preset.category,
                                              description: preset.description,
                                              imageUrl: preset.imageUrl,
                                              entryFee: preset.entryFee,
                                              center: preset.center,
                                              radiusKm: selectedRadiusKm,
                                            );
                                          },
                                    icon: Icon(
                                      alreadyReady
                                          ? Icons.map_rounded
                                          : Icons.download_rounded,
                                      size: 17,
                                    ),
                                    label: Text(
                                      alreadyReady
                                          ? 'Buka Peta Offline'
                                          : 'Unduh (${selectedRadiusKm.toStringAsFixed(0)} km)',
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
                                        borderRadius: BorderRadius.circular(12),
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
                  ),
                );
              },
            );
          },
        );
      },
    ).whenComplete(() {
      _isBlankSpotPromptOpen = false;
    });
  }

  void _handleNetworkGpsChanged() {
    if (!mounted) return;
    final monitor = NetworkGpsMonitorService.instance;
    final shouldAutoRedirect =
        monitor.isOffline && monitor.wentOfflineTick != _lastHandledOfflineTick;

    setState(() {
      _isOfflineMode = widget.initialOfflineMode || monitor.isOffline;
      if (shouldAutoRedirect) {
        _lastHandledOfflineTick = monitor.wentOfflineTick;
        // Auto-redirect ke Tab Peta (index 3) agar Peta Offline + GPS Satelit langsung tampil
        _activeTabIndex = 3;
      }
    });

    if (shouldAutoRedirect) {
      final nearestArea = OfflineMapTileService.instance.findNearestReadyArea(
        monitor.currentPosition,
      );

      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.terracotta,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: Text(
            nearestArea != null
                ? AppLocale.tr(
                    'Sinyal terputus — Membuka Peta Offline terdekat: ${nearestArea.name} (GPS Satelit aktif).',
                    'Signal lost — Opening nearest Offline Map: ${nearestArea.name} (Satellite GPS active).',
                  )
                : AppLocale.tr(
                    'Sinyal terputus — Beralih ke Tab Peta (GPS Satelit aktif).',
                    'Signal lost — Switched to Map Tab (Satellite GPS active).',
                  ),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          action: SnackBarAction(
            label: AppLocale.tr('Kantong Offline', 'Offline'),
            textColor: AppColors.cream,
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const OfflinePocketScreen(),
                ),
              );
            },
          ),
        ),
      );

      // Smart Auto-Direct: langsung buka Peta Offline area terdekat jika sudah terunduh di HP
      if (nearestArea != null && !_isAutomatedWidgetTest) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => OfflineAreaMapViewerScreen(area: nearestArea),
            ),
          );
        });
      }
      return;
    }

    // Saat online + GPS aktif: cek geofence ≤25 km sebelum masuk area blank spot
    _maybeShowNearbyBlankSpotPrompt();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ApiConfig.authNotifier.removeListener(_handleAuthSessionChanged);
    AuthSession.instance.removeListener(_handleAuthSessionChanged);
    NetworkGpsMonitorService.instance.removeListener(_handleNetworkGpsChanged);
    NewDestinationAlertService.instance
        .removeListener(_handleNewDestinationAlertChanged);
    TripETicketStore.instance.removeListener(_handleNewETicket);
    OrganizerNotificationBridge.latestNotif
        .removeListener(_handleAdminVerificationNotif);
    DestinationClosureReportService.instance.reports
        .removeListener(_handleClosureUpdates);
    DestinationClosureReportService.instance.closedDestinations
        .removeListener(_handleClosureUpdates);
    _exploreScrollController?.dispose();
    _petaScrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleNewETicket() {
    final ticket = TripETicketStore.instance.lastIssuedTicket;
    if (ticket == null || !mounted) return;
    final notifId = 'notif_eticket_${ticket.bookingCode}';
    final exists = _appNotifications.any((n) => n['id'] == notifId);
    if (exists) return;
    setState(() {
      _appNotifications.insert(0, {
        'id': notifId,
        'title': 'e-Tiket Trip Go Terbit: ${ticket.bookingCode}',
        'message':
            '${ticket.tripTitle} (${ticket.departureDate} • ${ticket.departureTime}) — Ketuk untuk melihat & unduh PDF.',
        'time': 'Baru saja',
        'isRead': false,
        'type': 'eticket',
        'ticketCode': ticket.bookingCode,
      });

      final reminderId = 'notif_readiness_${ticket.tripId}';
      final hasReminder = _appNotifications.any((n) => n['id'] == reminderId);
      if (!hasReminder) {
        _appNotifications.insert(0, {
          'id': reminderId,
          'title': 'Pengingat Wajib: Validasi Rencana & Persiapan',
          'message':
              'Jadwal ${ticket.tripTitle} (${ticket.departureDate} • ${ticket.departureTime}) sudah dekat, namun Rencana & Persiapan belum difinalisasi. Ketuk untuk melengkapi!',
          'time': 'Pengingat Jadwal',
          'isRead': false,
          'type': 'readiness_reminder',
          'tripId': ticket.tripId,
        });
      }
    });
  }

  void _syncReadinessReminderNotifications() {
    if (!mounted) return;
    final activeReminders = MeetingReminderStore.instance.activeTripIds;
    setState(() {
      // 1. Sinkronkan pengingat kesiapan perjalanan peserta
      for (final trip in _activeOpenTrips) {
        if (trip.isCurrentUserJoined && trip.isReadinessFinalized) {
          final reminderId = 'notif_readiness_${trip.id}';
          for (final n in _appNotifications) {
            if (n['id'] == reminderId) {
              n['isRead'] = true;
              n['title'] = 'Validasi Rencana & Persiapan Selesai ✓';
              n['message'] =
                  '${trip.title} sudah terfinalisasi (Jadwal, Persiapan & Barang Bawaan siap).';
            }
          }
        }
      }

      // 2. Sinkronkan pengingat titik kumpul persisten ke Pusat Notifikasi
      _appNotifications.removeWhere((n) {
        if (n['type'] != 'meeting_reminder') return false;
        final tid = (n['tripId'] ?? '').toString().trim();
        return tid.isEmpty || !activeReminders.contains(tid);
      });
      for (final trip in _activeOpenTrips) {
        if (!activeReminders.contains(trip.id)) continue;
        final meetingNotifId = 'notif_meeting_${trip.id}';
        final exists = _appNotifications.any((n) => n['id'] == meetingNotifId);
        if (!exists) {
          _appNotifications.insert(0, {
            'id': meetingNotifId,
            'title': 'Pengingat Titik Kumpul: ${trip.title}',
            'message':
                'Titik kumpul di ${trip.meetingPointName} • ${trip.departureDate} (${trip.departureTime}).',
            'time': 'Pengingat Aktif',
            'isRead': _readNotificationIds.contains(meetingNotifId),
            'type': 'meeting_reminder',
            'tripId': trip.id,
          });
        }
      }
    });
  }

  void _handleAdminVerificationNotif() {
    final notif = OrganizerNotificationBridge.latestNotif.value;
    if (notif == null || !mounted) return;
    final exists = _appNotifications.any((n) => n['id'] == notif['id']);
    if (exists) return;
    setState(() {
      _appNotifications.insert(0, Map<String, dynamic>.from(notif));
    });
  }

  void _handleClosureUpdates() {
    if (!mounted) return;
    final reports = DestinationClosureReportService.instance.reports.value;
    final closedMap = DestinationClosureReportService.instance.closedDestinations.value;
    bool changed = false;

    for (final r in reports) {
      if (r.id == 'REP-2026-001') continue; // sample lama
      final notifId = 'notif_closure_rep_${r.id}';
      if (!_appNotifications.any((n) => n['id'] == notifId)) {
        _appNotifications.insert(0, {
          'id': notifId,
          'title': r.status == 'approved_closed'
              ? 'Lokasi Ditutup Resmi: ${r.destinationTitle}'
              : 'Laporan Lapangan Terkirim: ${r.destinationTitle}',
          'message': r.status == 'approved_closed'
              ? 'Penyebab: ${r.category}. Akses lokasi dinonaktifkan demi keselamatan.'
              : 'Menunggu verifikasi Tim Mitigasi • Penyebab: ${r.category}',
          'time': 'Baru saja',
          'isRead': false,
          'type': r.status == 'approved_closed' ? 'closure_alert' : 'closure_report',
          'destinationId': r.destinationId,
        });
        changed = true;
      }
    }

    for (final status in closedMap.values) {
      if (status.destinationId == 'dest_lembah_anai_lama' ||
          status.destinationId == 'nyarai-terpencil') {
        continue; // seed bawaan
      }
      final notifId = 'notif_closure_closed_${status.destinationId}';
      if (!_appNotifications.any((n) => n['id'] == notifId)) {
        _appNotifications.insert(0, {
          'id': notifId,
          'title': 'Peringatan Penutupan: ${status.destinationTitle}',
          'message': '${status.reason} (${status.verifiedBy})',
          'time': 'Baru saja',
          'isRead': false,
          'type': 'closure_alert',
          'destinationId': status.destinationId,
        });
        changed = true;
      }
    }

    if (changed) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _activeTabIndex == 0) {
      unawaited(_refreshBerandaData());
    }
  }

  String? _lastSyncedAuthUserId;

  void _handleAuthSessionChanged() {
    if (!mounted) return;
    final user = ApiConfig.authNotifier.value;
    setState(() {
      if (user != null) {
        _profileName = user.fullName;
        _profilePhone = user.phoneNumber;
        _profileRole = user.role;
        _profileOrigin = 'Padang, Sumatera Barat';
        _isGuestMode = false;
      } else {
        _lastSyncedAuthUserId = null;
        _isGuestMode = true;
        _profileName = 'Tamu (Guest)';
        _profilePhone = '';
        _profileRole = 'Mode Tamu';
        _profileOrigin = 'Sumatera Barat';
        if (_activeTabIndex == 4) {
          _activeTabIndex = 0;
        }
        // Sembunyikan daftar simpanan & seluruh state sesi lama di Mode Tamu; data cloud tetap utuh
        _savedIds.clear();
        _joinedOpenTripIds.clear();
        _userOpenTripPayments.clear();
        TripETicketStore.instance.clear();
        _appNotifications.removeWhere(
          (n) =>
              n['type'] == 'eticket' ||
              n['type'] == 'readiness' ||
              n['type'] == 'readiness_reminder' ||
              n['type'] == 'meeting_reminder',
        );
        _activeOpenTrips = [
          for (final trip in _activeOpenTrips)
            if (trip.verificationStatus == TripVerificationStatus.approved)
              trip.copyWith(
                isCurrentUserJoined: false,
                isRegisteredAndPaid: false,
                paidBookingCode: '',
                isCreatedByCurrentUser: false,
                isScheduleReviewed: false,
                isReadinessFinalized: false,
                isTripCompleted: false,
                hasReviewedOrganizer: false,
              ),
        ];
      }
    });
    if (user == null && !_isOfflineMode) {
      unawaited(_fetchOpenTripsFromBackend());
    }
    if (user != null && _lastSyncedAuthUserId != user.id) {
      _lastSyncedAuthUserId = user.id;
      _fetchSavedPlacesFromBackend();
      _fetchOpenTripsFromBackend();
      unawaited(
        PushNotificationService.instance.syncDeviceLocation(
          lat: _userLat,
          lng: _userLng,
        ),
      );
      _fetchLiveNotificationsFromBackend();
    }
  }

  @override
  void initState() {
    super.initState();
    _activeTabIndex =
        (widget.initialTabIndex == 4 && !ApiConfig.isAuthenticated)
            ? 0
            : widget.initialTabIndex;
    _isOfflineMode =
        widget.initialOfflineMode || NetworkGpsMonitorService.instance.isOffline;
    _savedIds = <String>[];
    if (widget.initialLoading) {
      _savedViewState = 'shimmer';
    }
    if (ApiConfig.currentUser != null) {
      _lastSyncedAuthUserId = ApiConfig.currentUser!.id;
      _profileName = ApiConfig.currentUser!.fullName;
      _profilePhone = ApiConfig.currentUser!.phoneNumber;
      _profileRole = ApiConfig.currentUser!.role;
      _isGuestMode = false;
    } else {
      _isGuestMode = !ApiConfig.isAuthenticated;
    }
    WidgetsBinding.instance.addObserver(this);
    if (widget.isGuest && !ApiConfig.isAuthenticated) {
      AuthSession.instance.setGuestMode();
    }
    AuthSession.instance.addListener(_handleAuthSessionChanged);
    ApiConfig.authNotifier.addListener(_handleAuthSessionChanged);
    _lastHandledOfflineTick = NetworkGpsMonitorService.instance.wentOfflineTick;
    NetworkGpsMonitorService.instance.addListener(_handleNetworkGpsChanged);
    NetworkGpsMonitorService.instance.ensureStarted();
    NewDestinationAlertService.instance
        .addListener(_handleNewDestinationAlertChanged);
    if (!_isAutomatedWidgetTest) {
      NewDestinationAlertService.instance.loadPopupHistory().then((_) {
        NewDestinationAlertService.instance.syncFromBackendNotifications();
        if (mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _maybeShowNearbyBlankSpotPrompt();
            }
          });
        }
      });
    }
    TripETicketStore.instance.addListener(_handleNewETicket);
    OrganizerNotificationBridge.latestNotif
        .addListener(_handleAdminVerificationNotif);
    DestinationClosureReportService.instance.reports
        .removeListener(_handleClosureUpdates);
    DestinationClosureReportService.instance.reports
        .addListener(_handleClosureUpdates);
    DestinationClosureReportService.instance.closedDestinations
        .addListener(_handleClosureUpdates);
    unawaited(
      PushNotificationService.instance.initialize(
        onOpenDestination: _handleDestinationDeepLink,
        onForegroundNewDestination: () =>
            _refreshBerandaData(force: true, triggerPopup: true),
      ),
    );
    unawaited(_bootstrapBerandaData());
    unawaited(TripETicketStore.instance.load());
    unawaited(
      MeetingReminderStore.instance
          .load()
          .then((_) => _syncReadinessReminderNotifications()),
    );
    _fetchOpenTripsFromBackend();
    if (ApiConfig.isAuthenticated) {
      _fetchSavedPlacesFromBackend();
    }
  }

  Future<void> _bootstrapBerandaData() async {
    if (!mounted) return;
    _lastBerandaRefreshAt = _now();
    await Future.wait([
      _resolveAndSyncDeviceGps(fetchAfterSync: false),
      _fetchActiveDiscoveryRadius(),
      _fetchDestinationsFromBackend(),
    ]);
    if (!mounted || _isOfflineMode) return;
    await Future.wait([
      _fetchNewlyApprovedDestinations(triggerPopup: true),
      _fetchLiveNotificationsFromBackend(),
    ]);
  }

  Future<void> _fetchActiveDiscoveryRadius() async {
    if (_isOfflineMode) return;
    final resolved = await ApiService.getDiscoveryRadiusKm(
      fallback: _activeDiscoveryRadiusKm,
    );
    if (!mounted) return;
    _activeDiscoveryRadiusKm = resolved;
  }

  bool _isWithinDiscoveryRadius(SavedDestinationModel item) {
    final lat = _userLat;
    final lng = _userLng;
    final destLat = item.latitude;
    final destLng = item.longitude;
    if (lat != null &&
        lng != null &&
        _isValidGps(lat, lng) &&
        destLat != null &&
        destLng != null &&
        _isValidGps(destLat, destLng)) {
      final straightKm =
          Geolocator.distanceBetween(lat, lng, destLat, destLng) / 1000.0;
      return straightKm <= _activeDiscoveryRadiusKm;
    }
    return item.distanceKm <= _activeDiscoveryRadiusKm;
  }

  bool _isValidGps(double lat, double lng) {
    if (!lat.isFinite || !lng.isFinite) return false;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return false;
    return !(lat == 0 && lng == 0);
  }

  Future<({double lat, double lng})?> _fetchDeviceGpsCoords() async {
    if (widget.onFetchDeviceGps != null) {
      return await widget.onFetchDeviceGps!();
    }
    if (_isOfflineMode) return null;
    try {
      final permission = await Geolocator.checkPermission().timeout(
        const Duration(seconds: 2),
      );
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return null;
      }
      if (!kIsWeb) {
        try {
          final lastKnown = await Geolocator.getLastKnownPosition().timeout(
            const Duration(seconds: 2),
          );
          if (lastKnown != null &&
              _isValidGps(lastKnown.latitude, lastKnown.longitude)) {
            return (lat: lastKnown.latitude, lng: lastKnown.longitude);
          }
        } catch (_) {
          // Lanjutkan ke pembacaan posisi aktif jika posisi terakhir tidak tersedia.
        }
      }
      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 5),
        ),
      );
      if (_isValidGps(current.latitude, current.longitude)) {
        return (lat: current.latitude, lng: current.longitude);
      }
    } catch (_) {
      // Aman di lingkungan web/desktop/test tanpa plugin GPS atau bila izin belum aktif.
    }
    return null;
  }

  Future<void> _resolveAndSyncDeviceGps({bool fetchAfterSync = true}) async {
    if (_isOfflineMode && widget.onFetchDeviceGps == null) return;
    try {
      final coords = await _fetchDeviceGpsCoords();
      if (!mounted || coords == null) return;
      if (!_isValidGps(coords.lat, coords.lng)) return;

      _userLat = coords.lat;
      _userLng = coords.lng;

      await PushNotificationService.instance.syncDeviceLocation(
        lat: coords.lat,
        lng: coords.lng,
      );
      if (!fetchAfterSync || !mounted || _isOfflineMode) return;
      await Future.wait([
        _fetchNewlyApprovedDestinations(),
        _fetchLiveNotificationsFromBackend(),
      ]);
    } catch (_) {
      // Tetap aman jika pembacaan GPS atau sinkronisasi perangkat gagal.
    }
  }

  /// Menarik daftar destinasi tersimpan milik akun aktif dari database (`GET /api/v1/users/saved`)
  Future<void> _fetchSavedPlacesFromBackend({bool showFeedback = false}) async {
    if (!ApiConfig.isAuthenticated || _isOfflineMode) return;
    try {
      final response = await ApiService.getSavedPlaces();
      if (!mounted || !ApiConfig.isAuthenticated) return;
      if (response.isSuccess && response.data is List) {
        final rawList = response.data as List<dynamic>;
        final cloudIds = <String>[];
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            final destId = (item['destination_id'] ?? '').toString().trim();
            final destSlug = item['destination'] is Map<String, dynamic>
                ? ((item['destination'] as Map<String, dynamic>)['slug'] ?? '').toString().trim()
                : '';
            final resolved = destId.isNotEmpty ? destId : destSlug;
            if (resolved.isNotEmpty && !cloudIds.contains(resolved)) {
              cloudIds.add(resolved);
            }
          } else if (item is String && item.trim().isNotEmpty) {
            if (!cloudIds.contains(item.trim())) cloudIds.add(item.trim());
          }
        }
        setState(() {
          _savedIds = cloudIds;
        });
        if (showFeedback) {
          _showAppToast('Tersinkronisasi dengan cloud (${cloudIds.length} destinasi tersimpan)');
        }
      }
    } catch (_) {
      if (mounted && showFeedback) {
        _showAppToast('Gagal menyinkronkan daftar tersimpan ke server');
      }
    }
  }

  /// Menarik katalog destinasi dinamis dari backend Go (Supabase PostgreSQL)
  /// dengan fallback mulus ke katalog luring (`kAllSumbarDestinations`) saat tanpa sinyal.
  Future<void> _fetchDestinationsFromBackend({bool showFeedback = false}) async {
    if (_isOfflineMode) {
      if (showFeedback) {
        _showAppToast('Mode Luring aktif · Menampilkan katalog tersimpan di perangkat');
      }
      return;
    }
    try {
      final response = await ApiService.getDestinations();
      if (!mounted) return;
      if (response.isSuccess &&
          response.data is List &&
          (response.data as List).isNotEmpty) {
        final liveList =
            SavedDestinationModel.fromBackendList(response.data as List<dynamic>);
        setState(() {
          _destinations = liveList;
        });
        if (showFeedback) {
          _showAppToast(
            'Katalog diperbarui dari database (${liveList.length} destinasi)',
          );
        }
      } else if (showFeedback) {
        _showAppToast('Mode Luring: Menggunakan katalog tersimpan di perangkat');
      }
    } catch (_) {
      if (mounted && showFeedback) {
        _showAppToast('Gagal terhubung ke server · Menggunakan katalog luring');
      }
    }
  }

  bool _isNewlyApprovedDestination(SavedDestinationModel item) {
    if (item.isNew) return true;
    final verifiedAt = item.verifiedAt;
    if (verifiedAt == null) return false;
    return DateTime.now().toUtc().difference(verifiedAt.toUtc()).inDays <= 14;
  }

  List<SavedDestinationModel> _extractDestinationModels(dynamic rawData) {
    List<dynamic>? rawList;
    if (rawData is List) {
      rawList = rawData;
    } else if (rawData is Map<String, dynamic>) {
      if (rawData['destinations'] is List) {
        rawList = rawData['destinations'] as List<dynamic>;
      } else if (rawData['items'] is List) {
        rawList = rawData['items'] as List<dynamic>;
      }
    }
    if (rawList == null || rawList.isEmpty) return <SavedDestinationModel>[];
    final parsed = <SavedDestinationModel>[];
    for (int i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is Map<String, dynamic>) {
        parsed.add(SavedDestinationModel.fromBackendJson(item, baroIndex: i));
      }
    }
    return parsed;
  }

  /// Menarik daftar destinasi baru disetujui dalam 14 hari terakhir (mengikuti setelan radius Admin server, default 100 km).
  Future<void> _fetchNewlyApprovedDestinations({bool triggerPopup = true}) async {
    if (_isOfflineMode) return;
    try {
      final response = await ApiService.getDestinations(
        newlyApproved: true,
        recentDays: 14,
        lat: _userLat,
        lng: _userLng,
      );
      if (!mounted) return;
      final List<SavedDestinationModel> fresh;
      if (response.isSuccess) {
        fresh = response.data != null
            ? _extractDestinationModels(response.data)
                .where(
                  (d) =>
                      _isNewlyApprovedDestination(d) &&
                      _isWithinDiscoveryRadius(d),
                )
                .toList()
            : <SavedDestinationModel>[];
      } else {
        fresh = _destinations
            .where(
              (d) =>
                  _isNewlyApprovedDestination(d) &&
                  _isWithinDiscoveryRadius(d),
            )
            .toList();
      }
      if (!mounted) return;
      setState(() {
        _newDestinations = fresh;
        if (response.isSuccess) {
          _hasSyncedNewDestinationsFromBackend = true;
        }
      });
      if (triggerPopup && fresh.isNotEmpty) {
        unawaited(_maybeShowNewDestinationPopup(fresh));
      }
    } catch (_) {
      // Tetap aman tanpa error saat jaringan tidak tersedia atau GPS dilewati.
    }
  }

  Future<void> _maybeShowNewDestinationPopup(
    List<SavedDestinationModel> candidates,
  ) async {
    if (!mounted ||
        _isOfflineMode ||
        _activeTabIndex != 0 ||
        _isDiscoveryPopupVisible ||
        candidates.isEmpty) {
      return;
    }

    _isDiscoveryPopupVisible = true;
    try {
      SavedDestinationModel? unseen;
      for (final item in candidates) {
        final id = item.id.trim();
        if (id.isEmpty || !_isWithinDiscoveryRadius(item)) continue;
        final alreadySeen =
            await PushNotificationService.instance.hasSeenNewDestination(id);
        if (!mounted || _isOfflineMode || _activeTabIndex != 0) {
          return;
        }
        if (!alreadySeen) {
          unseen = item;
          break;
        }
      }
      if (unseen == null || !mounted || _isOfflineMode || _activeTabIndex != 0) {
        return;
      }

      await PushNotificationService.instance.markNewDestinationSeen(
        unseen.id.trim(),
      );
      if (!mounted || _isOfflineMode || _activeTabIndex != 0) return;

      await showNewDestinationPopupDialog(
        context,
        announcement: _toAnnouncement(unseen),
        initialIsSaved: _savedIds.contains(unseen.id),
        userDistanceKm: unseen.distanceKm > 0 ? unseen.distanceKm : null,
        maxRadiusKm: _activeDiscoveryRadiusKm,
        onExplorePressed: () => _openDestinationDetailModal(unseen!),
        onToggleBookmark: () async {
          _toggleBookmark(unseen!.id);
          return _savedIds.contains(unseen.id);
        },
        onSharePosterPressed: () {
          showDestinationSharePosterSheet(
            context,
            destination: unseen!.toFe1Destination(),
            rating: unseen.rating,
          );
        },
      );
    } finally {
      _isDiscoveryPopupVisible = false;
    }
  }

  Future<void> _refreshBerandaData({
    bool showFeedback = false,
    bool force = false,
    bool triggerPopup = true,
  }) async {
    if (!mounted) return;
    if (_isOfflineMode) {
      if (showFeedback) {
        await _fetchDestinationsFromBackend(showFeedback: true);
      }
      return;
    }
    final now = _now();
    if (!force &&
        _lastBerandaRefreshAt != null &&
        now.difference(_lastBerandaRefreshAt!) < const Duration(seconds: 15)) {
      return;
    }
    _lastBerandaRefreshAt = now;
    await Future.wait([
      if (_userLat == null || _userLng == null)
        _resolveAndSyncDeviceGps(fetchAfterSync: false),
      _fetchActiveDiscoveryRadius(),
      _fetchDestinationsFromBackend(showFeedback: showFeedback),
    ]);
    if (!mounted || _isOfflineMode) return;
    await Future.wait([
      _fetchNewlyApprovedDestinations(triggerPopup: triggerPopup),
      _fetchLiveNotificationsFromBackend(),
    ]);
  }

  /// Resolusi deep-link notifikasi push / lonceng notifikasi ke layar detail destinasi.
  /// Mencari di cache lokal terlebih dahulu; jika belum ada, fetch langsung `GET /api/v1/destinations/:id`.
  Future<void> _handleDestinationDeepLink(String destinationId) async {
    final targetId = destinationId.trim();
    if (targetId.isEmpty || !mounted) return;
    final lowerTarget = targetId.toLowerCase();

    bool matchesDestination(SavedDestinationModel item) {
      return item.id.trim().toLowerCase() == lowerTarget ||
          (item.backendId?.trim().toLowerCase() == lowerTarget);
    }

    SavedDestinationModel? cached;
    for (final item in _newDestinations) {
      if (matchesDestination(item)) {
        cached = item;
        break;
      }
    }
    if (cached == null) {
      for (final item in _destinations) {
        if (matchesDestination(item)) {
          cached = item;
          break;
        }
      }
    }
    if (cached != null) {
      _openDestinationDetailModal(cached);
      return;
    }

    try {
      final response = await ApiService.getDestinationDetail(
        targetId,
        userLat: _userLat,
        userLng: _userLng,
      );
      if (!mounted) return;

      Map<String, dynamic>? destJson;
      if (response.isSuccess && response.data is Map<String, dynamic>) {
        final rawMap = response.data as Map<String, dynamic>;
        if (rawMap['destination'] is Map<String, dynamic>) {
          destJson = rawMap['destination'] as Map<String, dynamic>;
        } else if (rawMap.containsKey('id') || rawMap.containsKey('name')) {
          destJson = rawMap;
        }
      }

      if (destJson != null) {
        final fetched = SavedDestinationModel.fromBackendJson(
          destJson,
          baroIndex: _destinations.length,
        );
        if (!mounted) return;
        _openDestinationDetailModal(fetched);
        return;
      }

      _showAppToast('Destinasi belum tersedia atau gagal dimuat.');
    } catch (_) {
      if (mounted) {
        _showAppToast('Gagal memuat detail destinasi dari server.');
      }
    }
  }

  String _mapBackendNotificationType(String rawType) {
    switch (rawType.trim().toUpperCase()) {
      case 'NEW_DESTINATION':
      case 'NEW_DESTINATION_RADIUS':
        return 'new_destination';
      case 'HIDDEN_GEM_STATUS':
        return 'status';
      case 'HAZARD_ALERT':
      case 'WEATHER':
        return 'weather';
      case 'OPEN_TRIP':
      case 'OPENTRIP':
        return 'opentrip';
      case 'ETICKET':
      case 'E_TICKET':
        return 'eticket';
      case 'PASSPORT':
      case 'GAMIFICATION':
        return 'passport';
      case 'FESTIVAL':
        return 'festival';
      default:
        return 'general';
    }
  }

  String _formatNotificationTime(String? rawIso) {
    final parsed = rawIso != null ? DateTime.tryParse(rawIso) : null;
    if (parsed == null) return 'Baru saja';
    final diff = DateTime.now().toUtc().difference(parsed.toUtc());
    if (diff.isNegative || diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays == 1) return 'Kemarin';
    return '${diff.inDays} hari lalu';
  }

  /// Menarik daftar notifikasi sistem & destinasi baru live (`GET /api/v1/notifications`).
  Future<void> _fetchLiveNotificationsFromBackend() async {
    if (_isOfflineMode) return;
    try {
      final response = await ApiService.getNotifications(
        lat: _userLat,
        lng: _userLng,
      );
      if (!mounted || !response.isSuccess) return;

      List<dynamic>? rawList;
      if (response.data is List) {
        rawList = response.data as List<dynamic>;
      } else if (response.data is Map<String, dynamic>) {
        final dataMap = response.data as Map<String, dynamic>;
        if (dataMap['notifications'] is List) {
          rawList = dataMap['notifications'] as List<dynamic>;
        } else if (dataMap['items'] is List) {
          rawList = dataMap['items'] as List<dynamic>;
        }
      }

      final liveItems = <Map<String, dynamic>>[];
      if (rawList != null) {
        for (final item in rawList) {
          if (item is! Map<String, dynamic>) continue;
          final id = (item['id'] ?? '').toString().trim();
          final title = (item['title'] ?? '').toString().trim();
          if (title.isEmpty) continue;
          final rawType =
              (item['notification_type'] ?? item['type'] ?? 'general').toString();
          final refId =
              (item['reference_id'] ?? item['destination_id'] ?? '').toString().trim();
          final resolvedId = id.isNotEmpty ? id : 'live-${liveItems.length}';
          final mappedType = _mapBackendNotificationType(rawType);
          liveItems.add({
            'id': resolvedId,
            'title': title,
            'message': (item['message'] ?? '').toString(),
            'time': _formatNotificationTime(item['created_at']?.toString()),
            'isRead': (item['is_read'] == true) ||
                _readNotificationIds.contains(resolvedId),
            'type': mappedType,
            if (refId.isNotEmpty) 'referenceId': refId,
            if (mappedType == 'eticket' && refId.isNotEmpty) 'ticketCode': refId,
            if (item['distance_km'] is num)
              'distanceKm': (item['distance_km'] as num).toDouble(),
          });
        }
      }

      if (!mounted) return;
      setState(() {
        final liveIds = liveItems.map((e) => e['id']?.toString()).toSet();
        final preserved = _appNotifications.where((existing) {
          final existingId = existing['id']?.toString() ?? '';
          return !_staticPlaceholderNotifIds.contains(existingId) &&
              !liveIds.contains(existingId);
        }).toList();
        _appNotifications
          ..clear()
          ..addAll(liveItems)
          ..addAll(preserved);
      });
    } catch (_) {
      // Fallback aman ke daftar notifikasi lokal bila server tidak dapat dijangkau.
    }
  }

  /// Menarik daftar kategori Open Trip dinamis dari tabel `categories` (`module_type=destination`)
  /// dengan fallback aman ke 5 kluster lokal saat luring / API kosong.
  Future<void> _fetchOpenTripCategories() async {
    if (_isOfflineMode && widget.onLoadOpenTripCategories == null) return;
    try {
      final rawNames = widget.onLoadOpenTripCategories != null
          ? await widget.onLoadOpenTripCategories!()
          : await ApiService.getOpenTripCategories();
      if (!mounted) return;
      final seen = <String>{'semua'};
      final cleaned = <String>[];
      for (final raw in rawNames) {
        final name = raw.trim();
        if (name.isNotEmpty && seen.add(name.toLowerCase())) {
          cleaned.add(name);
        }
      }
      if (cleaned.isEmpty) return;
      setState(() {
        _openTripCategories = cleaned;
        if (_openTripFilterCategory != 'Semua' &&
            !cleaned.any(
              (c) =>
                  c.toLowerCase() ==
                  _openTripFilterCategory.trim().toLowerCase(),
            )) {
          _openTripFilterCategory = 'Semua';
        }
      });
    } catch (_) {
      // Pertahankan daftar kategori fallback / terakhir yang valid saat gagal terhubung
    }
  }

  /// Menarik daftar Open Trip live dari backend (`GET /api/v1/community/shared-trips`)
  /// dengan fallback mulus ke daftar lokal saat offline / API tidak terjangkau.
  Future<void> _fetchOpenTripsFromBackend({bool showFeedback = false}) async {
    if (_isOfflineMode) {
      if (showFeedback) {
        _showAppToast('Mode Luring aktif · Menampilkan daftar Open Trip lokal');
      }
      return;
    }
    unawaited(_fetchOpenTripCategories());
    try {
      final response = await ApiService.getSharedTrips();
      if (!mounted) return;
      final dynamic rawData = response.data;
      final List<dynamic>? rawList = rawData is List
          ? rawData
          : (rawData is Map<String, dynamic> && rawData['trips'] is List
              ? rawData['trips'] as List<dynamic>
              : null);
      if (response.isSuccess && rawList != null) {
        final syncedJoinedIds = <String>{};
        final syncedFinalizedIds = <String>{};
        final syncedReviewedIds = <String>{};
        final syncedPayments = <String, OpenTripPaymentItem>{};
        final syncedAllPayments = <OpenTripPaymentItem>[];
        bool hasParticipationSync = false;
        bool hasFinalizedSync = false;
        bool hasReviewedSync = false;
        if (rawData is Map<String, dynamic>) {
          if (rawData['joined_trip_ids'] is List) {
            hasParticipationSync = true;
            for (final rawId in rawData['joined_trip_ids'] as List<dynamic>) {
              final tid = rawId?.toString().trim() ?? '';
              if (tid.isNotEmpty) {
                syncedJoinedIds.add(tid);
              }
            }
          }
          if (rawData['finalized_trip_ids'] is List) {
            hasFinalizedSync = true;
            for (final rawId in rawData['finalized_trip_ids'] as List<dynamic>) {
              final tid = rawId?.toString().trim() ?? '';
              if (tid.isNotEmpty) {
                syncedFinalizedIds.add(tid);
              }
            }
          }
          if (rawData['reviewed_trip_ids'] is List) {
            hasReviewedSync = true;
            for (final rawId in rawData['reviewed_trip_ids'] as List<dynamic>) {
              final tid = rawId?.toString().trim() ?? '';
              if (tid.isNotEmpty) {
                syncedReviewedIds.add(tid);
              }
            }
          }
          if (rawData['user_payments'] is List) {
            hasParticipationSync = true;
            for (final rawPay in rawData['user_payments'] as List<dynamic>) {
              if (rawPay is Map<String, dynamic>) {
                final payment = OpenTripPaymentItem.fromJson(rawPay);
                if (payment.tripId.isNotEmpty) {
                  syncedAllPayments.add(payment);
                  final st = payment.status.toUpperCase();
                  if (st == 'ESCROW_LOCKED' || st == 'RELEASED') {
                    syncedPayments.putIfAbsent(payment.tripId, () => payment);
                    syncedJoinedIds.add(payment.tripId);
                  }
                }
              }
            }
          }
          if (rawData['refunded_payments'] is List) {
            hasParticipationSync = true;
            for (final rawPay in rawData['refunded_payments'] as List<dynamic>) {
              if (rawPay is Map<String, dynamic>) {
                final payment = OpenTripPaymentItem.fromJson(rawPay);
                if (payment.tripId.isNotEmpty) {
                  syncedAllPayments.add(payment);
                }
              }
            }
          }
        }
        final activeUid = ApiConfig.isAuthenticated ? ApiConfig.currentUserId : '';
        final prevById = <String, OpenTripItem>{
          for (final existing in _activeOpenTrips) existing.id: existing,
        };
        final parsed = <OpenTripItem>[];
        final parsedByTripId = <String, OpenTripItem>{};
        for (int i = 0; i < rawList.length; i++) {
          final item = rawList[i];
          if (item is Map<String, dynamic>) {
            final trip = OpenTripItem.fromBackendJson(
              item,
              destinations: _destinations,
              fallbackIndex: i + 1,
              joinedTripIds: syncedJoinedIds,
              finalizedTripIds: syncedFinalizedIds,
              reviewedTripIds: syncedReviewedIds,
              currentUserId: activeUid,
            );
            final payment = syncedPayments[trip.id];
            if (payment != null) {
              if (payment.status.toUpperCase() == 'RELEASED') {
                trip.isTripCompleted = true;
              }
              if (payment.bookingCode.isNotEmpty) {
                trip.paidBookingCode = payment.bookingCode;
              }
            }
            if (ApiConfig.isAuthenticated) {
              final prev = prevById[trip.id];
              if (prev != null &&
                  (trip.isCurrentUserJoined || trip.isCreatedByCurrentUser)) {
                trip.isScheduleReviewed = prev.isScheduleReviewed;
                trip.isReadinessFinalized = hasFinalizedSync
                    ? syncedFinalizedIds.contains(trip.id)
                    : (trip.isReadinessFinalized || prev.isReadinessFinalized);
                trip.isTripCompleted =
                    trip.isTripCompleted || prev.isTripCompleted;
                trip.hasReviewedOrganizer = hasReviewedSync
                    ? syncedReviewedIds.contains(trip.id)
                    : (trip.hasReviewedOrganizer || prev.hasReviewedOrganizer);
              }
            }
            parsed.add(trip);
            parsedByTripId[trip.id] = trip;
          }
        }
        if (hasParticipationSync) {
          final syncedTickets = <TripETicket>[];
          final seenBookingCodes = <String>{};
          for (final payment in syncedAllPayments) {
            if (payment.bookingCode.isEmpty ||
                !seenBookingCodes.add(payment.bookingCode)) {
              continue;
            }
            final matchedTrip = parsedByTripId[payment.tripId];
            syncedTickets.add(
              TripETicket(
                paymentId: payment.id,
                bookingCode: payment.bookingCode,
                tripId: payment.tripId,
                tripTitle: matchedTrip?.title ?? 'Open Trip WISGO',
                singleDestination:
                    matchedTrip?.singleDestination ?? 'Sumatera Barat',
                category: matchedTrip?.category ?? 'Trip Go',
                departureDate: matchedTrip?.departureDate ?? '-',
                departureTime: matchedTrip?.departureTime ?? 'Sesuai jadwal',
                duration: matchedTrip?.duration ?? '1 Hari',
                meetingPointName:
                    matchedTrip?.meetingPointName ?? 'Titik Kumpul Open Trip',
                meetingPointAddress:
                    matchedTrip?.meetingPointAddress ?? 'Sumatera Barat',
                organizerName:
                    matchedTrip?.organizer.name ?? 'Penyelenggara WISGO',
                organizerPhone: matchedTrip?.organizer.phone ?? '-',
                participantName: payment.fullName.isNotEmpty
                    ? payment.fullName
                    : (ApiConfig.currentUserName.isNotEmpty
                        ? ApiConfig.currentUserName
                        : 'Wisatawan WISGO'),
                participantCount: payment.seats,
                totalAmount: payment.amount > 0
                    ? payment.amount
                    : ((matchedTrip?.pricePerPerson ?? 0) * payment.seats),
                paymentMethod: payment.paymentMethod,
                paymentQrCode: payment.qrTicketCode,
                escrowStatus: payment.status,
                issuedAt: payment.paidAt ?? DateTime.now(),
              ),
            );
          }
          TripETicketStore.instance.replaceAllFromServer(syncedTickets);
        }
        setState(() {
          _activeOpenTrips = parsed;
          _openTripServiceError = null;
          _isOpenTripMaintenance = false;
          _hasFetchedOpenTripsOnce = true;
          if (hasParticipationSync) {
            _joinedOpenTripIds
              ..clear()
              ..addAll(syncedJoinedIds);
            _userOpenTripPayments
              ..clear()
              ..addAll(syncedPayments);
          } else if (!ApiConfig.isAuthenticated) {
            _joinedOpenTripIds.clear();
            _userOpenTripPayments.clear();
            TripETicketStore.instance.clear();
          }
        });
        _syncReadinessReminderNotifications();
        if (showFeedback) {
          if (parsed.isNotEmpty) {
            _showAppToast(
              'Daftar Open Trip diperbarui (${parsed.length} trip live)',
            );
          } else {
            _maybeShowTripGoStatusPopup(force: true);
          }
        } else if (_activeTabIndex == 1 && parsed.isEmpty) {
          _maybeShowTripGoStatusPopup();
        }
      } else {
        final isMaintenance = response.statusCode == 503;
        final errMsg = response.message.trim().isNotEmpty
            ? response.message.trim()
            : (isMaintenance
                ? 'Halaman Trip Go sedang dalam pemeliharaan sistem. Silakan coba beberapa saat lagi.'
                : 'Layanan Trip Go belum dapat dijangkau saat ini. Periksa koneksi Anda atau coba muat ulang.');
        setState(() {
          _openTripServiceError = errMsg;
          _isOpenTripMaintenance = isMaintenance;
          _hasFetchedOpenTripsOnce = true;
        });
        if (showFeedback || _activeTabIndex == 1) {
          _maybeShowTripGoStatusPopup(force: showFeedback);
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _openTripServiceError =
            'Tidak dapat terhubung ke layanan Trip Go saat ini. Layanan mungkin sedang diperbarui atau koneksi terganggu.';
        _isOpenTripMaintenance = false;
        _hasFetchedOpenTripsOnce = true;
      });
      if (showFeedback || _activeTabIndex == 1) {
        _maybeShowTripGoStatusPopup(force: showFeedback);
      }
    }
  }

  void _maybeShowTripGoStatusPopup({bool force = false}) {
    if (!mounted) return;
    if (_openTripServiceError != null) {
      if (!force && _hasShownTripGoServicePopup) return;
      _hasShownTripGoServicePopup = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showWisgoNoticeDialog(
          context,
          variant: _isOpenTripMaintenance
              ? WisgoNoticeVariant.maintenance
              : WisgoNoticeVariant.warning,
          title: _isOpenTripMaintenance
              ? 'Trip Go Sedang Dalam Perbaikan'
              : 'Layanan Trip Go Sementara Terganggu',
          message: _openTripServiceError!,
          actionLabel: 'Coba Lagi',
          onAction: () => _fetchOpenTripsFromBackend(showFeedback: true),
        );
      });
      return;
    }

    if (_activeOpenTrips.isEmpty && (_hasFetchedOpenTripsOnce || force)) {
      if (!force && _hasShownTripGoEmptyPopup) return;
      _hasShownTripGoEmptyPopup = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showWisgoNoticeDialog(
          context,
          variant: WisgoNoticeVariant.empty,
          badgeLabel: 'Belum Ada Jadwal',
          icon: Icons.hiking_rounded,
          title: 'Belum Ada Trip Go Tersedia',
          message:
              'Saat ini belum ada jadwal Trip Go yang dibuka oleh Host di Sumatera Barat. Silakan cek kembali nanti atau mulai buat Trip Go Anda sendiri.',
          actionLabel: 'Muat Ulang',
          onAction: () => _fetchOpenTripsFromBackend(showFeedback: true),
        );
      });
    }
  }

  void _showAppToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.ink,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 2000),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.cream,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'WISGO',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: AppColors.sage,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _toggleBookmark(String id) {
    AuthGuard.check(
      context,
      featureName: 'Simpan Destinasi Favorit',
      onAuthenticated: () {
        final bool wasSaved = _savedIds.contains(id);
        setState(() {
          if (wasSaved) {
            _savedIds.remove(id);
            if (_savedIds.isEmpty && _activeTabIndex == 1) {
              _savedViewState = 'empty';
            }
          } else {
            _savedIds.add(id);
            if (_savedViewState == 'empty') {
              _savedViewState = 'loaded';
            }
          }
        });
        _showAppToast(
          wasSaved
              ? 'Dihapus dari daftar tersimpan'
              : 'Disimpan ke cloud (Destinasi Tersimpan)',
        );
        // Sinkronisasi permanen ke database Supabase (POST /api/v1/users/saved/:id)
        if (!_isOfflineMode) {
          ApiService.toggleSavedPlace(destinationId: id);
        }
      },
    );
  }

  void _openPlaceBarometer(int baroIndex) {
    setState(() {
      _activeTabIndex = 3; // Buka Peta Interaktif
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.notifier,
      builder: (context, _, __) {
        return Scaffold(
          backgroundColor: AppColors.cream,
          extendBody: true,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                // Global Static Offline Notification Banner (Item 6)
                if (_isOfflineMode)
                  OfflineBanner(
                    onRetry: () => setState(() => _isOfflineMode = false),
                  ),

                // Active Main View (Lazy-mounted 5 Tabs: Beranda, Trip Go, Check-In, Peta, Profil)
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final safeTabIndex =
                          _activeTabIndex.clamp(0, _navItems.length - 1);
                      _mountedTabs.add(safeTabIndex);
                      return IndexedStack(
                        index: safeTabIndex,
                        children: [
                          TickerMode(
                            enabled: safeTabIndex == 0,
                            child: _mountedTabs.contains(0)
                                ? _buildExploreView()
                                : const SizedBox.shrink(),
                          ),
                          _mountedTabs.contains(1)
                              ? _buildOpenTripView()
                              : const SizedBox.shrink(),
                          // Mount QrScannerSheet only while active so camera stops off-tab.
                          safeTabIndex == 2
                              ? QrScannerSheet(
                                  embedded: true,
                                  onNavigateToProfile: () {
                                    setState(() => _activeTabIndex = 4);
                                  },
                                )
                              : const SizedBox.shrink(),
                          _mountedTabs.contains(3)
                              ? _buildPetaView()
                              : const SizedBox.shrink(),
                          _mountedTabs.contains(4)
                              ? _buildProfileView()
                              : const SizedBox.shrink(),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: _buildClean4ButtonBottomNavigationBar(),
        );
      },
    );
  }

  // ===========================================================================
  // VIEW 0: JELAJAH DAERAH & ALAM SUMATERA BARAT
  // ===========================================================================
  String get _activeSortLabel => wisgoSortButtonLabel(_sortMode);

  Future<void> _openSortBottomSheet() async {
    final picked = await showWisgoDestinationSortSheet(
      context,
      currentSortMode: _sortMode,
    );
    if (!mounted || picked == null) return;
    setState(() => _sortMode = picked);
    final scrollCtrl = _exploreScrollController;
    if (scrollCtrl != null && scrollCtrl.hasClients) {
      scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _buildHeroLandmarkSlider() {
    return WisgoHeroSlider(
      slides: _heroLandmarks,
      isEnglish: AppLocale.isEn,
      onOpenDetail: _openDestinationDetailModal,
      onOpen360: _open360AndDenahModal,
    );
  }

  void _openKamusMinangScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AudioCultureScreen(
          embedded: false,
          remindedFestivalIds: _remindedFestivalIds,
          onToggleReminder: _toggleFestivalReminder,
          onNavigateToGps: _navigateToGpsLocation,
          festivals: _budayaFestivals,
        ),
      ),
    );
  }

  void _runWithAuthGuard({
    required String title,
    required String description,
    required VoidCallback onAllowed,
  }) {
    if (!_isCurrentGuest) {
      onAllowed();
      return;
    }
    AuthGuard.check(
      context,
      featureName: title,
      actionTitle: title,
      actionDescription: description,
      onAuthenticated: onAllowed,
    );
  }

  List<Map<String, dynamic>> _allServiceCategoryItems() {
    return <Map<String, dynamic>>[
      {
        'label': AppLocale.tr('Wisata', 'Explore'),
        'fullTitle': AppLocale.tr('Wisata Sumatera Barat', 'West Sumatra Tours'),
        'subtitle': AppLocale.tr(
          'Jelajahi 10 destinasi alam & budaya pilihan Sumbar',
          'Explore 10 curated nature & cultural destinations',
        ),
        'section': 'Eksplorasi & Navigasi',
        'icon': Icons.landscape_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_wisata.png',
        'iconColor': AppColors.forest,
        'bgColor': AppColors.sage,
        'onTap': _scrollToWisataSection,
      },
      {
        'label': AppLocale.tr('Trip Go', 'Trip Go'),
        'fullTitle': AppLocale.tr('Trip Go & Open Trip Sumbar', 'Trip Go & Open Trips'),
        'subtitle': AppLocale.tr(
          'Gabung rombongan wisata seru, e-tiket & chat grup',
          'Join curated group open trips, e-tickets & group chat',
        ),
        'section': 'Eksplorasi & Navigasi',
        'icon': Icons.backpack_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_tripgo.png',
        'iconColor': AppColors.forest,
        'bgColor': AppColors.sage,
        'onTap': () {
          setState(() => _activeTabIndex = 1);
          _maybeShowTripGoStatusPopup();
        },
      },
      {
        'label': AppLocale.tr('Kamus', 'Dictionary'),
        'fullTitle': AppLocale.tr('Kamus & Audio Minang', 'Minang Dictionary'),
        'subtitle': AppLocale.tr(
          'Panduan ungkapan bahasa Minang lengkap dengan suara',
          'Local Minang phrases with authentic voice audio',
        ),
        'section': 'Budaya, Keamanan & Paspor',
        'icon': Icons.translate_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_kamus.png',
        'iconColor': AppColors.warningDark,
        'bgColor': AppColors.warningBg,
        'onTap': _openKamusMinangScreen,
      },
      {
        'label': AppLocale.tr('Tur 360°', '360° Tour'),
        'fullTitle': AppLocale.tr('Tur Virtual 360°', '360° Virtual Tour'),
        'subtitle': AppLocale.tr(
          'Pratinjau panorama 360° destinasi sebelum berangkat',
          'Preview 360° panoramas before traveling',
        ),
        'section': 'Eksplorasi & Navigasi',
        'icon': Icons.threesixty_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_tur360.png',
        'iconColor': AppColors.terracotta,
        'bgColor': AppColors.coralTint,
        'onTap': () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => VirtualTour360GalleryScreen(
                  destinations: _destinations
                      .map((d) => d.toFe1Destination())
                      .toList(),
                ),
              ),
            ),
      },
      {
        'label': AppLocale.tr('Darurat', 'Emergency'),
        'fullTitle': AppLocale.tr('Darurat SOS & Info Bencana', 'Emergency & News'),
        'subtitle': AppLocale.tr(
          'Kontak darurat 115/112 & berita wisata bencana terkini',
          '115/112 emergency contacts & disaster travel news',
        ),
        'section': 'Budaya, Keamanan & Paspor',
        'icon': Icons.health_and_safety_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_darurat.png',
        'iconColor': AppColors.danger,
        'bgColor': AppColors.dangerBg,
        'onTap': () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HazardSosScreen()),
            ),
      },
      {
        'label': AppLocale.tr('Simpan', 'Saved'),
        'fullTitle': AppLocale.tr('Destinasi Tersimpan', 'Saved Places'),
        'subtitle': AppLocale.tr(
          'Akses cepat daftar tempat wisata favorit Anda',
          'Quick access to your bookmarked destinations',
        ),
        'section': 'Eksplorasi & Navigasi',
        'icon': Icons.bookmark_rounded,
        'showDotBadge': ApiConfig.isAuthenticated && _savedIds.isNotEmpty,
        'badgeKey': const Key('saved_icon_badge_dot'),
        'iconAsset': 'assets/images/ikon-kategori/cat_simpan.png',
        'iconColor': AppColors.info,
        'bgColor': AppColors.infoBg,
        'onTap': _openSavedPlacesModal,
      },
      {
        'label': AppLocale.tr('Peta', 'Map'),
        'fullTitle': AppLocale.tr('Peta Interaktif Sumbar', 'Interactive Map'),
        'subtitle': AppLocale.tr(
          'Peta GPS asli, rute Shunlu & pantauan destinasi',
          'Real GPS map, Shunlu routes & nearby spots',
        ),
        'section': 'Eksplorasi & Navigasi',
        'icon': Icons.map_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_peta.png',
        'iconColor': AppColors.pinNavigasiBiru,
        'bgColor': AppColors.infoBg,
        'onTap': () => setState(() => _activeTabIndex = 3),
      },
      {
        'label': AppLocale.tr('Shunlu', 'Shunlu'),
        'fullTitle': AppLocale.tr('Jelajah Peta & Kompas Gunung', 'Shunlu & Compass'),
        'subtitle': AppLocale.tr(
          'Rute koridor wisata, peta mikro & kompas puncak Sumbar',
          'Corridor route finder, micro map & mountain compass',
        ),
        'section': 'Eksplorasi & Navigasi',
        'icon': Icons.explore_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_shunlu.png',
        'iconColor': AppColors.forest,
        'bgColor': AppColors.sage,
        'onTap': () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MapExploreShunluScreen()),
            ),
      },
      {
        'label': AppLocale.tr('Offline', 'Offline'),
        'fullTitle': AppLocale.tr('Kantong Offline Zero-Signal', 'Offline Pocket'),
        'subtitle': AppLocale.tr(
          'Unduh peta & info darurat untuk area tanpa sinyal',
          'Download maps & emergency info for blank-spot areas',
        ),
        'section': 'Eksplorasi & Navigasi',
        'icon': Icons.cloud_off_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_offline.png',
        'iconColor': AppColors.muted,
        'bgColor': AppColors.creamSubtle,
        'onTap': () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const OfflinePocketScreen()),
            ),
      },
      {
        'label': AppLocale.tr('Event', 'Events'),
        'fullTitle': AppLocale.tr('Kalender Event & Budaya', 'Culture Calendar'),
        'subtitle': AppLocale.tr(
          'Jadwal festival nagari, tradisi & acara wisata Sumbar',
          'Local village festivals & cultural events',
        ),
        'section': 'Budaya, Keamanan & Paspor',
        'icon': Icons.calendar_month_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_event.png',
        'iconColor': AppColors.terracotta,
        'bgColor': AppColors.coralTint,
        'onTap': _openKalenderBudayaModal,
      },
      {
        'label': AppLocale.tr('Paspor', 'Passport'),
        'fullTitle': AppLocale.tr('Paspor Digital Minang', 'Digital Passport'),
        'subtitle': AppLocale.tr(
          'Kumpulkan stempel kunjungan GPS & lencana penjelajah',
          'Collect GPS visit stamps & explorer badges',
        ),
        'section': 'Budaya, Keamanan & Paspor',
        'icon': Icons.badge_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_paspor.png',
        'iconColor': AppColors.forest,
        'bgColor': AppColors.sage,
        'onTap': _openDigitalPassportModal,
      },
      {
        'label': AppLocale.tr('Check-In', 'Check-In'),
        'fullTitle': AppLocale.tr('Check-In GPS & Challenge', 'GPS Check-In'),
        'subtitle': AppLocale.tr(
          'Check-in dalam radius lokasi wisata untuk kumpulkan XP & stempel',
          'Check in within destination GPS radius to earn XP & stamps',
        ),
        'section': 'Budaya, Keamanan & Paspor',
        'icon': Icons.where_to_vote_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_checkin.png',
        'iconColor': AppColors.success,
        'bgColor': AppColors.successBg,
        'onTap': () => _runWithAuthGuard(
              title: 'Masuk untuk Check-In GPS',
              description:
                  'Simpan stempel kunjungan, XP petualang, dan progres Challenge 10 Destinasi ke akunmu.',
              onAllowed: _openQrScannerModal,
            ),
      },
      {
        'label': AppLocale.tr('Usul', 'Suggest'),
        'fullTitle': AppLocale.tr('Usul Destinasi Baru', 'Suggest Destination'),
        'subtitle': AppLocale.tr(
          'Laporkan hidden gem Sumatera Barat ke Dispar Sumbar',
          'Submit a hidden gem to West Sumatra Tourism Board',
        ),
        'section': 'Budaya, Keamanan & Paspor',
        'icon': Icons.add_location_alt_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_usul.png',
        'iconColor': AppColors.warningDark,
        'bgColor': AppColors.warningBg,
        'onTap': _openUsulDestinasiModal,
      },
    ];
  }

  Widget _buildServiceCategoryIcon(
    Map<String, dynamic> item, {
    required double size,
  }) {
    final iconAsset = item['iconAsset'] as String?;
    final iconColor = (item['iconColor'] as Color?) ?? AppColors.forest;
    final bgColor = (item['bgColor'] as Color?) ?? AppColors.sage;

    Widget fallbackIcon() => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
          ),
          child: Icon(
            item['icon'] as IconData,
            size: size * 0.52,
            color: iconColor,
          ),
        );

    if (iconAsset == null || iconAsset.isEmpty) {
      return fallbackIcon();
    }

    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        iconAsset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => fallbackIcon(), cacheWidth: 800),
    );
  }

  void _openAllCategoriesPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (pageCtx) => AnimatedBuilder(
          animation: ApiConfig.authNotifier,
          builder: (pageCtx, _) {
            final allItems = _allServiceCategoryItems();
            final exploreItems = allItems
                .where((e) => e['section'] == 'Eksplorasi & Navigasi')
                .toList();
            final cultureItems = allItems
                .where((e) => e['section'] == 'Budaya, Keamanan & Paspor')
                .toList();
            return Scaffold(
          backgroundColor: AppColors.cream,
          appBar: AppBar(
            backgroundColor: AppColors.cream,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: AppColors.ink,
              ),
              onPressed: () => Navigator.pop(pageCtx),
            ),
            title: Text(
              AppLocale.tr('Semua Kategori Layanan', 'All Service Categories'),
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                letterSpacing: -0.3,
              ),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(
                height: 1,
                color: AppColors.warmBorder.withValues(alpha: 0.7),
              ),
            ),
          ),
          body: Stack(
            children: [
              // Pendar latar lembut agar efek kaca buram (frosted glass) terlihat hidup & hangat
              Positioned(
                top: -40,
                right: -50,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.sage.withValues(alpha: 0.75),
                        AppColors.sage.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 60,
                left: -60,
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.goldSoft.withValues(alpha: 0.28),
                        AppColors.goldSoft.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
                children: [
                  _buildAllCategorySection(
                    pageCtx: pageCtx,
                    title: AppLocale.tr(
                      'Eksplorasi & Navigasi',
                      'Explore & Navigation',
                    ),
                    items: exploreItems,
                  ),
                  const SizedBox(height: 22),
                  _buildAllCategorySection(
                    pageCtx: pageCtx,
                    title: AppLocale.tr(
                      'Budaya, Keamanan & Paspor',
                      'Culture, Safety & Passport',
                    ),
                    items: cultureItems,
                  ),
                ],
              ),
            ],
          ),
        );
          },
        ),
      ),
    );
  }

  Widget _buildAllCategorySection({
    required BuildContext pageCtx,
    required String title,
    required List<Map<String, dynamic>> items,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, right: 2, bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.sage.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${items.length} ${AppLocale.tr('Layanan', 'Services')}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.forest,
                  ),
                ),
              ),
            ],
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: items.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: 94,
          ),
          itemBuilder: (context, idx) {
            final item = items[idx];
            return ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      Navigator.pop(pageCtx);
                      (item['onTap'] as VoidCallback)();
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: 0.56),
                            AppColors.creamSubtle.withValues(alpha: 0.34),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.74),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.ink.withValues(alpha: 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              _buildServiceCategoryIcon(item, size: 40),
                              if (item['showDotBadge'] == true)
                                Positioned(
                                  key: item['badgeKey'] as Key?,
                                  top: -2,
                                  right: -3,
                                  child: Container(
                                    width: 9,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDC2626),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: AppColors.cream, width: 1.5),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item['label'] as String,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildServiceCategoryGrid() {
    final allItems = _allServiceCategoryItems();
    // 4 layanan utama (termasuk Kamus Minang agar selalu menonjol) + Lainnya -> semua memakai custom 3D icon WISGO
    final primaryFour = [
      allItems[0], // Wisata
      allItems[1], // Trip Go (ikon 3D baru)
      allItems[2], // Kamus Minang
      allItems[3], // Tur 360°
    ];
    final rowItems = <Map<String, dynamic>>[
      ...primaryFour,
      {
        'label': AppLocale.tr('Lainnya', 'More'),
        'icon': Icons.grid_view_rounded,
        'iconAsset': 'assets/images/ikon-kategori/cat_lainnya.png',
        'iconColor': AppColors.forest,
        'bgColor': AppColors.sage,
        'onTap': _openAllCategoriesPage,
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              AppLocale.tr('Kategori Layanan', 'Quick Services'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                letterSpacing: -0.3,
              ),
            ),
            Text(
              '${allItems.length} ${AppLocale.tr('Layanan', 'Services')}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(rowItems.length, (i) {
            final item = rowItems[i];
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i == rowItems.length - 1 ? 0 : 6),
                child: InkWell(
                  onTap: item['onTap'] as VoidCallback,
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                              width: 54,
                              height: 54,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Colors.white.withValues(alpha: 0.56),
                                    AppColors.creamSubtle.withValues(alpha: 0.38),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  width: 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.ink.withValues(alpha: 0.04),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: _buildServiceCategoryIcon(item, size: 36),
                            ),
                        ),
                            if (item['showDotBadge'] == true)
                              Positioned(
                                key: item['badgeKey'] as Key?,
                                top: -2,
                                right: -3,
                                child: Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDC2626),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: AppColors.cream, width: 1.5),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item['label'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  ApprovedDestinationAnnouncement _toAnnouncement(SavedDestinationModel d) {
    final ticketLabel =
        d.tariffs.isNotEmpty ? d.tariffs.first.official : 'Lihat Tarif Resmi';
    return ApprovedDestinationAnnouncement(
      id: 'live_new_${d.id}',
      destinationId: d.id,
      name: d.title,
      regency: d.region,
      provinceId: '13',
      provinceName: 'Sumatera Barat',
      category: d.natureType == 'ALL' ? 'Alam' : d.natureType,
      imageUrl: d.imageUrl,
      rating: d.rating,
      ticketLabel: ticketLabel,
      latitude: d.latitude ?? -0.9471,
      longitude: d.longitude ?? 100.4172,
      highlightNote: d.terrainNote.isNotEmpty
          ? d.terrainNote
          : 'Destinasi baru terverifikasi resmi oleh tim WISGO.',
      approvedBy: 'Admin Dispar Sumatera Barat',
      approvedAt: d.verifiedAt ?? DateTime.now(),
    );
  }

  Widget _buildNewlyAddedDestinationsCarousel() {
    final alertService = NewDestinationAlertService.instance;
    final List<ApprovedDestinationAnnouncement> items;
    if (_newDestinations.isNotEmpty) {
      items = _newDestinations.map(_toAnnouncement).toList();
    } else if (_hasSyncedNewDestinationsFromBackend) {
      items = const <ApprovedDestinationAnnouncement>[];
    } else {
      items = alertService.matchingAnnouncements();
    }
    if (items.isEmpty) return const SizedBox.shrink();

    SavedDestinationModel? resolveLiveModel(
      ApprovedDestinationAnnouncement ann,
    ) {
      for (final d in _newDestinations) {
        if (d.id == ann.destinationId) return d;
      }
      return _findSavedForAnnouncement(ann);
    }

    return NewlyAddedDestinationsSection(
      items: items,
      radiusKm: _activeDiscoveryRadiusKm,
      distanceKmResolver: (ann) {
        for (final d in _newDestinations) {
          if (d.id == ann.destinationId) return d.distanceKm;
        }
        return alertService.distanceFromCurrentUserKm(ann);
      },
      isSavedResolver: (ann) {
        final matched = resolveLiveModel(ann);
        return _savedIds.contains(matched?.id ?? ann.destinationId);
      },
      onToggleBookmark: (ann) {
        final matched = resolveLiveModel(ann);
        _toggleBookmark(matched?.id ?? ann.destinationId);
      },
      onTapDestination: (ann) {
        final matched = resolveLiveModel(ann);
        if (matched != null) {
          _openDestinationDetailModal(matched);
        } else {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => DestinationDetailScreen(
                destination: _destinationModelForAnnouncement(ann),
              ),
            ),
          );
        }
      },
    );
  }

  Widget _buildNearestRecommendationPair() {
    final nearest = List<SavedDestinationModel>.from(_destinations)
      ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    final topTwo = nearest.take(2).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                AppLocale.tr('Rekomendasi Terdekat', 'Nearby Picks'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppLocale.tr('GPS Aktif', 'GPS Active'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(width: 5),
                const CircleAvatar(
                  radius: 3.5,
                  backgroundColor: AppColors.success,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(topTwo.length, (i) {
            final place = topTwo[i];
            final isBookmarked = _savedIds.contains(place.id);
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i == 0 ? 10 : 0),
                child: ValueListenableBuilder<Map<String, DestinationClosureStatus>>(
                  valueListenable: DestinationClosureReportService.instance.closedDestinations,
                  builder: (context, closedMap, _) {
                    final isClosed = closedMap.containsKey(place.id);
                    final closure = closedMap[place.id];
                    return Material(
                      color: isClosed ? const Color(0xFFEDE9E3) : AppColors.bgCard,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          if (isClosed) {
                            _showDestinationClosedDialog(context, place, closure);
                          } else {
                            _openDestinationDetailModal(place);
                          }
                        },
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isClosed
                                  ? AppColors.terracotta.withValues(alpha: 0.60)
                                  : AppColors.warmBorder.withValues(alpha: 0.9),
                              width: isClosed ? 1.5 : 1.0,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                height: 118,
                                width: double.infinity,
                                child: ColorFiltered(
                                  colorFilter: isClosed
                                      ? const ColorFilter.matrix(<double>[
                                          0.2126, 0.7152, 0.0722, 0, 0,
                                          0.2126, 0.7152, 0.0722, 0, 0,
                                          0.2126, 0.7152, 0.0722, 0, 0,
                                          0,      0,      0,      1, 0,
                                        ])
                                      : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Container(color: AppColors.forest),
                                      WisgoDestinationImage(
                                        source: place.imageUrl,
                                        destinationId: place.id,
                                        destinationTitle: place.title,
                                        fit: BoxFit.cover,
                                        cacheWidth: 480,
                                        fallback: Image.asset(
                                          'assets/images/splash_bg_1.jpg',
                                          fit: BoxFit.cover, cacheWidth: 800),
                                      ),
                                      // Gradasi bawah halus untuk keterbacaan kategori tanpa stiker blok mencolok
                                      Positioned.fill(
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: [
                                                Colors.transparent,
                                                Colors.transparent,
                                                AppColors.ink.withValues(alpha: isClosed ? 0.75 : 0.58),
                                              ],
                                              stops: const [0.0, 0.52, 1.0],
                                            ),
                                          ),
                                        ),
                                      ),
                                      // Pill rating minimalis kiri atas / Badge DITUTUP
                                      Positioned(
                                        top: 8,
                                        left: 8,
                                        child: isClosed
                                            ? Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFDC2626),
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: const Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.block_rounded,
                                                      size: 10,
                                                      color: Colors.white,
                                                    ),
                                                    SizedBox(width: 3),
                                                    Text(
                                                      'DITUTUP',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.w800,
                                                        color: Colors.white,
                                                        letterSpacing: 0.3,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              )
                                            : Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: AppColors.ink.withValues(alpha: 0.54),
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    if (place.rating > 0 && place.reviewsCount > 0) ...[
                                                      const Icon(
                                                        Icons.star_rounded,
                                                        size: 12,
                                                        color: Color(0xFFF3C669),
                                                      ),
                                                      const SizedBox(width: 3),
                                                      Text(
                                                        place.rating.toStringAsFixed(1),
                                                        style: const TextStyle(
                                                          fontSize: 11,
                                                          fontWeight: FontWeight.w700,
                                                          color: Colors.white,
                                                          fontFeatures: [
                                                            FontFeature.tabularFigures(),
                                                          ],
                                                        ),
                                                      ),
                                                    ] else
                                                      const Text(
                                                        'Baru',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight: FontWeight.w700,
                                                          color: Colors.white,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                      ),
                                      // Tombol bookmark bundar bersih kanan atas
                                      Positioned(
                                        top: 8,
                                        right: 8,
                                        child: Material(
                                          color: Colors.white.withValues(alpha: 0.92),
                                          shape: const CircleBorder(),
                                          child: InkWell(
                                            onTap: () => _toggleBookmark(place.id),
                                            customBorder: const CircleBorder(),
                                            child: SizedBox(
                                              width: 28,
                                              height: 28,
                                              child: Icon(
                                                isBookmarked
                                                    ? Icons.bookmark_rounded
                                                    : Icons.bookmark_border_rounded,
                                                size: 15,
                                                color: isBookmarked
                                                    ? AppColors.terracotta
                                                    : AppColors.ink,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      // Label kategori minimalis di tepi bawah foto
                                      Positioned(
                                        bottom: 8,
                                        left: 10,
                                        right: 10,
                                        child: Text(
                                          place.natureType,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                            letterSpacing: 0.1,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(11, 10, 11, 11),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      height: 34,
                                      child: Text(
                                        place.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: isClosed ? const Color(0xFF555555) : AppColors.ink,
                                          height: 1.25,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${place.distanceKm.toStringAsFixed(place.distanceKm.truncateToDouble() == place.distanceKm ? 0 : 1)} km • ${place.region}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                              color: isClosed ? const Color(0xFF777777) : AppColors.muted,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          width: 24,
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: isClosed ? const Color(0xFFE5E7EB) : AppColors.sage,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 13,
                                            color: isClosed ? const Color(0xFF6B7280) : AppColors.forest,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildWeatherConditionCard() {
    return BerandaWeatherBmkgSection(
      onOpenSos: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const HazardSosScreen()),
        );
      },
    );
  }

  Widget _buildTahukahKamuCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFDF2EB),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFC85B2D).withValues(alpha: 0.22),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFC85B2D),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.lightbulb_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocale.tr('Tahukah Kamu?', 'Did You Know?'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  AppLocale.tr(
                    'Atap melengkung runcing Rumah Gadang melambangkan tanduk kerbau (Gonjong) serta filosofi Adat Basandi Syarak, Syarak Basandi Kitabullah.',
                    'The curved horn-shaped roof (Gonjong) of Rumah Gadang symbolizes buffalo horns and the Minangkabau philosophy of Adat Basandi Syarak, Syarak Basandi Kitabullah.',
                  ),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExploreView() {
    final filtered = _destinations.where((item) {
      final regMatch = matchesWisgoRegion(item, _currentExploreRegion);
      final typeMatch = matchesWisgoCategory(item, _currentExploreType);
      var searchMatch = true;
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final facs = item.facilities.join(' ').toLowerCase();
        final target =
            '${item.title} ${item.subRegion} ${item.region} ${item.categoryTag} ${item.natureType} $facs'
                .toLowerCase();
        searchMatch = target.contains(query);
      }
      return regMatch && typeMatch && searchMatch;
    }).toList();

    sortWisgoDestinations(filtered, _sortMode);

    final isExploreFiltering = _searchQuery.isNotEmpty ||
        _sortMode != 'default' ||
        _currentExploreRegion != 'ALL' ||
        _currentExploreType != 'ALL';

    String exploreListHeading =
        AppLocale.tr('Destinasi Wisata Pilihan', 'Featured Destinations');
    if (_searchQuery.isNotEmpty) {
      exploreListHeading = AppLocale.tr('Hasil Pencarian', 'Search Results');
    } else if (_sortMode == 'rating') {
      exploreListHeading =
          AppLocale.tr('Urutan Rating Tertinggi', 'Top Rated Destinations');
    } else if (_sortMode == 'distance') {
      exploreListHeading =
          AppLocale.tr('Urutan Jarak Terdekat', 'Nearest Destinations');
    } else if (_sortMode == 'name') {
      exploreListHeading =
          AppLocale.tr('Urutan Nama Destinasi (A–Z)', 'Alphabetical (A–Z)');
    }

    return Stack(
      children: [
        RefreshIndicator(
          color: AppColors.forest,
          backgroundColor: AppColors.cream,
          onRefresh: () => _refreshBerandaData(
            showFeedback: true,
            force: true,
            triggerPopup: true,
          ),
          child: CustomScrollView(
            controller: _safeExploreScrollController,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
            // Pinned Frosted Glass App Bar Header
            SliverAppBar(
              pinned: true,
              floating: false,
              elevation: 0,
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              automaticallyImplyLeading: false,
              toolbarHeight: 64,
              titleSpacing: 16,
              flexibleSpace: ClipRect(
                child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.cream.withValues(alpha: 0.82),
                      border: Border(
                        bottom: BorderSide(
                          color: AppColors.warmBorder.withValues(alpha: 0.70),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
              ),
              title: Row(
                children: [
                  // Logo Resmi WISGO (Transparan langsung menyatu di header)
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: Image.asset(
                      'assets/images/logo_primary.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.explore_rounded,
                        size: 22,
                        color: AppColors.forest,
                      ), cacheWidth: 800),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AppLocale.tr('Jelajah Sumbar', 'Explore Sumbar'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 1),
                        GestureDetector(
                          onTap: () =>
                              setState(() => _isOfflineMode = !_isOfflineMode),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: _isOfflineMode
                                      ? AppColors.terracotta
                                      : AppColors.success,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  _isOfflineMode
                                      ? AppLocale.tr(
                                          'Luring • ${_destinations.length} Destinasi',
                                          'Offline • ${_destinations.length} Destinations',
                                        )
                                      : AppLocale.tr(
                                          'Online • ${_destinations.length} Destinasi',
                                          'Online • ${_destinations.length} Destinations',
                                        ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _isOfflineMode
                                        ? AppColors.terracotta
                                        : AppColors.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 1. Siaga SOS (Check-In kini berada di Tab Bar bawah agar header lebih lega)
                  Tooltip(
                    message: 'Darurat SOS & Berita Bencana',
                    child: Material(
                      color: AppColors.dangerBg,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const HazardSosScreen(),
                          ),
                        ),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6.5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.danger
                                  .withValues(alpha: 0.28),
                            ),
                          ),
                          child: const Icon(
                            Icons.sos_rounded,
                            size: 15,
                            color: AppColors.danger,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),

                  // 3. Lonceng Pusat Notifikasi & Pengingat WISGO
                  Tooltip(
                    message: 'Pusat Notifikasi & Pengingat WISGO',
                    child: Material(
                      color: Colors.white,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: _openNotificationCenterModal,
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.warmBorder),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            clipBehavior: Clip.none,
                            children: [
                              const Icon(
                                Icons.notifications_none_rounded,
                                size: 19,
                                color: AppColors.ink,
                              ),
                              if (_unreadNotificationCount > 0)
                                Positioned(
                                  top: -2,
                                  right: -2,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.danger,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 1.3,
                                      ),
                                    ),
                                    constraints: const BoxConstraints(
                                      minWidth: 15,
                                      minHeight: 15,
                                    ),
                                    child: Text(
                                      '$_unreadNotificationCount',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Scrollable Header Content (User-Friendly, Clean & Uncluttered)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Search Bar + Tombol Urutkan (1 Baris Rapi)
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(color: AppColors.warmBorder),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.ink.withValues(alpha: 0.04),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: TextField(
                              controller: _searchController,
                              onChanged: (val) =>
                                  setState(() => _searchQuery = val.trim()),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: AppLocale.tr(
                                  'Cari destinasi, daerah, fasilitas...',
                                  'Search destinations, regions, facilities...',
                                ),
                                hintStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.muted.withValues(alpha: 0.7),
                                ),
                                prefixIcon: const Icon(
                                  Icons.search_rounded,
                                  size: 19,
                                  color: AppColors.muted,
                                ),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? GestureDetector(
                                        onTap: () {
                                          _searchController.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                        child: const Icon(
                                          Icons.close_rounded,
                                          size: 17,
                                          color: AppColors.muted,
                                        ),
                                      )
                                    : null,
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 11,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Tombol Urutkan (Buka Sheet Urutkan yang Ramah Pengguna)
                        Material(
                          color: _sortMode == 'default'
                              ? Colors.white
                              : AppColors.forest,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            onTap: _openSortBottomSheet,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              height: 43,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _sortMode == 'default'
                                      ? AppColors.warmBorder
                                      : AppColors.forest,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.ink.withValues(alpha: 0.04),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.swap_vert_rounded,
                                    size: 16,
                                    color: _sortMode == 'default'
                                        ? AppColors.forest
                                        : AppColors.cream,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _activeSortLabel,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: _sortMode == 'default'
                                          ? AppColors.ink
                                          : AppColors.cream,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Bagian Showcase Beranda (otomatis beralih ke mode hasil cari/urut saat user memilih Urutkan, Cari, atau Filter)
                    if (!isExploreFiltering) ...[
                      // 2. Hero Landmark Utama (Multi-Slide Interactive Slider)
                      _buildHeroLandmarkSlider(),
                      const SizedBox(height: 18),

                      // 3. Kategori Layanan (5 item rata penuh + Lainnya)
                      _buildServiceCategoryGrid(),
                      const SizedBox(height: 18),

                      // 4. Rekomendasi Terdekat (2 Kartu Sejajar)
                      _buildNearestRecommendationPair(),
                      const SizedBox(height: 18),

                      // 5. Kartu Cuaca & Kondisi Udara Gelap
                      _buildWeatherConditionCard(),
                      const SizedBox(height: 18),

                      // 5b. Baru Ditambahkan di Sekitarmu (<= 100 km, slider timbul otomatis)
                      _buildNewlyAddedDestinationsCarousel(),
                      const SizedBox(height: 20),
                    ],

                    // 6. Header Seksi Destinasi Wisata Pilihan / Hasil Urutan + Filter Wilayah & Kategori
                    Row(
                      key: _safeWisataSectionKey,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  exploreListHeading,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ),
                              if (isExploreFiltering) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '(${filtered.length})',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.forest,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isExploreFiltering)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _sortMode = 'default';
                                _searchQuery = '';
                                _searchController.clear();
                                _currentExploreRegion = 'ALL';
                                _currentExploreType = 'ALL';
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.sage,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.close_rounded,
                                    size: 13,
                                    color: AppColors.forest,
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'Reset',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.forest,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          Text(
                            '${filtered.length} ${AppLocale.tr('Lokasi', 'Places')}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // 7. Bar Filter Ringkas (Menggantikan 2 Slider Daerah & Kategori Bertumpuk)
                    _buildExploreFilterBar(),
                  ],
                ),
              ),
            ),

            // Scrollable Destination Feed
            if (filtered.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: Column(
                      children: [
                        Text(
                          AppLocale.tr(
                            'Belum ada destinasi untuk filter ${wisgoCategoryDisplayLabel(_currentExploreType)} di ${wisgoRegionDisplayLabel(_currentExploreRegion)}',
                            'No destinations found for ${wisgoCategoryDisplayLabel(_currentExploreType)} in ${wisgoRegionDisplayLabel(_currentExploreRegion)}',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppLocale.tr(
                            'Silakan pilih wilayah lain atau reset filter untuk melihat seluruh destinasi Sumbar.',
                            'Please select another region or reset filters to view all West Sumatra destinations.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () => setState(() {
                            _currentExploreRegion = 'ALL';
                            _currentExploreType = 'ALL';
                          }),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.forest,
                            foregroundColor: AppColors.cream,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            AppLocale.tr(
                              'Reset Filter Wilayah & Kategori',
                              'Reset Region & Category Filters',
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    mainAxisExtent: 254,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => _buildDestinationGridCard(
                      filtered[index],
                    ),
                    childCount:
                        (!isExploreFiltering && filtered.length > 4)
                        ? 4
                        : filtered.length,
                  ),
                ),
              ),
              if (filtered.length > 4 || !isExploreFiltering)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                    child: Center(
                      child: OutlinedButton.icon(
                        onPressed: () => _openAllDestinationsScreen(),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFFCF7),
                          foregroundColor: AppColors.forest,
                          side: const BorderSide(color: AppColors.sageBorder),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        icon: const Icon(
                          Icons.grid_view_rounded,
                          size: 16,
                          color: AppColors.forest,
                        ),
                        label: Text(
                          AppLocale.tr(
                            'Lihat Semua Destinasi (${kAllSumbarDestinations.length})',
                            'View All Destinations (${kAllSumbarDestinations.length})',
                          ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],

            // 8b. Berita Wisata & Info Jalur Sumbar (tepat di bawah Destinasi Wisata Pilihan)
            if (!isExploreFiltering)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                  child: SumbarNewsSection(
                    onOpenHazardSos: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const HazardSosScreen(),
                        ),
                      );
                    },
                  ),
                ),
              ),

            // 9. Kartu Budaya "Tahukah Kamu?" + Ruang Scroll Aman di atas FAB & Tab Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 168),
                child: _buildTahukahKamuCard(),
              ),
            ),
            ],
          ),
        ),

        // Floating Action Button Usul Wisata (Glassmorphic Hijau Tembus Pandang seperti sebelumnya)
        Positioned(
          bottom: MediaQuery.paddingOf(context).bottom + 78,
          right: 16,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: AppColors.forest.withValues(alpha: 0.24),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Material(
                  color: AppColors.forest.withValues(alpha: 0.78),
                  child: InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    onTap: _openUsulDestinasiModal,
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.30),
                          width: 1.1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.add_rounded,
                            size: 18,
                            color: AppColors.cream,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            AppLocale.tr('Usul Wisata', 'Suggest Spot'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.cream,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // NAVIGASI FITUR PINTAR INTEGRASI FE-1 & DETAIL MEDAN (LAYAR 01, 02, 03, 07)
  // ===========================================================================
  // ===========================================================================
  // VIEW 1: TAB PETA RUTE (NAVIGASI, RENCANA TRIP & PANTAU ROMBONGAN)
  // ===========================================================================
  /// Cocokkan nama destinasi Trip Go ke katalog destinasi live (untuk 360° & Ulasan terhubung)
  SavedDestinationModel _findDestinationForTrip(String destName) =>
      resolveTripDestination(destName, _destinations);

  /// Modal Panduan Trip Go Lengkap (1-8 Terpadu)
  void _openTripGoGuideModal() {
    showTripGoGuideSheet(context);
  }

  void _openOrganizerHubModal() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OpenTripOrganizerHubSheet(
        allTrips: _activeOpenTrips,
        destinations: _destinations,
        isOfflineMode: _isOfflineMode,
        onTripCreated: (newTrip) {
          setState(() {
            if (!_activeOpenTrips.any((t) => t.id == newTrip.id)) {
              _activeOpenTrips.insert(0, newTrip);
            }
          });
        },
        onTripsChanged: () {
          if (mounted) setState(() {});
          if (!_isOfflineMode && ApiConfig.isAuthenticated) {
            unawaited(_fetchOpenTripsFromBackend());
          }
        },
      ),
    );
  }

  Widget _buildOpenTripView() {
    final myOrganizerTrips =
        _activeOpenTrips.where((t) => t.isCreatedByCurrentUser).toList();
    final hasApprovedOrganizerTrip = myOrganizerTrips
        .any((t) => t.verificationStatus == TripVerificationStatus.approved);
    final hasPendingOrganizerTrip = myOrganizerTrips
        .any((t) => t.verificationStatus == TripVerificationStatus.pendingAdmin);

    final publicApprovedTrips = _activeOpenTrips
        .where((t) =>
            !t.isCreatedByCurrentUser &&
            t.verificationStatus == TripVerificationStatus.approved)
        .toList();

    final q = _tripGoSearchQuery.trim().toLowerCase();
    bool matchesTripFilter(OpenTripItem t) {
      final catMatch = _openTripFilterCategory == 'Semua' ||
          t.category.trim().toLowerCase() ==
              _openTripFilterCategory.trim().toLowerCase();
      if (!catMatch) return false;
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.singleDestination.toLowerCase().contains(q) ||
          t.organizer.name.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q);
    }

    final filteredMyTrips = myOrganizerTrips.where(matchesTripFilter).toList();
    final filteredTrips = publicApprovedTrips.where(matchesTripFilter).toList();

    return Stack(
      children: [
        // Scrollable Body: Header Trip Go ikut ter-scroll agar tagline tidak tetap & memotong card
        RefreshIndicator(
          color: AppColors.forest,
          onRefresh: () => _fetchOpenTripsFromBackend(showFeedback: true),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 116),
            children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              decoration: BoxDecoration(
                color: AppColors.bgCard,
                border: const Border(
                  bottom: BorderSide(color: AppColors.warmBorder),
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Trip Go',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Tooltip(
                            message: AppLocale.tr(
                              'Baca Panduan Trip Go (1–8)',
                              'Read Trip Go Guide (1–8)',
                            ),
                            child: InkWell(
                              mouseCursor: SystemMouseCursors.click,
                              onTap: _openTripGoGuideModal,
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.creamSubtle,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: AppColors.warmBorder),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.menu_book_rounded,
                                      size: 14,
                                      color: AppColors.forest,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      AppLocale.tr('Panduan', 'Guide'),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.forest,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.sage,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: AppColors.sageBorder),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: AppColors.success,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  AppLocale.tr(
                                    '${publicApprovedTrips.length} Aktif',
                                    '${publicApprovedTrips.length} Active',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.forest,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    AppLocale.tr(
                      'Jelajahi destinasi impian bareng teman baru & pemandu lokal berlisensi — aman, terarah, dan seru!',
                      'Explore dream destinations with new friends & licensed local guides — safe, guided, and fun!',
                    ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.muted,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Pencarian Trip Go Modern
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppColors.bgCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.warmBorder),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.ink.withValues(alpha: 0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: TextField(
                      onChanged: (val) => setState(() => _tripGoSearchQuery = val),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.ink,
                      ),
                      decoration: InputDecoration(
                        hintText: AppLocale.tr(
                          'Cari Trip Go, destinasi, atau pemandu…',
                          'Search Trip Go, destinations, or guides…',
                        ),
                        hintStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          color: AppColors.muted,
                        ),
                        prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.forest),
                        suffixIcon: _tripGoSearchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.muted),
                                onPressed: () => setState(() => _tripGoSearchQuery = ''),
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                  ),

                  // Filter Kategori Perjalanan Terstruktur (Dinamis BE-2 + 5 Kluster Fallback)
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: <String>['Semua', ..._openTripCategories].map((category) {
                        final isSelected = _openTripFilterCategory.trim().toLowerCase() ==
                            category.trim().toLowerCase();
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            selected: isSelected,
                            label: Text(
                              AppLocale.translateCategory(category),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isSelected ? Colors.white : AppColors.forest,
                              ),
                            ),
                            backgroundColor: Colors.white,
                            selectedColor: AppColors.forest,
                            checkmarkColor: Colors.white,
                            side: BorderSide(
                              color: isSelected ? AppColors.forest : AppColors.sageBorder,
                            ),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                            onSelected: (val) {
                              setState(() {
                                _openTripFilterCategory = category;
                              });
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 1. Prioritas Penyelenggara: OPEN TRIP SAYA (Card sama + tombol Edit Open Trip)
                  if (filteredMyTrips.isNotEmpty) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          width: 4,
                          height: 16,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: AppColors.forest,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            AppLocale.tr(
                              'OPEN TRIP SAYA (${filteredMyTrips.length})',
                              'MY OPEN TRIPS (${filteredMyTrips.length})',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                              letterSpacing: 0.15,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: _openOrganizerHubModal,
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.sage,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: AppColors.sageBorder),
                            ),
                            child: Text(
                              AppLocale.tr(
                                'Prioritas Penyelenggara',
                                'Organizer Priority',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...filteredMyTrips.map((trip) {
                      return OpenTripCard(
                        trip: trip,
                        isOrganizerView: true,
                        isOfflineMode: _isOfflineMode,
                        onTripEdited: (updated) {
                          setState(() {
                            final idx = _activeOpenTrips
                                .indexWhere((t) => t.id == updated.id);
                            if (idx != -1) {
                              _activeOpenTrips[idx] = updated;
                            }
                          });
                          _syncReadinessReminderNotifications();
                        },
                        onTripUpdated: () {
                          _syncReadinessReminderNotifications();
                          if (!_isOfflineMode) {
                            unawaited(_fetchOpenTripsFromBackend());
                          }
                          if (mounted) setState(() {});
                        },
                        onTripDeleted: (deletedId) {
                          setState(() {
                            _activeOpenTrips.removeWhere((t) => t.id == deletedId);
                          });
                        },
                        onSimulateAdminApprove: (kDebugMode && _isOfflineMode)
                            ? () {
                                setState(() {
                                  trip.verificationStatus =
                                      TripVerificationStatus.approved;
                                });
                                OrganizerNotificationBridge.emit(
                                  tripId: trip.id,
                                  tripTitle: trip.title,
                                  approved: true,
                                );
                                _syncReadinessReminderNotifications();
                              }
                            : null,
                        onOpenDestination360: () {
                          final matched =
                              _findDestinationForTrip(trip.singleDestination);
                          _open360AndDenahModal(matched);
                        },
                        onOpenDestinationReviews: () {
                          final matched =
                              _findDestinationForTrip(trip.singleDestination);
                          _openDestinationDetailModal(matched, initialSection: 2);
                        },
                      );
                    }),
                    const SizedBox(height: 8),
                  ],

                  // 2. Daftar Kartu Open Trip Terbuka (Peserta / Wisatawan)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 4,
                        height: 16,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: AppColors.brush,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          AppLocale.tr(
                            'Jadwal Trip Go Terbuka (${filteredTrips.length})',
                            'Open Trip Go Schedules (${filteredTrips.length})',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                            letterSpacing: -0.15,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.creamSubtle,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.warmBorder),
                        ),
                        child: Text(
                          AppLocale.tr('1 Destinasi Tunggal', 'Single Destination'),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (filteredTrips.isEmpty)
                    Builder(
                      builder: (context) {
                        if (_openTripServiceError != null &&
                            _activeOpenTrips.isEmpty) {
                          return WisgoStatusNoticeCard(
                            variant: _isOpenTripMaintenance
                                ? WisgoNoticeVariant.maintenance
                                : WisgoNoticeVariant.warning,
                            title: _isOpenTripMaintenance
                                ? AppLocale.tr(
                                    'Trip Go Sedang Dalam Perbaikan',
                                    'Trip Go Under Maintenance',
                                  )
                                : AppLocale.tr(
                                    'Layanan Trip Go Belum Terjangkau',
                                    'Trip Go Service Unreachable',
                                  ),
                            message: _openTripServiceError!,
                            primaryActionLabel: AppLocale.tr('Coba Lagi', 'Retry'),
                            onPrimaryAction: () =>
                                _fetchOpenTripsFromBackend(showFeedback: true),
                            secondaryActionLabel: AppLocale.tr('Detail Info', 'Details'),
                            onSecondaryAction: () =>
                                _maybeShowTripGoStatusPopup(force: true),
                          );
                        }
                        final hasActiveFilter =
                            _openTripFilterCategory != 'Semua' ||
                                _tripGoSearchQuery.trim().isNotEmpty;
                        if (_activeOpenTrips.isEmpty) {
                          return WisgoStatusNoticeCard(
                            variant: WisgoNoticeVariant.empty,
                            badgeLabel: AppLocale.tr('Belum Ada Jadwal', 'No Schedules Yet'),
                            icon: Icons.hiking_rounded,
                            title: AppLocale.tr(
                              'Belum Ada Trip Go Tersedia',
                              'No Trip Go Available Yet',
                            ),
                            message: AppLocale.tr(
                              'Saat ini belum ada jadwal Trip Go yang dibuka. Anda bisa memuat ulang atau membuka jadwal baru melalui tombol Buat Trip Go.',
                              'There are currently no open Trip Go schedules. You can refresh or host a new trip using the Create Trip Go button.',
                            ),
                            primaryActionLabel: AppLocale.tr('Muat Ulang', 'Refresh'),
                            onPrimaryAction: () =>
                                _fetchOpenTripsFromBackend(showFeedback: true),
                            secondaryActionLabel: AppLocale.tr('Lihat Info', 'View Info'),
                            onSecondaryAction: () =>
                                _maybeShowTripGoStatusPopup(force: true),
                          );
                        }
                        return WisgoStatusNoticeCard(
                          variant: WisgoNoticeVariant.empty,
                          badgeLabel: AppLocale.tr('Tidak Ditemukan', 'Not Found'),
                          icon: Icons.search_off_rounded,
                          title: AppLocale.tr('Trip Go Tidak Ditemukan', 'No Trip Go Found'),
                          message: hasActiveFilter
                              ? AppLocale.tr(
                                  'Tidak ada jadwal Trip Go yang cocok dengan filter atau kata kunci pencarian Anda.',
                                  'No Trip Go schedules match your current filter or search keyword.',
                                )
                              : AppLocale.tr(
                                  'Belum ada Trip Go tersedia untuk kategori ini.',
                                  'No Trip Go schedules available for this category yet.',
                                ),
                          primaryActionLabel: hasActiveFilter
                              ? AppLocale.tr('Reset Filter', 'Reset Filters')
                              : AppLocale.tr('Muat Ulang', 'Refresh'),
                          onPrimaryAction: hasActiveFilter
                              ? () => setState(() {
                                    _openTripFilterCategory = 'Semua';
                                    _tripGoSearchQuery = '';
                                  })
                              : () => _fetchOpenTripsFromBackend(
                                    showFeedback: true,
                                  ),
                        );
                      },
                    )
                  else
                    for (int i = 0; i < filteredTrips.length; i += 2)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: OpenTripCard(
                                trip: filteredTrips[i],
                                isOrganizerView: false,
                                isOfflineMode: _isOfflineMode,
                                onTripUpdated: () {
                                  _syncReadinessReminderNotifications();
                                  if (!_isOfflineMode) {
                                    unawaited(_fetchOpenTripsFromBackend());
                                  }
                                  if (mounted) setState(() {});
                                },
                                onTripDeleted: (deletedId) {
                                  setState(() {
                                    _activeOpenTrips.removeWhere(
                                      (t) => t.id == deletedId,
                                    );
                                  });
                                },
                                onOpenDestination360: () {
                                  final matched = _findDestinationForTrip(
                                    filteredTrips[i].singleDestination,
                                  );
                                  _open360AndDenahModal(matched);
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: i + 1 < filteredTrips.length
                                  ? OpenTripCard(
                                      trip: filteredTrips[i + 1],
                                      isOrganizerView: false,
                                      isOfflineMode: _isOfflineMode,
                                      onTripUpdated: () {
                                        _syncReadinessReminderNotifications();
                                        if (!_isOfflineMode) {
                                          unawaited(
                                            _fetchOpenTripsFromBackend(),
                                          );
                                        }
                                        if (mounted) setState(() {});
                                      },
                                      onTripDeleted: (deletedId) {
                                        setState(() {
                                          _activeOpenTrips.removeWhere(
                                            (t) => t.id == deletedId,
                                          );
                                        });
                                      },
                                      onOpenDestination360: () {
                                        final matched = _findDestinationForTrip(
                                          filteredTrips[i + 1]
                                              .singleDestination,
                                        );
                                        _open360AndDenahModal(matched);
                                      },
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 88),
                ],
              ),
            ),
          ],
          ),
        ),

        // Floating Action Button "+ Open Trip" (seragam 1:1 dengan "+ Usul Wisata" di Beranda)
        Positioned(
          bottom: MediaQuery.paddingOf(context).bottom + 78,
          right: 16,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: AppColors.forest.withValues(alpha: 0.24),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Material(
                  color: AppColors.forest.withValues(alpha: 0.78),
                  child: InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    onTap: _openOrganizerHubModal,
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.30),
                          width: 1.1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.add_rounded,
                            size: 18,
                            color: AppColors.cream,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            hasApprovedOrganizerTrip
                                ? 'Open Trip (${myOrganizerTrips.length})'
                                : (hasPendingOrganizerTrip
                                    ? 'Open Trip (Pending)'
                                    : 'Open Trip'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.cream,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ),
          ),
        ),
      ],
    );
  }

  // Modal: Destinasi Tersimpan (Dibuka lewat icon simpan di header Beranda)
  void _openSavedPlacesModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final isAuthed = ApiConfig.isAuthenticated;
            final savedPlaces = isAuthed
                ? _destinations
                    .where((d) => _savedIds.contains(d.id))
                    .toList()
                : <SavedDestinationModel>[];

            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              decoration: const BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    decoration: BoxDecoration(
                      color: AppColors.warmBorder,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isAuthed
                                    ? AppLocale.tr('TERSINKRONISASI CLOUD', 'CLOUD SYNCED')
                                    : AppLocale.tr('AKUN BELUM MASUK', 'NOT SIGNED IN'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.1,
                                  color: AppColors.brush,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isAuthed
                                    ? AppLocale.tr(
                                        'Destinasi Tersimpan (${savedPlaces.length})',
                                        'Saved Destinations (${savedPlaces.length})',
                                      )
                                    : AppLocale.tr('Destinasi Tersimpan', 'Saved Destinations'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () => Navigator.pop(ctx),
                            child: const Icon(Icons.close_rounded, size: 22, color: AppColors.muted),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isAuthed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                      child: InkWell(
                        key: const Key('btn_sync_saved_places'),
                        onTap: () async {
                          await _fetchSavedPlacesFromBackend(showFeedback: true);
                          if (context.mounted) setModalState(() {});
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.sage,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.sageBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cloud_done_rounded,
                                size: 16,
                                color: AppColors.forest,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  AppLocale.tr(
                                    'Tersinkronisasi ke cloud (${ApiConfig.currentUserName})',
                                    'Synced to cloud (${ApiConfig.currentUserName})',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.forest,
                                  ),
                                ),
                              ),
                              const Icon(Icons.refresh_rounded, size: 14, color: AppColors.forest),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const Divider(height: 1, color: AppColors.warmBorder),
                  Expanded(
                    child: !isAuthed
                        ? Center(
                            key: const Key('saved_places_guest_locked'),
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(24),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: AppColors.sageBorder),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 58,
                                      height: 58,
                                      decoration: BoxDecoration(
                                        color: AppColors.sage,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: AppColors.sageBorder),
                                      ),
                                      child: const Icon(
                                        Icons.lock_outline_rounded,
                                        size: 28,
                                        color: AppColors.forest,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      AppLocale.tr(
                                        'Simpan Destinasi Favorit Anda',
                                        'Save Your Favorite Destinations',
                                      ),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      AppLocale.tr(
                                        'Masuk dengan akun WhatsApp untuk menyimpan dan melihat daftar destinasi favorit Anda. Data tersimpan tetap aman di cloud meskipun Anda keluar akun.',
                                        'Sign in with WhatsApp to save and view your favorite destinations. Your bookmarks stay safely synced in the cloud even after signing out.',
                                      ),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        height: 1.5,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton.icon(
                                        key: const Key('btn_saved_modal_login'),
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute<void>(
                                              builder: (_) => const LoginScreen(),
                                            ),
                                          );
                                        },
                                        icon: const Icon(Icons.login_rounded, size: 18),
                                        label: Text(
                                          AppLocale.tr(
                                            'Masuk dengan WhatsApp',
                                            'Sign In with WhatsApp',
                                          ),
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.forest,
                                          foregroundColor: AppColors.cream,
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(vertical: 13),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(14),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        : savedPlaces.isEmpty
                            ? Center(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(24),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(24),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(color: AppColors.sageBorder),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.bookmark_border_rounded,
                                          size: 44,
                                          color: AppColors.forest,
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          AppLocale.tr(
                                            'Belum Ada Destinasi Disimpan',
                                            'No Saved Destinations Yet',
                                          ),
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          AppLocale.tr(
                                            'Ketuk ikon bookmark pada destinasi wisata Sumbar untuk menyimpannya ke akun cloud Anda.',
                                            'Tap the bookmark icon on any West Sumatra destination to save it to your cloud account.',
                                          ),
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            height: 1.45,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        ElevatedButton(
                                          onPressed: () => Navigator.pop(ctx),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppColors.forest,
                                            foregroundColor: AppColors.cream,
                                            elevation: 0,
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                          ),
                                          child: Text(
                                            AppLocale.tr(
                                              'Jelajahi Destinasi',
                                              'Explore Destinations',
                                            ),
                                            style: const TextStyle(fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.all(16),
                                itemCount: savedPlaces.length,
                                itemBuilder: (context, idx) {
                                  final place = savedPlaces[idx];
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 14),
                                    child: _buildDestinationCard(
                                      place,
                                      isSavedContext: true,
                                      onBookmarkChanged: () => setModalState(() {}),
                                    ),
                                  );
                                },
                              ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // Data Master: Kalender Acara & Festival Budaya Minang
  static final List<Map<String, dynamic>> budayaFestivals = [
    {
      'id': 'ev_harau',
      'title': 'Festival Pasa Harau 2026',
      'date': '18 – 20 Desember 2026',
      'time': '08:00 – 22:00 WIB',
      'location': 'Lembah Harau, Kab. Lima Puluh Kota',
      'venue': 'Area Terbuka Tebing Granit Lembah Harau',
      'desc': 'Pagelaran akbar seni adat, randai tradisional, musik saluang, & kuliner nagari di bawah tebing granit.',
      'badge': 'Festival Adat Resmi',
      'badgeColor': 0xFF5A3E85,
      'badgeBg': 0xFFF3EDFA,
      'lat': -0.1008,
      'lng': 100.6728,
      'gpsCoordinate': '-0.1008, 100.6728',
      'imageUrl': 'https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?w=800',
      'longDesc': 'Festival Pasa Harau adalah perayaan kebudayaan tahunan Minangkabau terbesar di Lembah Harau. Diapit tebing granit raksasa setinggi 100-300 meter, festival ini menampilkan teater tradisional Randai, pertunjukan musik Saluang & Gandang Tambua, pameran kuliner legendaris 50 Kota, serta pergelaran busana tenun songket khas Luak Limopuluah.',
      'rundown': [
        'Hari 1: Pawai Budaya Adat 100 Gandang & Pembukaan Resmi Nagari',
        'Hari 2: Randai Semalam Suntuk, Pasar Kuliner Tradisional, & Lomba Pacu Terbang Itik',
        'Hari 3: Pentas Musik Etnik Kontemporer & Ritual Syukur Nagari Harau',
      ],
      'tips': 'Gunakan pakaian sopan, kenakan alas kaki nyaman untuk area berumput, dan siapkan kantong sampah pribadi demi menjaga keasrian lembah.',
    },
    {
      'id': 'ev_pacu_jawi',
      'title': 'Pacu Jawi Tradisional Luhak Nan Tuo',
      'date': 'Setiap Sabtu (Pukul 09:00 WIB)',
      'time': '09:00 – 16:30 WIB',
      'location': 'Kec. Pariangan, Kab. Tanah Datar',
      'venue': 'Sawah Basah Nagari Pariangan (Desa Terindah)',
      'desc': 'Balapan sepasang sapi di sawah basah berlumpur khas Minangkabau sebagai perayaan syukur panen padi nagari.',
      'badge': 'Warisan Budaya',
      'badgeColor': 0xFF1E5B82,
      'badgeBg': 0xFFE8F1F8,
      'lat': -0.4469,
      'lng': 100.4939,
      'gpsCoordinate': '-0.4469, 100.4939',
      'imageUrl': 'https://images.unsplash.com/photo-1544620347-c4fd4a3d5957?w=800',
      'longDesc': 'Pacu Jawi adalah tradisi permainan anak nagari turun-temurun di Tanah Datar yang digelar seusai panen padi. Seorang joki berdiri di atas bajak bambu dan memegang ekor sepasang sapi sambil meluncur kencang di hamparan sawah basah berlumpur. Tradisi ini menilai ketangkasan, kekompakan lari sapi lurus, dan nilai jual sapi bibit unggul.',
      'rundown': [
        '09:00 - 10:00: Pawai Sapi Hias Khas Luhak Nan Tuo',
        '10:30 - 12:30: Babak Pertama Pacu Jawi Sawah Berlumpur',
        '12:30 - 13:30: Makan Bajamba di Dangau Sawah Bersama Warga',
        '13:30 - 16:30: Babak Utama & Penilaian Ketangkasan Joki',
      ],
      'tips': 'Bawa baju ganti dan pelindung kamera dari cipratan lumpur basah. Jangan berdiri terlalu dekat dengan jalur lintasan sapi demi keselamatan.',
    },
    {
      'id': 'ev_maninjau',
      'title': 'Festival Pesona Danau Maninjau',
      'date': '24 – 26 Desember 2026',
      'time': '08:30 – 18:00 WIB',
      'location': 'Kelok 44 & Tepian Danau, Agam',
      'venue': 'Puncak Lawang (Take-off) & Muko-Muko Maninjau',
      'desc': 'Kejuaraan paralayang internasional dari puncak Lawang, pameran kriya perak, & santap rinuak segar.',
      'badge': 'Agenda Tahunan',
      'badgeColor': 0xFF15803D,
      'badgeBg': 0xFFDCFCE7,
      'lat': -0.2933,
      'lng': 100.1989,
      'gpsCoordinate': '-0.2933, 100.1989',
      'imageUrl': 'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?w=800',
      'longDesc': 'Festival tahunan kebanggaan Ranah Agam yang memadukan keindahan lanskap kaldera purba Danau Maninjau dengan atraksi kedirgantaraan dunia. Puluhan atlet paralayang terbang dari tebing Puncak Lawang menyuguhkan pemandangan spektakuler di atas Kelok 44, berpadu dengan kuliner khas ikan rinuak dan pameran kerajinan perak Koto Gadang.',
      'rundown': [
        'Hari 1: Kejuaraan Internasional Paralayang Puncak Lawang - Danau Maninjau',
        'Hari 2: Lomba Dayung Sampan Tradisional & Pesta Kuliner Olahan Rinuak',
        'Hari 3: Parade Musik Akustik Danau & Pagelaran Seni Tari Piring',
      ],
      'tips': 'Udara di Puncak Lawang berkabut dan sejuk, kenakan jaket hangat. Patuhi rambu jalan menurun saat melewati Kelok 44.',
    },
    {
      'id': 'ev_tabuik',
      'title': 'Pesta Budaya Tabuik Pariaman',
      'date': '10 Muharram (Puncak Hoyak Tabuik)',
      'time': '06:00 – 18:30 WIB',
      'location': 'Pantai Gandoriah, Kota Pariaman',
      'venue': 'Lapangan Merdeka & Pesisir Pantai Gandoriah',
      'desc': 'Prosesi kultural pengusungan Tabuik raksasa nan megah hingga pembuangan ke laut diiringi tambua tasa membahana.',
      'badge': 'Karnaval Akbar',
      'badgeColor': 0xFFC2410C,
      'badgeBg': 0xFFFFEDD5,
      'lat': -0.6272,
      'lng': 100.1192,
      'gpsCoordinate': '-0.6272, 100.1192',
      'imageUrl': 'https://images.unsplash.com/photo-1533174072545-7a4b6ad7a6c3?w=800',
      'longDesc': 'Pesta Budaya Tabuik adalah tradisi kolosal spektakuler masyarakat pesisir Pariaman. Dua menara Tabuik (Tabuik Pasa & Tabuik Subarang) setinggi 12 meter berornamen burung Buraq diarak ribuan warga diiringi dentuman ratusan Gandang Tambua Tasa, diakhiri ritual Hoyak Tabuik menuju laut lepas saat matahari terbenam.',
      'rundown': [
        '06:00 - 09:00: Ritual Maarak Jari-jari & Saroban',
        '10:00 - 14:00: Tabuik Naiak Pangkek di Lapangan Merdeka',
        '14:30 - 17:30: Hoyak Tabuik kolosal menuju pesisir Pantai Gandoriah',
        '18:00 - 18:30: Prosesi pelarungan Tabuik ke Samudera Hindia diiringi doa bersama',
      ],
      'tips': 'Suasana sangat padat dan meriah; simpan barang berharga di tas dada, gunakan topi dan tabir surya di area pantai.',
    },
    {
      'id': 'ev_batagak',
      'title': 'Batagak Panghulu & Alek Nagari',
      'date': 'Jadwal Adat Nagari',
      'time': '09:00 – 17:00 WIB',
      'location': 'Balai Adat Koto Gadang',
      'venue': 'Medan Nan Bapaneh & Rumah Gadang Suku',
      'desc': 'Upacara sakral pengangkatan Datuak Datuak pemangku adat suku Minangkabau dengan jamuan bajamba adat.',
      'badge': 'Hukum Adat',
      'badgeColor': 0xFF4338CA,
      'badgeBg': 0xFFEEF2FF,
      'lat': -0.3201,
      'lng': 100.3546,
      'gpsCoordinate': '-0.3201, 100.3546',
      'imageUrl': 'https://images.unsplash.com/photo-1514565131-fce0801e5785?w=800',
      'longDesc': 'Batagak Panghulu adalah musyawarah dan prosesi sakral penobatan gelar kepemimpinan adat (Datuak) bagi pewaris suku menurut garis keturunan matrilineal. Acara ini diiringi pidato adat Pasambahan penuh pepatah petitih tingkat tinggi, penyembelihan kerbau, dan tradisi Makan Bajamba bersama ribuan anak nagari.',
      'rundown': [
        '09:00 - 11:00: Sidang Kerapatan Adat Nagari (KAN) & Pidato Pasambahan',
        '11:00 - 12:30: Pemasangan Saluak & Keris Pusaka Pemangku Adat',
        '12:30 - 14:30: Makan Bajamba Adat di Rumah Gadang',
        '14:30 - 17:00: Arak-arakan Penghulu Keliling Nagari Koto Gadang',
      ],
      'tips': 'Wajib mengenakan pakaian sopan dan tertutup. Hormati prosesi sakral dan ikuti arahan tetua adat saat jamuan berlangsung.',
    },
  ];

  static List<Map<String, dynamic>> get _budayaFestivals => budayaFestivals;

  void _toggleFestivalReminder(Map<String, dynamic> ev) {
    setState(() {
      final id = ev['id'] as String;
      if (_remindedFestivalIds.contains(id)) {
        _remindedFestivalIds.remove(id);
      } else {
        _remindedFestivalIds.add(id);
        _appNotifications.insert(0, {
          'id': 'notif_${DateTime.now().millisecondsSinceEpoch}',
          'title': 'Pengingat Aktif: ${ev['title']}',
          'message': 'Jadwal acara ${ev['date']} di ${ev['location']} telah dipasang. Ketuk untuk panduan rute GPS.',
          'time': 'Baru saja',
          'isRead': false,
          'type': 'festival',
          'eventId': ev['id'],
        });
      }
    });
    final isReminded = _remindedFestivalIds.contains(ev['id']);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isReminded
              ? 'Pengingat aktif! Notifikasi pengingat untuk ${ev['title']} telah dijadwalkan.'
              : 'Pengingat untuk ${ev['title']} telah dinonaktifkan.',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        backgroundColor: isReminded ? AppColors.forest : AppColors.ink,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // Modal: Kalender Acara & Festival Budaya Minang (Dibuka lewat icon kalender di header Beranda)
  void _openKalenderBudayaModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => CulturalCalendarSheet(
        festivals: _budayaFestivals,
        remindedIds: _remindedFestivalIds,
        onSelectEvent: _openFestivalDetailModal,
        onToggleReminder: _toggleFestivalReminder,
      ),
    );
  }

  // Modal: Detail Festival Budaya (Deskripsi lengkap, navigasi GPS, dan toggle pengingat)
  void _openFestivalDetailModal(Map<String, dynamic> ev) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDetailState) {
            final isReminded = _remindedFestivalIds.contains(ev['id']);
            final badgeColor = Color(ev['badgeColor'] as int? ?? 0xFF5A3E85);
            final badgeBg = Color(ev['badgeBg'] as int? ?? 0xFFF3EDFA);
            final rundown = ev['rundown'] as List<String>? ?? [];

            return Container(
              height: MediaQuery.of(context).size.height * 0.92,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                children: [
                  // Handle Bar
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    decoration: BoxDecoration(
                      color: AppColors.warmBorder,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  // Modal Top Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: badgeBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                ev['badge'] as String,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: badgeColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Detail Acara Budaya',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: const Icon(Icons.close_rounded, size: 22, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: AppColors.warmBorder),

                  // Scrollable Body
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                      children: [
                        // Judul Festival
                        Text(
                          ev['title'] as String,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Jadwal & Waktu Info Chips
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppColors.creamSubtle,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.warmBorder),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.calendar_month_rounded, size: 13, color: AppColors.forest),
                                  const SizedBox(width: 5),
                                  Text(
                                    ev['date'] as String,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.forest,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppColors.creamSubtle,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.warmBorder),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.access_time_rounded, size: 13, color: AppColors.muted),
                                  const SizedBox(width: 5),
                                  Text(
                                    ev['time'] as String? ?? '08:00 WIB',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // KARTU LOKASI & GPS INTERAKTIF
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF7FBF8),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.forest.withValues(alpha: 0.35)),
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
                                      color: AppColors.forest,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(Icons.location_on_rounded, size: 18, color: Colors.white),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ev['location'] as String,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          ev['venue'] as String? ?? 'Sumatera Barat',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColors.sageBorder),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.my_location_rounded, size: 13, color: AppColors.forest),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Titik GPS: ${ev['gpsCoordinate']}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: [FontFeature.tabularFigures()],
                                          color: AppColors.forest,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              // Tombol Langsung Arahkan ke GPS
                              SizedBox(
                                width: double.infinity,
                                height: 42,
                                child: ElevatedButton.icon(
                                  onPressed: () {
                                    _navigateToGpsLocation(ev);
                                  },
                                  icon: const Icon(Icons.near_me_rounded, size: 16),
                                  label: const Text(
                                    'Arahkan ke Lokasi GPS',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.forest,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // DESKRIPSI KEBUDAYAAN
                        const Text(
                          'Tentang Acara & Nilai Budaya',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          ev['longDesc'] as String? ?? ev['desc'] as String,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.ink,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // SUSUNAN ACARA / AGENDA
                        if (rundown.isNotEmpty) ...[
                          const Text(
                            'Rangkaian Acara Utama',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...rundown.map((item) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      margin: const EdgeInsets.only(top: 6, right: 8),
                                      decoration: const BoxDecoration(
                                        color: AppColors.brush,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        item,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.ink,
                                          height: 1.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )),
                          const SizedBox(height: 14),
                        ],

                        // PANDUAN & TATA KRAMA NAGARI
                        if (ev['tips'] != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.warningBg.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.warning),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Tata Krama & Tips Kunjungan Nagari',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.warningDark,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        ev['tips'] as String,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.warningDark,
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // TOMBOL PENGINGAT / NOTIFIKASI ACARA
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.creamSubtle,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.warmBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    isReminded ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
                                    size: 18,
                                    color: isReminded ? AppColors.success : AppColors.ink,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isReminded ? 'Pengingat Festival Aktif' : 'Pasang Pengingat Acara',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: isReminded ? AppColors.success : AppColors.ink,
                                          ),
                                        ),
                                        Text(
                                          isReminded
                                              ? 'Anda akan menerima notifikasi otomatis di hari acara.'
                                              : 'Dapatkan pemberitahuan otomatis saat mendekati jadwal festival.',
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
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                height: 40,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    _toggleFestivalReminder(ev);
                                    setDetailState(() {});
                                  },
                                  icon: Icon(
                                    isReminded ? Icons.check_circle_rounded : Icons.add_alert_rounded,
                                    size: 16,
                                    color: isReminded ? AppColors.success : AppColors.forest,
                                  ),
                                  label: Text(
                                    isReminded ? 'Pengingat Aktif (Ketuk untuk Batalkan)' : 'Aktifkan Pengingat Acara',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: isReminded ? AppColors.success : AppColors.forest,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(
                                      color: isReminded ? AppColors.success : AppColors.forest,
                                      width: 1.2,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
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
                ],
              ),
            );
          },
        );
      },
    );
  }

  // Navigasi GPS: Dialog Arahkan Langsung ke GPS / Peta WisGo
  void _navigateToGpsLocation(Map<String, dynamic> ev) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppColors.warmBorder,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.forest.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.near_me_rounded, size: 20, color: AppColors.forest),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Navigasi Langsung ke GPS',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          ev['location'] as String,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.creamSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Titik Koordinat GPS:',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted),
                        ),
                        Text(
                          ev['gpsCoordinate'] as String,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                            color: AppColors.forest,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Target Acara:',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted),
                        ),
                        Expanded(
                          child: Text(
                            ev['title'] as String,
                            textAlign: TextAlign.right,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.ink),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Pilihan 1: Buka Peta Interaktif WisGo
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const MapExploreShunluScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.map_rounded, size: 18),
                  label: const Text(
                    'Buka Peta WisGo (Jelajah Interaktif)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Pilihan 2: Salin Koordinat GPS
              SizedBox(
                width: double.infinity,
                height: 42,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: ev['gpsCoordinate'] as String));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Koordinat GPS ${ev['gpsCoordinate']} berhasil disalin ke clipboard!',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        backgroundColor: AppColors.ink,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 15, color: AppColors.ink),
                  label: const Text(
                    'Salin Koordinat GPS',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.warmBorder),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Modal: Pusat Notifikasi & Pengingat WisGo
  void _openNotificationCenterModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setNotifState) {
            return Container(
              height: MediaQuery.of(context).size.height * 0.85,
              decoration: const BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    decoration: BoxDecoration(
                      color: AppColors.warmBorder,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  AppLocale.tr('Pusat Notifikasi', 'Notification Center'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                              if (_unreadNotificationCount > 0) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.danger,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    AppLocale.tr(
                                      '$_unreadNotificationCount Baru',
                                      '$_unreadNotificationCount New',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_unreadNotificationCount > 0)
                              GestureDetector(
                                onTap: () {
                                  setState(() {
                                    for (var n in _appNotifications) {
                                      n['isRead'] = true;
                                      final nid = n['id']?.toString().trim() ?? '';
                                      if (nid.isNotEmpty) {
                                        _readNotificationIds.add(nid);
                                      }
                                    }
                                  });
                                  setNotifState(() {});
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  child: Text(
                                    AppLocale.tr('Tandai Dibaca', 'Mark Read'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.forest,
                                    ),
                                  ),
                                ),
                              ),
                            GestureDetector(
                              onTap: () => Navigator.pop(ctx),
                              child: const Icon(Icons.close_rounded, size: 22, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: AppColors.warmBorder),
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sage,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.sageBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.campaign_rounded,
                          size: 18,
                          color: AppColors.forest,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppLocale.tr(
                                  'Pop-up Wilayah: ${AuthSession.instance.provinceName}',
                                  'Regional Pop-up: ${AuthSession.instance.provinceName}',
                                ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                              Text(
                                AppLocale.tr(
                                  'Menampilkan destinasi wisata baru di sekitar wilayah Anda (radius ≤ ${_activeDiscoveryRadiusKm.round()} km)',
                                  'Showing newly added destinations near your area (radius ≤ ${_activeDiscoveryRadiusKm.round()} km)',
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            NewDestinationAlertService.instance
                                .resetSeenForDemo();
                            final pending = NewDestinationAlertService
                                .instance.pendingPopupForCurrentUser;
                            if (pending != null) {
                              _openApprovedDestinationPopup(pending);
                            } else {
                              _showAppToast(
                                'Belum ada lokasi baru disetujui di ${AuthSession.instance.provinceName}.',
                              );
                            }
                          },
                          style: TextButton.styleFrom(
                            backgroundColor: AppColors.forest,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            AppLocale.tr('Lihat Pop-up', 'View Pop-up'),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _appNotifications.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.notifications_off_outlined, size: 48, color: AppColors.muted),
                                const SizedBox(height: 12),
                                Text(
                                  AppLocale.tr('Belum ada notifikasi', 'No notifications yet'),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _appNotifications.length,
                            itemBuilder: (context, idx) {
                              final notif = _appNotifications[idx];
                              final isRead = notif['isRead'] as bool? ?? false;
                              final type = notif['type'] as String? ?? 'general';

                              IconData notifIcon;
                              Color iconColor;
                              Color iconBg;

                              switch (type) {
                                case 'new_destination':
                                  notifIcon = Icons.explore_rounded;
                                  iconColor = AppColors.terracotta;
                                  iconBg = AppColors.coralTint;
                                  break;
                                case 'festival':
                                  notifIcon = Icons.calendar_month_rounded;
                                  iconColor = const Color(0xFF5A3E85);
                                  iconBg = const Color(0xFFF3EDFA);
                                  break;
                                case 'opentrip':
                                  notifIcon = Icons.groups_rounded;
                                  iconColor = AppColors.forest;
                                  iconBg = AppColors.successBorder;
                                  break;
                                case 'admin_rejected':
                                  notifIcon = Icons.gpp_bad_rounded;
                                  iconColor = AppColors.danger;
                                  iconBg = AppColors.dangerBg;
                                  break;
                                case 'closure_alert':
                                  notifIcon = Icons.block_rounded;
                                  iconColor = AppColors.danger;
                                  iconBg = AppColors.dangerBg;
                                  break;
                                case 'closure_report':
                                  notifIcon = Icons.report_problem_rounded;
                                  iconColor = AppColors.terracotta;
                                  iconBg = AppColors.warningBg;
                                  break;
                                case 'eticket':
                                  notifIcon = Icons.confirmation_number_rounded;
                                  iconColor = AppColors.forest;
                                  iconBg = AppColors.sage;
                                  break;
                                case 'readiness_reminder':
                                  notifIcon = Icons.assignment_late_rounded;
                                  iconColor = AppColors.warningDark;
                                  iconBg = AppColors.warningBg;
                                  break;
                                case 'passport':
                                  notifIcon = Icons.verified_rounded;
                                  iconColor = AppColors.info;
                                  iconBg = AppColors.infoBg;
                                  break;
                                case 'weather':
                                  notifIcon = Icons.wb_sunny_rounded;
                                  iconColor = AppColors.warning;
                                  iconBg = AppColors.warningBg;
                                  break;
                                case 'status':
                                  notifIcon = Icons.fact_check_rounded;
                                  iconColor = AppColors.info;
                                  iconBg = AppColors.infoBg;
                                  break;
                                default:
                                  notifIcon = Icons.notifications_rounded;
                                  iconColor = AppColors.ink;
                                  iconBg = AppColors.creamSubtle;
                              }

                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: isRead ? Colors.white : const Color(0xFFFCFDFD),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isRead ? AppColors.warmBorder : AppColors.forest.withValues(alpha: 0.4),
                                    width: isRead ? 1.0 : 1.3,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.ink.withValues(alpha: 0.03),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () {
                                      setState(() {
                                        notif['isRead'] = true;
                                        final nid = notif['id']?.toString().trim() ?? '';
                                        if (nid.isNotEmpty) {
                                          _readNotificationIds.add(nid);
                                        }
                                      });
                                      setNotifState(() {});

                                      // Jika notifikasi destinasi baru, deep-link langsung ke detail destinasi
                                      if (type == 'new_destination') {
                                        final refId = notif['referenceId']
                                                ?.toString()
                                                .trim() ??
                                            '';
                                        if (refId.isNotEmpty) {
                                          Navigator.pop(ctx);
                                          unawaited(
                                            _handleDestinationDeepLink(refId),
                                          );
                                          return;
                                        }
                                      }

                                      // Jika notifikasi festival, langsung buka detail festival
                                      if (type == 'festival' && notif['eventId'] != null) {
                                        final matched = _budayaFestivals.firstWhere(
                                          (f) => f['id'] == notif['eventId'],
                                          orElse: () => _budayaFestivals.first,
                                        );
                                        _openFestivalDetailModal(matched);
                                      } else if (type == 'opentrip' ||
                                          type == 'admin_rejected') {
                                        _openOrganizerHubModal();
                                      } else if (type == 'eticket' && notif['ticketCode'] != null) {
                                        final ticket = TripETicketStore.instance
                                            .findByCode(notif['ticketCode'] as String);
                                        if (ticket != null) {
                                          showTripETicketSheet(context, ticket);
                                        }
                                      } else if ((type == 'closure_alert' ||
                                              type == 'closure_report') &&
                                          notif['destinationId'] != null) {
                                        final destId =
                                            notif['destinationId'] as String;
                                        final matchedPlace =
                                            kAllSumbarDestinations.firstWhere(
                                          (d) => d.id == destId,
                                          orElse: () =>
                                              kAllSumbarDestinations.first,
                                        );
                                        final closure =
                                            DestinationClosureReportService
                                                .instance
                                                .getClosureStatus(destId);
                                        if (closure != null) {
                                          _showDestinationClosedDialog(
                                            context,
                                            matchedPlace,
                                            closure,
                                          );
                                        } else {
                                          _openDestinationDetailModal(
                                            matchedPlace,
                                          );
                                        }
                                      } else if (type == 'readiness_reminder' && notif['tripId'] != null) {
                                        if (_activeOpenTrips.isEmpty) return;
                                        final tripId = notif['tripId'] as String;
                                        final matchedTrip = _activeOpenTrips.firstWhere(
                                          (t) => t.id == tripId,
                                          orElse: () => _activeOpenTrips.first,
                                        );
                                        showModalBottomSheet(
                                          context: context,
                                          isScrollControlled: true,
                                          backgroundColor: Colors.transparent,
                                          builder: (_) => TripPlannerDetailSheet(
                                            trip: matchedTrip,
                                            isOrganizerMode: false,
                                            isJoinedParticipant: true,
                                            isOfflineMode: _isOfflineMode,
                                            onReadinessFinalized: _syncReadinessReminderNotifications,
                                          ),
                                        );
                                      }
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: iconBg,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            alignment: Alignment.center,
                                            child: Icon(notifIcon, size: 18, color: iconColor),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        notif['title'] as String,
                                                        style: TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight: isRead ? FontWeight.w700 : FontWeight.w800,
                                                          color: AppColors.ink,
                                                        ),
                                                      ),
                                                    ),
                                                    if (!isRead)
                                                      Container(
                                                        width: 7,
                                                        height: 7,
                                                        margin: const EdgeInsets.only(left: 6),
                                                        decoration: const BoxDecoration(
                                                          color: AppColors.danger,
                                                          shape: BoxShape.circle,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  notif['message'] as String,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: AppColors.muted,
                                                    height: 1.35,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Row(
                                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        notif['time'] as String,
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight: FontWeight.w600,
                                                          color: AppColors.muted.withValues(alpha: 0.8),
                                                        ),
                                                      ),
                                                    ),
                                                    if (type == 'festival' || type == 'new_destination') ...[
                                                      const SizedBox(width: 8),
                                                      Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          Text(
                                                            type == 'new_destination'
                                                                ? 'Lihat Lokasi'
                                                                : 'Lihat Rute GPS',
                                                            style: const TextStyle(
                                                              fontSize: 11,
                                                              fontWeight: FontWeight.w800,
                                                              color: AppColors.forest,
                                                            ),
                                                          ),
                                                          const Icon(Icons.chevron_right_rounded, size: 13, color: AppColors.forest),
                                                        ],
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // VIEW 2: ITEM 7 — KOMPONEN TABEL FAIR-PRICE BAROMETER (VERTIKAL)
  // ===========================================================================
  Widget _buildPetaView() {
    return Column(
      children: [
        // Top Sticky Header Peta (Clean & Minimalist)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
          decoration: const BoxDecoration(
            color: AppColors.cream,
            border: Border(
              bottom: BorderSide(color: AppColors.warmBorder),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'JELAJAH SUMATERA BARAT',
                        'EXPLORE WEST SUMATRA',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.3,
                        color: AppColors.brush,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocale.tr('Peta Wisata', 'Travel Map'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: Color(0xFF16A34A),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      AppLocale.tr('Padang', 'Padang'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Scrollable Peta Body (Clean Spacing & Breathing Room)
        Expanded(
          child: Builder(
            builder: (context) {
              final filteredMapDestinations =
                  filterSumbarMapDestinations(_selectedPetaCategory);
              return ListView(
                controller: _petaScrollController,
                physics: _petaMapInteracting
                    ? const NeverScrollableScrollPhysics()
                    : null,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 116),
                children: [
                  // 0. FILTER & LEGENDA PIN 3D PETA (1 Baris Horizontal Ramping & Ringan)
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: SumbarMapCategory.values.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 7),
                      itemBuilder: (context, idx) {
                        final cat = SumbarMapCategory.values[idx];
                        final active = _selectedPetaCategory == cat;
                        return Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () {
                              final nextList = filterSumbarMapDestinations(cat);
                              setState(() {
                                _selectedPetaCategory = cat;
                                if (_selectedPetaDestinationId != null &&
                                    !nextList.any(
                                      (d) => d.id == _selectedPetaDestinationId,
                                    )) {
                                  _selectedPetaDestinationId = null;
                                }
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 0,
                              ),
                              decoration: BoxDecoration(
                                color: active ? AppColors.forest : Colors.white,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: active
                                      ? AppColors.forest
                                      : AppColors.warmBorder,
                                  width: 1.0,
                                ),
                                boxShadow: active
                                    ? [
                                        BoxShadow(
                                          color: AppColors.forest.withValues(
                                            alpha: 0.18,
                                          ),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: active
                                        ? BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.92,
                                            ),
                                            shape: BoxShape.circle,
                                          )
                                        : null,
                                    alignment: Alignment.center,
                                    child: Image.asset(
                                      cat.pinAsset,
                                      width: 16,
                                      height: 16,
                                      fit: BoxFit.contain,
                                      filterQuality: FilterQuality.medium,
                                      errorBuilder: (_, __, ___) => Icon(
                                        cat.icon,
                                        size: 13,
                                        color: active
                                            ? AppColors.forest
                                            : AppColors.forest,
                                      ), cacheWidth: 800),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    cat.label,
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: active
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: active
                                          ? Colors.white
                                          : AppColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 10),
                  // 1. REAL INTERACTIVE SUMBAR MAP (Clean & Ringan)
                  SumbarRealMapWidget(
                    height: 330,
                    destinations: filteredMapDestinations,
                    selectedDestinationId: _selectedPetaDestinationId,
                    onDestinationSelected: (dest) {
                      setState(() => _selectedPetaDestinationId = dest.id);
                    },
                    onOpenDestinationDetail: _openMapDestinationDetail,
                    onLaunchGoogleMapsRoute: (dest) {
                      _launchGoogleMapsNavigation(
                        dest.position.latitude,
                        dest.position.longitude,
                        dest.name,
                      );
                    },
                    onOpenGoogleMapsHub: () =>
                        _launchGoogleMapsQuery('Wisata Sumatera Barat'),
                    onInteractionChanged: (interacting) {
                      if (_petaMapInteracting != interacting) {
                        setState(() => _petaMapInteracting = interacting);
                      }
                    },
                    onOpenFullShunlu: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const MapExploreShunluScreen(),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // 2. SLIM ACTION STRIP: Buka Peta Wisata di Google Maps
                  _buildBukaPetaWisataGmapsStrip(),

                  const SizedBox(height: 22),

                  // 3. PINTASAN FASILITAS SEARAH RUTE (Clean 4 Icons)
                  _buildPintasanSearahRuteSection(),

                  const SizedBox(height: 24),

                  // 4. TERDEKAT DARI LOKASIMU (Tersinkron dengan filter kategori peta)
                  _buildTerdekatDariLokasimuSection(filteredMapDestinations),

                  const SizedBox(height: 24),

                  // 5. PANTAUAN JALUR UTAMA & KEAMANAN
                  _buildPantauanJalurSumbarSection(),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  /// Membuka modal detail destinasi dari pin peta terpilih
  void _openMapDestinationDetail(SumbarMapDestination mapDest) {
    final lowerName = mapDest.name.toLowerCase();
    final firstWord = lowerName.split(RegExp(r'[\s&]+')).firstWhere(
          (w) => w.length >= 4,
          orElse: () => lowerName,
        );
    SavedDestinationModel? matched;
    for (final item in kAllSumbarDestinations) {
      if (item.id == mapDest.id ||
          item.title.toLowerCase().contains(firstWord) ||
          lowerName.contains(item.title.toLowerCase().split(' ').first)) {
        matched = item;
        break;
      }
    }
    _openDestinationDetailModal(matched ?? kAllSumbarDestinations.first);
  }

  /// Launch Google Maps directions (ringan & stabil di Android/iOS/Emulator)
  Future<void> _launchGoogleMapsNavigation(
    double lat,
    double lng,
    String destinationName,
  ) async {
    final opened = await launchWisgoGoogleMapsRoute(
      lat: lat,
      lng: lng,
      destinationName: destinationName,
    );
    if (!opened && mounted) {
      _showAppToast('Tidak dapat membuka Google Maps untuk $destinationName');
    }
  }

  /// Launch Google Maps query search near user location (e.g., SPBU, RM Padang, Masjid, ATM)
  Future<void> _launchGoogleMapsQuery(String query) async {
    final opened = await launchWisgoGoogleMapsSearch(query);
    if (!opened && mounted) {
      _showAppToast('Tidak dapat membuka pencarian Google Maps');
    }
  }

  /// 2. Slim Action Strip: Buka Peta Wisata di Google Maps
  Widget _buildBukaPetaWisataGmapsStrip() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _launchGoogleMapsQuery('Wisata Sumatera Barat'),
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: AppColors.forest,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: AppColors.forest.withValues(alpha: 0.16),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.map_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr(
                        'Buka Peta Wisata di Google Maps',
                        'Open Travel Map in Google Maps',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      AppLocale.tr(
                        'Navigasi langsung & info lalu lintas real-time',
                        'Direct navigation & live traffic updates',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFFD0E2D2),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppLocale.tr('Buka', 'Open'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 13,
                      color: AppColors.forest,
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

  /// 3. Pintasan Fasilitas Searah Rute (Clean 4 Tiles)
  Widget _buildPintasanSearahRuteSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocale.tr(
            'Cari Cepat di Sekitar',
            'Quick Nearby Search',
          ),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildPintasanQuickTile(
                icon: Icons.restaurant_rounded,
                iconAsset: 'assets/images/ikon-peta/nearby_rm_padang.png',
                iconColor: const Color(0xFFDC2626),
                bgColor: const Color(0xFFFEF2F2),
                title: AppLocale.tr('RM Padang', 'Dining'),
                onTap: () => _launchGoogleMapsQuery('Rumah Makan Padang terdekat'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildPintasanQuickTile(
                icon: Icons.local_gas_station_rounded,
                iconAsset: 'assets/images/ikon-peta/nearby_spbu.png',
                iconColor: const Color(0xFF2563EB),
                bgColor: const Color(0xFFEFF6FF),
                title: AppLocale.tr('SPBU', 'Fuel'),
                onTap: () => _launchGoogleMapsQuery('SPBU terdekat'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildPintasanQuickTile(
                icon: Icons.mosque_rounded,
                iconAsset: 'assets/images/ikon-peta/nearby_masjid.png',
                iconColor: AppColors.success,
                bgColor: AppColors.successBg,
                title: AppLocale.tr('Masjid', 'Mosque'),
                onTap: () => _launchGoogleMapsQuery('Masjid terdekat'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildPintasanQuickTile(
                icon: Icons.atm_rounded,
                iconAsset: 'assets/images/ikon-peta/nearby_atm.png',
                iconColor: const Color(0xFFD97706),
                bgColor: const Color(0xFFFFFBEB),
                title: AppLocale.tr('ATM', 'ATM'),
                onTap: () => _launchGoogleMapsQuery('ATM terdekat'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPintasanQuickTile({
    required IconData icon,
    String? iconAsset,
    required Color iconColor,
    required Color bgColor,
    required String title,
    required VoidCallback onTap,
  }) {
    Widget fallbackIcon() => Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 18),
        );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: 0.56),
                        AppColors.creamSubtle.withValues(alpha: 0.38),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.72),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.ink.withValues(alpha: 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: (iconAsset != null && iconAsset.isNotEmpty)
                      ? Image.asset(
                          iconAsset,
                          width: 36,
                          height: 36,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          errorBuilder: (_, __, ___) => fallbackIcon(), cacheWidth: 800)
                      : fallbackIcon(),
                ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExploreFilterBar() {
    return WisgoQuickFilterStrip(
      selectedRegion: _currentExploreRegion,
      selectedCategory: _currentExploreType,
      filterButtonIdleLabel: AppLocale.tr('Filter Daerah', 'Filter Region'),
      onOpenFilterSheet: _openExploreFilterSheet,
      onSelectCategory: (cat) => setState(() => _currentExploreType = cat),
      onClearRegion: () => setState(() => _currentExploreRegion = 'ALL'),
    );
  }

  Future<void> _openExploreFilterSheet() async {
    final result = await showWisgoDestinationFilterSheet(
      context,
      initialRegion: _currentExploreRegion,
      initialCategory: _currentExploreType,
      destinations: kAllSumbarDestinations,
    );
    if (!mounted || result == null) return;
    setState(() {
      _currentExploreRegion = result.region;
      _currentExploreType = result.category;
    });
  }

  String _resolveMapDestinationImageUrl(SumbarMapDestination mapDest) {
    final lowerName = mapDest.name.toLowerCase();
    final firstWord = lowerName.split(RegExp(r'[\s&]+')).firstWhere(
          (w) => w.length >= 4,
          orElse: () => lowerName,
        );
    for (final item in kAllSumbarDestinations) {
      if (item.id == mapDest.id ||
          item.title.toLowerCase().contains(firstWord) ||
          lowerName.contains(item.title.toLowerCase().split(' ').first)) {
        if (item.imageUrl.isNotEmpty) return item.imageUrl;
      }
    }
    switch (mapDest.id) {
      case 'masjid-raya-sumbar':
        return 'https://images.unsplash.com/photo-1584551246679-0daf3d275d0f?w=800';
      case 'pantai-air-manis':
      case 'pantai-padang-taplau':
      case 'pulau-pasumpahan':
        return 'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?w=800';
      case 'kota-tua-padang':
      case 'museum-adityawarman':
        return 'https://images.unsplash.com/photo-1533174072545-7a4b6ad7a6c3?w=800';
      default:
        return kAllSumbarDestinations.first.imageUrl;
    }
  }

  /// 4. Terdekat dari Lokasimu (Tersinkron dengan Filter Kategori Peta + Foto Transisi Blur Elegan)
  Widget _buildTerdekatDariLokasimuSection(
    List<SumbarMapDestination> destinations,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                _selectedPetaCategory == SumbarMapCategory.semua
                    ? AppLocale.tr(
                        'Terdekat dari Lokasimu',
                        'Nearest to Your Location',
                      )
                    : '${_selectedPetaCategory.label} (${destinations.length})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 9,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: AppColors.sage,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.near_me_rounded,
                    size: 11,
                    color: AppColors.forest,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'GPS Padang',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.forest,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 224,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: destinations.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final dest = destinations[index];
              final isSelected = _selectedPetaDestinationId == dest.id;
              final cardBg = isSelected ? AppColors.successBg : AppColors.bgCard;
              final photoUrl = _resolveMapDestinationImageUrl(dest);
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    setState(() => _selectedPetaDestinationId = dest.id);
                    if (_petaScrollController.hasClients) {
                      _petaScrollController.animateTo(
                        0,
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      );
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 228,
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isSelected ? AppColors.forest : AppColors.warmBorder,
                        width: isSelected ? 1.8 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.ink.withValues(
                            alpha: isSelected ? 0.09 : 0.04,
                          ),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(17),
                      child: Stack(
                        children: [
                          // 1. Foto Destinasi + Progressive Blur di Bagian Atas (di-clip rapi, tidak bocor shadow)
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: 136,
                            child: ClipRect(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  WisgoDestinationImage(
                                    source: photoUrl,
                                    destinationId: dest.id,
                                    destinationTitle: dest.name,
                                    fit: BoxFit.cover,
                                    cacheWidth: 520,
                                    fallback: Image.asset(
                                      'assets/images/splash_bg_1.jpg',
                                      fit: BoxFit.cover, cacheWidth: 800),
                                  ),
                                  ShaderMask(
                                    shaderCallback: (rect) => const LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.transparent,
                                        Colors.white,
                                        Colors.white,
                                      ],
                                      stops: [0.0, 0.48, 0.78, 1.0],
                                    ).createShader(rect),
                                    blendMode: BlendMode.dstIn,
                                    child: ImageFiltered(
                                      imageFilter: ImageFilter.blur(
                                        sigmaX: 8,
                                        sigmaY: 8,
                                        tileMode: TileMode.clamp,
                                      ),
                                      child: WisgoDestinationImage(
                                        source: photoUrl,
                                        destinationId: dest.id,
                                        destinationTitle: dest.name,
                                        fit: BoxFit.cover,
                                        cacheWidth: 320,
                                        filterQuality: FilterQuality.low,
                                        fallback: Image.asset(
                                          'assets/images/splash_bg_1.jpg',
                                          fit: BoxFit.cover, cacheWidth: 800),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // 2. Gradasi Smooth Penuh Seluruh Tinggi Card (100% solid warna card sebelum tepi foto berakhir -> 0 garis/shadow)
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    cardBg.withValues(alpha: 0.0),
                                    cardBg.withValues(alpha: 0.0),
                                    cardBg.withValues(alpha: 0.32),
                                    cardBg.withValues(alpha: 0.82),
                                    cardBg,
                                    cardBg,
                                  ],
                                  stops: const [
                                    0.0,
                                    0.32,
                                    0.44,
                                    0.53,
                                    0.59,
                                    1.0,
                                  ],
                                ),
                              ),
                            ),
                          ),
                          // Konten Kartu (Badge Atas + Judul & Tombol di Bawah)
                          Padding(
                            padding: const EdgeInsets.all(11),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: cardBg.withValues(alpha: 0.90),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(
                                            color: AppColors.warmBorder.withValues(alpha: 0.7),
                                          ),
                                        ),
                                        child: Text(
                                          '${dest.distanceLabel} • ${dest.durationLabel}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: dest.color,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        color: dest.color,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Icon(
                                        dest.icon,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      dest.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink,
                                        height: 1.25,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.place_rounded,
                                          size: 12,
                                          color: AppColors.muted,
                                        ),
                                        const SizedBox(width: 3),
                                        Expanded(
                                          child: Text(
                                            dest.region,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 9),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: () {
                                              setState(
                                                () => _selectedPetaDestinationId = dest.id,
                                              );
                                              if (_petaScrollController.hasClients) {
                                                _petaScrollController.animateTo(
                                                  0,
                                                  duration: const Duration(milliseconds: 280),
                                                  curve: Curves.easeOutCubic,
                                                );
                                              }
                                            },
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: AppColors.forest,
                                              backgroundColor: cardBg.withValues(alpha: 0.75),
                                              side: const BorderSide(
                                                color: AppColors.sageBorder,
                                              ),
                                              padding: const EdgeInsets.symmetric(vertical: 8),
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                            ),
                                            child: Text(
                                              AppLocale.tr('Fokus Peta', 'Focus Map'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: ElevatedButton.icon(
                                            onPressed: () => _launchGoogleMapsNavigation(
                                              dest.position.latitude,
                                              dest.position.longitude,
                                              dest.name,
                                            ),
                                            icon: const Icon(Icons.near_me_rounded, size: 12),
                                            label: Text(
                                              AppLocale.tr('Rute', 'Route'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: AppColors.forest,
                                              foregroundColor: Colors.white,
                                              elevation: 0,
                                              padding: const EdgeInsets.symmetric(vertical: 8),
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// 4. Daftar Peta Offline yang Telah Diunduh
  Widget _buildPantauanJalurSumbarSection() {
    return const DownloadedOfflineMapsSection();
  }

  Widget _buildDestinationGridCard(SavedDestinationModel place) {
    return ValueListenableBuilder<Map<String, DestinationClosureStatus>>(
      valueListenable: DestinationClosureReportService.instance.closedDestinations,
      builder: (context, closedMap, _) {
        final isClosed = closedMap.containsKey(place.id);
        final closure = closedMap[place.id];
        final isBookmarked = _savedIds.contains(place.id);
        final distText =
            '${place.distanceKm.toStringAsFixed(place.distanceKm.truncateToDouble() == place.distanceKm ? 0 : 1)} km';
        final cardBg = isClosed ? const Color(0xFFEDE9E3) : const Color(0xFFFFFCF7);

        return Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isClosed
                  ? AppColors.terracotta.withValues(alpha: 0.60)
                  : AppColors.warmBorder.withValues(alpha: 0.85),
              width: isClosed ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withValues(alpha: 0.055),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // Foto Atas Proporsional Ringkas + Progressive Blur (0 Garis Sambungan)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 174,
                child: ColorFiltered(
                  colorFilter: isClosed
                      ? const ColorFilter.matrix(<double>[
                          0.2126, 0.7152, 0.0722, 0, 0,
                          0.2126, 0.7152, 0.0722, 0, 0,
                          0.2126, 0.7152, 0.0722, 0, 0,
                          0,      0,      0,      1, 0,
                        ])
                      : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      WisgoDestinationImage(
                        source: place.imageUrl,
                        destinationId: place.id,
                        destinationTitle: place.title,
                        fit: BoxFit.cover,
                        cacheWidth: 480,
                        filterQuality: FilterQuality.medium,
                        fallback: const ColoredBox(color: AppColors.sage),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 44,
                        child: ClipRect(
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
                            child: ShaderMask(
                              shaderCallback: (rect) => const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.white],
                                stops: [0.0, 0.65],
                              ).createShader(rect),
                              blendMode: BlendMode.dstIn,
                              child: WisgoDestinationImage(
                                source: place.imageUrl,
                                destinationId: place.id,
                                destinationTitle: place.title,
                                fit: BoxFit.cover,
                                cacheWidth: 320,
                                alignment: Alignment.bottomCenter,
                                filterQuality: FilterQuality.low,
                                fallback: const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Gradasi Menyeluruh Full-Card (100% menutupi batas bawah foto sehingga mustahil muncul garis 1px)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.ink.withValues(alpha: isClosed ? 0.35 : 0.20),
                          Colors.transparent,
                          cardBg.withValues(alpha: 0.80),
                          cardBg,
                          cardBg,
                        ],
                        stops: const [0.0, 0.36, 0.54, 0.63, 1.0],
                      ),
                    ),
                  ),
                ),
              ),

              // Rating + Jarak (kiri atas) & Bookmark (kanan atas)
              Positioned(
                top: 8,
                left: 8,
                right: 8,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (isClosed)
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDC2626),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.block_rounded,
                                size: 10,
                                color: Colors.white,
                              ),
                              SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  'DITUTUP',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.ink.withValues(alpha: 0.56),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (place.rating > 0 && place.reviewsCount > 0) ...[
                                const Icon(
                                  Icons.star_rounded,
                                  size: 12,
                                  color: AppColors.goldSoft,
                                ),
                                const SizedBox(width: 2),
                              ],
                              Flexible(
                                child: Text(
                                  (place.rating > 0 && place.reviewsCount > 0)
                                      ? '${place.rating.toStringAsFixed(1)} • $distText'
                                      : 'Baru • $distText',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: () => _toggleBookmark(place.id),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: AppColors.ink.withValues(alpha: 0.44),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.30),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          isBookmarked
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_border_rounded,
                          size: 15,
                          color: isBookmarked ? AppColors.goldSoft : Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Konten Bawah Kartu (Judul Lebih Besar + Lokasi + 5 Ikon 3D + 2 Tombol)
              Positioned.fill(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Ruang visual foto fleksibel (mendorong judul + ikon turun rapi ke bawah)
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          if (isClosed) {
                            _showDestinationClosedDialog(context, place, closure);
                          } else {
                            _openDestinationDetailModal(place);
                          }
                        },
                        behavior: HitTestBehavior.translucent,
                        child: const SizedBox.expand(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(9, 0, 9, 9),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTap: () {
                              if (isClosed) {
                                _showDestinationClosedDialog(context, place, closure);
                              } else {
                                _openDestinationDetailModal(place);
                              }
                            },
                            child: Text(
                              place.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.2,
                                fontWeight: FontWeight.w800,
                                color: isClosed ? const Color(0xFF555555) : AppColors.ink,
                                height: 1.18,
                                letterSpacing: -0.25,
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(
                                Icons.location_on_rounded,
                                size: 11,
                                color: isClosed ? const Color(0xFF888888) : AppColors.brush,
                              ),
                              const SizedBox(width: 2),
                              Expanded(
                                child: Text(
                                  place.subRegion,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: isClosed ? const Color(0xFF777777) : AppColors.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // 2 Tombol Aksi Sejajar Rapi
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 30,
                                  child: OutlinedButton(
                                    onPressed: () {
                                      if (isClosed) {
                                        _showDestinationClosedDialog(context, place, closure);
                                      } else {
                                        _open360AndDenahModal(place);
                                      }
                                    },
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: AppColors.creamSubtle,
                                      foregroundColor: isClosed
                                          ? const Color(0xFF6B7280)
                                          : AppColors.forest,
                                      side: BorderSide(
                                        color: isClosed
                                            ? const Color(0xFFD1D5DB)
                                            : AppColors.sageBorder,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        AppLocale.tr('Panorama 360°', '360°'),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: SizedBox(
                                  height: 30,
                                  child: ElevatedButton(
                                    onPressed: () {
                                      if (isClosed) {
                                        _showDestinationClosedDialog(context, place, closure);
                                      } else {
                                        _openDestinationDetailModal(place);
                                      }
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isClosed
                                          ? const Color(0xFF6B7280)
                                          : AppColors.forest,
                                      foregroundColor: AppColors.cream,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        isClosed
                                            ? 'Ditutup'
                                            : AppLocale.tr('Detail', 'Details'),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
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
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDestinationCard(
    SavedDestinationModel place, {
    required bool isSavedContext,
    VoidCallback? onBookmarkChanged,
  }) {
    return ValueListenableBuilder<Map<String, DestinationClosureStatus>>(
      valueListenable: DestinationClosureReportService.instance.closedDestinations,
      builder: (context, closedMap, _) {
        final isClosed = closedMap.containsKey(place.id);
        final closure = closedMap[place.id];
        final isBookmarked = _savedIds.contains(place.id);
        final cardBg = isClosed ? const Color(0xFFEDE9E3) : Colors.white;

        return Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isClosed
                  ? AppColors.terracotta.withValues(alpha: 0.60)
                  : AppColors.warmBorder.withValues(alpha: 0.70),
              width: isClosed ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Visual Image Header (Cinematic & Clean) - Ketuk untuk Buka Detail
              GestureDetector(
                onTap: () {
                  if (isClosed) {
                    _showDestinationClosedDialog(context, place, closure);
                  } else {
                    _openDestinationDetailModal(place);
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: SizedBox(
                  height: 175,
                  width: double.infinity,
                  child: ColorFiltered(
                    colorFilter: isClosed
                        ? const ColorFilter.matrix(<double>[
                            0.2126, 0.7152, 0.0722, 0, 0,
                            0.2126, 0.7152, 0.0722, 0, 0,
                            0.2126, 0.7152, 0.0722, 0, 0,
                            0,      0,      0,      1, 0,
                          ])
                        : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(color: AppColors.forest),
                        WisgoDestinationImage(
                          source: place.imageUrl,
                          destinationId: place.id,
                          destinationTitle: place.title,
                          fit: BoxFit.cover,
                          cacheWidth: 720,
                          fallback: const ColoredBox(color: AppColors.forest),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [
                                AppColors.ink.withValues(alpha: isClosed ? 0.94 : 0.88),
                                AppColors.ink.withValues(alpha: 0.18),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.55, 1.0],
                            ),
                          ),
                        ),

                        // Top Category Tag / Badge DITUTUP & Floating Bookmark Button
                        Positioned(
                          top: 12,
                          left: 12,
                          right: 12,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: isClosed
                                    ? Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFDC2626),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.block_rounded,
                                              size: 11,
                                              color: Colors.white,
                                            ),
                                            SizedBox(width: 4),
                                            Text(
                                              'LOKASI DITUTUP',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                                letterSpacing: 0.3,
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                                        decoration: BoxDecoration(
                                          color: AppColors.cream.withValues(alpha: 0.92),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          place.categoryTag,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.forest,
                                          ),
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () {
                                  _toggleBookmark(place.id);
                                  onBookmarkChanged?.call();
                                },
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.35),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.30),
                                      width: 1,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                                    size: 18,
                                    color: isBookmarked ? Colors.amber : Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Bottom Image Overlay: Title & Subregion with Distance
                        Positioned(
                          bottom: 12,
                          left: 14,
                          right: 14,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                place.title,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: -0.3,
                                  height: 1.25,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  const Icon(Icons.location_on_rounded, size: 12, color: AppColors.sage),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    child: Text(
                                      '${place.subRegion} • ${place.distanceKm.toStringAsFixed(place.distanceKm.truncateToDouble() == place.distanceKm ? 0 : 1)} km',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.cream,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Card Content Body (Clean & Elegant)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Rating (kiri) + Ikon Fasilitas Compact (kanan, menggantikan posisi harga tiket)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (place.rating > 0 && place.reviewsCount > 0) ...[
                              const Icon(
                                Icons.star_rounded,
                                size: 17,
                                color: Colors.amber,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                place.rating.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '(${place.reviewsCount})',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.muted,
                                ),
                              ),
                            ] else ...[
                              const Icon(
                                Icons.fiber_new_rounded,
                                size: 16,
                                color: AppColors.forest,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                AppLocale.tr('Belum ada ulasan', 'No reviews yet'),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ],
                        ),

                      ],
                    ),
                    const SizedBox(height: 10),

                    // 3. Terrain Note Hint
                    Row(
                      children: [
                        const Icon(Icons.terrain_rounded, size: 12, color: AppColors.brush),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            place.terrainNote,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 4. Two Balanced Primary Action Buttons
                    Row(
                      children: [
                        Expanded(
                          flex: 1,
                          child: OutlinedButton(
                            onPressed: () {
                              if (isClosed) {
                                _showDestinationClosedDialog(context, place, closure);
                              } else {
                                _open360AndDenahModal(place);
                              }
                            },
                            style: OutlinedButton.styleFrom(
                              backgroundColor: AppColors.creamSubtle,
                              foregroundColor: isClosed
                                  ? const Color(0xFF6B7280)
                                  : AppColors.forest,
                              side: BorderSide(
                                color: isClosed
                                    ? const Color(0xFFD1D5DB)
                                    : AppColors.sageBorder,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.threesixty_rounded, size: 15),
                                  const SizedBox(width: 4),
                                  Text(
                                    AppLocale.tr('Panorama 360°', '360° Panorama'),
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 1,
                          child: ElevatedButton(
                            onPressed: () {
                              if (isClosed) {
                                _showDestinationClosedDialog(context, place, closure);
                              } else {
                                _openDestinationDetailModal(place);
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isClosed
                                  ? const Color(0xFF6B7280)
                                  : AppColors.forest,
                              foregroundColor: AppColors.cream,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                isClosed
                                    ? 'Ditutup'
                                    : AppLocale.tr('Detail', 'Details'),
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ===========================================================================
  // MODAL 1: TUR VIRTUAL 360° TERPADU (KONSISTEN DI SEMUA TOMBOL 360°)
  // ===========================================================================
  void _open360AndDenahModal(SavedDestinationModel place) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VirtualTour360Screen(
          destination: place.toFe1Destination(),
          onOpenDenah: () => _openDenahLokasiModal(place),
        ),
      ),
    );
  }

  void _openDenahLokasiModal(SavedDestinationModel place) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return _Explore360AndDenahSheet(
          place: place,
          initialSubTab: 'denah',
          onOpenDetail: () {
            Navigator.pop(ctx);
            _openDestinationDetailModal(place);
          },
        );
      },
    );
  }

  void _showDestinationClosedDialog(
    BuildContext context,
    SavedDestinationModel place,
    DestinationClosureStatus? closure,
  ) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.cream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AppColors.warmBorder),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppColors.terracotta.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.report_problem_rounded,
                color: AppColors.terracotta,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocale.tr('PEMBERITAHUAN', 'NOTICE'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: AppColors.terracotta,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    AppLocale.tr('Lokasi Wisata Ditutup', 'Destination Closed'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.terracotta.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.terracotta.withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppLocale.tr(
                      'Status: Resmi Ditutup dari WISGO',
                      'Status: Officially Closed on WISGO',
                    ),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.terracotta,
                    ),
                  ),
                  if (closure != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      AppLocale.tr(
                        'Penyebab: ${closure.reason}',
                        'Reason: ${closure.reason}',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      closure.description,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.ink,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppLocale.tr(
                        'Divalidasi oleh: ${closure.verifiedBy}',
                        'Verified by: ${closure.verifiedBy}',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 6),
                    Text(
                      AppLocale.tr(
                        'Lokasi ini dilaporkan terdampak bencana alam / ditutup permanen oleh otoritas demi mitigasi keselamatan jiwa wisatawan.',
                        'This location is reported affected by a disaster or closed by authorities for visitor safety.',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.ink,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    AppLocale.tr(
                      'Seluruh rute navigasi dan pemesanan layanan dinonaktifkan sementara.',
                      'All navigation routes and service bookings are temporarily disabled.',
                    ),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.warmBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: Text(
                    AppLocale.tr('Mengerti', 'Got It'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(dialogCtx);
                    _openDestinationDetailModal(place);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: AppColors.cream,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: Text(
                    AppLocale.tr('Lihat Info', 'View Info'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // MODAL 2: DETAIL DESTINASI + ULASAN + RINCIAN BIAYA & PEMESANAN (REQUEST 1 & 4)
  // ===========================================================================
  void _openDestinationDetailModal(
    SavedDestinationModel place, {
    int initialSection = 0,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (pageCtx) => DestinationDetailScreen(
          destination: place.toFe1Destination(),
          fullData: place,
          initialBookmarked: _savedIds.contains(place.id),
          initialSection: initialSection,
          onToggleBookmark: () {
            _toggleBookmark(place.id);
          },
          onOpenBarometer: () {
            Navigator.pop(pageCtx);
            _openPlaceBarometer(place.baroIndex);
          },
        ),
      ),
    );
  }

  // Catatan: Transaksi resmi in-app ditiadakan sesuai regulasi sistem, dialihkan langsung ke WhatsApp Vendor resmi.

  // ===========================================================================
  // MODAL 4: PEMINDAIAN PLANG SMART QR WISATA (ITEM 8)
  // ===========================================================================
  void _openQrScannerModal() {
    setState(() {
      _activeTabIndex = 2;
    });
  }

  // ===========================================================================
  // MODAL 5: LAPORAN SATGAS SABER PUNGLI & FASILITAS RUSAK (ITEM 9)
  // ===========================================================================
  // ===========================================================================
  // MODAL 8: FORMULIR USULAN DESTINASI WISATA BARU (ITEM 13)
  // ===========================================================================
  void _openUsulDestinasiModal() {
    _runWithAuthGuard(
      title: AppLocale.tr('Masuk untuk Usul Wisata', 'Sign In to Propose Spot'),
      description: AppLocale.tr(
        'Masuk dengan akun WISGO agar usulan destinasi wisata baru Anda dapat diverifikasi dan dicatat atas nama Anda.',
        'Sign in to your WISGO account so your proposed destination can be verified and credited to you.',
      ),
      onAllowed: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (ctx) => UsulDestinasiSheet(
            onSubmitSuccess: (name) {
              _showUsulanStatusDialog(name);
            },
          ),
        );
      },
    );
  }

  void _showUsulanStatusDialog(String name) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.warmBorder),
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withValues(alpha: 0.14),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header terpisah bersih
              Container(
                padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
                decoration: const BoxDecoration(
                  color: AppColors.creamSubtle,
                  border: Border(
                    bottom: BorderSide(color: AppColors.warmBorder),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.sage,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.sageBorder),
                      ),
                      child: const Icon(
                        Icons.assignment_turned_in_rounded,
                        color: AppColors.forest,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocale.tr('Status Usulan Terdaftar', 'Proposal Registered'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            AppLocale.tr(
                              'Pengajuan destinasi wisata baru',
                              'New tourist destination submission',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 19,
                        color: AppColors.muted,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),

              // Isi Status
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Kartu Nama Destinasi & Lencana Status
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocale.tr(
                              'Destinasi yang Diusulkan',
                              'Proposed Destination',
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.warningBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: AppColors.warning.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 14,
                                  color: AppColors.warningDark,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    AppLocale.tr(
                                      'Menunggu Verifikasi Admin',
                                      'Awaiting Admin Verification',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.warningDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Info Proses Kurasi
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.sage.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.sageBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: AppColors.forest,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              AppLocale.tr(
                                'Usulan Anda telah tercatat. Destinasi akan resmi tayang di katalog WISGO setelah disetujui oleh tim admin. Anda dapat memantau perkembangannya di Riwayat Usulan Saya.',
                                'Your submission has been recorded. The destination will appear in the WISGO catalog once approved by our admin team. You can track its status in My Proposals.',
                              ),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.ink,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.forest,
                          foregroundColor: AppColors.cream,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        child: Text(
                          AppLocale.tr(
                            'Mengerti & Pantau Status',
                            'Got It & Track Status',
                          ),
                          style: TextStyle(
                            fontSize: 13,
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



  // ===========================================================================
  // MODAL 9: PANTAU LOKASI ROMBONGAN (ITEM 17)
  // ===========================================================================
  // ===========================================================================
  // MODAL 10: PASPOR DIGITAL & VERIFIKASI GPS (ITEM 18)
  // ===========================================================================
  void _openDigitalPassportModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const DigitalPassportSheet(),
    );
  }

  void _openTravelExperienceDetailModal(TravelExperience exp) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => TravelExperienceDetailSheet(experience: exp),
    );
  }

  void _openTravelShareCardModal(TravelExperience exp) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => TravelShareCardSheet(
        experience: exp,
        onOpenVisitedDestination: (VisitedSumbarPin pin) {
          Navigator.pop(ctx);
          final lower = pin.name.toLowerCase();
          SavedDestinationModel? matched;
          for (final item in kAllSumbarDestinations) {
            if (item.id == pin.id ||
                item.title.toLowerCase() == lower ||
                lower.contains(item.title.toLowerCase().split(' ').first)) {
              matched = item;
              break;
            }
          }
          if (matched != null) {
            _openDestinationDetailModal(matched);
          } else {
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => DestinationDetailScreen(
                  destination: pin.toDestinationModel(),
                ),
              ),
            );
          }
        },
      ),
    );
  }

  // ===========================================================================
  // MODAL 13: DETAIL FASILITAS LINGKUNGAN KAWASAN (DENGAN HOVER & DETAIL)
  // ===========================================================================
  // HALAMAN PENUH: GANTI PROFIL WISATAWAN (Navigasi halaman penuh, bukan pop-up)
  Future<void> _openEditProfileModal() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
          initialName: _safeProfileName,
          initialPhone: _safeProfilePhone,
          initialOrigin: _safeProfileOrigin,
          initialRole: _safeProfileRole,
        ),
      ),
    );
    if (!mounted || saved != true) return;
    final session = AuthSession.instance;
    setState(() {
      _profileName = session.userName;
      _profilePhone = session.userPhone;
      _profileOrigin = session.userOrigin;
      _profileRole = session.userRole;
    });
    _showAppToast(
      AppLocale.tr(
        'Profil berhasil diperbarui',
        'Profile updated successfully',
      ),
    );
  }

  // VIEW 3: PROFIL WISATAWAN & PENGATURAN AKUN
  // ===========================================================================
  void _showGradeScaleGuideSheet(
    BuildContext context, {
    required AdventurerGrade currentGrade,
    required ContributorTier currentContribTier,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: const BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.warmBorder,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocale.tr(
                        'Panduan Skala Tingkatan WISGO',
                        'WISGO Level & Tier Guide',
                      ),
                      style: AppTypography.h2,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              Text(
                AppLocale.tr(
                  'Sistem tingkatan dipisahkan antara Penjelajah/Penyelenggara (5 Grade) dan Kontributor (3 Tier).',
                  'Levels are split between Explorer/Organizer (5 Grades) and Contributor (3 Tiers).',
                ),
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: 14),
              Text(
                AppLocale.tr(
                  '1. Skala Penjelajah / Penyelenggara (Grade 1–5)',
                  '1. Explorer / Organizer Scale (Grade 1–5)',
                ),
                style: AppTypography.title.copyWith(color: AppColors.forest),
              ),
              const SizedBox(height: 8),
              ...AdventurerGrade.allGrades.map((g) {
                final active = g.level == currentGrade.level;
                final xpLabel =
                    g.level == 5 ? '${g.minXp}+ XP' : '${g.minXp}–${g.maxXp - 1} XP';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: active ? AppColors.sage.withValues(alpha: 0.65) : AppColors.bgCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: active ? AppColors.forest : AppColors.warmBorder,
                      width: active ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(g.icon, size: 18, color: g.primaryColor),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Grade ${g.level}/5 • ${g.name}',
                                    style: AppTypography.title.copyWith(fontSize: 13),
                                  ),
                                ),
                                Text(
                                  xpLabel,
                                  style: AppTypography.withTabularFigures(
                                    AppTypography.caption.copyWith(
                                      color: AppColors.forest,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              g.description,
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.ink,
                              ),
                            ),
                            if (g.perks.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                AppLocale.tr(
                                  'Keuntungan: ${g.perks}',
                                  'Perks: ${g.perks}',
                                ),
                                style: AppTypography.caption.copyWith(
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 12),
              Text(
                AppLocale.tr(
                  '2. Skala Khusus Kontributor (3 Tier)',
                  '2. Contributor Tier Scale (3 Tiers)',
                ),
                style: AppTypography.title.copyWith(color: AppColors.forest),
              ),
              const SizedBox(height: 8),
              ...ContributorTier.allTiers.map((t) {
                final active = t.tier == currentContribTier.tier;
                final rangeLabel = t.nextTierTarget == null
                    ? AppLocale.tr(
                        '${t.minContributions}+ kontribusi',
                        '${t.minContributions}+ contributions',
                      )
                    : AppLocale.tr(
                        '${t.minContributions}–${t.nextTierTarget! - 1} kontribusi',
                        '${t.minContributions}–${t.nextTierTarget! - 1} contributions',
                      );
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: active ? AppColors.sage.withValues(alpha: 0.65) : AppColors.bgCard,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: active ? AppColors.forest : AppColors.warmBorder,
                      width: active ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(t.icon, size: 18, color: t.primaryColor),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Tier ${t.tier}/3 • ${t.name}',
                                    style: AppTypography.title.copyWith(fontSize: 13),
                                  ),
                                ),
                                Text(
                                  rangeLabel,
                                  style: AppTypography.withTabularFigures(
                                    AppTypography.caption.copyWith(
                                      color: AppColors.forest,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t.description,
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  /// Sumber tunggal (single source of truth) perhitungan statistik & Tier Kontributor
  /// khusus akun aktif agar kartu atas, tab +Kontributor, dan fitur Bagikan selalu 100% sinkron.
  ({
    int proposedCount,
    int reviewAndReportCount,
    int hostedTripsCount,
    int totalContrib,
    ContributorTier tier,
  }) _computeContributorStats() {
    final proposedCount = UsulDestinasiSheet.submittedCount;
    final ratingStore = OrganizerRatingStore.instance;
    final myReportCount = ApiConfig.isAuthenticated
        ? DestinationClosureReportService.instance.countReportsForUser(
            userId: ApiConfig.currentUserId,
            phone: ApiConfig.currentUserPhone,
          )
        : 0;
    final reviewAndReportCount = ratingStore.allReviews.length + myReportCount;
    final hostedTripsCount = ratingStore.completedTripsAsOrganizer;
    final totalContrib =
        proposedCount + reviewAndReportCount + hostedTripsCount;
    final tier = ContributorTier.fromContributionCount(totalContrib);
    return (
      proposedCount: proposedCount,
      reviewAndReportCount: reviewAndReportCount,
      hostedTripsCount: hostedTripsCount,
      totalContrib: totalContrib,
      tier: tier,
    );
  }

  void _openProfileAchievementShare({
    required String profileDisplayName,
    ProfileShareMode initialMode = ProfileShareMode.penjelajah,
  }) {
    final gameService = GamificationService.instance;
    final challenge = gameService.primaryChallenge;
    final contribStats = _computeContributorStats();
    final visitedLocs = gameService.activityHistory
        .map((a) => a.destinationTitle)
        .toSet()
        .toList();
    final contributedLocs = UsulDestinasiSheet.submittedSummaries
        .map((s) => s['name'] ?? '')
        .where((n) => n.isNotEmpty)
        .toList();

    showProfileAchievementShareSheet(
      context,
      userName: profileDisplayName,
      userOrigin: _safeProfileOrigin,
      explorerGradeTitle: gameService.currentGrade.title,
      explorerLevel: gameService.currentGrade.level,
      totalCheckIns: gameService.totalCheckpoints,
      passportStamps: challenge.currentCheckpoints,
      passportTarget: challenge.targetCheckpoints,
      totalXp: gameService.currentXp,
      visitedLocations: visitedLocs,
      proposedCount: contribStats.proposedCount,
      reviewAndReportCount: contribStats.reviewAndReportCount,
      hostedTripsCount: contribStats.hostedTripsCount,
      contributedLocations: contributedLocs,
      initialMode: initialMode,
    );
  }

  Widget _buildProfileView() {
    return ValueListenableBuilder<UserProfile?>(
      valueListenable: ApiConfig.authNotifier,
      builder: (context, authUser, _) {
        final isLoggedIn =
            (authUser != null && ApiConfig.isAuthenticated) && !_isCurrentGuest;
        final profileDisplayName =
            isLoggedIn ? authUser.fullName : _safeProfileName;
        final profileDisplayPhone =
            isLoggedIn ? authUser.phoneNumber : _safeProfilePhone;
        final profileInitials =
            isLoggedIn ? authUser.initials : _safeProfileInitials;

        return Column(
          children: [
            // Sticky Header Profil (Ringkas + Tombol Bagikan Pencapaian)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: const BoxDecoration(
                color: AppColors.cream,
                border: Border(
                  bottom: BorderSide(color: AppColors.warmBorder),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isLoggedIn
                              ? AppLocale.tr('AKUN WISGO', 'WISGO ACCOUNT')
                              : AppLocale.tr('MODE TAMU', 'GUEST MODE'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                            color: AppColors.brush,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          isLoggedIn
                              ? AppLocale.tr('Profil Saya', 'My Profile')
                              : AppLocale.tr('Akun Tamu', 'Guest Account'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                            letterSpacing: -0.3,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isLoggedIn) ...[
                    Material(
                      color: AppColors.forest,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        key: const Key('profile_header_share_btn'),
                        onTap: () => _openProfileAchievementShare(
                          profileDisplayName: profileDisplayName,
                          initialMode: _profileSubTabIndex == 1
                              ? ProfileShareMode.kontributor
                              : ProfileShareMode.penjelajah,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.share_rounded,
                                size: 13,
                                color: AppColors.goldSoft,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                AppLocale.tr('Bagikan', 'Share'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isLoggedIn ? AppColors.sage : AppColors.warmBorder,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isLoggedIn
                            ? AppColors.sageBorder
                            : AppColors.warmBorder,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isLoggedIn
                              ? Icons.verified_rounded
                              : Icons.person_outline_rounded,
                          size: 13,
                          color: isLoggedIn ? AppColors.forest : AppColors.muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isLoggedIn
                              ? AppLocale.tr('Terverifikasi', 'Verified')
                              : AppLocale.tr('Tamu', 'Guest'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color:
                                isLoggedIn ? AppColors.forest : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Scrollable Profile Content
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 116),
                children: [
                  // Mode Tamu: 1 Banner CTA Login Bersih (tanpa 3 tombol duplikat)
                  if (!isLoggedIn) ...[
                    _buildGuestLoginCtaBanner(),
                    const SizedBox(height: 16),
                    _buildProfileQuickShortcutsRow(),
                    const SizedBox(height: 16),
                    _buildProfileDeviceSettingsCard(),
                  ] else ...[
                    // 1. Kartu Identitas + Ringkasan XP & Aksi Share Pencapaian
                    _buildProfileIdentityHeroCard(
                      profileDisplayName: profileDisplayName,
                      profileDisplayPhone: profileDisplayPhone,
                      profileInitials: profileInitials,
                    ),
                    const SizedBox(height: 14),

                    // 2. Segmented Role Switcher: +Penjelajah | +Kontributor | Tiket & Akun
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppColors.creamSubtle,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: Row(
                        children: [
                          _buildProfileSubTabButton(
                            key: const Key('profile_tab_penjelajah'),
                            index: 0,
                            label: AppLocale.tr('+Penjelajah', '+Explorer'),
                            icon: Icons.explore_rounded,
                          ),
                          _buildProfileSubTabButton(
                            key: const Key('profile_tab_kontributor'),
                            index: 1,
                            label: AppLocale.tr('+Kontributor', '+Contributor'),
                            icon: Icons.volunteer_activism_rounded,
                          ),
                          _buildProfileSubTabButton(
                            key: const Key('profile_tab_akun'),
                            index: 2,
                            label: AppLocale.tr('e-Tiket', 'e-Tickets'),
                            icon: Icons.confirmation_number_rounded,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3. Konten Terstruktur Sesuai Tab Aktif
                    if (_profileSubTabIndex == 0)
                      _buildProfilePenjelajahTab(profileDisplayName)
                    else if (_profileSubTabIndex == 1)
                      _buildProfileKontributorTab(profileDisplayName)
                    else
                      _buildProfileTiketAkunTab(profileDisplayName),

                    // 4. Bantuan, Pengaturan & Akun (Selalu rapi di paling bawah)
                    const SizedBox(height: 20),
                    const Divider(height: 1, color: AppColors.warmBorder),
                    const SizedBox(height: 16),
                    Padding(
                      padding: const EdgeInsets.only(left: 2, bottom: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 14,
                            decoration: BoxDecoration(
                              color: AppColors.forest,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            AppLocale.tr(
                              'Bantuan & Pengaturan',
                              'Help & Settings',
                            ),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _buildProfileQuickShortcutsRow(),
                    const SizedBox(height: 14),
                    _buildProfileDeviceSettingsCard(),
                    const SizedBox(height: 18),
                    AccountActionSection(
                  userName: profileDisplayName,
                  isDeletionScheduled: AuthSession.instance.isDeletionScheduled,
                  scheduledDeletionDate:
                      AuthSession.instance.formattedDeletionDate,
                  deletionDaysRemaining:
                      AuthSession.instance.deletionDaysRemaining,
                  onConfirmLogout: () {
                    unawaited(
                      AuthSession.instance.logoutFromServer(allDevices: false),
                    );
                    setState(() {
                      _activeTabIndex = 0;
                      _isGuestMode = true;
                      _profileName = 'Tamu (Guest)';
                      _profilePhone = '';
                      _profileRole = 'Mode Tamu';
                      _profileOrigin = 'Sumatera Barat';
                      _joinedOpenTripIds.clear();
                    });
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).clearSnackBars();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: AppColors.ink,
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 3),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        content: Row(
                          children: [
                            const Icon(
                              Icons.check_circle_outline_rounded,
                              color: AppColors.sage,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                AppLocale.tr(
                                  'Berhasil keluar dari akun. Anda kini dalam Mode Tamu.',
                                  'Successfully signed out. You are now in Guest Mode.',
                                ),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.cream,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'WISGO',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: AppColors.sage,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LoginScreen(),
                      ),
                    );
                  },
                  onConfirmLogoutAllDevices: () {
                    unawaited(
                      AuthSession.instance.logoutFromServer(allDevices: true),
                    );
                    setState(() {
                      _activeTabIndex = 0;
                      _isGuestMode = true;
                      _profileName = 'Tamu (Guest)';
                      _profilePhone = '';
                      _profileRole = 'Mode Tamu';
                      _profileOrigin = 'Sumatera Barat';
                      _joinedOpenTripIds.clear();
                    });
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).clearSnackBars();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: AppColors.ink,
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 3),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        content: Row(
                          children: [
                            const Icon(
                              Icons.verified_user_outlined,
                              color: AppColors.sage,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                AppLocale.tr(
                                  'Berhasil keluar dari seluruh perangkat. Semua sesi aktif telah dicabut.',
                                  'Signed out from all devices. Every active session has been revoked.',
                                ),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.cream,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'WISGO',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: AppColors.sage,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LoginScreen(),
                      ),
                    );
                  },
                  onConfirmDeleteAccount: () async {
                    if (ApiConfig.isAuthenticated) {
                      final res = await ApiService.requestAccountDeletion();
                      if (!mounted) return;
                      if (!res.isSuccess) {
                        _showAppToast(
                          res.message.isNotEmpty
                              ? res.message
                              : AppLocale.tr(
                                  'Gagal mengajukan penghapusan akun. Coba lagi.',
                                  'Failed to schedule account deletion. Please try again.',
                                ),
                        );
                        return;
                      }
                      DateTime? serverDue;
                      if (res.data is Map<String, dynamic>) {
                        final rawDue =
                            (res.data as Map<String, dynamic>)['deletion_scheduled_at']
                                ?.toString();
                        if (rawDue != null && rawDue.isNotEmpty) {
                          serverDue = DateTime.tryParse(rawDue);
                        }
                      }
                      AuthSession.instance.requestAccountDeletion(
                        scheduledAt: serverDue,
                      );
                    } else {
                      AuthSession.instance.requestAccountDeletion();
                    }
                    final due = AuthSession.instance.formattedDeletionDate.isNotEmpty
                        ? AuthSession.instance.formattedDeletionDate
                        : '7 hari';
                    setState(() {});
                    _showAppToast(
                      AppLocale.tr(
                        'Penghapusan akun diajukan (jatuh tempo $due). Anda bisa membatalkan kapan saja selama masa tenggang 7 hari.',
                        'Account deletion scheduled for $due. You may cancel anytime during the 7-day grace period.',
                      ),
                    );
                  },
                  onCancelDeleteAccount: () async {
                    if (ApiConfig.isAuthenticated) {
                      final res = await ApiService.cancelAccountDeletion();
                      if (!mounted) return;
                      if (!res.isSuccess) {
                        _showAppToast(
                          res.message.isNotEmpty
                              ? res.message
                              : AppLocale.tr(
                                  'Gagal membatalkan pengajuan penghapusan akun.',
                                  'Failed to cancel account deletion request.',
                                ),
                        );
                        return;
                      }
                    }
                    AuthSession.instance.cancelAccountDeletion();
                    setState(() {});
                    _showAppToast(
                      AppLocale.tr(
                        'Pengajuan penghapusan akun dibatalkan. Akun Anda tetap aktif.',
                        'Account deletion request cancelled. Your account remains active.',
                      ),
                    );
                  },
                ),
                  ],

                  const SizedBox(height: 14),
                  const Center(
                    child: Text(
                      'WISGO • Rancak.in Sumatera Barat v1.0',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildProfileSubTabButton({
    required Key key,
    required int index,
    required String label,
    required IconData icon,
  }) {
    final active = _profileSubTabIndex == index;
    return Expanded(
      child: Material(
        key: key,
        color: active ? AppColors.forest : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _profileSubTabIndex = index),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: active ? AppColors.goldSoft : AppColors.muted,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: active ? Colors.white : AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileIdentityHeroCard({
    required String profileDisplayName,
    required String profileDisplayPhone,
    required String profileInitials,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.bgCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedBuilder(
                    animation: AuthSession.instance,
                    builder: (_, __) => WisgoProfileAvatar(
                      avatarMode: AuthSession.instance.avatarMode,
                      initials: profileInitials,
                      size: 56,
                      borderRadius: 18,
                    ),
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 11,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profileDisplayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$profileDisplayPhone • $_safeProfileOrigin',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.verified_user_rounded,
                          size: 11,
                          color: AppColors.forest,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            AppLocale.tr(
                              'OTP WhatsApp Terverifikasi',
                              'WhatsApp OTP Verified',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: AppColors.creamSubtle,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: _openEditProfileModal,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.edit_outlined,
                          size: 14,
                          color: AppColors.forest,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Edit',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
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
          const SizedBox(height: 11),
          // Badge Peran Penjelajah + Kontributor
          AnimatedBuilder(
            animation: Listenable.merge([
              GamificationService.instance,
              UsulDestinasiSheet.submittedRevision,
              OrganizerRatingStore.instance,
              DestinationClosureReportService.instance.reports,
            ]),
            builder: (context, _) {
              final gameService = GamificationService.instance;
              final grade = gameService.currentGrade;
              final contribStats = _computeContributorStats();
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: grade.primaryColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(grade.icon, size: 12, color: grade.primaryColor),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            AppLocale.tr('Penjelajah', 'Explorer'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: grade.primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Builder(
                    builder: (_) {
                      final cTier = contribStats.tier;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              cTier.icon,
                              size: 12,
                              color: AppColors.forest,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '${cTier.name} (Tier ${cTier.tier}/3)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          // Strip XP & 4 Metrik Kunci
          AnimatedBuilder(
            animation: Listenable.merge([
              GamificationService.instance,
              UsulDestinasiSheet.submittedRevision,
              OrganizerRatingStore.instance,
              DestinationClosureReportService.instance.reports,
            ]),
            builder: (context, _) {
              final gameService = GamificationService.instance;
              final grade = gameService.currentGrade;
              final contribStats = _computeContributorStats();
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: InkWell(
                            key: const Key('btn_grade_scale_info'),
                            onTap: () => _showGradeScaleGuideSheet(
                              context,
                              currentGrade: grade,
                              currentContribTier: contribStats.tier,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Grade ${grade.level}/5 • ${grade.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Icon(
                                  Icons.info_outline_rounded,
                                  size: 14,
                                  color: AppColors.forest,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${gameService.currentXp} / ${gameService.targetXpForNextLevel} XP',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: grade.primaryColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: gameService.levelProgressRatio,
                        backgroundColor: AppColors.warmBorder,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          grade.primaryColor,
                        ),
                        minHeight: 6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${grade.name}: ${grade.description}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                          height: 1.35,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: AdventurerGrade.allGrades.map((g) {
                          final isCurrent = g.level == grade.level;
                          return Container(
                            margin: const EdgeInsets.only(right: 5),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? AppColors.forest
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isCurrent
                                    ? AppColors.forest
                                    : AppColors.warmBorder,
                              ),
                            ),
                            child: Text(
                              '${g.level}. ${g.name}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isCurrent
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: isCurrent
                                    ? Colors.white
                                    : AppColors.muted,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 11),
                    Row(
                      children: [
                        Expanded(
                          child: _buildCompactProfileStat(
                            value: '${gameService.totalCheckpoints}',
                            label: 'Check-In',
                            onTap: () =>
                                setState(() => _profileSubTabIndex = 0),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 24,
                          color: AppColors.warmBorder,
                        ),
                        Expanded(
                          child: _buildCompactProfileStat(
                            value: '${contribStats.totalContrib}',
                            label: AppLocale.tr('Kontribusi', 'Contributions'),
                            onTap: () =>
                                setState(() => _profileSubTabIndex = 1),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 24,
                          color: AppColors.warmBorder,
                        ),
                        Expanded(
                          child: _buildCompactProfileStat(
                            value: '${gameService.totalTrips}',
                            label: 'Trip Go',
                            onTap: () =>
                                setState(() => _profileSubTabIndex = 2),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 24,
                          color: AppColors.warmBorder,
                        ),
                        Expanded(
                          child: _buildCompactProfileStat(
                            value: '${gameService.currentXp}',
                            label: 'XP',
                            onTap: _openDigitalPassportModal,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('profile_share_achievement_btn'),
              onPressed: () => _openProfileAchievementShare(
                profileDisplayName: profileDisplayName,
                initialMode: _profileSubTabIndex == 1
                    ? ProfileShareMode.kontributor
                    : ProfileShareMode.penjelajah,
              ),
              icon: const Icon(Icons.photo_camera_back_rounded, size: 16),
              label: Text(
                AppLocale.tr(
                  'Bagikan Pencapaian Lokasi (Foto Sendiri)',
                  'Share Location Achievement (Own Photo)',
                ),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.forest,
                backgroundColor: AppColors.creamSubtle,
                side: const BorderSide(color: AppColors.sageBorder),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          if (!_isCurrentGuest && !AuthSession.instance.isProfileComplete) ...[
            const SizedBox(height: 10),
            Material(
              color: AppColors.coralTint,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: const Key('btn_profile_incomplete_banner'),
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => CompleteProfileScreen(
                        phoneNumber: AuthSession.instance.userPhone,
                        returnResultOnFinish: true,
                      ),
                    ),
                  );
                  if (mounted) setState(() {});
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.terracotta.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: AppColors.terracotta,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppLocale.tr(
                            'Profil belum lengkap — Lengkapi sekarang',
                            'Profile incomplete — Complete now',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.terracotta,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppColors.terracotta,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // TAB 1 PROFIL: +PENJELAJAH
  Widget _buildProfilePenjelajahTab(String profileDisplayName) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Kartu Paspor Digital & Pencapaian Penjelajah (Latar FOTO asli, bukan warna solid)
        AnimatedBuilder(
          animation: GamificationService.instance,
          builder: (context, _) {
            final gameService = GamificationService.instance;
            final challenge = gameService.primaryChallenge;
            return ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      'assets/images/activity_pagaruyung.jpg',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Image.asset(
                        'assets/images/splash_bg_1.jpg',
                        fit: BoxFit.cover,
                      ), cacheWidth: 800),
                  ),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xD815291C),
                            Color(0xB81E3826),
                            Color(0xE80F1E14),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color:
                                      AppColors.goldSoft.withValues(alpha: 0.6),
                                ),
                              ),
                              child: Text(
                                AppLocale.tr(
                                  'PENJELAJAH • PASPOR MINANG',
                                  'EXPLORER • MINANG PASSPORT',
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: AppColors.goldSoft,
                                ),
                              ),
                            ),
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.workspace_premium_rounded,
                                color: AppColors.goldSoft,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          AppLocale.tr(
                            'Stempel & Lencana Penjelajah',
                            'Explorer Stamps & Badges',
                          ),
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppLocale.tr(
                            'Check-in GPS di kawasan wisata (< 100m) untuk mengumpulkan stempel resmi nagari & naik peringkat.',
                            'Check in via GPS at attractions (< 100m) to collect official village stamps & level up.',
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFFE2E6E0),
                            height: 1.38,
                          ),
                        ),
                        const SizedBox(height: 14),
                        InkWell(
                          onTap: () => ChallengesListSheet.show(context),
                          borderRadius: BorderRadius.circular(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      AppLocale.tr(
                                        '${challenge.currentCheckpoints} dari ${challenge.targetCheckpoints} Destinasi Nagari',
                                        '${challenge.currentCheckpoints} of ${challenge.targetCheckpoints} Nagari Destinations',
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.goldSoft,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    AppLocale.tr(
                                      '${challenge.progressPercent}% • Tantangan',
                                      '${challenge.progressPercent}% • Challenge',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius:
                                    const BorderRadius.all(Radius.circular(99)),
                                child: LinearProgressIndicator(
                                  value: challenge.progressRatio,
                                  backgroundColor: Colors.white24,
                                  valueColor: const AlwaysStoppedAnimation<Color>(
                                    AppColors.goldSoft,
                                  ),
                                  minHeight: 6,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                AppLocale.tr(
                                  'Koleksi Lencana Wisata',
                                  'Explorer Badge Showcase',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.goldSoft,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              AppLocale.tr(
                                '${gameService.unlockedBadgeCount} Terbuka • ${gameService.lockedBadgeCount} Terkunci',
                                '${gameService.unlockedBadgeCount} Unlocked • ${gameService.lockedBadgeCount} Locked',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFFE2E6E0),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: gameService.badges.map((badge) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: _buildBadgeChip(
                                  badge.title,
                                  isUnlocked: badge.isUnlocked,
                                  subtitle: badge.isUnlocked
                                      ? badge.subtitle
                                      : badge.requirementDescription,
                                  icon: badge.icon,
                                  color: badge.color,
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _openDigitalPassportModal,
                                icon: const Icon(
                                  Icons.verified_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  AppLocale.tr(
                                    'Paspor Digital',
                                    'Digital Passport',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.goldSoft,
                                  foregroundColor: const Color(0xFF1A2519),
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 11,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _openProfileAchievementShare(
                                  profileDisplayName: profileDisplayName,
                                  initialMode: ProfileShareMode.penjelajah,
                                ),
                                icon: const Icon(
                                  Icons.share_rounded,
                                  size: 15,
                                ),
                                label: Text(
                                  AppLocale.tr('Bagikan Foto', 'Share Photo'),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.45),
                                  ),
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.12),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 11,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 12),

        // Aksi Cepat +Penjelajah
        Row(
          children: [
            Expanded(
              child: _buildProfileActionTile(
                icon: Icons.qr_code_scanner_rounded,
                iconBg: AppColors.sage,
                iconColor: AppColors.forest,
                title: AppLocale.tr('+ Check-In Lokasi', '+ Location Check-In'),
                subtitle: AppLocale.tr('Verifikasi GPS < 100m', 'GPS Verification < 100m'),
                onTap: _openQrScannerModal,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildProfileActionTile(
                icon: Icons.map_rounded,
                iconBg: AppColors.infoBg,
                iconColor: AppColors.info,
                title: AppLocale.tr('+ Jelajah Peta', '+ Explore Map'),
                subtitle: AppLocale.tr('Temukan spot sekitar', 'Find nearby spots'),
                onTap: () => setState(() => _activeTabIndex = 3),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Riwayat Aktivitas Penjelajah
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10, right: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      size: 17,
                      color: AppColors.forest,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        AppLocale.tr('Riwayat Aktivitas', 'Activity History'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ActivityHistoryScreen(),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Text(
                          AppLocale.tr('Lihat Semua', 'View All'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.forest,
                          ),
                        ),
                        const SizedBox(width: 3),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 11,
                          color: AppColors.forest,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        AnimatedBuilder(
          animation: GamificationService.instance,
          builder: (context, _) {
            final history = GamificationService.instance.activityHistory;
            if (history.isEmpty) {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.warmBorder),
                ),
                child: Text(
                  AppLocale.tr(
                    'Belum ada aktivitas. Mulai check-in di destinasi pertamamu!',
                    'No activity yet. Start checking in at your first destination!',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              );
            }
            final preview = history.take(2).toList();
            return Row(
              children: List.generate(preview.length, (i) {
                final item = preview[i];
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: i == 0 && preview.length > 1 ? 10 : 0,
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.bgCard,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.warmBorder),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.ink.withValues(alpha: 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(17),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ActivityHistoryScreen(),
                                ),
                              );
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  height: 92,
                                  width: double.infinity,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.asset(
                                        item.resolvedImageAsset,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => Container(
                                          color: item.iconColor
                                              .withValues(alpha: 0.14),
                                          child: Icon(
                                            item.icon,
                                            size: 28,
                                            color: item.iconColor,
                                          ),
                                        ), cacheWidth: 800),
                                      const DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Color(0x28000000),
                                              Color(0x00000000),
                                              Color(0x52000000),
                                            ],
                                            stops: [0.0, 0.45, 1.0],
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        top: 7,
                                        right: 7,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.forest
                                                .withValues(alpha: 0.88),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: Colors.white
                                                  .withValues(alpha: 0.28),
                                            ),
                                          ),
                                          child: Text(
                                            '+${item.xpEarned} XP',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Positioned(
                                        left: 7,
                                        bottom: 7,
                                        child: Container(
                                          width: 24,
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: Colors.white
                                                .withValues(alpha: 0.92),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            item.icon,
                                            size: 13,
                                            color: item.iconColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(10, 9, 10, 10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        height: 32,
                                        child: Text(
                                          item.destinationTitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.ink,
                                            height: 1.25,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.place_outlined,
                                            size: 12,
                                            color: AppColors.muted,
                                          ),
                                          const SizedBox(width: 3),
                                          Expanded(
                                            child: Text(
                                              item.region,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            );
          },
        ),
        const SizedBox(height: 18),

        // Jejak WISGO & Travel Experience
        _buildTravelExperienceProfileSection(),
      ],
    );
  }

  // TAB 2 PROFIL: +KONTRIBUTOR
  Widget _buildProfileKontributorTab(String profileDisplayName) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        UsulDestinasiSheet.submittedRevision,
        OrganizerRatingStore.instance,
        DestinationClosureReportService.instance.reports,
      ]),
      builder: (context, _) {
        final proposals = UsulDestinasiSheet.submittedSummaries;
        final ratingStore = OrganizerRatingStore.instance;
        final reviews = ratingStore.allReviews;
        final contribStats = _computeContributorStats();
        final contributorTier = contribStats.tier;
        final tierTitle =
            'Tier ${contributorTier.tier}/3 • ${contributorTier.name}';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Kartu Banner Kontributor (Latar FOTO lanskap, bukan warna solid!)
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      'assets/images/activity_lembah_anai.jpg',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Image.asset(
                        'assets/images/splash_bg_2.jpg',
                        fit: BoxFit.cover,
                      ), cacheWidth: 800),
                  ),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xD8122618),
                            Color(0xB4193522),
                            Color(0xE80C1A10),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color:
                                      AppColors.goldSoft.withValues(alpha: 0.6),
                                ),
                              ),
                              child: Text(
                                AppLocale.tr(
                                  'KONTRIBUTOR WISGO SUMBAR',
                                  'WISGO WEST SUMATRA CONTRIBUTOR',
                                ),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: AppColors.goldSoft,
                                ),
                              ),
                            ),
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.volunteer_activism_rounded,
                                color: AppColors.goldSoft,
                                size: 19,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tierTitle,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppLocale.tr(
                            'Bantu memetakan wisata baru, kelola Open Trip berlisensi, dan jaga akurasi informasi lapangan Sumatera Barat.',
                            'Help map new destinations, host licensed Open Trips, and keep West Sumatra field information accurate.',
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFFE2E6E0),
                            height: 1.38,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            _buildPhotoCardMiniStat(
                              '${contribStats.proposedCount}',
                              AppLocale.tr('Usul Wisata', 'Proposals'),
                            ),
                            const SizedBox(width: 8),
                            _buildPhotoCardMiniStat(
                              '${contribStats.reviewAndReportCount}',
                              AppLocale.tr('Ulasan/Lapor', 'Reviews/Reports'),
                            ),
                            const SizedBox(width: 8),
                            _buildPhotoCardMiniStat(
                              '${contribStats.hostedTripsCount}',
                              AppLocale.tr('Trip Dikelola', 'Hosted Trips'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                key: const Key('profile_kontributor_usul_btn'),
                                onPressed: _openUsulDestinasiModal,
                                icon: const Icon(
                                  Icons.add_location_alt_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  AppLocale.tr('+ Usul Wisata', '+ Propose Spot'),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.goldSoft,
                                  foregroundColor: const Color(0xFF1A2519),
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 11,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                key: const Key('profile_kontributor_share_btn'),
                                onPressed: () => _openProfileAchievementShare(
                                  profileDisplayName: profileDisplayName,
                                  initialMode: ProfileShareMode.kontributor,
                                ),
                                icon: const Icon(
                                  Icons.share_rounded,
                                  size: 15,
                                ),
                                label: Text(
                                  AppLocale.tr('Bagikan Foto', 'Share Photo'),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.45),
                                  ),
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.12),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 11,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Aksi Cepat +Kontributor
            Row(
              children: [
                Expanded(
                  child: _buildProfileActionTile(
                    icon: Icons.add_location_alt_rounded,
                    iconBg: AppColors.sage,
                    iconColor: AppColors.forest,
                    title: AppLocale.tr('+ Usul Destinasi', '+ Propose Spot'),
                    subtitle: AppLocale.tr('Tambahkan spot baru', 'Add a new place'),
                    onTap: _openUsulDestinasiModal,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildProfileActionTile(
                    icon: Icons.hiking_rounded,
                    iconBg: AppColors.warningBg,
                    iconColor: AppColors.warningDark,
                    title: AppLocale.tr('+ Kelola Trip Go', '+ Manage Trip Go'),
                    subtitle: AppLocale.tr('Hub Penyelenggara', 'Organizer Hub'),
                    onTap: _openTripGoGuideModal,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Daftar Usulan Destinasi Saya
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.bgCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 18,
                              color: AppColors.forest,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                AppLocale.tr('Usulan Destinasi Saya', 'My Destination Proposals'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          AppLocale.tr(
                            '${proposals.length} Lokasi',
                            '${proposals.length} Spots',
                          ),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (proposals.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: AppColors.creamSubtle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: Text(
                        AppLocale.tr(
                          'Belum ada lokasi wisata yang Anda usulkan. Tekan "+ Usul Wisata" untuk menambahkan destinasi baru dan tercatat sebagai Kontributor WISGO.',
                          'You haven\'t proposed any destinations yet. Tap "+ Propose Spot" to add a new place and become a WISGO Contributor.',
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                          height: 1.4,
                        ),
                      ),
                    )
                  else
                    ...proposals.map(
                      (p) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: AppColors.cream,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.sageBorder),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.verified_rounded,
                              size: 18,
                              color: AppColors.forest,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p['name'] ?? '-',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  Text(
                                    '${p['region'] ?? ''} • ${p['category'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.warningBg,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                AppLocale.tr('Verifikasi', 'Reviewing'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.warningDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Pencapaian & Rating Penyelenggara Open Trip
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.bgCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(
                              Icons.workspace_premium_rounded,
                              size: 18,
                              color: AppColors.goldMinang,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                AppLocale.tr(
                                  'Pencapaian Penyelenggara',
                                  'Organizer Achievements',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warningBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 14,
                              color: AppColors.warning,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              AppLocale.tr(
                                '${ratingStore.overallAccountRating} (${reviews.length} Ulasan)',
                                '${ratingStore.overallAccountRating} (${reviews.length} Reviews)',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.warningDark,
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
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.sage,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Text(
                                '${ratingStore.completedTripsAsOrganizer}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                              Text(
                                AppLocale.tr('Trip Selesai', 'Completed Trips'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.forest,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.creamSubtle,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.warmBorder),
                          ),
                          child: Column(
                            children: [
                              Text(
                                ratingStore.overallAccountRating >= 4.8
                                    ? AppLocale.tr('Pemandu Prima', 'Top Guide')
                                    : AppLocale.tr('Terverifikasi', 'Verified'),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              Text(
                                AppLocale.tr('Lencana Akun', 'Account Badge'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (reviews.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  AppLocale.tr(
                                    'Ulasan Terbaru • ${reviews.first.reviewerName}',
                                    'Latest Review • ${reviews.first.reviewerName}',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.forest,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '★ ${reviews.first.rating}.0',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.warningDark,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            reviews.first.comment,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.ink,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // TAB 3 PROFIL: TIKET & AKUN
  Widget _buildProfileTiketAkunTab(String profileDisplayName) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Riwayat e-Tiket Trip Go Saya
        AnimatedBuilder(
          animation: TripETicketStore.instance,
          builder: (context, _) {
            final tickets = TripETicketStore.instance.tickets;
            return Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.bgCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(
                              Icons.confirmation_number_rounded,
                              size: 18,
                              color: AppColors.forest,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                AppLocale.tr('Riwayat e-Tiket Trip Go', 'Trip Go e-Ticket History'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.sage,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          AppLocale.tr(
                            '${tickets.length} Tiket',
                            '${tickets.length} Tickets',
                          ),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.forest,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (tickets.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.creamSubtle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.warmBorder),
                      ),
                      child: Text(
                        AppLocale.tr(
                          'Belum ada e-Tiket Trip Go. Setelah Anda melakukan Daftar & Bayar di Trip Go, e-Tiket resmi akan otomatis tersimpan di sini & di Notifikasi untuk diunduh/print PDF.',
                          'No Trip Go e-Tickets yet. Once you register & pay for a Trip Go, your official e-Ticket will appear here & in Notifications for PDF download.',
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                          height: 1.4,
                        ),
                      ),
                    )
                  else
                    ...tickets.map(
                      (t) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.cream,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.sageBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  t.bookingCode,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.forest,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: t.normalizedEscrowStatus == 'REFUNDED'
                                        ? AppColors.dangerBg
                                        : AppColors.successBg,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    t.shortStatusLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: t.normalizedEscrowStatus == 'REFUNDED'
                                          ? AppColors.danger
                                          : AppColors.success,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              t.tripTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              AppLocale.tr(
                                '${t.departureDate} • ${t.departureTime} • ${t.participantCount} Orang',
                                '${t.departureDate} • ${t.departureTime} • ${t.participantCount} Pax',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => showTripETicketSheet(
                                      context,
                                      t,
                                      onTicketMutated: () {
                                        if (!_isOfflineMode) {
                                          unawaited(_fetchOpenTripsFromBackend());
                                        }
                                        if (mounted) setState(() {});
                                      },
                                    ),
                                    icon: const Icon(
                                      Icons.qr_code_2_rounded,
                                      size: 15,
                                    ),
                                    label: Text(
                                      AppLocale.tr('Lihat Tiket', 'View Ticket'),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.forest,
                                      side: const BorderSide(
                                        color: AppColors.sageBorder,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () =>
                                        printOrDownloadTripETicketPdf(
                                      context,
                                      t,
                                    ),
                                    icon: const Icon(
                                      Icons.picture_as_pdf_rounded,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'Print PDF',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.forest,
                                      foregroundColor: AppColors.cream,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildPhotoCardMiniStat(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.36),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFFE0E6DF),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileActionTile({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: AppColors.bgCard,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 17, color: iconColor),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
    );
  }

  Widget _buildProfileQuickShortcutsRow() {
    return Row(
      children: [
        Expanded(
          child: _buildProfileActionTile(
            icon: Icons.translate_rounded,
            iconBg: AppColors.warningBg,
            iconColor: AppColors.warningDark,
            title: AppLocale.tr('Kamus Minang', 'Minang Dictionary'),
            subtitle: AppLocale.tr('Audio & Budaya', 'Audio & Culture'),
            onTap: _openKamusMinangScreen,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildProfileActionTile(
            icon: Icons.health_and_safety_rounded,
            iconBg: AppColors.dangerBg,
            iconColor: AppColors.danger,
            title: AppLocale.tr('Darurat SOS', 'Emergency SOS'),
            subtitle: AppLocale.tr('Hotline & Berita', 'Hotline & News'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const HazardSosScreen(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProfileDeviceSettingsCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: Text(
            AppLocale.tr('Pengaturan Perangkat', 'Device Settings'),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.2,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.bgCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(
                        color: AppColors.infoBg,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.language_rounded,
                        size: 18,
                        color: AppColors.info,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        AppLocale.tr('Bahasa Aplikasi', 'App Language'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const LanguageTogglePill(),
                  ],
                ),
              ),
              const Divider(
                height: 1,
                indent: 60,
                color: AppColors.warmBorder,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: _isOfflineMode
                            ? AppColors.warningBg
                            : AppColors.sage,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _isOfflineMode
                            ? Icons.cloud_off_rounded
                            : Icons.offline_pin_rounded,
                        size: 18,
                        color: _isOfflineMode
                            ? AppColors.warningDark
                            : AppColors.forest,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        AppLocale.tr('Mode Tanpa Sinyal', 'Offline Mode'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    Switch.adaptive(
                      value: _isOfflineMode,
                      activeTrackColor: AppColors.forest,
                      onChanged: (v) {
                        NetworkGpsMonitorService.instance
                            .setSimulatedOffline(v);
                        setState(() => _isOfflineMode = v);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }


  /// Banner ajakan masuk / registrasi untuk pengunjung Mode Tamu (Guest Mode)
  Widget _buildGuestLoginCtaBanner() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF7F4EE), Color(0xFFEFE8DB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFFD4C5B3),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.forest,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.forest.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.waving_hand_rounded,
                  color: AppColors.goldSoft,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocale.tr('Ayo Masuk ke Akun Anda!', 'Sign in to Your Account!'),
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppLocale.tr(
                        'Simpan data & progres petualangan Anda',
                        'Save your progress & adventure badges',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            AppLocale.tr(
              'Anda saat ini berada dalam Mode Tamu. Semua tab (Beranda, Open Trip, Peta, Kamus Minang) bebas dijelajahi! Masuk atau daftar akun untuk menyimpan riwayat perjalanan, mengoleksi stempel Paspor Minang, dan sinkronisasi lintas perangkat.',
              'You are exploring in Guest Mode. All tabs (Home, Open Trip, Map, Minang Dictionary) are fully accessible! Sign in to permanently save your journey logs, unlock passport stamps, and sync across devices.',
            ),
            style: const TextStyle(
              fontSize: 11.5,
              color: Color(0xFF4A453E),
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD4C5B3).withValues(alpha: 0.6)),
            ),
            child: Column(
              children: [
                _buildGuestFeatureRow(
                  Icons.military_tech_rounded,
                  AppColors.warning,
                  AppLocale.tr('5 Tingkat Grade & Lencana Petualang', '5 Adventurer Grades & Badges'),
                  AppLocale.tr('Kumpulkan XP dari check point & selesaikan challenge', 'Earn XP from check points & complete challenges'),
                ),
                const Divider(height: 16, color: AppColors.warmBorder),
                _buildGuestFeatureRow(
                  Icons.verified_rounded,
                  AppColors.forest,
                  AppLocale.tr('Paspor Digital Minang', 'Minang Digital Passport'),
                  AppLocale.tr('Stempel resmi nagari & bukti penjelajahan GPS', 'Official nagari stamps & GPS exploration proof'),
                ),
                const Divider(height: 16, color: AppColors.warmBorder),
                _buildGuestFeatureRow(
                  Icons.history_rounded,
                  AppColors.info,
                  AppLocale.tr('Riwayat Perjalanan & Aktivitas', 'Journey Logs & Timeline'),
                  AppLocale.tr('Simpan jejak rute wisata & sinkronisasi antar-perangkat', 'Save exploration routes & sync across devices'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              },
              icon: const Icon(Icons.login_rounded, size: 16),
              label: Text(
                AppLocale.tr('Masuk / Buat Akun Sekarang', 'Sign In / Register Now'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.forest,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuestFeatureRow(
    IconData icon,
    Color color,
    String title,
    String subtitle,
  ) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 17),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 1.5),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.muted,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded, size: 10, color: Colors.grey.shade600),
              const SizedBox(width: 2),
              Text(
                AppLocale.tr('Terkunci', 'Locked'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTravelExperienceProfileSection() {
    return AnimatedBuilder(
      animation: GamificationService.instance,
      builder: (context, _) {
        final gameService = GamificationService.instance;
        final jejakTrips = ApiConfig.isAuthenticated
            ? gameService.userTrips
            : <TravelExperience>[];
        final latestTrip = jejakTrips.isNotEmpty ? jejakTrips.first : null;
        final summary = gameService.tripsSummary;
        final visitedCount = ApiConfig.isAuthenticated
            ? (summary.visitedCount > 0 ? summary.visitedCount : jejakTrips.length)
            : 0;
        final totalDestinations = summary.totalDestinations > 0 ? summary.totalDestinations : 20;
        final displayLevelTitle = ApiConfig.isAuthenticated
            ? (summary.levelTitle.isNotEmpty ? summary.levelTitle : gameService.currentGrade.title)
            : 'Pemula';
        final displayXp = ApiConfig.isAuthenticated
            ? (summary.totalXp > 0 ? summary.totalXp : gameService.currentXp)
            : 0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section Header: Jejak WISGO (Item 1-2 Kampanye Sosial)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.travel_explore_rounded,
                              color: AppColors.forest,
                              size: 19,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Jejak WISGO',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppLocale.tr(
                            'Pamerkan momen wisatamu ke IG Story, TikTok, atau WA Status',
                            'Share your travel moments to IG Story, TikTok, or WA Status',
                          ),
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.ink.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.successBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.successBorder),
                    ),
                    child: const Text(
                      'Viral Share',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.success,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Compact Summary Card Jejak WISGO + tombol Lihat Semua
            Container(
              padding: const EdgeInsets.all(14),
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
                  Row(
                    children: [
                      _buildAggregatedStatItem(
                        '$visitedCount/$totalDestinations',
                        '',
                        AppLocale.tr('Destinasi', 'Destinations'),
                        Icons.explore_rounded,
                        AppColors.forest,
                      ),
                      _buildAggregatedDivider(),
                      _buildAggregatedStatItem(
                        latestTrip != null ? '#${latestTrip.stampNumber}' : '#0',
                        '',
                        AppLocale.tr('Stempel', 'Stamps'),
                        Icons.verified_rounded,
                        AppColors.success,
                      ),
                      _buildAggregatedDivider(),
                      _buildAggregatedStatItem(
                        displayLevelTitle,
                        '',
                        AppLocale.tr('Gelar', 'Title'),
                        Icons.military_tech_rounded,
                        AppColors.warning,
                      ),
                      _buildAggregatedDivider(),
                      _buildAggregatedStatItem(
                        '$displayXp',
                        'XP',
                        AppLocale.tr('Poin Wisata', 'Travel XP'),
                        Icons.stars_rounded,
                        AppColors.info,
                      ),
                    ],
                  ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1, color: AppColors.warmBorder),
              ),
              if (latestTrip == null) ...[
                Text(
                  AppLocale.tr(
                    'Belum ada jejak wisata. Check-in GPS atau ikuti Trip Go untuk menorehkan jejak pertamamu.',
                    'No travel footprints yet. Check in via GPS or join a Trip Go to record your first journey.',
                  ),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        setState(() => _activeTabIndex = 0);
                      },
                      icon: const Icon(Icons.explore_rounded, size: 15),
                      label: Text(
                        AppLocale.tr(
                          'Jelajahi Destinasi Sekarang',
                          'Explore Destinations Now',
                        ),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.cream,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: AppColors.forest.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.place_rounded,
                          size: 16,
                          color: AppColors.forest,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLocale.tr(
                                'Jejak Terbaru • ${latestTrip.tripDate}',
                                'Latest Footprint • ${latestTrip.tripDate}',
                              ),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              latestTrip.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: ElevatedButton.icon(
                      key: const Key('btn_lihat_semua_jejak_wisgo'),
                      onPressed: () => _showAllJejakWisgoSheet(jejakTrips),
                      icon: const Icon(Icons.collections_bookmark_rounded, size: 16),
                      label: Text(
                        AppLocale.tr(
                          'Lihat Semua Jejak WISGO (${jejakTrips.length})',
                          'View All WISGO Footprints (${jejakTrips.length})',
                        ),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
      },
    );
  }

  void _showAllJejakWisgoSheet(List<TravelExperience> jejakTrips) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetCtx).size.height * 0.85,
          ),
          decoration: const BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.ink.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 10, 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.travel_explore_rounded,
                      color: AppColors.forest,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppLocale.tr(
                              'Semua Jejak WISGO (${jejakTrips.length})',
                              'All WISGO Footprints (${jejakTrips.length})',
                            ),
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          Text(
                            AppLocale.tr(
                              'Pilih jejak untuk lihat detail atau bagikan stiker & kartu',
                              'Select a footprint to view details or share stickers & cards',
                            ),
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.ink.withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                      tooltip: AppLocale.tr('Tutup', 'Close'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppColors.warmBorder),
              Flexible(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  itemCount: jejakTrips.length,
                  itemBuilder: (_, index) => _buildTravelExperienceCard(jejakTrips[index]),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTravelExperienceCard(TravelExperience exp) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.warmBorder),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top tag & Date
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.forest.withValues(alpha: 0.09),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    exp.category,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.forest,
                    ),
                  ),
                ),
                Text(
                  exp.tripDate,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          // Title & Destination
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exp.title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(Icons.place_rounded, size: 12, color: AppColors.forest),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        '${exp.destinationName}, ${exp.cityRegency}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.forest,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 3 Blok Info Jejak WISGO
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMiniExpMetric(AppLocale.tr('Stempel', 'Stamp'), '#${exp.stampNumber}'),
                _buildMiniExpDivider(),
                _buildMiniExpMetric(
                  AppLocale.tr('Progres', 'Progress'),
                  AppLocale.tr(
                    '${exp.visitedCount}/${exp.totalDestinations} Destinasi',
                    '${exp.visitedCount}/${exp.totalDestinations} Spots',
                  ),
                ),
                _buildMiniExpDivider(),
                _buildMiniExpMetric(AppLocale.tr('Gelar', 'Title'), exp.levelTitle),
              ],
            ),
          ),

          // Lencana Pills
          if (exp.achievements.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: exp.achievements.map((ach) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: ach.ribbonColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: ach.ribbonColor.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(ach.icon, size: 11, color: ach.ribbonColor),
                        const SizedBox(width: 3),
                        Text(
                          ach.title,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: ach.ribbonColor,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),

          const SizedBox(height: 10),

          // 2 Action Buttons
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: OutlinedButton.icon(
                      onPressed: () => _openTravelExperienceDetailModal(exp),
                      icon: const Icon(Icons.info_outline_rounded, size: 14),
                      label: Text(
                        AppLocale.tr('Detail Jejak', 'Footprint Details'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.forest,
                        side: const BorderSide(color: AppColors.forest),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: ElevatedButton.icon(
                      onPressed: () => _openTravelShareCardModal(exp),
                      icon: const Icon(Icons.share_rounded, size: 14),
                      label: Text(
                        AppLocale.tr('Stiker & Kartu', 'Stickers & Card'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.forest,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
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

  Widget _buildAggregatedStatItem(String value, String unit, String label, IconData icon, Color color) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 1),
                Text(
                  unit,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAggregatedDivider() {
    return Container(
      width: 1,
      height: 24,
      color: AppColors.warmBorder,
    );
  }

  Widget _buildMiniExpMetric(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniExpDivider() {
    return Container(
      width: 1,
      height: 18,
      color: AppColors.warmBorder,
    );
  }

  Widget _buildCompactProfileStat({
    required String value,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadgeChip(
    String title, {
    required bool isUnlocked,
    required String subtitle,
    IconData? icon,
    Color? color,
  }) {
    final activeColor = color ?? AppColors.goldSoft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: isUnlocked
            ? const Color(0xFF382310)
            : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isUnlocked
              ? activeColor.withValues(alpha: 0.70)
              : Colors.white.withValues(alpha: 0.15),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isUnlocked ? activeColor.withValues(alpha: 0.20) : Colors.white10,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isUnlocked ? icon : Icons.lock_outline_rounded,
                size: 13,
                color: isUnlocked ? activeColor : Colors.white38,
              ),
            ),
            const SizedBox(width: 7),
          ],
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: isUnlocked ? AppColors.goldSoft : Colors.white54,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isUnlocked ? const Color(0xFFD9C9BC) : Colors.white38,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Bottom Navigation Bar Flat & Bersih (Tanpa Notch Menonjol / Tanpa Garis Home Palsu)
  Widget _buildClean4ButtonBottomNavigationBar() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
        child: SizedBox(
          height: 78,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final totalWidth = constraints.maxWidth;
              const double horizontalInset = 10.0;
              final usableWidth =
                  (totalWidth - (horizontalInset * 2)).clamp(1.0, totalWidth);
              final safeIndex = _activeTabIndex.clamp(0, _navItems.length - 1);
              final itemWidth = usableWidth / _navItems.length;
              final targetCenterX =
                  horizontalInset + (itemWidth * safeIndex) + (itemWidth / 2);

              return TweenAnimationBuilder<double>(
                tween: Tween<double>(end: targetCenterX),
                duration: const Duration(milliseconds: 340),
                curve: Curves.easeOutQuart,
                builder: (context, animatedCenterX, _) {
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // 1. Curved Bar Surface with Smooth Concave Notch & Layered Shadow
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _CurvedNotchBarPainter(
                            notchCenterX: animatedCenterX,
                          ),
                        ),
                      ),

                      // 2. Floating Active Circle Icon inside the Notch (Smooth AnimatedSwitcher)
                      Positioned(
                        top: -8,
                        left: animatedCenterX - 25,
                        child: Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: AppColors.bgCard,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.forest,
                              width: 3.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.forest.withValues(alpha: 0.24),
                                blurRadius: 18,
                                spreadRadius: 1,
                                offset: const Offset(0, 6),
                              ),
                              BoxShadow(
                                color: AppColors.ink.withValues(alpha: 0.12),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppColors.sage.withValues(alpha: 0.78),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 220),
                              transitionBuilder: (child, anim) =>
                                  ScaleTransition(
                                scale: CurvedAnimation(
                                  parent: anim,
                                  curve: Curves.easeOutBack,
                                ),
                                child: FadeTransition(
                                  opacity: anim,
                                  child: child,
                                ),
                              ),
                              child: Icon(
                                _navItems[safeIndex]['activeIcon'] as IconData,
                                key: ValueKey<int>(safeIndex),
                                size: 20,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // 3. 5 Navigation Columns (Beranda, Trip Go, Check-In, Peta, Profil)
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            horizontalInset,
                            16,
                            horizontalInset,
                            14,
                          ),
                          child: Row(
                            children: List.generate(_navItems.length, (idx) {
                              final isSelected = idx == safeIndex;
                              final item = _navItems[idx];

                              return Expanded(
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () async {
                                      final wasOtherTab = _activeTabIndex != 0;
                                      setState(() => _activeTabIndex = idx);
                                      if (idx == 0 && wasOtherTab) {
                                        unawaited(_refreshBerandaData());
                                      } else if (idx == 1) {
                                        _maybeShowTripGoStatusPopup();
                                      }
                                    },
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        AnimatedOpacity(
                                          duration: const Duration(
                                            milliseconds: 220,
                                          ),
                                          curve: Curves.easeOutCubic,
                                          opacity: isSelected ? 0.0 : 1.0,
                                          child: Icon(
                                            item['icon'] as IconData,
                                            size: 21,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 2,
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: AnimatedDefaultTextStyle(
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              curve: Curves.easeOutCubic,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: isSelected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                color: isSelected
                                                    ? AppColors.forest
                                                    : AppColors.muted,
                                                letterSpacing:
                                                    isSelected ? -0.1 : 0.0,
                                              ),
                                              child: Text(
                                                AppLocale.isEn
                                                    ? (item['labelEn']
                                                        as String)
                                                    : (item['label'] as String),
                                                maxLines: 1,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),

                      // 4. Bottom Home Indicator Pill
                      Positioned(
                        bottom: 5,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Container(
                            width: 108,
                            height: 4,
                            decoration: BoxDecoration(
                              color: AppColors.forest.withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// CustomPainter untuk menggambar Mobile Navigation Bar dengan lekukan cekung (Notch)
/// yang mengalir lembut (smooth cubic Bezier) beserta bayangan (shadow) berlapis.
class _CurvedNotchBarPainter extends CustomPainter {
  final double notchCenterX;

  const _CurvedNotchBarPainter({
    required this.notchCenterX,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const double topY = 14.0;
    const double cornerRadius = 20.0;
    const double minTopCorner = 8.0;
    const double maxNotchHalfWidth = 40.0;
    const double notchDepth = 47.0;

    // Pastikan pusat lekukan selalu tepat di tengah lingkaran aktif (termasuk Tab 0 & Tab 4)
    final double cx = notchCenterX.clamp(
      minTopCorner + 26.0,
      w - minTopCorner - 26.0,
    );
    final double maxLeftHalf =
        (cx - minTopCorner).clamp(26.0, maxNotchHalfWidth);
    final double maxRightHalf =
        ((w - minTopCorner) - cx).clamp(26.0, maxNotchHalfWidth);
    final double notchHalfWidth =
        maxLeftHalf < maxRightHalf ? maxLeftHalf : maxRightHalf;

    final double nStart = cx - notchHalfWidth;
    final double nEnd = cx + notchHalfWidth;
    final double leftTopRadius = nStart < cornerRadius ? nStart : cornerRadius;
    final double rightTopRadius =
        (w - nEnd) < cornerRadius ? (w - nEnd) : cornerRadius;
    // Proporsi control point Bezier yang lebih landai & organik agar tidak ada sudut tajam
    final double ctrlOuter = notchHalfWidth * 0.62;
    final double ctrlInner = notchHalfWidth * 0.56;

    final path = Path()
      ..moveTo(0, topY + leftTopRadius)
      ..quadraticBezierTo(0, topY, leftTopRadius, topY)
      ..lineTo(nStart, topY)
      ..cubicTo(
        cx - ctrlOuter,
        topY,
        cx - ctrlInner,
        notchDepth,
        cx,
        notchDepth,
      )
      ..cubicTo(
        cx + ctrlInner,
        notchDepth,
        cx + ctrlOuter,
        topY,
        nEnd,
        topY,
      )
      ..lineTo(w - rightTopRadius, topY)
      ..quadraticBezierTo(w, topY, w, topY + rightTopRadius)
      ..lineTo(w, h - cornerRadius)
      ..quadraticBezierTo(w, h, w - cornerRadius, h)
      ..lineTo(cornerRadius, h)
      ..quadraticBezierTo(0, h, 0, h - cornerRadius)
      ..close();

    // 1. Ambient Soft Shadow (terlihat jelas & halus di Web maupun Mobile)
    final ambientShadowPaint = Paint()
      ..color = AppColors.forest.withValues(alpha: 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16.0);
    canvas.save();
    canvas.translate(0, 7);
    canvas.drawPath(path, ambientShadowPaint);
    canvas.restore();

    // 2. Focused Elevation Shadow
    final keyShadowPaint = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.09)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0);
    canvas.save();
    canvas.translate(0, 2);
    canvas.drawPath(path, keyShadowPaint);
    canvas.restore();

    // 3. Material Elevation Drop Shadow
    canvas.drawShadow(
      path,
      AppColors.forest.withValues(alpha: 0.20),
      14.0,
      false,
    );

    // White Fill
    final fillPaint = Paint()
      ..color = AppColors.bgCard
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    // Subtle Border
    final borderPaint = Paint()
      ..color = AppColors.sageBorder.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _CurvedNotchBarPainter oldDelegate) {
    return oldDelegate.notchCenterX != notchCenterX;
  }
}

// =============================================================================
// MODAL BOTTOM SHEETS: 360° & DENAH, DETAIL & ULASAN, CHECKOUT WISGO ESCROW
// =============================================================================

class _Explore360AndDenahSheet extends StatefulWidget {
  final SavedDestinationModel place;
  final VoidCallback onOpenDetail;
  final String initialSubTab;

  const _Explore360AndDenahSheet({
    required this.place,
    required this.onOpenDetail,
    this.initialSubTab = '360',
  });

  @override
  State<_Explore360AndDenahSheet> createState() => _Explore360AndDenahSheetState();
}

class _Explore360AndDenahSheetState extends State<_Explore360AndDenahSheet> {
  late String _subTab; // '360' | 'denah'
  String _selectedDenahType = 'UMKM';
  bool _isQuickBookingOpen = false;
  bool _isPlayingVoiceOver = false;
  bool _isNarrationExpanded = false;
  double _voiceOverProgress = 0.0;
  Timer? _voiceOverTimer;
  double _yaw = 0.0;
  double _pitch = 0.0;

  @override
  void initState() {
    super.initState();
    _subTab = widget.initialSubTab;
  }

  @override
  void dispose() {
    _voiceOverTimer?.cancel();
    super.dispose();
  }

  void _toggleVoiceOver() {
    setState(() {
      _isPlayingVoiceOver = !_isPlayingVoiceOver;
      if (_isPlayingVoiceOver) {
        _voiceOverTimer?.cancel();
        _voiceOverTimer = Timer.periodic(const Duration(milliseconds: 200), (t) {
          if (!mounted) return;
          setState(() {
            _voiceOverProgress += 0.015;
            if (_voiceOverProgress >= 1.0) {
              _voiceOverProgress = 0.0;
              _isPlayingVoiceOver = false;
              t.cancel();
            }
          });
        });
      } else {
        _voiceOverTimer?.cancel();
      }
    });
  }

  String _getHistoricalNarration(SavedDestinationModel place) {
    if (place.title.toLowerCase().contains('harau')) {
      return 'Lembah Harau merupakan lembah cadas subur di Kabupaten Lima Puluh Kota yang dikelilingi tebing batuan granit terjal setinggi 100 hingga 500 meter. Penelitian geologis membuktikan lembah ini jutaan tahun lalu merupakan dasar lautan purba yang terangkat ke permukaan bumi. Dalam sejarah lisan Minangkabau, lembah ini menjadi saksi bermukimnya suku-suku awal Luhak Limopuluah dan menjadi benteng alam pertahanan nagari yang tak tertembus.';
    } else if (place.title.toLowerCase().contains('lubuk hitam') || place.title.toLowerCase().contains('cindakir')) {
      return 'Air Terjun Lubuk Hitam (Cindakir) memiliki formasi langka tiga tingkatan air terjun alami di kawasan hutan lindung Bungus Teluk Kabung. Berdasarkan penuturan tetua adat nagari, kolam alami pada tingkatan ketiga konon merupakan tempat pemandian dan meditasi para pemuka adat sebelum menempuh jalur maritim pesisir barat Sumatera pada abad ke-16.';
    } else if (place.title.toLowerCase().contains('sianok')) {
      return 'Ngarai Sianok adalah lembah patahan curam sepanjang 15 kilometer dengan dinding vertikal hingga 120 meter yang terbentuk dari pergerakan lempeng tektonik sesar Semangko. Dalam sejarah perjuangan masyarakat Bukittinggi, ngarai ini menjadi jalur persembunyian rahasia dan penghubung peradaban nagari Koto Gadang yang melegenda dengan kerajinan perak dan tokoh-tokoh pergerakan nasional.';
    } else if (place.title.toLowerCase().contains('singkarak')) {
      return 'Danau Singkarak terbentang luas di antara Kabupaten Solok dan Tanah Datar, menjadi habitat alami ikan bilih yang merupakan spesies endemik satu-satunya di dunia. Danau tektonik ini menyimpan sejarah jalur perdagangan tradisional garam dan rempah-rempah dari pedalaman Minangkabau menuju pesisir Selat Malaka sejak masa kerajaan Melayu Dharmasraya.';
    } else {
      return '${place.title} di wilayah ${place.subRegion} merupakan salah satu warisan alam dan peradaban nagari bersejarah di Sumatera Barat. Tempat ini menyimpan cerita turun-temurun masyarakat lokal mengenai kearifan menjaga hutan adat, kelestarian sumber mata air pegunungan, serta falsafah Minangkabau "Alam Takambang Jadi Guru".';
    }
  }

  void _contactVendorWhatsApp(int totalAmount, List<Map<String, dynamic>> items) {
    final itemSummaries = items.map((it) => '${it['name']} (${it['qty']}x)').join(', ');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Mengarahkan informasi layanan (${widget.place.title}) ke WhatsApp Vendor Resmi (+62 812-7578-953): $itemSummaries',
        ),
        backgroundColor: AppColors.forest,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      height: screenHeight * 0.90,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Drag handle
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            decoration: BoxDecoration(
              color: AppColors.warmBorder,
              borderRadius: BorderRadius.circular(99),
            ),
          ),

          // Header Top Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'EKSPLORASI LINGKUNGAN & DENAH KAWASAN',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: AppColors.brush,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.place.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.creamSubtle,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.warmBorder),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.close_rounded, size: 18, color: AppColors.ink),
                  ),
                ),
              ],
            ),
          ),

          // Subtabs: 360 vs Denah
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.creamSubtle,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.warmBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _subTab = '360'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _subTab == '360' ? AppColors.forest : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '360° Virtual Kawasan',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _subTab == '360' ? AppColors.cream : AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _subTab = 'denah'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _subTab == 'denah' ? AppColors.forest : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Denah Lokasi Interaktif',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _subTab == 'denah' ? AppColors.cream : AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Body Content
          Expanded(
            child: _subTab == '360'
                ? _build360PanoramaView()
                : _buildDenahLokasiView(),
          ),
        ],
      ),
    );
  }

  Widget _build360PanoramaView() {
    final bool useFallback360 = !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Viewer Panorama 360° Interaktif (Native 3D Sphere on Mobile/Web + Touch Pan, Resilient Fallback on Desktop)
          Positioned.fill(
            child: useFallback360
                ? _buildDesktopPanoramaFallback()
                : ClipRect(
                    child: PanoramaViewer(
                      animSpeed: 0.1,
                      latitude: _pitch,
                      longitude: _yaw,
                      onViewChanged: (lon, lat, tilt) {
                        setState(() {
                          _yaw = lon;
                          _pitch = lat;
                        });
                      },
                      child: Image.asset(
                        'assets/images/panorama_sumbar_default.jpg',
                        fit: BoxFit.cover, cacheWidth: 800),
                    ),
                  ),
          ),

          // 2. Baris Kontrol Atas: Status 360 & Tombol Sensor Gyro Fullscreen FE-1
          Positioned(
            top: 12,
            left: 14,
            right: 14,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.threed_rotation_rounded, size: 14, color: AppColors.sage),
                      SizedBox(width: 5),
                      Text(
                        'Geser 360° Aktif',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.cream,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => VirtualTour360Screen(
                          destination: widget.place.toFe1Destination(),
                        ),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.forest,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white, width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.screen_rotation_rounded,
                            size: 14, color: AppColors.cream),
                        SizedBox(width: 5),
                        Text(
                          'Sensor Gyro 360° Penuh',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.cream,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 3. Floating AI Voice Over Historical Storytelling Bar (Sejalan dengan 360°)
          Positioned(
            top: 52,
            left: 14,
            right: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.ink.withValues(alpha: 0.90),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _isPlayingVoiceOver ? Colors.amber : Colors.white24,
                  width: _isPlayingVoiceOver ? 1.5 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.40),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: _toggleVoiceOver,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _isPlayingVoiceOver ? AppColors.terracotta : AppColors.forest,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            _isPlayingVoiceOver ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  _isPlayingVoiceOver ? 'MEMUTAR NARASI BUDAYA' : 'AUDIO NARASI BUDAYA',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                    color: _isPlayingVoiceOver ? Colors.amber : AppColors.sage,
                                  ),
                                ),
                                if (_isPlayingVoiceOver) ...[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.graphic_eq_rounded, size: 14, color: Colors.amber),
                                ],
                              ],
                            ),
                            const SizedBox(height: 1),
                            Text(
                              'Sejarah ${widget.place.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _isNarrationExpanded = !_isNarrationExpanded),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _isNarrationExpanded ? 'Tutup' : 'Teks',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              Icon(
                                _isNarrationExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_isPlayingVoiceOver) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _voiceOverProgress,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
                        minHeight: 3,
                      ),
                    ),
                  ],
                  if (_isNarrationExpanded) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _getHistoricalNarration(widget.place),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.cream,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 4. Floating Quick Booking Button (Requirement 14)
          if (!_isQuickBookingOpen)
            Positioned(
              bottom: 58,
              left: 20,
              right: 20,
              child: Center(
                child: GestureDetector(
                  onTap: () => setState(() => _isQuickBookingOpen = true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: AppColors.forest,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.local_offer_outlined, size: 15, color: AppColors.cream),
                        const SizedBox(width: 6),
                        Text(
                          AppLocale.tr(
                            'Katalog Mitra (Segera Hadir)',
                            'Partner Catalog (Coming Soon)',
                          ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.cream,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // 5. Bottom gesture prompt when panel closed
          if (!_isQuickBookingOpen)
            Positioned(
              bottom: 18,
              left: 20,
              right: 20,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: const Text(
                    'Sentuh & geser layar untuk melihat sekeliling 360°',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.cream,
                    ),
                  ),
                ),
              ),
            ),

          // 7. Quick Booking Sliding Half-Panel over 360 view (Requirement 14 & 15)
          if (_isQuickBookingOpen)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: QuickBookingPanel(
                place: widget.place,
                onClose: () => setState(() => _isQuickBookingOpen = false),
                onProceedToPayment: (total, items) {
                  _contactVendorWhatsApp(total, items);
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDesktopPanoramaFallback() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double alignX = (_yaw % 360 - 180) / 180.0;

        return GestureDetector(
          onPanUpdate: (details) {
            setState(() {
              _yaw += details.delta.dx * 0.45;
              _pitch = (_pitch - details.delta.dy * 0.25).clamp(-45.0, 45.0);
            });
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Panorama 360 photo background that pans horizontally with drag
              Positioned.fill(
                child: Container(
                  color: AppColors.ink,
                  child: Image.asset(
                    'assets/images/panorama_sumbar_default.jpg',
                    fit: BoxFit.cover,
                    alignment: Alignment(alignX, (_pitch / 45.0).clamp(-1.0, 1.0)),
                    errorBuilder: (ctx, err, stack) => ReviewPhotoImage(
                      photoUrl: widget.place.imageUrl,
                      fit: BoxFit.cover,
                      alignment: Alignment(alignX, 0),
                    ), cacheWidth: 800),
                ),
              ),

              // Ambient gradient
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.55),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.70),
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDenahLokasiView() {
    final points = widget.place.denahPoints;
    final selectedPoint = points.firstWhere(
      (p) => p.category == _selectedDenahType,
      orElse: () => points.isNotEmpty
          ? points.first
          : DenahPoint(
              category: 'UMKM',
              title: 'Warung Kuliner UMKM Minang',
              description: 'Kuliner lokal autentik.',
              x: 50,
              y: 50,
            ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Info banner
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.sageBorder),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: AppColors.forest),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ketuk titik pin di denah untuk melihat fasilitas UMKM Makanan, Toilet, dan Parkir.',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Interactive Map Box
          Container(
            height: 220,
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.sage.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.forest, width: 2),
            ),
            child: Stack(
              children: [
                // Painted river and trees
                Positioned.fill(
                  child: CustomPaint(
                    painter: _SitePlanPainter(),
                  ),
                ),

                // Interactive Pin 1: Parkir
                _buildDenahPin(
                  category: 'PARKIR',
                  label: 'Parkir', iconData: Icons.local_parking_rounded,
                  topPct: 0.68,
                  leftPct: 0.16,
                ),
                // Interactive Pin 2: Loket
                _buildDenahPin(
                  category: 'LOKET',
                  label: 'Loket', iconData: Icons.confirmation_number_rounded,
                  topPct: 0.55,
                  leftPct: 0.36,
                ),
                // Interactive Pin 3: UMKM
                _buildDenahPin(
                  category: 'UMKM',
                  label: 'UMKM Makanan', iconData: Icons.restaurant_rounded,
                  topPct: 0.42,
                  leftPct: 0.56,
                ),
                // Interactive Pin 4: Toilet
                _buildDenahPin(
                  category: 'TOILET',
                  label: 'Toilet', iconData: Icons.wc_rounded,
                  topPct: 0.28,
                  leftPct: 0.42,
                ),
                // Interactive Pin 5: Musholla
                _buildDenahPin(
                  category: 'MUSHOLLA',
                  label: 'Musholla', iconData: Icons.mosque_rounded,
                  topPct: 0.22,
                  leftPct: 0.72,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Highlighted POI Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.sageBorder),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.sage,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'TITIK ${selectedPoint.category}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.forest,
                        ),
                      ),
                    ),
                    const Text(
                      'Terverifikasi Petugas',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.brush,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  selectedPoint.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  selectedPoint.description,
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Bottom Action: Buka Navigasi Peta Rute & Google Maps
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _showMapNavigationSheet(
                      context,
                      widget.place,
                      _selectedDenahType,
                      widget.onOpenDetail,
                    );
                  },
                  icon: const Icon(Icons.directions_rounded, size: 18),
                  label: const Text(
                    'Buka Peta & Rute Navigasi',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: AppColors.cream,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: widget.onOpenDetail,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.forest,
                  side: const BorderSide(color: AppColors.warmBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Detail',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDenahPin({
    required String category,
    required String label,
    required IconData iconData,
    required double topPct,
    required double leftPct,
  }) {
    final isSelected = _selectedDenahType == category;
    return Positioned(
      top: 220 * topPct - 14,
      left: 320 * leftPct - 30,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedDenahType = category;
            // Geser yaw visual ke arah lokasi hotspot titik yang dipilih
            if (category == 'PARKIR') {
              _yaw = -60.0;
            } else if (category == 'LOKET') {
              _yaw = -25.0;
            } else if (category == 'UMKM') {
              _yaw = 20.0;
            } else if (category == 'TOILET') {
              _yaw = 65.0;
            } else if (category == 'MUSHOLLA') {
              _yaw = 110.0;
            }
          });
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  Icon(iconData, size: 16, color: AppColors.cream),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Menuju lokasi:  (Koordinat Titik Terpilih)',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              backgroundColor: AppColors.forest,
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 1),
            ),
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.forest : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppColors.terracotta : AppColors.sageBorder,
              width: isSelected ? 2 : 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: isSelected ? AppColors.terracotta.withValues(alpha: 0.4) : Colors.black12,
                blurRadius: isSelected ? 8 : 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                iconData,
                size: 13,
                color: isSelected ? AppColors.cream : AppColors.forest,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: isSelected ? AppColors.cream : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// MODAL PETA NAVIGASI & RUTE LOKASI (GOOGLE MAPS)
// =============================================================================

void _showMapNavigationSheet(
  BuildContext context,
  SavedDestinationModel place,
  String targetFacility,
  VoidCallback onOpenDetail,
) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _MapNavigationSheet(
      place: place,
      targetFacility: targetFacility,
      onOpenDetail: onOpenDetail,
    ),
  );
}

class _MapNavigationSheet extends StatelessWidget {
  final SavedDestinationModel place;
  final String targetFacility;
  final VoidCallback onOpenDetail;

  const _MapNavigationSheet({
    required this.place,
    required this.targetFacility,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    final facilityName = targetFacility == 'PARKIR'
        ? 'Tempat Parkir Resmi'
        : targetFacility == 'LOKET'
            ? 'Loket Tiket Pokdarwis'
            : targetFacility == 'UMKM'
                ? 'Warung UMKM Makanan'
                : targetFacility == 'TOILET'
                    ? 'Toilet & Sanitasi'
                    : targetFacility == 'MUSHOLLA'
                        ? 'Musholla & Tempat Ibadah'
                        : targetFacility;

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Drag handle
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            decoration: BoxDecoration(
              color: AppColors.warmBorder,
              borderRadius: BorderRadius.circular(99),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'PETA NAVIGASI & RUTE LOKASI',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                          color: AppColors.brush,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        place.title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.warmBorder),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                // Info Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.sageBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.sage,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Menuju: $facilityName',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.forest,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              place.subRegion,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${place.distanceKm} km',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.forest,
                            ),
                          ),
                          Text(
                            '± ${place.distanceKm * 2} mnt',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Real Interactive GPS Map Container
                SumbarRealMapWidget(
                  height: 240,
                  selectedDestinationId: place.id,
                  compactNavigationTitle: 'GPS Aktif • Akurasi 5m',
                ),
                const SizedBox(height: 18),

                // Start Navigation Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Membuka rute GPS Google Maps menuju ${place.title}...'),
                          backgroundColor: AppColors.forest,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                    icon: const Icon(Icons.navigation_rounded, size: 18),
                    label: const Text(
                      'Mulai Navigasi Langsung di Google Maps',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: AppColors.cream,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Check Detail Button
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      onOpenDetail();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.forest,
                      side: const BorderSide(color: AppColors.warmBorder),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Lihat Rincian Biaya & Tiket Masuk Resmi',
                      style: TextStyle(
                        fontSize: 11.5,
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
    );
  }
}

// =============================================================================

// MODAL 3: CHECKOUT PEMESANAN RESMI (WISGO ESCROW & TIKET QR)
// =============================================================================

class _SitePlanPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // River
    final riverPaint = Paint()
      ..color = AppColors.sage.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 26
      ..strokeCap = StrokeCap.round;

    final riverPath = Path();
    riverPath.moveTo(0, h * 0.75);
    riverPath.quadraticBezierTo(w * 0.35, h * 0.5, w * 0.65, h * 0.7);
    riverPath.quadraticBezierTo(w * 0.85, h * 0.85, w, h * 0.45);
    canvas.drawPath(riverPath, riverPaint);

    // Main Road
    final roadPaint = Paint()
      ..color = AppColors.warmBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;

    final roadPath = Path();
    roadPath.moveTo(w * 0.05, h * 0.95);
    roadPath.lineTo(w * 0.25, h * 0.75);
    roadPath.lineTo(w * 0.55, h * 0.8);
    roadPath.lineTo(w * 0.95, h * 0.7);
    canvas.drawPath(roadPath, roadPaint);
  }

  @override
  bool shouldRepaint(covariant _SitePlanPainter oldDelegate) => false;
}

