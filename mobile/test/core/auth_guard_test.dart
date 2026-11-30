import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/models/user_profile.dart';
import 'package:rancakin_mobile/core/network/api_config.dart';
import 'package:rancakin_mobile/core/widgets/auth_guard_dialog.dart';
import 'package:rancakin_mobile/features/auth/presentation/screens/login_screen.dart';
import 'package:rancakin_mobile/features/passport/presentation/widgets/digital_passport_sheet.dart';
import 'package:rancakin_mobile/features/proposal/presentation/widgets/usul_destinasi_sheet.dart';

void main() {
  setUp(() {
    ApiConfig.clearAuth();
  });

  tearDown(() {
    ApiConfig.clearAuth();
  });

  group('AuthGuard Core & Interactive Dialog Tests', () {
    testWidgets(
      'Authenticated user: AuthGuard.check executes callback directly without opening modal',
      (tester) async {
        // Setup authenticated session
        const user = UserProfile(
          id: 'usr-auth-01',
          phoneNumber: '+62 812-7578-953',
          fullName: 'Ahmad Fauzi',
          role: 'tourist',
        );
        ApiConfig.setAuthSession(token: 'valid-jwt-token-abc', user: user);
        expect(ApiConfig.isAuthenticated, isTrue);

        bool callbackInvoked = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    AuthGuard.check(
                      context,
                      featureName: 'Klaim Stempel GPS Paspor Minang',
                      onAuthenticated: () {
                        callbackInvoked = true;
                      },
                    );
                  },
                  child: const Text('Trigger Guard'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap trigger button
        await tester.tap(find.text('Trigger Guard'));
        await tester.pump();

        // Callback is invoked immediately
        expect(callbackInvoked, isTrue);

        // No modal is shown
        expect(find.byType(AuthGuardDialog), findsNothing);
        expect(find.text('Masuk Terlebih Dahulu'), findsNothing);
      },
    );

    testWidgets(
      'Guest user: AuthGuard.check displays Minangkabau bottom sheet and does not invoke callback',
      (tester) async {
        expect(ApiConfig.isAuthenticated, isFalse);

        bool callbackInvoked = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    AuthGuard.check(
                      context,
                      featureName: 'Klaim Stempel GPS Paspor Minang',
                      onAuthenticated: () {
                        callbackInvoked = true;
                      },
                    );
                  },
                  child: const Text('Trigger Guard'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap trigger button
        await tester.tap(find.text('Trigger Guard'));
        await tester.pumpAndSettle();

        // Callback was NOT invoked
        expect(callbackInvoked, isFalse);

        // Minangkabau Auth Guard Dialog is rendered
        expect(find.byType(AuthGuardDialog), findsOneWidget);
        expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
        expect(
          find.text(
            'Fitur Klaim Stempel GPS Paspor Minang memerlukan akun WhatsApp terverifikasi agar data dan stempel tersimpan aman ke cloud.',
          ),
          findsOneWidget,
        );

        // Actions are visible
        expect(find.byKey(const Key('btn_auth_guard_login')), findsOneWidget);
        expect(find.text('Masuk dengan WhatsApp'), findsOneWidget);
        expect(find.byKey(const Key('btn_auth_guard_guest')), findsOneWidget);
        expect(find.text('Lanjutkan sebagai Tamu'), findsOneWidget);

        // Tap "Lanjutkan sebagai Tamu" dismisses the modal
        await tester.tap(find.byKey(const Key('btn_auth_guard_guest')));
        await tester.pumpAndSettle();

        expect(find.byType(AuthGuardDialog), findsNothing);
        expect(callbackInvoked, isFalse);
      },
    );

    testWidgets(
      'Guest user: Tapping "Masuk dengan WhatsApp" closes modal and navigates to LoginScreen',
      (tester) async {
        expect(ApiConfig.isAuthenticated, isFalse);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    AuthGuard.check(
                      context,
                      featureName: 'Pengusulan Destinasi Baru',
                      onAuthenticated: () {},
                    );
                  },
                  child: const Text('Open Guard'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open guard modal
        await tester.tap(find.text('Open Guard'));
        await tester.pumpAndSettle();

        expect(find.byType(AuthGuardDialog), findsOneWidget);

        // Tap "Masuk dengan WhatsApp"
        await tester.tap(find.byKey(const Key('btn_auth_guard_login')));
        await tester.pumpAndSettle();

        // Navigates to LoginScreen
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'DigitalPassportSheet: Guest tapping "Check-in Lokasi Tiba" triggers AuthGuard',
      (tester) async {
        expect(ApiConfig.isAuthenticated, isFalse);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: DigitalPassportSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final checkinButton = find.byKey(const Key('btn_checkin_gps'));
        expect(checkinButton, findsOneWidget);

        await tester.tap(checkinButton);
        await tester.pumpAndSettle();

        // Auth Guard dialog opens
        expect(find.byType(AuthGuardDialog), findsOneWidget);
        expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
      },
    );

    testWidgets(
      'UsulDestinasiSheet: Guest tapping submit triggers AuthGuard',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        expect(ApiConfig.isAuthenticated, isFalse);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: UsulDestinasiSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final submitButton = find.byKey(const Key('btn_submit_proposal'));
        await tester.scrollUntilVisible(
          submitButton,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(submitButton, findsOneWidget);

        await tester.tap(submitButton);
        await tester.pumpAndSettle();

        // Auth Guard dialog opens
        expect(find.byType(AuthGuardDialog), findsOneWidget);
        expect(find.text('Masuk Terlebih Dahulu'), findsOneWidget);
      },
    );

    testWidgets(
      'UsulDestinasiSheet: Authenticated user autofills proposer name',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1600));
        const user = UserProfile(
          id: 'usr-fauzi-99',
          phoneNumber: '+62 811-2233-4455',
          fullName: 'Ahmad Fauzi Rangkayo',
          role: 'tourist',
        );
        ApiConfig.setAuthSession(token: 'mock-token', user: user);

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: UsulDestinasiSheet(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Proposer text field is autofilled from ApiConfig.currentUser; WA phone field is removed
        expect(find.text('Ahmad Fauzi Rangkayo'), findsOneWidget);
        expect(find.text('+62 811-2233-4455'), findsNothing);
      },
    );
  });
}
