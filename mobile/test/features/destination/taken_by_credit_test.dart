import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rancakin_mobile/features/fair_price/data/models/fair_price_tariff_model.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/destination_detail/destination_detail_screen.dart';
import 'package:rancakin_mobile/features/fe1_visual_map/models/destination_model.dart';

void main() {
  test('DestinationModel, Scene360Model, dan SavedDestinationModel mem-parsing taken_by', () {
    final dest = DestinationModel.fromJson(<String, dynamic>{
      'id': 'dest-taken-1',
      'name': 'Danau Kredit Uji',
      'category': 'Alam & Geopark',
      'city_regency': 'Kab. Solok',
      'description': 'Danau jernih.',
      'latitude': -0.95,
      'longitude': 100.78,
      'cover_image': '',
      'crowd_level': 'Sepi',
      'taken_by': 'Rina Fotografer',
      'scenes_360': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'sc-1',
          'destination_id': 'dest-taken-1',
          'title': 'Panorama 360° Danau',
          'type': 'ground',
          'panorama_url': 'https://example.com/pano.jpg',
          'taken_by': 'Rina Fotografer',
        },
      ],
    });
    expect(dest.takenBy, 'Rina Fotografer');
    expect(dest.scenes360.first.takenBy, 'Rina Fotografer');

    final saved = SavedDestinationModel.fromBackendJson(<String, dynamic>{
      'id': 'dest-taken-1',
      'name': 'Danau Kredit Uji',
      'city_regency': 'Kab. Solok',
      'category': 'Alam & Geopark',
      'taken_by': 'Rina Fotografer',
    });
    expect(saved.takenBy, 'Rina Fotografer');
  });

  testWidgets('Detail destinasi menampilkan Foto: <taken_by> bila terisi dan tetap aman bila kosong', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const destWithCredit = DestinationModel(
      id: 'dest-credit-ui-1',
      name: 'Puncak Lawang Kredit',
      category: 'Alam & Geopark',
      cityRegency: 'Kab. Agam',
      description: 'Pemandangan Danau Maninjau dari atas bukit.',
      latitude: -0.2600,
      longitude: 100.2400,
      crowdLevel: 'Sedang',
      takenBy: 'Rina Fotografer',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: DestinationDetailScreen(destination: destWithCredit),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Foto: Rina Fotografer'), findsOneWidget);

    // Destinasi lama tanpa taken_by tetap tampil normal tanpa error
    const legacyDest = DestinationModel(
      id: 'dest-legacy-no-credit',
      name: 'Destinasi Lama Tanpa Kredit',
      category: 'Alam & Geopark',
      cityRegency: 'Kota Padang',
      description: 'Destinasi lama sebelum field taken_by ditambahkan.',
      latitude: -0.9471,
      longitude: 100.4172,
      crowdLevel: 'Sepi',
      takenBy: '',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: DestinationDetailScreen(destination: legacyDest),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Destinasi Lama Tanpa Kredit'), findsWidgets);
    expect(find.text('Foto: Rina Fotografer'), findsNothing);
  });
}
