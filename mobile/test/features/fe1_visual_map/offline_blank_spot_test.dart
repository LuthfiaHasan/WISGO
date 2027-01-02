import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/offline_pocket/services/offline_map_tile_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefsAreasKey = 'wisgo_offline_map_areas_v2';
const _prefsDismissedKey = 'wisgo_blank_spot_dismissed_v1';

OfflineRegionPreset _preset({
  required String id,
  required String name,
  required double lat,
  required double lng,
  bool isBlankSpot = true,
  bool isCurrentLocation = false,
}) {
  return OfflineRegionPreset(
    id: id,
    name: name,
    regency: 'Sumatera Barat',
    imageUrl: '',
    center: LatLng(lat, lng),
    defaultRadiusKm: 15.0,
    isCurrentLocationPreset: isCurrentLocation,
    isBlankSpotZone: isBlankSpot,
    signalStatus: isBlankSpot ? 'Area Blank Spot' : '4G Normal',
  );
}

// Data nyata backend (seeder.go) vs fallback lokal.
final _nyaraiBackend = _preset(
  id: 'dest-004',
  name: 'Ekowisata Air Terjun Nyarai & Lubuk Gamaran',
  lat: -0.68342,
  lng: 100.38812,
);
final _nyaraiFallback = _preset(
  id: 'dest_nyarai',
  name: 'Hutan Gamaran & Air Terjun Nyarai',
  lat: -0.6590,
  lng: 100.3260,
);
final _silokekBackend = _preset(
  id: 'dest-010',
  name: 'Geopark Nasional Silokek & Ngalau Basurek',
  lat: -0.68419,
  lng: 100.99214,
);
final _silokekFallback = _preset(
  id: 'dest_silokek',
  name: 'Geopark Nasional Silokek',
  lat: -0.6315,
  lng: 100.9852,
);
final _harau = _preset(
  id: 'dest-001',
  name: 'Lembah Harau & Tebing Granit',
  lat: -0.1025,
  lng: 100.6710,
);
final _gpsCurrent = _preset(
  id: 'gps-current',
  name: 'Sekitar Lokasi Saya',
  lat: -0.9471,
  lng: 100.4172,
  isBlankSpot: false,
  isCurrentLocation: true,
);

Map<String, dynamic> _downloadedAreaJson({
  required String id,
  required String name,
  required double lat,
  required double lng,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'regency': 'Sumatera Barat',
    'category': 'Alam & Geopark',
    'center_lat': lat,
    'center_lng': lng,
    'radius_km': 15.0,
    'tile_count': 120,
    'size_bytes': 1024 * 1024,
    'downloaded_at': '2026-01-01T00:00:00.000',
    'downloaded_styles': ['medan'],
    'needs_local_download': false,
    'synced_to_backend': false,
  };
}

void main() {
  late OfflineMapTileService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    service = OfflineMapTileService.instance;
    service.resetForTesting();
  });

  tearDown(() {
    service.resetForTesting();
  });

  group('Identitas area lintas sumber (temuan 2)', () {
    test('Nyarai backend dan fallback dianggap satu area', () {
      expect(
        OfflineMapTileService.sameBlankSpotArea(
          OfflineAreaRef(
            id: _nyaraiBackend.id,
            name: _nyaraiBackend.name,
            center: _nyaraiBackend.center,
          ),
          OfflineAreaRef(
            id: _nyaraiFallback.id,
            name: _nyaraiFallback.name,
            center: _nyaraiFallback.center,
          ),
        ),
        isTrue,
      );
    });

    test('Silokek backend dan fallback dianggap satu area', () {
      expect(
        OfflineMapTileService.sameBlankSpotArea(
          OfflineAreaRef(
            id: _silokekBackend.id,
            name: _silokekBackend.name,
            center: _silokekBackend.center,
          ),
          OfflineAreaRef(
            id: _silokekFallback.id,
            name: _silokekFallback.name,
            center: _silokekFallback.center,
          ),
        ),
        isTrue,
      );
    });

    test('area berbeda <10 km tanpa kata khas bersama tidak dianggap sama', () {
      final a = OfflineAreaRef(
        id: 'area-a',
        name: 'Pantai Air Manis',
        center: const LatLng(-0.9900, 100.3600),
      );
      final b = OfflineAreaRef(
        id: 'area-b',
        name: 'Bukit Karang Putih',
        center: const LatLng(-0.9700, 100.3700),
      );
      expect(
        OfflineMapTileService.sameBlankSpotArea(a, b),
        isFalse,
      );
    });

    test('kata khas sama tetapi jarak >10 km tidak dianggap sama', () {
      final a = OfflineAreaRef(
        id: 'area-a',
        name: 'Air Terjun Nyarai',
        center: const LatLng(-0.68342, 100.38812),
      );
      final b = OfflineAreaRef(
        id: 'area-b',
        name: 'Air Terjun Nyarai Timur',
        center: const LatLng(-0.5000, 100.38812),
      );
      expect(
        OfflineMapTileService.sameBlankSpotArea(a, b),
        isFalse,
      );
    });

    test('ID sama dengan perbedaan huruf besar/spasi tetap dianggap sama', () {
      final a = OfflineAreaRef(id: ' Dest-004 ', name: 'Nama A');
      final b = OfflineAreaRef(id: 'dest-004', name: 'Nama B');
      expect(OfflineMapTileService.sameBlankSpotArea(a, b), isTrue);
    });
  });

  group('Status "Nanti" tersimpan permanen sementara (temuan 1)', () {
    test(
        'penolakan bertahan setelah layanan dibuat ulang dan kedaluwarsa >1 hari',
        () async {
      final t0 = DateTime(2026, 1, 10, 8);
      service.debugNow = () => t0;
      service.debugSetRegionPresets(
        [_gpsCurrent, _harau, _nyaraiBackend],
        loadedFromBackend: true,
      );

      final first = service.findNearbyUndownloadedBlankSpot(
        _nyaraiBackend.center,
        triggerRadiusKm: 25,
      );
      expect(first?.preset.id, 'dest-004');

      await service.dismissBlankSpot(first!.preset);
      expect(
          service.findNearbyUndownloadedBlankSpot(
            _nyaraiBackend.center,
            triggerRadiusKm: 25,
          ),
          isNull);

      // Simulasikan restart aplikasi: state memori hilang, pref tetap ada.
      service.resetForTesting();
      service.debugNow = () => t0.add(const Duration(hours: 12));
      await service.hydrateFromLocalStorage();
      service.debugSetRegionPresets(
        [_gpsCurrent, _harau, _nyaraiBackend],
        loadedFromBackend: true,
      );
      expect(service.isBlankSpotDismissed(_nyaraiBackend), isTrue);
      expect(
        service.findNearbyUndownloadedBlankSpot(
          // Dekat koordinat fallback (7,4 km dari pusat backend).
          _nyaraiFallback.center,
          triggerRadiusKm: 25,
        ),
        isNull,
      );

      // Lewat 1 hari: area boleh ditawarkan kembali.
      service.resetForTesting();
      service.debugNow = () => t0.add(const Duration(days: 1, minutes: 1));
      await service.hydrateFromLocalStorage();
      service.debugSetRegionPresets(
        [_gpsCurrent, _harau, _nyaraiBackend],
        loadedFromBackend: true,
      );
      expect(service.isBlankSpotDismissed(_nyaraiBackend), isFalse);
      final again = service.findNearbyUndownloadedBlankSpot(
        _nyaraiBackend.center,
        triggerRadiusKm: 25,
      );
      expect(again?.preset.id, 'dest-004');
    });

    test('penolakan pada entri fallback menahan entri backend area yang sama',
        () async {
      final t0 = DateTime(2026, 1, 10, 8);
      service.debugNow = () => t0;
      service.debugSetRegionPresets(
        [_gpsCurrent, _harau],
        loadedFromBackend: false,
      );

      final fallbackMatch = service.findNearbyUndownloadedBlankSpot(
        _nyaraiFallback.center,
        triggerRadiusKm: 25,
      );
      expect(fallbackMatch?.preset.id, 'dest_nyarai');

      await service.dismissBlankSpot(fallbackMatch!.preset);

      service.debugSetRegionPresets(
        [_gpsCurrent, _harau, _nyaraiBackend],
        loadedFromBackend: true,
      );
      expect(
        service.findNearbyUndownloadedBlankSpot(
          _nyaraiBackend.center,
          triggerRadiusKm: 25,
        ),
        isNull,
      );
      // Area lain tetap boleh ditawarkan.
      service.debugSetRegionPresets(
        [_gpsCurrent, _harau, _nyaraiBackend, _silokekBackend],
        loadedFromBackend: true,
      );
      expect(
        service
            .findNearbyUndownloadedBlankSpot(
              _silokekBackend.center,
              triggerRadiusKm: 25,
            )
            ?.preset
            .id,
        'dest-010',
      );
    });

    test('data penolakan rusak di SharedPreferences tidak memblokir pemuatan',
        () async {
      SharedPreferences.setMockInitialValues({
        _prefsDismissedKey: '{bukan json',
      });
      service.resetForTesting();
      await service.hydrateFromLocalStorage();
      service.debugSetRegionPresets(
        [_gpsCurrent, _harau, _nyaraiBackend],
        loadedFromBackend: true,
      );
      expect(
        service
            .findNearbyUndownloadedBlankSpot(
              _nyaraiBackend.center,
              triggerRadiusKm: 25,
            )
            ?.preset
            .id,
        'dest-004',
      );
    });
  });

  group('Area terunduh dan katalog tunggal (temuan 2)', () {
    test('unduhan fallback Nyarai membuat entri backend dianggap terunduh',
        () async {
      SharedPreferences.setMockInitialValues({
        _prefsAreasKey: jsonEncode([
          _downloadedAreaJson(
            id: _nyaraiFallback.id,
            name: _nyaraiFallback.name,
            lat: _nyaraiFallback.center.latitude,
            lng: _nyaraiFallback.center.longitude,
          ),
        ]),
      });
      service.resetForTesting();
      await service.hydrateFromLocalStorage();
      service.debugSetRegionPresets(
        [_gpsCurrent, _harau, _nyaraiBackend, _silokekBackend],
        loadedFromBackend: true,
      );

      expect(
        service.isAreaDownloaded(
          _nyaraiBackend.id,
          areaName: _nyaraiBackend.name,
          center: _nyaraiBackend.center,
        ),
        isTrue,
      );
      expect(
        service
            .findArea(
              _nyaraiBackend.id,
              areaName: _nyaraiBackend.name,
              center: _nyaraiBackend.center,
            )
            ?.id,
        'dest_nyarai',
      );
      expect(
        service.isAreaDownloaded(
          _silokekBackend.id,
          areaName: _silokekBackend.name,
          center: _silokekBackend.center,
        ),
        isFalse,
      );
      expect(
        service.findNearbyUndownloadedBlankSpot(
          _nyaraiBackend.center,
          triggerRadiusKm: 25,
        ),
        isNull,
      );
    });

    test('katalog backend tidak mencampur fallback duplikat', () {
      service.debugSetRegionPresets(
        [_gpsCurrent, _harau],
        loadedFromBackend: true,
      );
      expect(
        service.findNearbyUndownloadedBlankSpot(
          _nyaraiFallback.center,
          triggerRadiusKm: 25,
        ),
        isNull,
      );

      service.debugSetRegionPresets(
        [_gpsCurrent, _harau],
        loadedFromBackend: false,
      );
      expect(
        service
            .findNearbyUndownloadedBlankSpot(
              _nyaraiFallback.center,
              triggerRadiusKm: 25,
            )
            ?.preset
            .id,
        'dest_nyarai',
      );
    });

    test('kandidat duplikat dalam satu katalog tidak memicu pop-up berulang',
        () async {
      final t0 = DateTime(2026, 1, 10, 8);
      service.debugNow = () => t0;
      // Katalog backend berisi dua entri untuk area Nyarai yang sama.
      service.debugSetRegionPresets(
        [_gpsCurrent, _harau, _nyaraiBackend, _nyaraiFallback],
        loadedFromBackend: true,
      );
      expect(
        service
            .findNearbyUndownloadedBlankSpot(
              _nyaraiBackend.center,
              triggerRadiusKm: 25,
            )
            ?.preset
            .id,
        'dest-004',
      );

      await service.dismissBlankSpot(_nyaraiBackend);
      expect(
        service.findNearbyUndownloadedBlankSpot(
          _nyaraiFallback.center,
          triggerRadiusKm: 25,
        ),
        isNull,
      );
    });
  });
}
