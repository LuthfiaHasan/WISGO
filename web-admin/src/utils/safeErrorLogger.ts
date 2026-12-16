// ============================================================================
// SAFE ERROR LOGGER BERENKRIPSI (AES-GCM WEB CRYPTO API) — WEB ADMIN WISGO
// Menyamarkan error teknis agar token/stack trace tidak bocor di Console browser.
// ============================================================================

const ENCRYPTED_LOG_STORAGE_KEY = 'wisgo_diag_encrypted_log';
const MAX_ENCRYPTED_LOG_ENTRIES = 25;

const SENSITIVE_PATTERNS: RegExp[] = [
  /Bearer\s+[A-Za-z0-9\-_.~+/]+=*/gi,
  /eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/g,
  /(password|passwd|kata_sandi|new_password|token|refresh_token|reset_token|secret|api_key|authorization|cookie)\s*[:=]\s*["']?[^\s"',}]+["']?/gi,
  /\b(?:62|0)8[1-9][0-9]{7,11}\b/g,
];

let ephemeralAesKeyPromise: Promise<CryptoKey | null> | null = null;

function getSubtleCrypto(): SubtleCrypto | null {
  try {
    if (typeof globalThis !== 'undefined' && globalThis.crypto?.subtle) {
      return globalThis.crypto.subtle;
    }
    return null;
  } catch {
    return null;
  }
}

async function getSessionEncryptionKey(): Promise<CryptoKey | null> {
  if (!ephemeralAesKeyPromise) {
    ephemeralAesKeyPromise = (async () => {
      const subtle = getSubtleCrypto();
      if (!subtle) return null;
      try {
        return await subtle.generateKey(
          { name: 'AES-GCM', length: 256 },
          false,
          ['encrypt', 'decrypt']
        );
      } catch {
        return null;
      }
    })();
  }
  return ephemeralAesKeyPromise;
}

/**
 * Menyamarkan token, password, dan potongan sensitif dari pesan error.
 */
export function redactSensitiveText(raw: string): string {
  let out = String(raw || '').slice(0, 400);
  for (const pattern of SENSITIVE_PATTERNS) {
    out = out.replace(pattern, '[REDACTED]');
  }
  return out;
}

export function redactSensitiveError(raw: unknown): string {
  const rawStr =
    raw instanceof Error
      ? raw.message
      : typeof raw === 'string'
        ? raw
        : 'Terjadi kesalahan sistem.';
  return redactSensitiveText(rawStr).replace(/[\r\n]+/g, ' ').trim();
}

function toBase64(bytes: Uint8Array): string {
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary);
}

/**
 * Mengenkripsi payload diagnostik menggunakan AES-GCM 256-bit (Web Crypto API).
 */
export async function encryptDiagnosticPayload(plainText: string): Promise<string | null> {
  const subtle = getSubtleCrypto();
  const key = await getSessionEncryptionKey();
  if (!subtle || !key) return null;

  try {
    const iv = globalThis.crypto.getRandomValues(new Uint8Array(12));
    const encoded = new TextEncoder().encode(plainText);
    const cipherBuffer = await subtle.encrypt({ name: 'AES-GCM', iv }, key, encoded);
    return `${toBase64(iv)}.${toBase64(new Uint8Array(cipherBuffer))}`;
  } catch {
    return null;
  }
}

/**
 * Mencatat error secara aman tanpa membocorkan objek error mentah/stack trace ke console.
 * Ringkasan yang sudah disamarkan disimpan terenkripsi AES-GCM di sessionStorage.
 */
export function logSafeError(context: string, err: unknown): void {
  const rawMessage =
    err instanceof Error
      ? err.message
      : typeof err === 'string'
        ? err
        : 'Unexpected runtime error';

  const sanitizedEntry = JSON.stringify({
    ts: new Date().toISOString(),
    ctx: redactSensitiveText(context),
    msg: redactSensitiveText(rawMessage),
  });

  if (typeof import.meta !== 'undefined' && import.meta.env?.DEV) {
    console.warn(`[WISGO:${redactSensitiveText(context)}]`, redactSensitiveText(rawMessage));
  }

  void encryptDiagnosticPayload(sanitizedEntry).then((encrypted) => {
    if (!encrypted) return;
    try {
      if (typeof sessionStorage === 'undefined') return;
      const existingRaw = sessionStorage.getItem(ENCRYPTED_LOG_STORAGE_KEY);
      const parsed: string[] = existingRaw ? JSON.parse(existingRaw) : [];
      const next = Array.isArray(parsed)
        ? [...parsed.slice(-(MAX_ENCRYPTED_LOG_ENTRIES - 1)), encrypted]
        : [encrypted];
      sessionStorage.setItem(ENCRYPTED_LOG_STORAGE_KEY, JSON.stringify(next));
    } catch {
      // Abaikan jika kuota sessionStorage penuh
    }
  });
}

export function logSafeClientError(scope: string, error: unknown): void {
  logSafeError(scope, error);
}

/**
 * Mengembalikan pesan error bersih untuk ditampilkan ke pengguna (tanpa stack trace teknis).
 */
export function getSafeUserErrorMessage(err: unknown, fallback: string): string {
  if (err instanceof Error && err.message.trim()) {
    const cleaned = redactSensitiveText(err.message.trim());
    if (
      !/stack|syntaxerror|typeerror|referenceerror|econnrefused|network error|failed to fetch|status code 5\d\d/i.test(
        cleaned
      )
    ) {
      return cleaned;
    }
  }
  return fallback;
}

export function toFriendlyApiError(
  error: unknown,
  fallback = 'Terjadi gangguan sementara. Silakan coba beberapa saat lagi.'
): string {
  return getSafeUserErrorMessage(error, fallback);
}
