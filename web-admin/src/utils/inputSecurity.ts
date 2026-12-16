// ============================================================================
// WISGO WEB ADMIN - UTILITAS KEAMANAN INPUT, URL ANTI-XSS, & MAGIC BYTES FOTO
// Menutup poin keamanan #7, #8, #10, #18, #19, dan #20 di sisi browser Admin.
// ============================================================================

export const MAX_UPLOAD_PHOTO_BYTES = 5 * 1024 * 1024; // 5 MB standar foto WISGO
export const MAX_ICON_BYTES = 1 * 1024 * 1024; // 1 MB khusus ikon kategori PNG/WebP

export type VerifiedImageFormat = 'image/jpeg' | 'image/png' | 'image/webp';

const CONTROL_CHARS_REGEX = /[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g;
const DANGEROUS_TAG_BLOCK_REGEX = /<(script|style|iframe|object|embed|svg)[^>]*>[\s\S]*?<\/\1>/gi;
const HTML_TAG_REGEX = /<[^>]*>/g;
const EMAIL_REGEX = /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/;

/**
 * Bersihkan input teks satu baris dari tag HTML/skrip berbahaya & karakter kontrol tersembunyi.
 */
export function sanitizePlainText(raw: string, maxLength = 240): string {
  if (!raw) return '';
  const cleaned = raw
    .replace(CONTROL_CHARS_REGEX, '')
    .replace(DANGEROUS_TAG_BLOCK_REGEX, '')
    .replace(HTML_TAG_REGEX, '')
    .replace(/\s+/g, ' ')
    .trim();
  return maxLength > 0 ? cleaned.slice(0, maxLength) : cleaned;
}

/**
 * Bersihkan input teks multi-baris (deskripsi/catatan) sambil mempertahankan baris baru.
 */
export function sanitizeMultilineText(raw: string, maxLength = 2000): string {
  if (!raw) return '';
  const cleaned = raw
    .replace(CONTROL_CHARS_REGEX, '')
    .replace(DANGEROUS_TAG_BLOCK_REGEX, '')
    .replace(HTML_TAG_REGEX, '')
    .replace(/\r\n/g, '\n')
    .trim();
  return maxLength > 0 ? cleaned.slice(0, maxLength) : cleaned;
}

/**
 * Validasi format alamat email standar.
 */
export function isValidEmail(raw: string): boolean {
  const clean = sanitizePlainText(raw, 160).toLowerCase();
  return EMAIL_REGEX.test(clean);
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
 * Saring URL eksternal untuk mencegah serangan XSS protokol (javascript:, vbscript:, data:).
 * Opsi allowBlob hanya digunakan untuk Object URL hasil fetch berkas KYC terproteksi.
 */
export function toSafeExternalUrl(
  raw?: string | null,
  options: { allowBlob?: boolean; allowRelative?: boolean } = {}
): string | null {
  const { allowBlob = false, allowRelative = false } = options;
  const trimmed = (raw || '').trim();
  if (!trimmed) return null;

  // Tolak protocol-relative (//evil.com) dan karakter kontrol
  if (trimmed.startsWith('//') || CONTROL_CHARS_REGEX.test(trimmed)) {
    return null;
  }

  if (allowRelative && trimmed.startsWith('/')) {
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
 * Saring URL gambar (https/http, path relatif lokal, atau Data URI JPEG/PNG/WebP aman).
 * Menolak keras data:image/svg+xml, data:text/html, dan javascript:.
 */
export function toSafeImageUrl(raw?: string | null): string | null {
  const trimmed = (raw || '').trim();
  if (!trimmed) return null;
  if (trimmed.startsWith('//') || CONTROL_CHARS_REGEX.test(trimmed)) {
    return null;
  }

  const lower = trimmed.toLowerCase();
  if (
    lower.startsWith('data:image/jpeg;base64,') ||
    lower.startsWith('data:image/png;base64,') ||
    lower.startsWith('data:image/webp;base64,')
  ) {
    return trimmed;
  }

  if (lower.startsWith('data:')) {
    return null;
  }

  return toSafeExternalUrl(trimmed, { allowRelative: true });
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

  // Tolak cepat berdasarkan ekstensi/MIME SVG yang rawan Stored XSS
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

  // Cek header executable/arsip berbahaya (MZ, ELF, PK ZIP, %PDF-)
  const isPE = bytes[0] === 0x4d && bytes[1] === 0x5a;
  const isELF =
    bytes[0] === 0x7f && bytes[1] === 0x45 && bytes[2] === 0x4c && bytes[3] === 0x46;
  const isZIP =
    bytes[0] === 0x50 && bytes[1] === 0x4b && bytes[2] === 0x03 && bytes[3] === 0x04;
  if (isPE || isELF || isZIP) {
    throw new Error('File ditolak oleh pemindai keamanan karena terdeteksi bukan gambar asli.');
  }

  // Cek signature teks berbahaya di 512 byte awal (<svg, <script, <?php, <html)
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

  // Verifikasi Magic Bytes gambar asli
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
