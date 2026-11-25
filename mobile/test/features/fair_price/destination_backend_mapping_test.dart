import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';

void main() {
  group('SavedDestinationModel.fromBackendJson & fromBackendList', () {
    test('enriches matching local destination with live database tariffs & distance', () {
      final dbJson = <String, dynamic>{
        'id': 'dest-001',
        'slug': 'lembah-harau',
        'name': 'Lembah Harau (Aka Barayun & Sarasah Bunta)',
        'category': 'Alam & Tebing',
        'city_regency': 'Kab. Lima Puluh Kota',
        'description': 'Tebing granit purba 300 meter.',
        'cover_image': '',
        'distance_km': 138,
        'travel_time_min': 205,
        'estimated_cost': 15000,
        'medan_indicator': {
          'vehicle_access': 'Mobil OK (Jalan aspal datar)',
          'cellular_signal': 'Blank Spot di lembah dalam',
          'facilities': 'Toilet & Musala Lengkap',
        },
        'tariffs': [
          {
            'item_name': 'Tiket Masuk Kawasan Lembah Harau',
            'category': 'cat_trf_tiket',
            'price': 15000,
            'unit': 'per orang',
            'regulation_ref': 'Perda Kab. Lima Puluh Kota No. 7/2023',
          },
          {
            'item_name': 'Parkir Resmi Motor',
            'category': 'cat_trf_parkir',
            'price': 3000,
            'unit': 'per kendaraan',
            'regulation_ref': 'Peraturan Nagari Tarantang No. 2/2024',
          },
        ],
      };

      final parsed = SavedDestinationModel.fromBackendJson(dbJson, baroIndex: 0);

      expect(parsed.id, 'lembah-harau');
      expect(parsed.title, 'Lembah Harau (Aka Barayun & Sarasah Bunta)');
      expect(parsed.distanceKm, 138.0);
      expect(parsed.duration, '3 jam 25 mnt berkendara');
      expect(parsed.imageUrl, isNotEmpty);
      expect(parsed.calcRates.tiket, 15000);
      expect(parsed.calcRates.motor, 3000);
      expect(parsed.tariffs.length, 2);
      expect(parsed.tariffs.first.official, 'Rp 15.000 / per orang');
      expect(parsed.perdaRef, 'Perda Kab. Lima Puluh Kota No. 7/2023');
    });

    test('parses DB-only destination (Mentawai) with mapped region, fallback image, and tariffs', () {
      final dbJson = <String, dynamic>{
        'id': 'dest-020',
        'slug': 'desa-adat-madobag-mentawai',
        'name': 'Desa Adat Uma Madobag & Kulukubuk Siberut',
        'category': 'Budaya & Sejarah',
        'city_regency': 'Kab. Kepulauan Mentawai',
        'description': 'Jantung kebudayaan Sikerei di Pulau Siberut.',
        'cover_image': '',
        'distance_km': 155,
        'travel_time_min': 240,
        'estimated_cost': 50000,
        'tariffs': [
          {
            'item_name': 'Retribusi Kunjungan Budaya Siberut',
            'category': 'cat_trf_tiket',
            'price': 50000,
            'unit': 'per orang',
            'regulation_ref': 'Perda Kab. Kepulauan Mentawai No. 4/2023',
          },
        ],
      };

      final parsed = SavedDestinationModel.fromBackendJson(dbJson, baroIndex: 19);

      expect(parsed.id, 'desa-adat-madobag-mentawai');
      expect(parsed.region, 'Daerah Terpencil');
      expect(parsed.natureType, 'Nagari & Hutan Terpencil');
      expect(parsed.imageUrl, startsWith('https://'));
      expect(parsed.calcRates.tiket, 50000);
      expect(parsed.verticalFees.first.price, 'Rp 50.000');
    });

    test('fromBackendList falls back to kAllSumbarDestinations when API list is empty', () {
      final result = SavedDestinationModel.fromBackendList(const []);
      expect(result.length, kAllSumbarDestinations.length);
    });
  });
}
