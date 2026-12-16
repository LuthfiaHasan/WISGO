// ============================================================================
// WISGO WEB ADMIN - LOGGER ERROR AMAN (ANTI KEBOCORAN DETAIL DI CONSOLE)
// Menutup poin keamanan #6 (Error jangan bocor) di sisi browser Web Admin.
// ============================================================================

const BEARER_REGEX = /bearer\s+[A-Za-z0-9\-_.=]+/gi;
const JWT_REGEX = /\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b/g;
const SECRET_KV_REGEX = /(password|passwd|secret|token|api_key)\s*[:=]\s*["']?[^\s"',}]+["']?/gi;
const PHONE_REGEX = /\b(?:62|0)8[1-9][0-9]{7,11}\b/g;

/**
 * Sensor token JWT, Bearer, kata sandi, dan nomor HP dari teks error mentah.
 */
export function redactSensitiveError(raw: unknown): string {
  const rawStr =
    raw instanceof Error
      ? raw.message
      : typeof raw === 'string'
        ? raw
        : 'Terjadi kesalahan sistem.';

  return rawStr
    .replace(/[\r\n]+/g, ' ')
    .replace(BEARER_REGEX, 'Bearer [REDACTED]')
    .replace(JWT_REGEX, '[JWT_REDACTED]')
    .replace(SECRET_KV_REGEX, '$1=[REDACTED]')
    .replace(PHONE_REGEX, '[PHONE_REDACTED]')
    .trim()
    .slice(0, 260);
}

/**
 * Catat error sisi klien secara aman:
 * - Hanya dicetak ke Console browser saat mode development (import.meta.env.DEV) dalam bentuk tersensor.
 * - Diam total di build produksi agar tidak membocorkan struktur kode atau detail teknis ke DevTools.
 */
export function logSafeClientError(scope: string, error: unknown): void {
  if (!import.meta.env.DEV) return;
  const safeScope = scope.trim() || 'WebAdmin';
  const safeMsg = redactSensitiveError(error);
  console.warn(`[${safeScope}] ${safeMsg}`);
}

/**
 * Mengubah error teknis menjadi pesan ramah pengguna untuk ditampilkan di UI.
 */
export function toFriendlyApiError(
  error: unknown,
  fallback = 'Terjadi gangguan sementara. Silakan coba beberapa saat lagi.'
): string {
  if (error instanceof Error) {
    const cleaned = redactSensitiveError(error.message);
    if (
      cleaned &&
      !/network error|failed to fetch|econnrefused|status code 5\d\d|syntaxerror|typeerror/i.test(
        cleaned
      )
    ) {
      return cleaned;
    }
  }
  return fallback;
}
