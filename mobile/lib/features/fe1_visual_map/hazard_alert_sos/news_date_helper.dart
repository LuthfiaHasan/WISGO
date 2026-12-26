import '../../../core/localization/app_locale.dart';
import '../models/destination_model.dart';

const Map<String, int> _kMonthMap = <String, int>{
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'mei': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'agu': 8,
  'ags': 8,
  'sep': 9,
  'oct': 10,
  'okt': 10,
  'nov': 11,
  'dec': 12,
  'des': 12,
};

const List<String> _kIdMonthShort = <String>[
  '',
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

const List<String> _kEnMonthShort = <String>[
  '',
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Mem-parse berbagai format tanggal berita:
/// - ISO-8601 (`2026-12-16T14:32:00+07:00`, `2026-12-16T07:32:00Z`)
/// - RFC-2822 / RSS (`Wed, 16 Dec 2026 14:32:00 +0700`, `16 Dec 2026 14:32:00 GMT`)
DateTime? parseSumbarNewsDate(String raw) {
  final cleaned = raw.split('•').first.trim();
  if (cleaned.isEmpty) return null;

  final iso = DateTime.tryParse(cleaned);
  if (iso != null) return iso;

  // Format RFC-2822 / RSS: [Day,] DD Mon YYYY [HH:MM[:SS]] [±HHMM | GMT | WIB]
  final rfc = RegExp(
    r'^(?:[A-Za-z]{3,9},\s*)?(\d{1,2})\s+([A-Za-z]{3,9})\s+(\d{4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?(?:\s*([+-]\d{4}|WIB|WITA|WIT|GMT|UTC))?$',
    caseSensitive: false,
  ).firstMatch(cleaned);
  if (rfc != null) {
    final day = int.tryParse(rfc.group(1) ?? '');
    final monRaw = (rfc.group(2) ?? '').toLowerCase();
    final monKey = monRaw.length >= 3 ? monRaw.substring(0, 3) : monRaw;
    final month = _kMonthMap[monKey];
    final year = int.tryParse(rfc.group(3) ?? '');
    final hour = int.tryParse(rfc.group(4) ?? '0') ?? 0;
    final minute = int.tryParse(rfc.group(5) ?? '0') ?? 0;
    final second = int.tryParse(rfc.group(6) ?? '0') ?? 0;
    final tz = (rfc.group(7) ?? '').toUpperCase();

    if (day != null && month != null && year != null) {
      var utc = DateTime.utc(year, month, day, hour, minute, second);
      if (tz == 'WIB') {
        utc = utc.subtract(const Duration(hours: 7));
      } else if (tz == 'WITA') {
        utc = utc.subtract(const Duration(hours: 8));
      } else if (tz == 'WIT') {
        utc = utc.subtract(const Duration(hours: 9));
      } else if (tz.startsWith('+') || tz.startsWith('-')) {
        final sign = tz.startsWith('-') ? -1 : 1;
        final offH = int.tryParse(tz.substring(1, 3)) ?? 0;
        final offM = int.tryParse(tz.substring(3, 5)) ?? 0;
        final offset = Duration(hours: offH, minutes: offM);
        utc = sign > 0 ? utc.subtract(offset) : utc.add(offset);
      }
      return utc.toLocal();
    }
  }

  return null;
}

/// Format waktu berita yang ringkas, ramah pengguna, dwibahasa (ID/EN), dan bebas string RSS mentah.
String formatSumbarNewsTime(String publishedAt) {
  final isEn = AppLocale.isEn;
  final months = isEn ? _kEnMonthShort : _kIdMonthShort;
  final cleaned = publishedAt.split('•').first.trim();
  if (cleaned.isEmpty) return isEn ? 'Latest' : 'Terkini';
  final low = cleaned.toLowerCase();
  if (low == 'baru saja') return isEn ? 'Just now' : 'Baru saja';
  if (low == 'hari ini') return isEn ? 'Today' : 'Hari ini';
  if (low.contains('lalu') || low.contains('hari ini') || low.contains('baru saja')) {
    return cleaned;
  }

  final parsed = parseSumbarNewsDate(cleaned);
  if (parsed != null) {
    final now = DateTime.now();
    final local = parsed.toLocal();
    final diff = now.difference(local);
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');

    if (diff.inSeconds < 0) {
      return '${local.day} ${months[local.month]} ${local.year}';
    }
    if (diff.inMinutes < 2) return isEn ? 'Just now' : 'Baru saja';
    if (diff.inMinutes < 60) {
      return isEn ? '${diff.inMinutes}m ago' : '${diff.inMinutes} mnt lalu';
    }
    if (diff.inHours < 24 && now.day == local.day && now.month == local.month && now.year == local.year) {
      return isEn ? '${diff.inHours}h ago' : '${diff.inHours} jam lalu';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (local.day == yesterday.day &&
        local.month == yesterday.month &&
        local.year == yesterday.year) {
      return isEn ? 'Yesterday, $hh:$mm' : 'Kemarin, $hh:$mm';
    }
    if (diff.inDays < 7) {
      return isEn ? '${diff.inDays}d ago' : '${diff.inDays} hari lalu';
    }
    return '${local.day} ${months[local.month]} ${local.year}';
  }

  // Fallback aman jika teks non-tanggal (mis. "ANTARA Sumbar")
  if (low == 'antara sumbar') return isEn ? 'Latest' : 'Terkini';
  return cleaned.length > 22 ? '${cleaned.substring(0, 20)}…' : cleaned;
}

/// Mengurutkan daftar berita dari tanggal publikasi paling baru ke terlama.
List<SumbarNewsModel> sortSumbarNewsLatestFirst(List<SumbarNewsModel> items) {
  final indexed = items.asMap().entries.toList();
  indexed.sort((a, b) {
    final da = parseSumbarNewsDate(a.value.publishedAt);
    final db = parseSumbarNewsDate(b.value.publishedAt);
    if (da != null && db != null) {
      final cmp = db.compareTo(da);
      if (cmp != 0) return cmp;
    } else if (da != null && db == null) {
      return -1;
    } else if (da == null && db != null) {
      return 1;
    }
    return a.key.compareTo(b.key);
  });
  return indexed.map((e) => e.value).toList();
}
