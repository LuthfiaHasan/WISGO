// ============================================================================
// HELPER FORMATTER TERPUSAT WISGO WEB ADMIN (HUMANIZED DATA — INDONESIA)
// ============================================================================

const BULAN_ID = [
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

/**
 * Mengubah string ISO/tanggal apa pun menjadi format Indonesia natural.
 * Contoh:
 * - "2026-11-28T07:00:00Z" (withTime: true) -> "28 Nov 2026 · 14:00 WIB" (atau jam lokal WIB)
 * - "2026-11-28" (withTime: false) -> "28 Nov 2026"
 * Jika input sudah berupa teks natural (misal "2 jam lalu" atau "28 Nov 2026"),
 * dikembalikan bersih tanpa merusaknya.
 */
export function formatDateIndo(
  value?: string | Date | null,
  options?: { withTime?: boolean; fallback?: string }
): string {
  const fallback = options?.fallback ?? '-';
  if (!value) return fallback;

  if (typeof value === 'string') {
    const trimmed = value.trim();
    if (!trimmed) return fallback;
    // Jika teks relatif / sudah ramah manusia (bukan pola ISO / YYYY-MM-DD)
    const looksIsoOrSlash =
      /^\d{4}-\d{2}-\d{2}/.test(trimmed) ||
      /^\d{4}\/\d{2}\/\d{2}/.test(trimmed) ||
      trimmed.includes('T') && /Z$|[+-]\d{2}:?\d{2}$/.test(trimmed);
    if (!looksIsoOrSlash) {
      return trimmed;
    }

    // Khusus format ISO YYYY-MM-DDTHH:mm(:ss)Z — jika jam eksplisit 07:00:00Z untuk jadwal lokal WIB,
    // kita parse aman menggunakan Date standar dan tampilkan waktu WIB konsisten.
    const dateOnlyMatch = /^(\d{4})-(\d{2})-(\d{2})$/.exec(trimmed);
    if (dateOnlyMatch) {
      const y = Number(dateOnlyMatch[1]);
      const m = Number(dateOnlyMatch[2]) - 1;
      const d = Number(dateOnlyMatch[3]);
      if (m >= 0 && m < 12) {
        return `${String(d).padStart(2, '0')} ${BULAN_ID[m]} ${y}`;
      }
    }

    const parsed = new Date(trimmed);
    if (Number.isNaN(parsed.getTime())) return trimmed;

    // Jika input mengandung komponen jam dan withTime !== false
    const hasTimePart = /T\d{2}:\d{2}/.test(trimmed);
    const showTime = options?.withTime ?? hasTimePart;
    return formatDateObjectIndo(parsed, showTime);
  }

  if (value instanceof Date && !Number.isNaN(value.getTime())) {
    return formatDateObjectIndo(value, Boolean(options?.withTime));
  }

  return fallback;
}

function formatDateObjectIndo(date: Date, withTime: boolean): string {
  // Konversi ke WIB (UTC+7) secara deterministik agar konsisten di semua zona browser
  const utcMs = date.getTime() + date.getTimezoneOffset() * 60 * 1000;
  const wib = new Date(utcMs + 7 * 60 * 60 * 1000);
  const dd = String(wib.getDate()).padStart(2, '0');
  const mon = BULAN_ID[wib.getMonth()] || '';
  const yyyy = wib.getFullYear();

  if (!withTime) {
    return `${dd} ${mon} ${yyyy}`;
  }
  const hh = String(wib.getHours()).padStart(2, '0');
  const mm = String(wib.getMinutes()).padStart(2, '0');
  return `${dd} ${mon} ${yyyy} · ${hh}:${mm} WIB`;
}

/**
 * Format angka mata uang Rupiah yang seragam di seluruh tabel & KPI.
 * Contoh: 150000 -> "Rp 150.000"
 */
export function formatRupiah(amount?: number | null): string {
  const safe = Number.isFinite(Number(amount)) ? Math.round(Number(amount)) : 0;
  return `Rp ${safe.toLocaleString('id-ID')}`;
}

/**
 * Format jarak kilometer konsisten.
 */
export function formatDistanceKm(km?: number | null): string {
  const safe = Number.isFinite(Number(km)) ? Number(km) : 0;
  const rounded = Math.round(safe * 10) / 10;
  return `${rounded.toLocaleString('id-ID')} km`;
}

/**
 * Format persentase konsisten.
 */
export function formatPercent(val?: number | null, digits = 0): string {
  const safe = Number.isFinite(Number(val)) ? Number(val) : 0;
  return `${safe.toFixed(digits)}%`;
}

/**
 * Membangun tautan Google Maps bersih dari koordinat latitude & longitude.
 */
export function buildGoogleMapsUrl(lat?: number | null, lng?: number | null): string {
  const safeLat = Number.isFinite(Number(lat)) ? Number(lat) : -0.9471;
  const safeLng = Number.isFinite(Number(lng)) ? Number(lng) : 100.3543;
  return `https://www.google.com/maps/search/?api=1&query=${safeLat},${safeLng}`;
}
