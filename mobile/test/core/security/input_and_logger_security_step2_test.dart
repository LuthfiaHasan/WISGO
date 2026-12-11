import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:rancakin_mobile/core/network/api_client.dart';
import 'package:rancakin_mobile/core/security/input_security.dart';
import 'package:rancakin_mobile/core/security/safe_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SafeLogger.useMemoryKeyForTests = true;
    SafeLogger.resetForTests();
    ApiClient.testHttpClient = null;
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
    SafeLogger.resetForTests();
  });

  group('Langkah 2 Mobile — Validasi, Sanitasi Input, & Anti-XSS Link', () {
    test('sanitizePlainText membersihkan script/tag HTML, kontrol karakter, dan spasi ganda', () {
      final cleaned = InputSecurity.sanitizePlainText(
        '  <script>alert(1)</script> <b>Lembah   Harau</b>\x00\x07  ',
      );
      expect(cleaned, 'Lembah Harau');
    });

    test('sanitizeMultilineText mempertahankan baris baru tapi menghapus script & tag HTML', () {
      final cleaned = InputSecurity.sanitizeMultilineText(
        'Akses jalan bagus.\n\n<iframe src="evil"></iframe>Kondisi <i>aman</i> dikunjungi.\n\n\n\nTerima kasih.',
      );
      expect(cleaned, 'Akses jalan bagus.\n\nKondisi aman dikunjungi.\n\nTerima kasih.');
    });

    test('Validator email, nomor HP, dan koordinat bekerja ketat', () {
      expect(InputSecurity.isValidEmail('budi.sumbar@wisgo.id'), isTrue);
      expect(InputSecurity.isValidEmail('bukan-email'), isFalse);
      expect(InputSecurity.isValidIndonesianPhone('+62 812-7578-953'), isTrue);
      expect(InputSecurity.isValidIndonesianPhone('1234'), isFalse);
      expect(InputSecurity.isValidCoordinate(-0.9471, 100.4172), isTrue);
      expect(InputSecurity.isValidCoordinate(999, 100), isFalse);
      expect(InputSecurity.isValidCoordinate(0, 0), isFalse);
    });

    test('parseSafeExternalUri memblokir skema XSS berbahaya dan mengizinkan tautan resmi', () {
      expect(InputSecurity.parseSafeExternalUri('javascript:alert(1)'), isNull);
      expect(InputSecurity.parseSafeExternalUri('JAVASCRIPT:void(0)'), isNull);
      expect(InputSecurity.parseSafeExternalUri('file:///etc/passwd'), isNull);
      expect(InputSecurity.parseSafeExternalUri('data:text/html,<script>x</script>'), isNull);
      expect(InputSecurity.parseSafeExternalUri('intent://evil#Intent;end'), isNull);
      expect(InputSecurity.parseSafeExternalUri('https://example.com/\r\nX-Injected: 1'), isNull);

      expect(
        InputSecurity.parseSafeExternalUri('https://sumbar.antaranews.com/berita/123'),
        isNotNull,
      );
      expect(InputSecurity.parseSafeExternalUri('tel:112'), isNotNull);
      expect(InputSecurity.parseSafeExternalUri('geo:-0.9471,100.4172'), isNotNull);
    });
  });

  group('Langkah 2 Mobile — SafeLogger Terenkripsi (crypto) & Error Masking', () {
    test('redactSensitiveText menyensor JWT, Bearer token, IP privat, URL, dan nomor HP', () {
      const raw =
          'Gagal call http://192.168.100.31:8080/api/v1/auth/me dengan Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1c3IifQ.abcdefghijklmnopqrstuvwxyz0123456789 untuk +628127578953';
      final redacted = SafeLogger.redactSensitiveText(raw);
      expect(redacted.contains('192.168.100.31'), isFalse);
      expect(redacted.contains('eyJhbGci'), isFalse);
      expect(redacted.contains('8127578953'), isFalse);
      expect(redacted.contains('[URL_REDACTED]'), isTrue);
      expect(redacted.contains('[REDACTED]'), isTrue);
      expect(redacted.contains('[PHONE_REDACTED]'), isTrue);
    });

    test('encryptLogEntry & decryptLogEntry menggunakan crypto HMAC dan mendeteksi perubahan isi', () {
      final key = Uint8List.fromList(List<int>.generate(32, (i) => i + 7));
      const secretMsg = '{"scope":"ApiClient","msg":"connection failed"}';

      final enc1 = SafeLogger.encryptLogEntry(secretMsg, key);
      final enc2 = SafeLogger.encryptLogEntry(secretMsg, key);

      // Nonce acak -> pesan sama menghasilkan ciphertext berbeda
      expect(enc1, isNot(equals(enc2)));
      expect(enc1.contains('ApiClient'), isFalse);
      expect(enc1.startsWith('v1.'), isTrue);

      // Dekripsi dengan kunci benar sukses
      expect(SafeLogger.decryptLogEntry(enc1, key), secretMsg);

      // Kunci salah -> ditolak
      final wrongKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 99));
      expect(SafeLogger.decryptLogEntry(enc1, wrongKey), isNull);

      // Tampering (ubah 1 karakter ciphertext) -> HMAC gagal & ditolak
      final parts = enc1.split('.');
      final tamperedCipher =
          '${parts[2].substring(0, parts[2].length - 1)}${parts[2].endsWith('A') ? 'B' : 'A'}';
      final tampered = '${parts[0]}.${parts[1]}.$tamperedCipher.${parts[3]}';
      expect(SafeLogger.decryptLogEntry(tampered, key), isNull);
    });

    test('recordError menyimpan log dalam bentuk terenkripsi di penyimpanan lokal', () async {
      SafeLogger.recordError(
        'TestScope',
        Exception('Internal failure at 192.168.100.31'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final prefs = await SharedPreferences.getInstance();
      final rawStored = prefs.getStringList('wisgo_encrypted_error_logs_v1') ?? [];
      expect(rawStored, isNotEmpty);
      // Isi mentah di storage TIDAK boleh terbaca teks polos
      expect(rawStored.first.contains('Internal failure'), isFalse);
      expect(rawStored.first.contains('192.168.100.31'), isFalse);

      // Dekripsi resmi mengembalikan data tersensor
      final decrypted = await SafeLogger.readDecryptedLogs();
      expect(decrypted, isNotEmpty);
      expect(decrypted.first['scope'], 'TestScope');
      expect(decrypted.first['msg'].toString().contains('[HOST_REDACTED]'), isTrue);
    });

    test('ApiClient menyamarkan exception mentah agar tidak bocor ke pesan pengguna', () async {
      ApiClient.testHttpClient = MockClient((_) async {
        throw StateError('Secret internal DB host 10.0.0.5 crashed');
      });

      final res = await ApiClient.get('/destinations');
      expect(res.isSuccess, isFalse);
      expect(res.statusCode, 500);
      expect(res.message.contains('10.0.0.5'), isFalse);
      expect(res.message.contains('StateError'), isFalse);
    });
  });
}
