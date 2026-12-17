import 'package:flutter_test/flutter_test.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AppLocale Persistence & Dictionary Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      AppLocale.setLocale('id');
    });

    tearDown(() {
      AppLocale.setLocale('id');
    });

    test('setLocale switches language and persists across AppLocale.init()', () async {
      expect(AppLocale.code, equals('id'));
      expect(AppLocale.isEn, isFalse);
      expect(AppLocale.tr('Beranda', 'Home'), equals('Beranda'));

      AppLocale.setLocale('en');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(AppLocale.code, equals('en'));
      expect(AppLocale.isEn, isTrue);
      expect(AppLocale.tr('Beranda', 'Home'), equals('Home'));

      // Simulasi restart aplikasi (reset state memori lalu baca ulang SharedPreferences)
      AppLocale.notifier.value = 'id';
      await AppLocale.init();
      expect(AppLocale.code, equals('en'));
      expect(AppLocale.isEn, isTrue);
    });

    test('dictionary helpers translate standard Indonesian labels in EN mode only', () {
      AppLocale.setLocale('id');
      expect(AppLocale.translateCategory('Alam & Geopark'), equals('Alam & Geopark'));
      expect(AppLocale.translateCrowdLevel('Ramai'), equals('Ramai'));
      expect(AppLocale.translateDifficulty('Menantang'), equals('Menantang'));
      expect(AppLocale.translateStatus('Waspada'), equals('Waspada'));

      AppLocale.setLocale('en');
      expect(AppLocale.translateCategory('Semua'), equals('All'));
      expect(AppLocale.translateCategory('Alam & Geopark'), equals('Nature & Geopark'));
      expect(AppLocale.translateCategory('Budaya & Sejarah'), equals('Culture & Heritage'));
      expect(AppLocale.translateCrowdLevel('Sepi'), equals('Quiet'));
      expect(AppLocale.translateCrowdLevel('Ramai'), equals('Busy'));
      expect(AppLocale.translateDifficulty('Mudah'), equals('Easy'));
      expect(AppLocale.translateDifficulty('Menantang'), equals('Challenging'));
      expect(AppLocale.translateStatus('Aman'), equals('Safe'));
      expect(AppLocale.translateStatus('Waspada'), equals('Caution'));
      expect(AppLocale.translateStatus('Terverifikasi'), equals('Verified'));
      expect(AppLocale.translateSignalStrength('Blank Spot'), equals('No Signal (Blank Spot)'));
      expect(AppLocale.translateSignalStrength('Kuat 4G'), equals('Strong Signal (4G/5G)'));
      expect(AppLocale.translateVehicleAccess('Mobil & Motor'), equals('Car & Motorcycle'));
      expect(AppLocale.translateFacility('Musholla'), equals('Prayer Room'));
      expect(AppLocale.translateFacility('Area Parkir'), equals('Parking Area'));
      expect(AppLocale.translateSeverity('DARURAT'), equals('EMERGENCY'));
      expect(AppLocale.translateSeverity('WASPADA'), equals('CAUTION'));
    });
  });
}
