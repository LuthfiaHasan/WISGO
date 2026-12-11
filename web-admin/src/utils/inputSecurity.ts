// ============================================================================
// VALIDASI, SANITASI INPUT & PROTEKSI ANTI-XSS TERPUSAT — WEB ADMIN WISGO
// ============================================================================

const CONTROL_CHAR_REGEX = /[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g;
const SCRIPT_BLOCK_REGEX = /<script\b[^<]*(?:(?!<\/script>)<[^<]*)*<\/script>/gi;
const HTML_TAG_REGEX = /<\/?[a-z][^>]*>/gi;
const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

const SAFE_RASTER_DATA_IMAGE_REGEX =
  /^data:image\/(?:png|jpeg|jpg|webp|gif);base64,[a-z0-9+/=\s]+$/i;

/**
 * Membersihkan input teks satu baris dari karakter kontrol berbahaya dan tag HTML/script.
 */
export function sanitizePlainText(input: string, maxLength = 500): string {
  const cleaned = String(input ?? '')
    .replace(CONTROL_CHAR_REGEX, '')
    .replace(SCRIPT_BLOCK_REGEX, '')
    .replace(HTML_TAG_REGEX, '')
    .replace(/\s+/g, ' ')
    .trim();
  return cleaned.length > maxLength ? cleaned.slice(0, maxLength) : cleaned;
}

/**
 * Membersihkan input teks multi-baris (deskripsi/catatan) sambil mempertahankan baris baru.
 */
export function sanitizeMultilineText(input: string, maxLength = 4000): string {
  const cleaned = String(input ?? '')
    .replace(CONTROL_CHAR_REGEX, '')
    .replace(SCRIPT_BLOCK_REGEX, '')
    .replace(HTML_TAG_REGEX, '')
    .replace(/\r\n/g, '\n')
    .trim();
  return cleaned.length > maxLength ? cleaned.slice(0, maxLength) : cleaned;
}

/**
 * Validasi & normalisasi alamat email kedinasan.
 */
export function validateEmailInput(rawEmail: string): {
  valid: boolean;
  normalized: string;
  error?: string;
} {
  const normalized = sanitizePlainText(rawEmail, 254).toLowerCase();
  if (!normalized) {
    return { valid: false, normalized, error: 'Alamat email kedinasan wajib diisi.' };
  }
  if (!EMAIL_REGEX.test(normalized)) {
    return {
      valid: false,
      normalized,
      error: 'Masukkan format email kedinasan yang valid (contoh: admin@wisgo.id).',
    };
  }
  return { valid: true, normalized };
}

/**
 * Validasi kata sandi terpusat (konsisten >= 8 karakter antara HTML & JS).
 */
export function validatePasswordInput(
  password: string,
  options?: { requireComplexity?: boolean }
): { valid: boolean; error?: string } {
  const raw = String(password ?? '');
  if (!raw) {
    return { valid: false, error: 'Kata sandi wajib diisi.' };
  }
  if (raw.length < 8) {
    return { valid: false, error: 'Kata sandi minimal terdiri dari 8 karakter.' };
  }
  if (raw.length > 128) {
    return { valid: false, error: 'Kata sandi maksimal 128 karakter.' };
  }
  if (options?.requireComplexity) {
    const hasUpper = /[A-Z]/.test(raw);
    const hasLower = /[a-z]/.test(raw);
    const hasDigit = /\d/.test(raw);
    if (raw.length < 10 || !hasUpper || !hasLower || !hasDigit) {
      return {
        valid: false,
        error:
          'Kata sandi baru minimal 10 karakter dan wajib mengandung huruf besar, huruf kecil, serta angka.',
      };
    }
  }
  return { valid: true };
}

/**
 * Memastikan tautan eksternal pada <a href="..."> hanya memakai protokol http:// atau https://
 * sehingga protokol berbahaya seperti javascript:, data:, vbscript: diblokir total.
 */
export function sanitizeSafeExternalUrl(
  rawUrl: string | undefined | null,
  fallback = '#'
): string {
  const trimmed = String(rawUrl ?? '').replace(CONTROL_CHAR_REGEX, '').trim();
  if (!trimmed) return fallback;
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol === 'https:' || parsed.protocol === 'http:') {
      return parsed.toString();
    }
    return fallback;
  } catch {
    return fallback;
  }
}

/**
 * Validasi URL aman sebelum memanggil window.open (mengizinkan http/https, blob KYC terautentikasi,
 * dan path lokal /uploads/ atau /assets/; memblokir javascript: dan data:image/svg+xml).
 */
export function sanitizeSafeWindowOpenUrl(rawUrl: string | undefined | null): string | null {
  const trimmed = String(rawUrl ?? '').replace(CONTROL_CHAR_REGEX, '').trim();
  if (!trimmed) return null;

  if (trimmed.startsWith('/uploads/') || trimmed.startsWith('/assets/')) {
    if (trimmed.includes('..') || /\.svg(\?|$)/i.test(trimmed)) {
      return null;
    }
    return trimmed;
  }

  try {
    const parsed = new URL(trimmed);
    if (
      parsed.protocol === 'https:' ||
      parsed.protocol === 'http:' ||
      parsed.protocol === 'blob:'
    ) {
      return parsed.toString();
    }
    return null;
  } catch {
    return null;
  }
}

/**
 * Validasi URL gambar aman untuk <img src> dan input galeri.
 * Mengizinkan http(s), path lokal /assets/ atau /uploads/, dan data URL raster (PNG/JPG/WebP/GIF).
 * Memblokir keras data:image/svg+xml, javascript:, dan protokol tak dikenal.
 */
export function sanitizeSafeImageUrl(rawUrl: string | undefined | null): string | null {
  const trimmed = String(rawUrl ?? '').replace(CONTROL_CHAR_REGEX, '').trim();
  if (!trimmed) return null;

  if (/^data:image\/svg\+xml/i.test(trimmed) || /^javascript:/i.test(trimmed)) {
    return null;
  }

  if (trimmed.startsWith('data:image/')) {
    return SAFE_RASTER_DATA_IMAGE_REGEX.test(trimmed) ? trimmed : null;
  }

  if (trimmed.startsWith('/assets/') || trimmed.startsWith('/uploads/')) {
    if (trimmed.includes('..')) return null;
    return trimmed;
  }

  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol === 'https:' || parsed.protocol === 'http:') {
      return parsed.toString();
    }
    return null;
  } catch {
    return null;
  }
}

/**
 * Memeriksa apakah file ikon kategori yang diunggah adalah format raster aman (PNG, WebP, JPG/JPEG).
 * File .svg / image/svg+xml ditolak keras demi mencegah XSS.
 */
export function isAllowedRasterIconFile(file: { name: string; type: string }): boolean {
  const mime = (file.type || '').toLowerCase();
  const name = (file.name || '').toLowerCase();
  if (mime === 'image/svg+xml' || name.endsWith('.svg')) {
    return false;
  }
  const allowedMimes = new Set(['image/png', 'image/webp', 'image/jpeg', 'image/jpg']);
  const allowedExt = /\.(png|webp|jpe?g)$/i.test(name);
  return allowedMimes.has(mime) || (!mime && allowedExt);
}
