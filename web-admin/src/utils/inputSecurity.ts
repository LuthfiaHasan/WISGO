// ============================================================================
// VALIDASI, SANITASI INPUT, PROTEKSI ANTI-XSS & MAGIC BYTES FOTO — WEB ADMIN WISGO
// ============================================================================

export const MAX_UPLOAD_PHOTO_BYTES = 5 * 1024 * 1024; // 5 MB standar foto WISGO
export const MAX_ICON_BYTES = 1 * 1024 * 1024; // 1 MB khusus ikon kategori PNG/WebP

export type VerifiedImageFormat = 'image/jpeg' | 'image/png' | 'image/webp';

const CONTROL_CHAR_REGEX = /[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g;
const DANGEROUS_TAG_BLOCK_REGEX =
  /<(script|style|iframe|object|embed|svg)[^>]*>[\s\S]*?<\/\1>/gi;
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
    .replace(DANGEROUS_TAG_BLOCK_REGEX, '')
    .replace(HTML_TAG_REGEX, '')
    .replace(/\s+/g, ' ')
    .trim();
  return maxLength > 0 && cleaned.length > maxLength ? cleaned.slice(0, maxLength) : cleaned;
}

/**
 * Membersihkan input teks multi-baris (deskripsi/catatan) sambil mempertahankan baris baru.
 */
export function sanitizeMultilineText(input: string, maxLength = 4000): string {
  const cleaned = String(input ?? '')
    .replace(CONTROL_CHAR_REGEX, '')
    .replace(DANGEROUS_TAG_BLOCK_REGEX, '')
    .replace(HTML_TAG_REGEX, '')
    .replace(/\r\n/g, '\n')
    .trim();
  return maxLength > 0 && cleaned.length > maxLength ? cleaned.slice(0, maxLength) : cleaned;
}

/**
 * Validasi format alamat email standar (helper ringkas).
 */
export function isValidEmail(raw: string): boolean {
  const clean = sanitizePlainText(raw, 254).toLowerCase();
  return EMAIL_REGEX.test(clean);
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
 * Validasi kekuatan kata sandi baru (selaras 100% dengan backend Go auth/password.go):
 * minimal 10 karakter, mengandung huruf besar, huruf kecil, dan angka.
 */
export function validateStrongPassword(password: string): string {
  if (!password) return 'Kata sandi baru wajib diisi.';
  if (password.length < 10) {
    return 'Kata sandi baru minimal terdiri dari 10 karakter.';
  }
  if (!/[A-Z]/.test(password)) {
    return 'Kata sandi baru wajib mengandung minimal 1 huruf besar (A-Z).';
  }
  if (!/[a-z]/.test(password)) {
    return 'Kata sandi baru wajib mengandung minimal 1 huruf kecil (a-z).';
  }
  if (!/[0-9]/.test(password)) {
    return 'Kata sandi baru wajib mengandung minimal 1 angka (0-9).';
  }
  return '';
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
 * Saring URL eksternal dengan opsi allowBlob/allowRelative (anti-XSS protokol).
 */
export function toSafeExternalUrl(
  raw?: string | null,
  options: { allowBlob?: boolean; allowRelative?: boolean } = {}
): string | null {
  const { allowBlob = false, allowRelative = false } = options;
  const trimmed = String(raw ?? '').trim();
  if (!trimmed) return null;

  if (trimmed.startsWith('//') || CONTROL_CHAR_REGEX.test(trimmed)) {
    return null;
  }

  if (allowRelative && trimmed.startsWith('/')) {
    if (trimmed.includes('..') || /\.svg(\?|$)/i.test(trimmed)) return null;
    return trimmed;
  }

  const lower = trimmed.toLowerCase();
  if (allowBlob && lower.startsWith('blob:')) {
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

export function toSafeImageUrl(raw?: string | null): string | null {
  return sanitizeSafeImageUrl(raw);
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

/**
 * Membaca header biner (Magic Bytes) file sebelum diproses browser/Canvas:
 * - Menegakkan batas ukuran (default 5 MB)
 * - Memverifikasi signature asli JPEG (FF D8 FF), PNG (89 50 4E 47), atau WebP (RIFF....WEBP)
 * - Menolak file .svg, HTML, skrip PHP, atau binary executable (MZ/ELF/ZIP) yang menyamar jadi foto.
 */
export async function inspectImageFileMagicBytes(
  file: File,
  options: {
    maxBytes?: number;
    allowedFormats?: VerifiedImageFormat[];
  } = {}
): Promise<VerifiedImageFormat> {
  const {
    maxBytes = MAX_UPLOAD_PHOTO_BYTES,
    allowedFormats = ['image/jpeg', 'image/png', 'image/webp'],
  } = options;

  if (!file || file.size <= 0) {
    throw new Error('File gambar tidak boleh kosong.');
  }

  if (file.size > maxBytes) {
    const limitMb = Math.max(1, Math.round(maxBytes / (1024 * 1024)));
    throw new Error(`Ukuran file terlalu besar. Maksimal ${limitMb} MB per foto.`);
  }

  if (
    file.type.toLowerCase() === 'image/svg+xml' ||
    /\.svgz?$/i.test(file.name)
  ) {
    throw new Error(
      'Upload file SVG diblokir demi keamanan (anti XSS). Gunakan gambar PNG, JPG, atau WebP.'
    );
  }

  const headerSlice = file.slice(0, Math.min(file.size, 512));
  const buffer = await headerSlice.arrayBuffer();
  const bytes = new Uint8Array(buffer);

  if (bytes.length < 12) {
    throw new Error('File gambar rusak atau terlalu kecil untuk diverifikasi.');
  }

  const isPE = bytes[0] === 0x4d && bytes[1] === 0x5a;
  const isELF =
    bytes[0] === 0x7f && bytes[1] === 0x45 && bytes[2] === 0x4c && bytes[3] === 0x46;
  const isZIP =
    bytes[0] === 0x50 && bytes[1] === 0x4b && bytes[2] === 0x03 && bytes[3] === 0x04;
  if (isPE || isELF || isZIP) {
    throw new Error('File ditolak oleh pemindai keamanan karena terdeteksi bukan gambar asli.');
  }

  const previewText = new TextDecoder('latin1').decode(bytes).toLowerCase();
  if (
    previewText.includes('<svg') ||
    previewText.includes('<script') ||
    previewText.includes('<?php') ||
    previewText.includes('<!doctype html') ||
    previewText.includes('<html')
  ) {
    throw new Error('File ditolak karena terdeteksi mengandung kode HTML/SVG/skrip berbahaya.');
  }

  const isJPEG = bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
  const isPNG =
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47 &&
    bytes[4] === 0x0d &&
    bytes[5] === 0x0a &&
    bytes[6] === 0x1a &&
    bytes[7] === 0x0a;
  const isWebP =
    bytes[0] === 0x52 &&
    bytes[1] === 0x49 &&
    bytes[2] === 0x46 &&
    bytes[3] === 0x46 &&
    bytes[8] === 0x57 &&
    bytes[9] === 0x45 &&
    bytes[10] === 0x42 &&
    bytes[11] === 0x50;

  let detected: VerifiedImageFormat | null = null;
  if (isJPEG) detected = 'image/jpeg';
  else if (isPNG) detected = 'image/png';
  else if (isWebP) detected = 'image/webp';

  if (!detected || !allowedFormats.includes(detected)) {
    const labelList = allowedFormats
      .map((f) => f.replace('image/', '').toUpperCase())
      .join(', ');
    throw new Error(
      `Format file tidak valid atau gagal verifikasi isi asli. Gunakan gambar ${labelList} asli.`
    );
  }

  return detected;
}
