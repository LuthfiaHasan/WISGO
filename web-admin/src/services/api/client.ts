// ============================================================================
// AXIOS CLIENT, SESSION STORAGE, 401 AUTO-REFRESH & ERROR EXTRACTOR
// ============================================================================

import axios, { AxiosError, InternalAxiosRequestConfig } from 'axios';
import type { AdminAuthResponse } from '../../types/contract';
import { isAllowedAdminRole, isJwtExpired } from '../../utils/rbac';


const TOKEN_STORAGE_KEY = 'wisgo_admin_jwt';
const USER_STORAGE_KEY = 'wisgo_admin_user';
const LEGACY_TOKEN_KEYS = [
  TOKEN_STORAGE_KEY,
  USER_STORAGE_KEY,
  'wisgo_admin_token',
  'rancakin_admin_jwt',
  'rancakin_admin_user',
] as const;

export const SESSION_EXPIRED_EVENT = 'wisgo:session-expired';

const AUTH_SKIP_REFRESH_PATHS = [
  '/auth/admin/login',
  '/auth/login',
  '/auth/refresh',
  '/auth/logout',
  '/auth/logout-all',
  '/auth/forgot-password',
  '/auth/reset-password',
];

export interface RetryableAxiosRequestConfig extends InternalAxiosRequestConfig {
  _retry?: boolean;
  _skipAuthRefresh?: boolean;
}

function getSafeSessionStorage(): Storage | null {
  try {
    return typeof sessionStorage !== 'undefined' ? sessionStorage : null;
  } catch {
    return null;
  }
}

function getSafeLocalStorage(): Storage | null {
  try {
    return typeof localStorage !== 'undefined' ? localStorage : null;
  } catch {
    return null;
  }
}

export function clearLocalAdminSession(): void {
  const ss = getSafeSessionStorage();
  const ls = getSafeLocalStorage();
  for (const key of LEGACY_TOKEN_KEYS) {
    ss?.removeItem(key);
    ls?.removeItem(key);
  }
}

function dispatchSessionExpiredEvent(reason: string): void {
  if (typeof window === 'undefined' || typeof window.dispatchEvent !== 'function') return;
  window.dispatchEvent(
    new CustomEvent(SESSION_EXPIRED_EVENT, {
      detail: { reason },
    })
  );
}

export function getStoredAdminToken(): string | null {
  const ss = getSafeSessionStorage();
  const ls = getSafeLocalStorage();
  const fromSession = ss?.getItem(TOKEN_STORAGE_KEY);
  if (fromSession) return fromSession;

  // Migrasi satu kali dari penyimpanan localStorage lama ke sessionStorage bila masih valid
  const fromLegacyLocal = ls?.getItem(TOKEN_STORAGE_KEY);
  const rawLegacyUser = ls?.getItem(USER_STORAGE_KEY);
  if (fromLegacyLocal && rawLegacyUser) {
    try {
      const parsedUser = JSON.parse(rawLegacyUser);
      if (
        isRealSignedJWT(fromLegacyLocal) &&
        !isJwtExpired(fromLegacyLocal) &&
        isAllowedAdminRole(parsedUser?.role)
      ) {
        ss?.setItem(TOKEN_STORAGE_KEY, fromLegacyLocal);
        ss?.setItem(USER_STORAGE_KEY, rawLegacyUser);
        ls?.removeItem(TOKEN_STORAGE_KEY);
        ls?.removeItem(USER_STORAGE_KEY);
        return fromLegacyLocal;
      }
    } catch {
      // Abaikan dan bersihkan di bawah
    }
    clearLocalAdminSession();
  }
  return null;
}

export const apiClient = axios.create({
  baseURL: import.meta.env.VITE_API_BASE_URL || '/api/v1',
  timeout: 4000,
  withCredentials: true,
  headers: { 'Content-Type': 'application/json' },
});

apiClient.interceptors.request.use((config) => {
  const token = getStoredAdminToken();
  if (token && !config.headers.Authorization) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

let activeRefreshPromise: Promise<AdminAuthResponse | null> | null = null;

function isAuthRefreshExcluded(url?: string): boolean {
  if (!url) return false;
  return AUTH_SKIP_REFRESH_PATHS.some((path) => url.includes(path));
}

apiClient.interceptors.response.use(
  (response) => response,
  async (error: AxiosError) => {
    const originalConfig = error.config as RetryableAxiosRequestConfig | undefined;
    const status = error.response?.status;

    if (
      status !== 401 ||
      !originalConfig ||
      originalConfig._retry ||
      originalConfig._skipAuthRefresh ||
      isAuthRefreshExcluded(originalConfig.url)
    ) {
      return Promise.reject(error);
    }

    // Hanya jalankan auto-refresh / paksa logout jika ada sesi admin aktif di browser
    const hadLocalSession = Boolean(getStoredAdminToken());
    if (!hadLocalSession) {
      return Promise.reject(error);
    }

    originalConfig._retry = true;

    try {
      if (!activeRefreshPromise) {
        activeRefreshPromise = refreshAdminSession().finally(() => {
          activeRefreshPromise = null;
        });
      }

      const refreshed = await activeRefreshPromise;
      if (refreshed?.token) {
        originalConfig.headers = originalConfig.headers || {};
        originalConfig.headers.Authorization = `Bearer ${refreshed.token}`;
        return apiClient(originalConfig);
      }
    } catch {
      // Fall through ke pembersihan sesi di bawah
    }

    clearLocalAdminSession();
    dispatchSessionExpiredEvent(
      'Sesi administrator telah kedaluwarsa atau dicabut di server. Silakan masuk kembali.'
    );
    return Promise.reject(error);
  }
);

export function isRealSignedJWT(token: string): boolean {
  const parts = token.split('.');
  if (parts.length !== 3) return false;
  // Tolak keras token lama yang memakai signature tiruan atau prefix tidak terverifikasi
  if (
    parts[2].startsWith('wisgo_sig_') ||
    parts[2].startsWith('rancakin_sig_') ||
    parts[2].startsWith('wisgo-komando-sig')
  ) {
    return false;
  }
  return parts[2].length >= 32;
}

export function saveAdminSession(session: AdminAuthResponse): void {
  if (!isAllowedAdminRole(session.user?.role) || !isRealSignedJWT(session.token)) {
    clearLocalAdminSession();
    return;
  }
  const ss = getSafeSessionStorage();
  const ls = getSafeLocalStorage();
  ss?.setItem(TOKEN_STORAGE_KEY, session.token);
  ss?.setItem(USER_STORAGE_KEY, JSON.stringify(session.user));
  // Pastikan token tidak tertinggal di localStorage lintas sesi browser
  ls?.removeItem(TOKEN_STORAGE_KEY);
  ls?.removeItem(USER_STORAGE_KEY);
  ls?.removeItem('wisgo_admin_token');
  ls?.removeItem('rancakin_admin_jwt');
  ls?.removeItem('rancakin_admin_user');
}

export function getStoredAdminSession(): AdminAuthResponse | null {
  const token = getStoredAdminToken();
  const ss = getSafeSessionStorage();
  const rawUser = ss?.getItem(USER_STORAGE_KEY);
  if (!token || !rawUser) return null;
  if (!isRealSignedJWT(token) || isJwtExpired(token)) {
    clearLocalAdminSession();
    return null;
  }
  try {
    const user = JSON.parse(rawUser);
    if (!isAllowedAdminRole(user?.role)) {
      clearLocalAdminSession();
      return null;
    }
    return { token, expires_at: '', user };
  } catch {
    clearLocalAdminSession();
    return null;
  }
}

export async function refreshAdminSession(): Promise<AdminAuthResponse | null> {
  try {
    const res = await apiClient.post(
      '/auth/refresh',
      {},
      { timeout: 5000, _skipAuthRefresh: true } as RetryableAxiosRequestConfig
    );
    const payload = res.data?.data;
    const rawUser = payload?.user;
    if (
      !payload?.token ||
      !rawUser ||
      !isRealSignedJWT(payload.token) ||
      !isAllowedAdminRole(rawUser.role)
    ) {
      return null;
    }
    const expiresInSec = Number(payload?.expires_in || 1800);
    const role = rawUser.role;
    const session: AdminAuthResponse = {
      token: payload.token,
      expires_at: new Date(Date.now() + expiresInSec * 1000).toISOString(),
      user: {
        id: rawUser.id,
        phone_number: rawUser.phone_number || '',
        full_name: rawUser.full_name || 'Administrator Portal WISGO',
        role,
        jenis_input: 'web_admin',
        email: rawUser.email || '',
        agency:
          role === 'pokdarwis'
            ? 'Operator Pokdarwis WISGO'
            : 'Pusat Komando Terpadu WISGO',
        created_at: rawUser.created_at || new Date().toISOString(),
      },
    };
    saveAdminSession(session);
    return session;
  } catch {
    return null;
  }
}

export function extractApiErrorMessage(err: unknown, fallback: string): string {
  if (axios.isAxiosError(err)) {
    const serverMsg = (err.response?.data as { message?: string } | undefined)?.message;
    if (typeof serverMsg === 'string' && serverMsg.trim().length > 0) {
      return serverMsg.trim();
    }
    if (err.message) {
      return err.message;
    }
  } else if (err instanceof Error && err.message.trim().length > 0) {
    return err.message.trim();
  }
  return fallback;
}
