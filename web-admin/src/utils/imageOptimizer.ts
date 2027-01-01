// ============================================================================
// UTILITAS VALIDASI MAGIC BYTES, BATAS 5 MB & KOMPRESI TAJAM (ANTI-BURIK)
// Mencegah upload file palsu/berbahaya (XSS/polyglot) & QuotaExceededError
// ============================================================================

import { logSafeError } from './safeErrorLogger';

export const MAX_IMAGE_UPLOAD_BYTES = 5 * 1024 * 1024; // 5 MB ketat
export const MAX_PANORAMA_360_UPLOAD_BYTES = 15 * 1024 * 1024; // 15 MB khusus Panorama 360°
export const ALLOWED_IMAGE_ACCEPT =
  'image/jpeg,image/png,image/webp,.jpg,.jpeg,.png,.webp';

export type AllowedRasterImageMime = 'image/jpeg' | 'image/png' | 'image/webp';

export interface ImageOptimizationResult {
  dataUrl: string;
  width: number;
  height: number;
  originalSize: number;
  compressedSize: number;
  aspectRatio: number;
  isEquirectangular: boolean; // true jika rasio mendekati 2:1 (~1.85 s.d 2.15)
  fileName: string;
  mimeType: string;
}

export interface CompressOptions {
  maxWidth?: number;
  maxHeight?: number;
  quality?: number; // kualitas awal (default 0.86 agar tetap tajam)
  minQuality?: number; // batas bawah kualitas agar tidak burik (default 0.78)
  targetMaxOutputBytes?: number; // target ukuran hasil kompresi (default 650 KB)
  maxInputBytes?: number; // batas maksimal file mentah (default 5 MB)
  maxBytes?: number; // alias kompatibilitas batas ukuran input
  allowedFormats?: AllowedRasterImageMime[];
  format?: 'image/webp' | 'image/jpeg';
  forceEquirectangularCrop?: boolean;
}

/**
 * Mendeteksi tipe gambar asli berdasarkan Magic Bytes (file header biner),
 * bukan sekadar ekstensi nama file atau MIME yang mudah dipalsukan.
 */
export function detectImageMimeFromMagicBytes(
  bytes: Uint8Array
): AllowedRasterImageMime | null {
  if (!bytes || bytes.length < 12) return null;

  // JPEG: FF D8 FF
  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return 'image/jpeg';
  }

  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47 &&
    bytes[4] === 0x0d &&
    bytes[5] === 0x0a &&
    bytes[6] === 0x1a &&
    bytes[7] === 0x0a
  ) {
    return 'image/png';
  }

  // WebP: "RIFF" (0..3) + "WEBP" (8..11)
  if (
    bytes[0] === 0x52 &&
    bytes[1] === 0x49 &&
    bytes[2] === 0x46 &&
    bytes[3] === 0x46 &&
    bytes[8] === 0x57 &&
    bytes[9] === 0x45 &&
    bytes[10] === 0x42 &&
    bytes[11] === 0x50
  ) {
    return 'image/webp';
  }

  return null;
}

/**
 * Validasi ketat file gambar sebelum diproses Canvas:
 * 1) Tolak ukuran kosong atau > 5 MB
 * 2) Tolak keras SVG / tipe non-raster / binary executable / skrip polyglot
 * 3) Verifikasi Magic Bytes biner asli (JPG / PNG / WebP)
 */
export async function validateImageUploadFile(
  file: File,
  maxBytes = MAX_IMAGE_UPLOAD_BYTES,
  allowedFormats: AllowedRasterImageMime[] = ['image/jpeg', 'image/png', 'image/webp']
): Promise<{
  valid: boolean;
  detectedMime?: AllowedRasterImageMime;
  error?: string;
}> {
  if (!file) {
    return { valid: false, error: 'Tidak ada file gambar yang dipilih.' };
  }

  const lowerName = (file.name || '').toLowerCase();
  const lowerType = (file.type || '').toLowerCase();
  if (lowerType === 'image/svg+xml' || /\.svgz?$/i.test(lowerName)) {
    return {
      valid: false,
      error: 'File SVG tidak diizinkan demi keamanan. Gunakan JPG, PNG, atau WebP.',
    };
  }

  if (file.size <= 0) {
    return { valid: false, error: 'File gambar kosong atau rusak.' };
  }

  if (file.size > maxBytes) {
    return {
      valid: false,
      error: `Ukuran file melebihi batas maksimal ${formatByteSize(maxBytes)} (ukuran file Anda: ${formatByteSize(file.size)}).`,
    };
  }

  try {
    const headerBuffer = await file.slice(0, Math.min(file.size, 512)).arrayBuffer();
    const bytes = new Uint8Array(headerBuffer);

    // Tolak executable / arsip berbahaya (PE MZ, ELF, ZIP)
    if (
      bytes.length >= 4 &&
      ((bytes[0] === 0x4d && bytes[1] === 0x5a) ||
        (bytes[0] === 0x7f && bytes[1] === 0x45 && bytes[2] === 0x4c && bytes[3] === 0x46) ||
        (bytes[0] === 0x50 && bytes[1] === 0x4b && bytes[2] === 0x03 && bytes[3] === 0x04))
    ) {
      return {
        valid: false,
        error: 'File ditolak oleh pemindai keamanan karena terdeteksi bukan gambar asli.',
      };
    }

    // Tolak skrip HTML/SVG/PHP di header awal
    const previewText = new TextDecoder('latin1').decode(bytes).toLowerCase();
    if (
      previewText.includes('<svg') ||
      previewText.includes('<script') ||
      previewText.includes('<?php') ||
      previewText.includes('<!doctype html') ||
      previewText.includes('<html')
    ) {
      return {
        valid: false,
        error: 'File ditolak karena terdeteksi mengandung kode HTML/SVG/skrip berbahaya.',
      };
    }

    const detectedMime = detectImageMimeFromMagicBytes(bytes);
    if (!detectedMime || !allowedFormats.includes(detectedMime)) {
      return {
        valid: false,
        error:
          'Isi file tidak cocok dengan format gambar asli JPG, PNG, atau WebP (gagal pemeriksaan Magic Bytes).',
      };
    }
    return { valid: true, detectedMime };
  } catch {
    return { valid: false, error: 'Gagal memverifikasi header file gambar.' };
  }
}

/**
 * Downscale bertahap (step-down 50%) agar hasil resize besar -> kecil tetap tajam (anti-burik).
 */
function drawSharpResizedCanvas(
  img: HTMLImageElement,
  targetWidth: number,
  targetHeight: number
): HTMLCanvasElement {
  let currentWidth = img.naturalWidth || img.width;
  let currentHeight = img.naturalHeight || img.height;

  let sourceCanvas: HTMLCanvasElement | HTMLImageElement = img;
  while (currentWidth * 0.5 > targetWidth && currentHeight * 0.5 > targetHeight) {
    const nextWidth = Math.max(targetWidth, Math.round(currentWidth * 0.5));
    const nextHeight = Math.max(targetHeight, Math.round(currentHeight * 0.5));
    const stepCanvas = document.createElement('canvas');
    stepCanvas.width = nextWidth;
    stepCanvas.height = nextHeight;
    const stepCtx = stepCanvas.getContext('2d');
    if (!stepCtx) break;
    stepCtx.imageSmoothingEnabled = true;
    stepCtx.imageSmoothingQuality = 'high';
    stepCtx.drawImage(sourceCanvas, 0, 0, nextWidth, nextHeight);
    sourceCanvas = stepCanvas;
    currentWidth = nextWidth;
    currentHeight = nextHeight;
  }

  const finalCanvas = document.createElement('canvas');
  finalCanvas.width = targetWidth;
  finalCanvas.height = targetHeight;
  const ctx = finalCanvas.getContext('2d');
  if (!ctx) {
    throw new Error('Gagal menginisialisasi konteks HTML5 Canvas 2D.');
  }
  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(sourceCanvas, 0, 0, targetWidth, targetHeight);
  return finalCanvas;
}

function estimateBase64Bytes(dataUrl: string): number {
  const head = dataUrl.indexOf(',') + 1;
  const base64Len = Math.max(0, dataUrl.length - head);
  return Math.round((base64Len * 3) / 4);
}

/**
 * Validasi + kompres file gambar secara adaptif dengan ketajaman terjaga (anti-burik).
 * Re-encoding Canvas otomatis menghapus metadata EXIF/GPS tersembunyi.
 */
export async function optimizeImageFile(
  file: File,
  options: CompressOptions = {}
): Promise<ImageOptimizationResult> {
  const {
    maxWidth = 1600,
    maxHeight = 1200,
    quality = 0.86,
    minQuality = 0.78,
    targetMaxOutputBytes = 650 * 1024,
    maxInputBytes,
    maxBytes,
    allowedFormats = ['image/jpeg', 'image/png', 'image/webp'],
    format = 'image/webp',
  } = options;

  const effectiveMaxBytes = maxInputBytes ?? maxBytes ?? MAX_IMAGE_UPLOAD_BYTES;
  const check = await validateImageUploadFile(file, effectiveMaxBytes, allowedFormats);
  if (!check.valid) {
    throw new Error(check.error || 'File gambar tidak valid.');
  }

  return new Promise((resolve, reject) => {
    const reader = new FileReader();

    reader.onload = (readerEvent) => {
      const img = new Image();

      img.onload = () => {
        try {
          const width = img.naturalWidth || img.width;
          const height = img.naturalHeight || img.height;
          const aspectRatio = width / Math.max(1, height);
          const isEquirectangular = aspectRatio >= 1.85 && aspectRatio <= 2.15;

          let targetWidth = width;
          let targetHeight = height;

          if (targetWidth > maxWidth) {
            targetHeight = Math.round((targetHeight * maxWidth) / targetWidth);
            targetWidth = maxWidth;
          }

          if (targetHeight > maxHeight) {
            targetWidth = Math.round((targetWidth * maxHeight) / targetHeight);
            targetHeight = maxHeight;
          }

          const canvas = drawSharpResizedCanvas(img, targetWidth, targetHeight);

          let outputMime: 'image/webp' | 'image/jpeg' = format;
          let currentQuality = Math.min(0.95, Math.max(minQuality, quality));
          let dataUrl = canvas.toDataURL(outputMime, currentQuality);

          if (format === 'image/webp' && !dataUrl.startsWith('data:image/webp')) {
            outputMime = 'image/jpeg';
            dataUrl = canvas.toDataURL('image/jpeg', currentQuality);
          }

          let compressedSize = estimateBase64Bytes(dataUrl);
          while (compressedSize > targetMaxOutputBytes && currentQuality > minQuality + 0.01) {
            currentQuality = Math.max(minQuality, Number((currentQuality - 0.04).toFixed(2)));
            const candidate = canvas.toDataURL(outputMime, currentQuality);
            const candidateSize = estimateBase64Bytes(candidate);
            if (candidateSize < compressedSize) {
              dataUrl = candidate;
              compressedSize = candidateSize;
            } else {
              break;
            }
          }

          resolve({
            dataUrl,
            width: targetWidth,
            height: targetHeight,
            originalSize: file.size,
            compressedSize,
            aspectRatio,
            isEquirectangular,
            fileName: file.name,
            mimeType: outputMime,
          });
        } catch (err) {
          reject(
            err instanceof Error ? err : new Error('Gagal mengompresi gambar di browser.')
          );
        }
      };

      img.onerror = () => {
        reject(new Error('File yang dipilih bukan merupakan format gambar valid.'));
      };

      img.src = readerEvent.target?.result as string;
    };

    reader.onerror = () => {
      reject(new Error('Gagal membaca file dari device lokal.'));
    };

    reader.readAsDataURL(file);
  });
}

/**
 * Format ukuran byte menjadi label yang ramah pengguna (KB / MB)
 */
export function formatByteSize(bytes: number): string {
  if (!bytes || bytes <= 0) return '0 KB';
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
}

/**
 * Helper penyimpanan localStorage yang aman dari QuotaExceededError
 */
export function safeSetLocalStorage(key: string, value: string): boolean {
  try {
    localStorage.setItem(key, value);
    return true;
  } catch (err: unknown) {
    logSafeError(`safeSetLocalStorage:${key}`, err);
    try {
      const tempKeys = ['rancakin_cache_temp', 'rancakin_preview_temp'];
      for (const tk of tempKeys) {
        localStorage.removeItem(tk);
      }
      localStorage.setItem(key, value);
      return true;
    } catch (retryErr: unknown) {
      logSafeError(`safeSetLocalStorage.retry:${key}`, retryErr);
      return false;
    }
  }
}
