import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/features/auth/services/auth_session.dart';
import 'package:rancakin_mobile/features/saved/presentation/screens/saved_places_screen.dart';
import 'package:rancakin_mobile/features/saved/presentation/widgets/profile_achievement_share_sheet.dart';

void main() {
  testWidgets(
      'Profile displays +Penjelajah, +Kontributor, Tiket & Akun tabs and photo-based Share Achievement sheet',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 932));

    AuthSession.instance.setAuthenticatedUser(
      name: 'Nuranisa Dina',
      phone: '+62 812-7578-953',
    );
    ApiConfig.setAuthSession(
      token: 'test-token',
      user: const UserProfile(
        id: 'usr-test-1',
        fullName: 'Nuranisa Dina',
        phoneNumber: '+62 812-7578-953',
        role: 'tourist',
      ),
    );
    addTearDown(() {
      AuthSession.instance.setGuestMode();
      ApiConfig.clearAuth();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: SavedPlacesScreen(
          initialTabIndex: 4, // Tab Profil
          initialLoading: false,
          initialOfflineMode: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Header & Role Tabs exist
    expect(find.text('Profil Saya'), findsOneWidget);
    expect(find.byKey(const Key('profile_header_share_btn')), findsOneWidget);
    expect(find.byKey(const Key('profile_tab_penjelajah')), findsOneWidget);
    expect(find.byKey(const Key('profile_tab_kontributor')), findsOneWidget);
    expect(find.byKey(const Key('profile_tab_akun')), findsOneWidget);

    // 2. Default tab +Penjelajah shows Paspor Digital & Check-In shortcuts
    expect(find.text('Stempel & Lencana Penjelajah'), findsOneWidget);
    expect(find.text('+ Check-In Lokasi'), findsOneWidget);

    // 3. Switch to +Kontributor tab
    await tester.tap(find.byKey(const Key('profile_tab_kontributor')));
    await tester.pumpAndSettle();
    expect(find.text('KONTRIBUTOR WISGO SUMBAR'), findsOneWidget);
    expect(find.text('Usulan Destinasi Saya'), findsOneWidget);
    expect(find.text('Pencapaian Penyelenggara'), findsOneWidget);

    // 4. Switch to e-Tiket tab (Settings & Akun live cleanly at the bottom)
    expect(find.text('e-Tiket'), findsOneWidget);
    await tester.tap(find.byKey(const Key('profile_tab_akun')));
    await tester.pumpAndSettle();
    expect(find.text('Riwayat e-Tiket Trip Go'), findsOneWidget);
    expect(find.text('Bantuan & Pengaturan'), findsOneWidget);

    // 5. Open Photo-based Profile Share Sheet from header button
    await tester.tap(find.byKey(const Key('profile_header_share_btn')));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileAchievementShareSheet), findsOneWidget);
    expect(find.text('Bagikan Pencapaian Profil'), findsOneWidget);
    expect(find.text('PENCAPAIAN PENJELAJAH LOKASI'), findsOneWidget);
    expect(find.byKey(const Key('profile_share_pick_gallery')), findsOneWidget);
    expect(find.byKey(const Key('profile_share_pick_camera')), findsOneWidget);

    // 6. Switch share sheet mode to +Kontributor
    await tester.tap(find.byKey(const Key('profile_share_mode_kontributor')));
    await tester.pumpAndSettle();
    expect(find.text('PENCAPAIAN KONTRIBUTOR LOKASI'), findsOneWidget);
  });
}
