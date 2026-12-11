// ============================================================================
// RBAC & VALIDASI ROLE / JWT TERPUSAT — WEB ADMIN WISGO
// ============================================================================

export const ADMIN_ALLOWED_ROLES = ['admin_dispar', 'pokdarwis'] as const;
export type AllowedAdminRole = (typeof ADMIN_ALLOWED_ROLES)[number];

export type AdminMenuKey =
  | 'destinations'
  | 'cms_360'
  | 'challenges'
  | 'command_center'
  | 'trip_go'
  | 'dispar_analytics';

const ROLE_MENU_PERMISSIONS: Record<AllowedAdminRole, readonly AdminMenuKey[]> = {
  admin_dispar: [
    'destinations',
    'cms_360',
    'challenges',
    'command_center',
    'trip_go',
    'dispar_analytics',
  ],
  pokdarwis: ['destinations', 'cms_360', 'trip_go'],
};

/**
 * Validasi ketat agar hanya role resmi portal Web Admin (admin_dispar / pokdarwis)
 * yang diperbolehkan masuk. Role non-admin seperti 'tourist' ditolak keras.
 */
export function isAllowedAdminRole(role: unknown): role is AllowedAdminRole {
  return (
    typeof role === 'string' &&
    (ADMIN_ALLOWED_ROLES as readonly string[]).includes(role)
  );
}

/**
 * Mengembalikan daftar menu yang boleh diakses oleh role tertentu.
 */
export function getAllowedMenusForRole(role: unknown): AdminMenuKey[] {
  if (!isAllowedAdminRole(role)) return [];
  return [...ROLE_MENU_PERMISSIONS[role]];
}

/**
 * Mengecek apakah role pengguna berhak membuka menu tertentu di Portal Admin.
 */
export function canAccessAdminMenu(role: unknown, menuKey: AdminMenuKey): boolean {
  if (!isAllowedAdminRole(role)) return false;
  return ROLE_MENU_PERMISSIONS[role].includes(menuKey);
}

/**
 * Menu bawaan yang aman untuk role admin aktif.
 */
export function getDefaultMenuForRole(role: unknown): AdminMenuKey {
  const allowed = getAllowedMenusForRole(role);
  return allowed[0] ?? 'destinations';
}

/**
 * Mendekode payload JSON dari JWT (Base64URL) untuk kebutuhan UI (misal cek exp).
 * Catatan keamanan: validasi kriptografi tetap ditegakkan 100% oleh Backend Go.
 */
export function decodeJwtPayload(token: string): Record<string, unknown> | null {
  try {
    const parts = token.split('.');
    if (parts.length !== 3 || !parts[1]) return null;
    const base64 = parts[1].replace(/-/g, '+').replace(/_/g, '/');
    const padLen = (4 - (base64.length % 4)) % 4;
    const padded = base64 + '='.repeat(padLen);
    const jsonStr = atob(padded);
    const parsed: unknown = JSON.parse(jsonStr);
    if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
      return parsed as Record<string, unknown>;
    }
    return null;
  } catch {
    return null;
  }
}

/**
 * Mengecek apakah klaim `exp` pada JWT sudah lewat (dengan toleransi clock skew).
 */
export function isJwtExpired(token: string, skewSeconds = 15): boolean {
  const payload = decodeJwtPayload(token);
  if (!payload) return true;
  const exp = payload.exp;
  if (typeof exp !== 'number' || !Number.isFinite(exp)) return true;
  const nowSec = Math.floor(Date.now() / 1000);
  return exp <= nowSec + skewSeconds;
}
