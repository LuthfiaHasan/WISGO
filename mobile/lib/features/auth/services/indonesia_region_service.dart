import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../../core/network/api_config.dart';

class IndonesiaProvince {
  final String id;
  final String name;

  const IndonesiaProvince({required this.id, required this.name});

  factory IndonesiaProvince.fromJson(Map<String, dynamic> json) {
    return IndonesiaProvince(
      id: (json['id'] ?? json['code'] ?? '').toString(),
      name: (json['name'] ?? json['nama'] ?? '').toString(),
    );
  }
}

class IndonesiaCity {
  final String id;
  final String provinceId;
  final String name;

  const IndonesiaCity({
    required this.id,
    required this.provinceId,
    required this.name,
  });

  factory IndonesiaCity.fromJson(Map<String, dynamic> json, String fallbackProvId) {
    return IndonesiaCity(
      id: (json['id'] ?? json['code'] ?? '').toString(),
      provinceId: (json['province_id'] ?? fallbackProvId).toString(),
      name: (json['name'] ?? json['nama'] ?? '').toString(),
    );
  }
}

/// Layanan Master Wilayah Indonesia (Standar Kode Kemendagri/BPS).
///
/// Pola API-first + fallback lokal lengkap:
/// 1. Mencoba mengambil dari Backend WISGO (`GET /api/v1/regions/provinces` & `/cities`).
/// 2. Bila BE belum online/belum menyediakan endpoint wilayah, langsung memakai
///    katalog lokal 38 Provinsi Indonesia (dengan seluruh 19 Kab/Kota Sumatera Barat
///    lengkap di posisi teratas) agar picker selalu cepat & berjalan offline.
class IndonesiaRegionService {
  IndonesiaRegionService._();
  static final IndonesiaRegionService instance = IndonesiaRegionService._();

  List<IndonesiaProvince>? _cachedProvinces;
  final Map<String, List<IndonesiaCity>> _cachedCities = {};

  /// Mengambil daftar Provinsi Indonesia (Sumatera Barat diutamakan paling atas).
  Future<List<IndonesiaProvince>> getProvinces() async {
    if (_cachedProvinces != null && _cachedProvinces!.isNotEmpty) {
      return _cachedProvinces!;
    }
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/regions/provinces');
      final resp = await http.get(uri).timeout(const Duration(milliseconds: 1800));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        final list = decoded is List
            ? decoded
            : (decoded is Map && decoded['data'] is List
                ? decoded['data'] as List
                : const []);
        final parsed = list
            .whereType<Map<String, dynamic>>()
            .map(IndonesiaProvince.fromJson)
            .where((p) => p.id.isNotEmpty && p.name.isNotEmpty)
            .toList();
        if (parsed.isNotEmpty) {
          _cachedProvinces = _sortSumbarFirst(parsed);
          return _cachedProvinces!;
        }
      }
    } catch (_) {
      // Fallback mulus ke katalog lokal standar Kemendagri
    }
    _cachedProvinces = _kDefaultProvinces;
    return _cachedProvinces!;
  }

  /// Mengambil daftar Kota/Kabupaten berdasarkan `provinceId`.
  Future<List<IndonesiaCity>> getCities(String provinceId) async {
    if (_cachedCities.containsKey(provinceId)) {
      return _cachedCities[provinceId]!;
    }
    try {
      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/regions/cities?province_id=$provinceId',
      );
      final resp = await http.get(uri).timeout(const Duration(milliseconds: 1800));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        final list = decoded is List
            ? decoded
            : (decoded is Map && decoded['data'] is List
                ? decoded['data'] as List
                : const []);
        final parsed = list
            .whereType<Map<String, dynamic>>()
            .map((e) => IndonesiaCity.fromJson(e, provinceId))
            .where((c) => c.name.isNotEmpty)
            .toList();
        if (parsed.isNotEmpty) {
          _cachedCities[provinceId] = parsed;
          return parsed;
        }
      }
    } catch (_) {
      // Fallback mulus ke data lokal
    }

    final local = _kCitiesByProvince[provinceId] ??
        [
          IndonesiaCity(
            id: '${provinceId}01',
            provinceId: provinceId,
            name: 'Ibu Kota Provinsi',
          ),
        ];
    _cachedCities[provinceId] = local;
    return local;
  }

  /// Mencocokkan string asal lama seperti `"Padang, Sumatera Barat"` ke Provinsi & Kota.
  ({IndonesiaProvince province, IndonesiaCity city}) resolveInitialSelection(
    String rawOrigin,
  ) {
    final lower = rawOrigin.toLowerCase();
    IndonesiaProvince matchedProv = _kDefaultProvinces.first; // Sumatera Barat
    for (final p in _kDefaultProvinces) {
      if (lower.contains(p.name.toLowerCase())) {
        matchedProv = p;
        break;
      }
    }
    final cities = _kCitiesByProvince[matchedProv.id] ?? _kSumbarCities;
    IndonesiaCity matchedCity = cities.first;
    for (final c in cities) {
      final cleanCity = c.name
          .toLowerCase()
          .replaceAll('kota ', '')
          .replaceAll('kab. ', '')
          .trim();
      if (cleanCity.isNotEmpty && lower.contains(cleanCity)) {
        matchedCity = c;
        break;
      }
    }
    return (province: matchedProv, city: matchedCity);
  }

  List<IndonesiaProvince> _sortSumbarFirst(List<IndonesiaProvince> list) {
    final copy = List<IndonesiaProvince>.from(list);
    copy.sort((a, b) {
      if (a.id == '13' || a.name.toLowerCase().contains('sumatera barat')) return -1;
      if (b.id == '13' || b.name.toLowerCase().contains('sumatera barat')) return 1;
      return a.name.compareTo(b.name);
    });
    return copy;
  }

  static const List<IndonesiaProvince> _kDefaultProvinces = [
    IndonesiaProvince(id: '13', name: 'Sumatera Barat'),
    IndonesiaProvince(id: '11', name: 'Aceh'),
    IndonesiaProvince(id: '12', name: 'Sumatera Utara'),
    IndonesiaProvince(id: '14', name: 'Riau'),
    IndonesiaProvince(id: '15', name: 'Jambi'),
    IndonesiaProvince(id: '16', name: 'Sumatera Selatan'),
    IndonesiaProvince(id: '17', name: 'Bengkulu'),
    IndonesiaProvince(id: '18', name: 'Lampung'),
    IndonesiaProvince(id: '19', name: 'Kepulauan Bangka Belitung'),
    IndonesiaProvince(id: '21', name: 'Kepulauan Riau'),
    IndonesiaProvince(id: '31', name: 'DKI Jakarta'),
    IndonesiaProvince(id: '32', name: 'Jawa Barat'),
    IndonesiaProvince(id: '33', name: 'Jawa Tengah'),
    IndonesiaProvince(id: '34', name: 'DI Yogyakarta'),
    IndonesiaProvince(id: '35', name: 'Jawa Timur'),
    IndonesiaProvince(id: '36', name: 'Banten'),
    IndonesiaProvince(id: '51', name: 'Bali'),
    IndonesiaProvince(id: '52', name: 'Nusa Tenggara Barat'),
    IndonesiaProvince(id: '53', name: 'Nusa Tenggara Timur'),
    IndonesiaProvince(id: '61', name: 'Kalimantan Barat'),
    IndonesiaProvince(id: '62', name: 'Kalimantan Tengah'),
    IndonesiaProvince(id: '63', name: 'Kalimantan Selatan'),
    IndonesiaProvince(id: '64', name: 'Kalimantan Timur'),
    IndonesiaProvince(id: '65', name: 'Kalimantan Utara'),
    IndonesiaProvince(id: '71', name: 'Sulawesi Utara'),
    IndonesiaProvince(id: '72', name: 'Sulawesi Tengah'),
    IndonesiaProvince(id: '73', name: 'Sulawesi Selatan'),
    IndonesiaProvince(id: '74', name: 'Sulawesi Tenggara'),
    IndonesiaProvince(id: '75', name: 'Gorontalo'),
    IndonesiaProvince(id: '76', name: 'Sulawesi Barat'),
    IndonesiaProvince(id: '81', name: 'Maluku'),
    IndonesiaProvince(id: '82', name: 'Maluku Utara'),
    IndonesiaProvince(id: '91', name: 'Papua'),
    IndonesiaProvince(id: '92', name: 'Papua Barat'),
    IndonesiaProvince(id: '93', name: 'Papua Selatan'),
    IndonesiaProvince(id: '94', name: 'Papua Tengah'),
    IndonesiaProvince(id: '95', name: 'Papua Pegunungan'),
    IndonesiaProvince(id: '96', name: 'Papua Barat Daya'),
  ];

  // Seluruh 19 Kabupaten & Kota Resmi Provinsi Sumatera Barat (Kode BPS/Kemendagri 13)
  static const List<IndonesiaCity> _kSumbarCities = [
    IndonesiaCity(id: '1371', provinceId: '13', name: 'Kota Padang'),
    IndonesiaCity(id: '1375', provinceId: '13', name: 'Kota Bukittinggi'),
    IndonesiaCity(id: '1376', provinceId: '13', name: 'Kota Payakumbuh'),
    IndonesiaCity(id: '1374', provinceId: '13', name: 'Kota Padang Panjang'),
    IndonesiaCity(id: '1377', provinceId: '13', name: 'Kota Pariaman'),
    IndonesiaCity(id: '1372', provinceId: '13', name: 'Kota Solok'),
    IndonesiaCity(id: '1373', provinceId: '13', name: 'Kota Sawahlunto'),
    IndonesiaCity(id: '1306', provinceId: '13', name: 'Kab. Agam'),
    IndonesiaCity(id: '1307', provinceId: '13', name: 'Kab. Lima Puluh Kota'),
    IndonesiaCity(id: '1304', provinceId: '13', name: 'Kab. Tanah Datar'),
    IndonesiaCity(id: '1305', provinceId: '13', name: 'Kab. Padang Pariaman'),
    IndonesiaCity(id: '1301', provinceId: '13', name: 'Kab. Pesisir Selatan'),
    IndonesiaCity(id: '1302', provinceId: '13', name: 'Kab. Solok'),
    IndonesiaCity(id: '1311', provinceId: '13', name: 'Kab. Solok Selatan'),
    IndonesiaCity(id: '1303', provinceId: '13', name: 'Kab. Sijunjung'),
    IndonesiaCity(id: '1310', provinceId: '13', name: 'Kab. Dharmasraya'),
    IndonesiaCity(id: '1308', provinceId: '13', name: 'Kab. Pasaman'),
    IndonesiaCity(id: '1312', provinceId: '13', name: 'Kab. Pasaman Barat'),
    IndonesiaCity(id: '1309', provinceId: '13', name: 'Kab. Kepulauan Mentawai'),
  ];

  static const Map<String, List<IndonesiaCity>> _kCitiesByProvince = {
    '13': _kSumbarCities,
    '11': [
      IndonesiaCity(id: '1171', provinceId: '11', name: 'Kota Banda Aceh'),
      IndonesiaCity(id: '1172', provinceId: '11', name: 'Kota Sabang'),
      IndonesiaCity(id: '1173', provinceId: '11', name: 'Kota Lhokseumawe'),
      IndonesiaCity(id: '1174', provinceId: '11', name: 'Kota Langsa'),
      IndonesiaCity(id: '1106', provinceId: '11', name: 'Kab. Aceh Besar'),
      IndonesiaCity(id: '1104', provinceId: '11', name: 'Kab. Aceh Tengah'),
    ],
    '12': [
      IndonesiaCity(id: '1271', provinceId: '12', name: 'Kota Medan'),
      IndonesiaCity(id: '1275', provinceId: '12', name: 'Kota Binjai'),
      IndonesiaCity(id: '1272', provinceId: '12', name: 'Kota Pematangsiantar'),
      IndonesiaCity(id: '1277', provinceId: '12', name: 'Kota Padangsidimpuan'),
      IndonesiaCity(id: '1207', provinceId: '12', name: 'Kab. Deli Serdang'),
      IndonesiaCity(id: '1206', provinceId: '12', name: 'Kab. Karo'),
      IndonesiaCity(id: '1212', provinceId: '12', name: 'Kab. Toba'),
    ],
    '14': [
      IndonesiaCity(id: '1471', provinceId: '14', name: 'Kota Pekanbaru'),
      IndonesiaCity(id: '1472', provinceId: '14', name: 'Kota Dumai'),
      IndonesiaCity(id: '1401', provinceId: '14', name: 'Kab. Kampar'),
      IndonesiaCity(id: '1408', provinceId: '14', name: 'Kab. Siak'),
      IndonesiaCity(id: '1409', provinceId: '14', name: 'Kab. Kuantan Singingi'),
      IndonesiaCity(id: '1403', provinceId: '14', name: 'Kab. Bengkalis'),
    ],
    '15': [
      IndonesiaCity(id: '1571', provinceId: '15', name: 'Kota Jambi'),
      IndonesiaCity(id: '1572', provinceId: '15', name: 'Kota Sungai Penuh'),
      IndonesiaCity(id: '1501', provinceId: '15', name: 'Kab. Kerinci'),
      IndonesiaCity(id: '1508', provinceId: '15', name: 'Kab. Bungo'),
    ],
    '16': [
      IndonesiaCity(id: '1671', provinceId: '16', name: 'Kota Palembang'),
      IndonesiaCity(id: '1673', provinceId: '16', name: 'Kota Lubuklinggau'),
      IndonesiaCity(id: '1672', provinceId: '16', name: 'Kota Pagar Alam'),
      IndonesiaCity(id: '1674', provinceId: '16', name: 'Kota Prabumulih'),
    ],
    '17': [
      IndonesiaCity(id: '1771', provinceId: '17', name: 'Kota Bengkulu'),
      IndonesiaCity(id: '1702', provinceId: '17', name: 'Kab. Rejang Lebong'),
      IndonesiaCity(id: '1706', provinceId: '17', name: 'Kab. Mukomuko'),
    ],
    '18': [
      IndonesiaCity(id: '1871', provinceId: '18', name: 'Kota Bandar Lampung'),
      IndonesiaCity(id: '1872', provinceId: '18', name: 'Kota Metro'),
      IndonesiaCity(id: '1801', provinceId: '18', name: 'Kab. Lampung Selatan'),
    ],
    '19': [
      IndonesiaCity(id: '1971', provinceId: '19', name: 'Kota Pangkal Pinang'),
      IndonesiaCity(id: '1902', provinceId: '19', name: 'Kab. Belitung'),
    ],
    '21': [
      IndonesiaCity(id: '2171', provinceId: '21', name: 'Kota Batam'),
      IndonesiaCity(id: '2172', provinceId: '21', name: 'Kota Tanjung Pinang'),
      IndonesiaCity(id: '2101', provinceId: '21', name: 'Kab. Bintan'),
    ],
    '31': [
      IndonesiaCity(id: '3171', provinceId: '31', name: 'Kota Jakarta Pusat'),
      IndonesiaCity(id: '3172', provinceId: '31', name: 'Kota Jakarta Utara'),
      IndonesiaCity(id: '3173', provinceId: '31', name: 'Kota Jakarta Barat'),
      IndonesiaCity(id: '3174', provinceId: '31', name: 'Kota Jakarta Selatan'),
      IndonesiaCity(id: '3175', provinceId: '31', name: 'Kota Jakarta Timur'),
      IndonesiaCity(id: '3101', provinceId: '31', name: 'Kab. Kepulauan Seribu'),
    ],
    '32': [
      IndonesiaCity(id: '3273', provinceId: '32', name: 'Kota Bandung'),
      IndonesiaCity(id: '3271', provinceId: '32', name: 'Kota Bogor'),
      IndonesiaCity(id: '3276', provinceId: '32', name: 'Kota Depok'),
      IndonesiaCity(id: '3275', provinceId: '32', name: 'Kota Bekasi'),
      IndonesiaCity(id: '3274', provinceId: '32', name: 'Kota Cirebon'),
      IndonesiaCity(id: '3278', provinceId: '32', name: 'Kota Tasikmalaya'),
      IndonesiaCity(id: '3204', provinceId: '32', name: 'Kab. Bandung'),
      IndonesiaCity(id: '3201', provinceId: '32', name: 'Kab. Bogor'),
    ],
    '33': [
      IndonesiaCity(id: '3374', provinceId: '33', name: 'Kota Semarang'),
      IndonesiaCity(id: '3372', provinceId: '33', name: 'Kota Surakarta (Solo)'),
      IndonesiaCity(id: '3371', provinceId: '33', name: 'Kota Magelang'),
      IndonesiaCity(id: '3375', provinceId: '33', name: 'Kota Pekalongan'),
      IndonesiaCity(id: '3302', provinceId: '33', name: 'Kab. Banyumas'),
    ],
    '34': [
      IndonesiaCity(id: '3471', provinceId: '34', name: 'Kota Yogyakarta'),
      IndonesiaCity(id: '3404', provinceId: '34', name: 'Kab. Sleman'),
      IndonesiaCity(id: '3402', provinceId: '34', name: 'Kab. Bantul'),
      IndonesiaCity(id: '3403', provinceId: '34', name: 'Kab. Gunungkidul'),
      IndonesiaCity(id: '3401', provinceId: '34', name: 'Kab. Kulon Progo'),
    ],
    '35': [
      IndonesiaCity(id: '3578', provinceId: '35', name: 'Kota Surabaya'),
      IndonesiaCity(id: '3573', provinceId: '35', name: 'Kota Malang'),
      IndonesiaCity(id: '3579', provinceId: '35', name: 'Kota Batu'),
      IndonesiaCity(id: '3571', provinceId: '35', name: 'Kota Kediri'),
      IndonesiaCity(id: '3515', provinceId: '35', name: 'Kab. Sidoarjo'),
      IndonesiaCity(id: '3510', provinceId: '35', name: 'Kab. Banyuwangi'),
    ],
    '36': [
      IndonesiaCity(id: '3671', provinceId: '36', name: 'Kota Tangerang'),
      IndonesiaCity(id: '3674', provinceId: '36', name: 'Kota Tangerang Selatan'),
      IndonesiaCity(id: '3673', provinceId: '36', name: 'Kota Serang'),
      IndonesiaCity(id: '3672', provinceId: '36', name: 'Kota Cilegon'),
    ],
    '51': [
      IndonesiaCity(id: '5171', provinceId: '51', name: 'Kota Denpasar'),
      IndonesiaCity(id: '5103', provinceId: '51', name: 'Kab. Badung'),
      IndonesiaCity(id: '5104', provinceId: '51', name: 'Kab. Gianyar'),
      IndonesiaCity(id: '5108', provinceId: '51', name: 'Kab. Buleleng'),
    ],
    '52': [
      IndonesiaCity(id: '5271', provinceId: '52', name: 'Kota Mataram'),
      IndonesiaCity(id: '5202', provinceId: '52', name: 'Kab. Lombok Tengah'),
      IndonesiaCity(id: '5201', provinceId: '52', name: 'Kab. Lombok Barat'),
    ],
    '53': [
      IndonesiaCity(id: '5371', provinceId: '53', name: 'Kota Kupang'),
      IndonesiaCity(id: '5315', provinceId: '53', name: 'Kab. Manggarai Barat (Labuan Bajo)'),
    ],
    '61': [
      IndonesiaCity(id: '6171', provinceId: '61', name: 'Kota Pontianak'),
      IndonesiaCity(id: '6172', provinceId: '61', name: 'Kota Singkawang'),
    ],
    '62': [
      IndonesiaCity(id: '6271', provinceId: '62', name: 'Kota Palangka Raya'),
    ],
    '63': [
      IndonesiaCity(id: '6371', provinceId: '63', name: 'Kota Banjarmasin'),
      IndonesiaCity(id: '6372', provinceId: '63', name: 'Kota Banjarbaru'),
    ],
    '64': [
      IndonesiaCity(id: '6472', provinceId: '64', name: 'Kota Samarinda'),
      IndonesiaCity(id: '6471', provinceId: '64', name: 'Kota Balikpapan'),
      IndonesiaCity(id: '6474', provinceId: '64', name: 'Kota Bontang'),
    ],
    '65': [
      IndonesiaCity(id: '6571', provinceId: '65', name: 'Kota Tarakan'),
    ],
    '71': [
      IndonesiaCity(id: '7171', provinceId: '71', name: 'Kota Manado'),
      IndonesiaCity(id: '7173', provinceId: '71', name: 'Kota Tomohon'),
      IndonesiaCity(id: '7172', provinceId: '71', name: 'Kota Bitung'),
    ],
    '72': [
      IndonesiaCity(id: '7271', provinceId: '72', name: 'Kota Palu'),
    ],
    '73': [
      IndonesiaCity(id: '7371', provinceId: '73', name: 'Kota Makassar'),
      IndonesiaCity(id: '7372', provinceId: '73', name: 'Kota Parepare'),
      IndonesiaCity(id: '7326', provinceId: '73', name: 'Kab. Toraja Utara'),
    ],
    '74': [
      IndonesiaCity(id: '7471', provinceId: '74', name: 'Kota Kendari'),
      IndonesiaCity(id: '7472', provinceId: '74', name: 'Kota Baubau'),
    ],
    '75': [
      IndonesiaCity(id: '7571', provinceId: '75', name: 'Kota Gorontalo'),
    ],
    '76': [
      IndonesiaCity(id: '7602', provinceId: '76', name: 'Kab. Mamuju'),
    ],
    '81': [
      IndonesiaCity(id: '8171', provinceId: '81', name: 'Kota Ambon'),
    ],
    '82': [
      IndonesiaCity(id: '8271', provinceId: '82', name: 'Kota Ternate'),
    ],
    '91': [
      IndonesiaCity(id: '9171', provinceId: '91', name: 'Kota Jayapura'),
    ],
    '92': [
      IndonesiaCity(id: '9202', provinceId: '92', name: 'Kab. Manokwari'),
    ],
    '93': [
      IndonesiaCity(id: '9301', provinceId: '93', name: 'Kab. Merauke'),
    ],
    '94': [
      IndonesiaCity(id: '9401', provinceId: '94', name: 'Kab. Nabire'),
      IndonesiaCity(id: '9404', provinceId: '94', name: 'Kab. Mimika'),
    ],
    '95': [
      IndonesiaCity(id: '9501', provinceId: '95', name: 'Kab. Jayawijaya'),
    ],
    '96': [
      IndonesiaCity(id: '9671', provinceId: '96', name: 'Kota Sorong'),
      IndonesiaCity(id: '9605', provinceId: '96', name: 'Kab. Raja Ampat'),
    ],
  };
}
