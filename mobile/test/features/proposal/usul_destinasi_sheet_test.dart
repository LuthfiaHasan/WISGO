import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/features/proposal/presentation/widgets/usul_destinasi_sheet.dart';

void main() {
  testWidgets(
      'UsulDestinasiSheet auto-detects GPS, provides searchable Sumbar locations & Google Maps link',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));
    UsulDestinasiSheet.clearSubmittedRegistryForTest();

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: UsulDestinasiSheet(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Auto GPS coordinates populated without manual input (scroll to GPS section in 2-tab form)
    expect(find.text('Ajukan Destinasi'), findsOneWidget);
    expect(find.text('Riwayat Usulan Saya'), findsOneWidget);
    final mapsButton = find.text('Buka & Arahkan di Google Maps ↗');
    await tester.ensureVisible(mapsButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('Koordinat GPS:'), findsOneWidget);
    expect(find.text('Lokasi Sekarang'), findsOneWidget);
    expect(mapsButton, findsOneWidget);

    // Search available location & select
    final searchField = find.byKey(const Key('usul_gps_search_field'));
    expect(searchField, findsOneWidget);
    await tester.ensureVisible(searchField);
    await tester.pumpAndSettle();
    await tester.tap(searchField);
    await tester.pumpAndSettle();

    expect(find.text('Gunakan Lokasi Sekarang (GPS Perangkat)'), findsOneWidget);

    await tester.enterText(searchField, 'Jam Gadang');
    await tester.pumpAndSettle();
    final jamGadangOption = find.text('Jam Gadang & Ngarai Sianok');
    expect(jamGadangOption, findsOneWidget);
    await tester.ensureVisible(jamGadangOption);
    await tester.pumpAndSettle();

    await tester.tap(jamGadangOption);
    await tester.pumpAndSettle();

    expect(find.text('Jam Gadang & Ngarai Sianok (Bukittinggi)'), findsOneWidget);
    expect(find.text('Koordinat GPS: -0.305100, 100.369200'), findsOneWidget);
  });
}
