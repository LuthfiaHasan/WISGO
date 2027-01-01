import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/features/proposal/presentation/widgets/usul_destinasi_sheet.dart';

void main() {
  testWidgets(
      'UsulDestinasiSheet extracts GPS from copied Google Maps URL/coords & clipboard',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    UsulDestinasiSheet.clearSubmittedRegistryForTest();

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return const <String, dynamic>{
            'text': 'https://maps.google.com/?q=-0.098412,100.672195',
          };
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UsulDestinasiSheet(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Usul Destinasi'), findsOneWidget);
    expect(find.byKey(const Key('tab_riwayat_usulan')), findsOneWidget);

    final gpsField = find.byKey(const Key('usul_gps_input_field'));
    final openGmapsBtn = find.byKey(const Key('usul_open_gmaps_btn'));
    final pasteGmapsBtn = find.byKey(const Key('usul_paste_gmaps_btn'));
    await tester.ensureVisible(pasteGmapsBtn);
    await tester.pumpAndSettle();

    expect(gpsField, findsOneWidget);
    expect(find.text('Lokasi Sekarang'), findsOneWidget);
    expect(openGmapsBtn, findsOneWidget);
    expect(pasteGmapsBtn, findsOneWidget);

    // 1. Pasting full Google Maps URL into field extracts normalized lat, lng
    await tester.enterText(
      gpsField,
      'https://www.google.com/maps/place/Air+Terjun/@-0.305100,100.369200,17z',
    );
    await tester.pumpAndSettle();

    final fieldWidget1 = tester.widget<TextField>(gpsField);
    expect(fieldWidget1.controller?.text, '-0.305100, 100.369200');
    expect(
      find.text('Koordinat berhasil disalin dari Google Maps ✓'),
      findsOneWidget,
    );

    // 2. Tapping "Tempel dari Google" extracts coordinates from clipboard URL
    await tester.tap(pasteGmapsBtn);
    await tester.pumpAndSettle();

    final fieldWidget2 = tester.widget<TextField>(gpsField);
    expect(fieldWidget2.controller?.text, '-0.098412, 100.672195');
  });
}
