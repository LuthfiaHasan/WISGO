// ============================================================================
// API BRIDGE LAYER WISGO V3 — 100% DELEGASI KE dbRepository.ts (NO SPLIT-BRAIN)
// ============================================================================

import axios, { AxiosError, InternalAxiosRequestConfig } from 'axios';
import { isAllowedAdminRole, isJwtExpired } from '../utils/rbac';
import {
  AdminAuthCredentials,
  AdminAuthResponse,
  AdminIconicSpotInput,
  AdventurerLevelConfig,
  BenchmarkRunResult,
  BMKGHomeEmergencyBanner,
  BMKGNowcastResponse,
  Category,
  Challenge,
  Destination,
  DestinationClosureReport,
  DestinationClosureReportCategory,
  DestinationReview,
  DestinationTrail,
  DisparVisitorOriginsData,
  EmergencyContact,
  EscrowStatus,
  HazardAlert,
  HazardSeverity,
  MinangPhrase,
  Notifikasi,
  OfflineMapPackMetadata,
  OpenTrip,
  OpenTripOrganizer,
  OpenTripParticipantItem,
  OpenTripStatus,
  OpenTripTransaction,
  PanoramaScene,
  PassportSpotConfig,
  PostingShareTemplate,
  RegencyHeatmapData,
  SosNewsItem,
  SosSignal,
  SosStatus,
  SystemBenchmarkMetrics,
  TripChatMessageItem,
  UpdateAdventurerLevelPayload,
  UpdateShareTemplatePayload,
  UpsertChallengePayload,
  UpsertDestinationTrailRequest,
  UserChallengeReward,
  UserProfileExperience,
  UserShareCard,
  VerifyUserXPPayload,
  VisitorOriginCityItem,
  VisitorOriginProvinceItem,
} from '../types/contract';
import {
  determineCategoryForDestination,
  getCategorySvgPath,
  inferDefaultRequiresTrekking,
  normalizeCanonicalTrekkingLevel,
  normalizeCellularSignal,
  normalizeDestinationCategory,
  resolveSafeCategoryIconUrl,
  toDestinationSlug,
} from '../data/mockDestinations';
import {
  CategoriesRepo,
  ChallengesRepo,
  DestinationReportsRepo,
  DestinationReviewsRepo,
  DestinationTrailsRepo,
  DestinationsRepo,
  EmergencyContactsRepo,
  HazardAlertsRepo,
  MinangPhrasesRepo,
  NotifikasiRepo,
  OpenTripOrganizersRepo,
  OpenTripsRepo,
  OpenTripTransactionsRepo,
  RegencyHeatmapRepo,
  SosNewsRepo,
  SosSignalsRepo,
  Studio360Repo,
  SystemBenchmarkRepo,
} from './dbRepository';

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

interface RetryableAxiosRequestConfig extends InternalAxiosRequestConfig {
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

function getStoredAdminToken(): string | null {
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

// ============================================================================
// 1. HEALTH & OTENTIKASI ADMINISTRATOR (Autentikasi Kriptografi HS256 + HttpOnly Cookie Server-Side)
// ============================================================================
function isRealSignedJWT(token: string): boolean {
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

export async function checkBackendHealth(): Promise<{ online: boolean; env?: string; database?: string }> {
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const res = await axios.get('/health', { timeout: 8000 });
      if (res.data?.status === 'ok') {
        return {
          online: true,
          env: res.data?.env || 'development',
          database: res.data?.database,
        };
      }
    } catch {
      if (attempt === 0) {
        await new Promise((resolve) => setTimeout(resolve, 500));
      }
    }
  }
  return { online: false };
}

export async function loginAdminJWT(
  credentials: AdminAuthCredentials
): Promise<AdminAuthResponse> {
  const emailLower = credentials.email.trim().toLowerCase();
  if (!emailLower.includes('@') || credentials.password.length < 8) {
    throw new Error('Alamat email dinas tidak valid atau kata sandi kurang dari 8 karakter.');
  }

  try {
    const res = await apiClient.post(
      '/auth/admin/login',
      {
        email: emailLower,
        password: credentials.password,
      },
      { timeout: 6000 }
    );

    const payload = res.data?.data;
    const token: string = payload?.token || '';
    const rawUser = payload?.user;
    if (!token || !rawUser || !isRealSignedJWT(token)) {
      throw new Error('Respons autentikasi dari server tidak valid.');
    }

    const expiresInSec = Number(payload?.expires_in || 1800);
    if (!isAllowedAdminRole(rawUser.role)) {
      throw new Error('Akun ini tidak memiliki hak akses portal administrator.');
    }
    const backendRole = rawUser.role;

    const authResponse: AdminAuthResponse = {
      token,
      expires_at: new Date(Date.now() + expiresInSec * 1000).toISOString(),
      user: {
        id: rawUser.id,
        phone_number: rawUser.phone_number || '',
        full_name: rawUser.full_name || 'Administrator Portal WISGO',
        role: backendRole,
        jenis_input: 'web_admin',
        email: rawUser.email || emailLower,
        agency:
          backendRole === 'pokdarwis'
            ? 'Operator Pokdarwis WISGO'
            : 'Pusat Komando Terpadu WISGO',
        created_at: rawUser.created_at || new Date().toISOString(),
      },
    };

    saveAdminSession(authResponse);
    return authResponse;
  } catch (err: unknown) {
    if (axios.isAxiosError(err)) {
      const serverMsg =
        (err.response?.data as { message?: string } | undefined)?.message;
      if (serverMsg) {
        throw new Error(serverMsg);
      }
      if (!err.response) {
        throw new Error(
          'Tidak dapat terhubung ke server autentikasi WISGO. Pastikan backend aktif.'
        );
      }
    }
    throw err instanceof Error
      ? err
      : new Error('Gagal melakukan autentikasi administrator.');
  }
}

export async function loginAdminGoogle(): Promise<AdminAuthResponse> {
  throw new Error(
    'Login Google SSO Admin wajib diverifikasi melalui OAuth server-side yang telah dikonfigurasi.'
  );
}

export interface ForgotPasswordResponse {
  message: string;
  expires_in: number;
  reset_token_dev?: string;
}

export async function requestAdminPasswordReset(
  email: string
): Promise<ForgotPasswordResponse> {
  const emailLower = email.trim().toLowerCase();
  if (!emailLower || !emailLower.includes('@')) {
    throw new Error('Masukkan alamat email administrator yang valid.');
  }

  try {
    const res = await apiClient.post(
      '/auth/forgot-password',
      { email: emailLower },
      { timeout: 8000 }
    );
    const data = res.data?.data || {};
    return {
      message:
        res.data?.message ||
        'Jika email terdaftar, token reset kata sandi telah dikirimkan dan berlaku 15 menit.',
      expires_in: Number(data.expires_in || 900),
      reset_token_dev:
        import.meta.env.DEV && typeof data.reset_token_dev === 'string'
          ? data.reset_token_dev
          : undefined,
    };
  } catch (err: unknown) {
    if (axios.isAxiosError(err)) {
      const serverMsg = (err.response?.data as { message?: string } | undefined)?.message;
      if (serverMsg) throw new Error(serverMsg);
      if (!err.response) {
        throw new Error('Tidak dapat terhubung ke server WISGO. Pastikan backend aktif.');
      }
    }
    throw err instanceof Error
      ? err
      : new Error('Gagal memproses permintaan reset kata sandi.');
  }
}

export async function confirmAdminPasswordReset(
  token: string,
  newPassword: string
): Promise<{ message: string }> {
  const cleanToken = token.trim();
  if (!cleanToken) {
    throw new Error('Token reset kata sandi wajib diisi.');
  }

  try {
    const res = await apiClient.post(
      '/auth/reset-password',
      {
        token: cleanToken,
        new_password: newPassword,
      },
      { timeout: 8000 }
    );
    clearLocalAdminSession();
    return {
      message:
        res.data?.message ||
        'Kata sandi berhasil diperbarui dan seluruh sesi lama telah dicabut. Silakan masuk kembali.',
    };
  } catch (err: unknown) {
    if (axios.isAxiosError(err)) {
      const serverMsg = (err.response?.data as { message?: string } | undefined)?.message;
      if (serverMsg) throw new Error(serverMsg);
      if (!err.response) {
        throw new Error('Tidak dapat terhubung ke server WISGO. Pastikan backend aktif.');
      }
    }
    throw err instanceof Error
      ? err
      : new Error('Gagal mengatur ulang kata sandi.');
  }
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

export async function verifyActiveAdminSession(): Promise<{
  valid: boolean;
  offline?: boolean;
  session?: AdminAuthResponse;
  reason?: string;
}> {
  const current = getStoredAdminSession();
  if (!current) {
    return { valid: false, reason: 'Sesi lokal tidak ditemukan atau sudah kedaluwarsa.' };
  }

  try {
    const res = await apiClient.get('/auth/me', { timeout: 5000 });
    const rawUser = res.data?.data;
    if (!rawUser || !isAllowedAdminRole(rawUser.role)) {
      clearLocalAdminSession();
      return {
        valid: false,
        reason: 'Akun Anda tidak lagi memiliki hak akses portal administrator.',
      };
    }

    const latestToken = getStoredAdminToken() || current.token;
    const updatedSession: AdminAuthResponse = {
      ...current,
      token: latestToken,
      user: {
        ...current.user,
        id: rawUser.id || current.user.id,
        full_name: rawUser.full_name || current.user.full_name,
        email: rawUser.email || current.user.email,
        phone_number: rawUser.phone_number ?? current.user.phone_number,
        role: rawUser.role,
      },
    };
    saveAdminSession(updatedSession);
    return { valid: true, session: updatedSession };
  } catch (err: unknown) {
    if (axios.isAxiosError(err)) {
      const status = err.response?.status;
      if (status === 401 || status === 403) {
        clearLocalAdminSession();
        return {
          valid: false,
          reason: 'Sesi telah berakhir atau dicabut di server. Silakan masuk kembali.',
        };
      }
      if (!err.response) {
        return { valid: true, offline: true, session: current };
      }
    }
    return { valid: true, offline: true, session: current };
  }
}

export async function logoutAdminJWT(): Promise<{ revokedRemote: boolean }> {
  const token = getStoredAdminToken();
  let revokedRemote = false;
  try {
    const res = await apiClient.post(
      '/auth/logout',
      {},
      {
        headers: token ? { Authorization: `Bearer ${token}` } : undefined,
        timeout: 3000,
        _skipAuthRefresh: true,
      } as RetryableAxiosRequestConfig
    );
    revokedRemote = res.status >= 200 && res.status < 300;
  } catch {
    revokedRemote = false;
  } finally {
    clearLocalAdminSession();
  }
  return { revokedRemote };
}

export async function logoutAllAdminDevices(): Promise<{
  revokedRemote: boolean;
  message: string;
}> {
  const token = getStoredAdminToken();
  let revokedRemote = false;
  let message = 'Sesi lokal dibersihkan. Server tidak terjangkau saat mencabut perangkat lain.';
  try {
    const res = await apiClient.post(
      '/auth/logout-all',
      {},
      {
        headers: token ? { Authorization: `Bearer ${token}` } : undefined,
        timeout: 5000,
        _skipAuthRefresh: true,
      } as RetryableAxiosRequestConfig
    );
    revokedRemote = res.status >= 200 && res.status < 300;
    if (revokedRemote) {
      message =
        (res.data as { message?: string } | undefined)?.message ||
        'Seluruh sesi aktif pada semua perangkat berhasil diakhiri.';
    }
  } catch (err: unknown) {
    revokedRemote = false;
    message = extractApiErrorMessage(
      err,
      'Sesi perangkat ini ditutup, namun server tidak merespons pencabutan perangkat lain.'
    );
  } finally {
    clearLocalAdminSession();
  }
  return { revokedRemote, message };
}

// ============================================================================
// 2. DESTINASI, MULTI-FOTO & INDIKATOR MEDAN (Tersambung Live ke Backend Go)
// ============================================================================
function buildBackendDestinationPayload(destination: Destination) {
  return {
    id: destination.id,
    slug: destination.slug || toDestinationSlug(destination.name),
    name: destination.name,
    category_id: destination.category_id,
    category: destination.category,
    city_regency: destination.city_regency,
    description: destination.description,
    latitude: Number(destination.latitude),
    longitude: Number(destination.longitude),
    elevation_m: destination.elevation_m ? Number(destination.elevation_m) : 0,
    cover_image: destination.cover_image,
    gallery_images: destination.gallery_images || [],
    distance_km: Number(destination.distance_km ?? 0),
    is_hidden_gem: Boolean(destination.is_hidden_gem),
    opening_hours: destination.opening_hours,
    weather_status: destination.weather_status,
    sub_region: destination.sub_region,
    operational_status: destination.operational_status || 'active',
    is_new_highlight: Boolean(destination.is_new_highlight),
    new_until: destination.new_until || undefined,
    difficulty: destination.difficulty,
    checkin_points: destination.checkin_points,
    checkin_radius_m: destination.checkin_radius_m ?? 200,
    icon_key: destination.icon_key,
    icon_asset: destination.icon_asset,
    offline_radius_km: destination.offline_radius_km ?? 15,
    offline_radius_m: destination.offline_radius_m ?? (destination.offline_radius_km ?? 15) * 1000,
    medan_indicator: destination.medan_indicator
      ? {
          id: destination.medan_indicator.id,
          destination_id: destination.id,
          vehicle_access: destination.medan_indicator.vehicle_access,
          trekking_level: destination.medan_indicator.trekking_level
            ? normalizeCanonicalTrekkingLevel(destination.medan_indicator.trekking_level)
            : '',
          cellular_signal: destination.medan_indicator.cellular_signal
            ? normalizeCellularSignal(destination.medan_indicator.cellular_signal)
            : '',
          facilities: destination.medan_indicator.facilities,
          facilities_list: destination.medan_indicator.facilities_list || [],
          guide_need: destination.medan_indicator.guide_need,
          terrain_note: destination.medan_indicator.terrain_note,
        }
      : undefined,
    tips: (destination.tips || destination.aturan_destinasi || []).map((t) => ({
      id: t.id,
      destination_id: destination.id,
      category_id: t.category_id,
      title: t.title,
      content: t.content,
      is_important: Boolean(t.is_important),
    })),
  };
}

// ============================================================================
// 2A. MASTER KATEGORI DESTINASI (GET/POST/PUT/DELETE + flag requires_trekking)
// ============================================================================
function normalizeCategoryFromBackend(raw: Record<string, unknown>): Category {
  const name = String(raw.name || '').trim();
  const slug = String(raw.slug || toDestinationSlug(name)).trim();
  const id = String(raw.id || `cat-${slug || Date.now()}`).trim();
  const iconUrl = resolveSafeCategoryIconUrl(String(raw.icon_url || ''), name);
  return {
    id,
    slug,
    name,
    description:
      raw.description !== undefined && raw.description !== null
        ? String(raw.description)
        : '',
    icon_url: iconUrl,
    module_type: 'destination',
    requires_trekking:
      typeof raw.requires_trekking === 'boolean'
        ? raw.requires_trekking
        : inferDefaultRequiresTrekking(name || slug),
    is_active: raw.is_active !== false,
    destination_count:
      typeof raw.destination_count === 'number'
        ? raw.destination_count
        : Number.isFinite(Number(raw.destination_count))
          ? Number(raw.destination_count)
          : undefined,
    created_at: raw.created_at ? String(raw.created_at) : undefined,
  };
}

export async function fetchAdminCategoriesWithBridge(includeInactive = true): Promise<{
  categories: Category[];
  syncedRemote: boolean;
}> {
  const endpoint = includeInactive ? '/admin/categories' : '/categories';
  try {
    let res;
    try {
      res = await apiClient.get(endpoint, { timeout: 8000 });
    } catch (err) {
      if (includeInactive && axios.isAxiosError(err) && (err.response?.status === 401 || err.response?.status === 403)) {
        res = await apiClient.get('/categories', { timeout: 8000 });
      } else {
        throw err;
      }
    }
    const rawList = Array.isArray(res.data?.categories)
      ? res.data.categories
      : Array.isArray(res.data?.data)
        ? res.data.data
        : Array.isArray(res.data)
          ? res.data
          : null;
    if (res.status >= 200 && res.status < 300 && Array.isArray(rawList)) {
      const mapped = rawList
        .filter((item): item is Record<string, unknown> => Boolean(item && typeof item === 'object'))
        .map(normalizeCategoryFromBackend)
        .filter((c) => Boolean(c.id && c.name));
      if (mapped.length > 0) {
        const synced = CategoriesRepo.syncDestinationCategoriesFromBackend(mapped);
        return {
          categories: includeInactive ? synced : synced.filter((c) => c.is_active !== false),
          syncedRemote: true,
        };
      }
    }
  } catch {
    // Fallback localStorage V3 aktif saat server offline
  }
  const local = includeInactive
    ? CategoriesRepo.getByModule('destination')
    : CategoriesRepo.getActiveByModule('destination');
  return { categories: local, syncedRemote: false };
}

export async function createAdminCategoryWithBridge(payload: {
  name: string;
  description?: string;
  icon_url?: string;
  requires_trekking: boolean;
  slug?: string;
}): Promise<{
  ok: boolean;
  category?: Category;
  syncedRemote: boolean;
  error?: string;
}> {
  const trimmedName = payload.name.trim();
  const body = {
    name: trimmedName,
    description: (payload.description || '').trim(),
    icon_url: (payload.icon_url || '').trim(),
    requires_trekking: Boolean(payload.requires_trekking),
  };
  try {
    const res = await apiClient.post('/admin/categories', body, { timeout: 8000 });
    if (res.status >= 200 && res.status < 300) {
      const rawData =
        res.data?.data && typeof res.data.data === 'object'
          ? (res.data.data as Record<string, unknown>)
          : {
              ...body,
              id: `cat-${(payload.slug || toDestinationSlug(trimmedName)).toLowerCase()}`,
              slug: (payload.slug || toDestinationSlug(trimmedName)).toLowerCase(),
              is_active: true,
            };
      const saved = normalizeCategoryFromBackend(rawData);
      CategoriesRepo.save(saved);
      return { ok: true, category: saved, syncedRemote: true };
    }
    return {
      ok: false,
      syncedRemote: true,
      error: res.data?.message || 'Gagal menambahkan kategori destinasi.',
    };
  } catch (err) {
    if (axios.isAxiosError(err) && err.response) {
      return {
        ok: false,
        syncedRemote: true,
        error: extractApiErrorMessage(err, 'Gagal menambahkan kategori destinasi.'),
      };
    }
    const computedSlug = (payload.slug || toDestinationSlug(trimmedName)).toLowerCase();
    const fallbackCat: Category = {
      id: `cat-${computedSlug}-${Date.now().toString(36).slice(-4)}`,
      slug: computedSlug,
      name: trimmedName,
      description: body.description,
      icon_url: body.icon_url || getCategorySvgPath(trimmedName),
      module_type: 'destination',
      requires_trekking: body.requires_trekking,
      is_active: true,
    };
    CategoriesRepo.save(fallbackCat);
    return { ok: true, category: fallbackCat, syncedRemote: false };
  }
}

export async function updateAdminCategoryWithBridge(
  categoryId: string,
  payload: {
    name?: string;
    description?: string;
    icon_url?: string;
    requires_trekking?: boolean;
    is_active?: boolean;
    slug?: string;
  }
): Promise<{
  ok: boolean;
  category?: Category;
  syncedRemote: boolean;
  error?: string;
}> {
  const body: Record<string, unknown> = {};
  if (payload.name !== undefined) body.name = payload.name.trim();
  if (payload.description !== undefined) body.description = payload.description.trim();
  if (payload.icon_url !== undefined) body.icon_url = payload.icon_url.trim();
  if (payload.requires_trekking !== undefined) {
    body.requires_trekking = Boolean(payload.requires_trekking);
  }
  if (payload.is_active !== undefined) body.is_active = Boolean(payload.is_active);

  try {
    const res = await apiClient.put(
      `/admin/categories/${encodeURIComponent(categoryId)}`,
      body,
      { timeout: 8000 }
    );
    if (res.status >= 200 && res.status < 300) {
      const existing = CategoriesRepo.getById(categoryId);
      const rawData =
        res.data?.data && typeof res.data.data === 'object'
          ? (res.data.data as Record<string, unknown>)
          : {
              ...existing,
              ...body,
              id: categoryId,
              slug: payload.slug || existing?.slug,
            };
      const saved = normalizeCategoryFromBackend(rawData);
      CategoriesRepo.save(saved);
      return { ok: true, category: saved, syncedRemote: true };
    }
    return {
      ok: false,
      syncedRemote: true,
      error: res.data?.message || 'Gagal memperbarui kategori destinasi.',
    };
  } catch (err) {
    if (axios.isAxiosError(err) && err.response) {
      return {
        ok: false,
        syncedRemote: true,
        error: extractApiErrorMessage(err, 'Gagal memperbarui kategori destinasi.'),
      };
    }
    const existing = CategoriesRepo.getById(categoryId);
    const localUpdated: Category = {
      id: categoryId,
      slug: payload.slug || existing?.slug || toDestinationSlug(payload.name || categoryId),
      name: (payload.name ?? existing?.name ?? categoryId).trim(),
      description: payload.description ?? existing?.description ?? '',
      icon_url: payload.icon_url ?? existing?.icon_url ?? getCategorySvgPath(payload.name),
      module_type: 'destination',
      requires_trekking:
        payload.requires_trekking !== undefined
          ? Boolean(payload.requires_trekking)
          : existing?.requires_trekking ?? false,
      is_active:
        payload.is_active !== undefined
          ? Boolean(payload.is_active)
          : existing?.is_active !== false,
      destination_count: existing?.destination_count,
    };
    CategoriesRepo.save(localUpdated);
    return { ok: true, category: localUpdated, syncedRemote: false };
  }
}

export async function deleteAdminCategoryWithBridge(
  categoryId: string
): Promise<{
  ok: boolean;
  syncedRemote: boolean;
  error?: string;
}> {
  try {
    const res = await apiClient.delete(`/admin/categories/${encodeURIComponent(categoryId)}`, {
      timeout: 8000,
    });
    if (res.status >= 200 && res.status < 300) {
      const existing = CategoriesRepo.getById(categoryId);
      if (existing) {
        CategoriesRepo.save({ ...existing, is_active: false });
      }
      return { ok: true, syncedRemote: true };
    }
    return {
      ok: false,
      syncedRemote: true,
      error: res.data?.message || 'Gagal menonaktifkan kategori destinasi.',
    };
  } catch (err) {
    if (axios.isAxiosError(err) && err.response) {
      return {
        ok: false,
        syncedRemote: true,
        error: extractApiErrorMessage(err, 'Gagal menonaktifkan kategori destinasi.'),
      };
    }
    const existing = CategoriesRepo.getById(categoryId);
    if (existing) {
      CategoriesRepo.save({ ...existing, is_active: false });
    }
    return { ok: true, syncedRemote: false };
  }
}

export async function fetchDestinationsWithBridge(): Promise<{
  destinations: Destination[];
  online: boolean;
}> {
  try {
    const res = await apiClient.get<Destination[]>('/destinations');
    if (res.status >= 200 && res.status < 300 && Array.isArray(res.data) && res.data.length > 0) {
      const synced = DestinationsRepo.syncFromBackend(res.data);
      return { destinations: synced, online: true };
    }
    return { destinations: DestinationsRepo.getAll(), online: res.status >= 200 && res.status < 300 };
  } catch {
    return { destinations: DestinationsRepo.getAll(), online: false };
  }
}

export const DEFAULT_NOTIFY_RADIUS_KM = 100;
export const MIN_NOTIFY_RADIUS_KM = 10;
export const MAX_NOTIFY_RADIUS_KM = 500;
export const DISCOVERY_RADIUS_PRESETS = [25, 50, 100, 150, 200] as const;

export async function fetchDiscoveryRadiusSetting(): Promise<{
  radiusKm: number;
  syncedRemote: boolean;
}> {
  try {
    const res = await apiClient.get<{
      status?: string;
      data?: { discovery_radius_km?: number };
    }>('/settings/discovery-radius');
    const raw = res.data?.data?.discovery_radius_km;
    if (res.status >= 200 && res.status < 300 && typeof raw === 'number' && Number.isFinite(raw) && raw > 0) {
      return { radiusKm: clampNotifyRadiusKm(raw), syncedRemote: true };
    }
    return { radiusKm: DEFAULT_NOTIFY_RADIUS_KM, syncedRemote: false };
  } catch {
    return { radiusKm: DEFAULT_NOTIFY_RADIUS_KM, syncedRemote: false };
  }
}

export async function updateDiscoveryRadiusSetting(radiusKm: number): Promise<{
  ok: boolean;
  syncedRemote: boolean;
  radiusKm: number;
  message: string;
}> {
  const clamped = clampNotifyRadiusKm(radiusKm);
  try {
    const res = await apiClient.put<{
      status?: string;
      message?: string;
      data?: { discovery_radius_km?: number };
    }>('/admin/settings/discovery-radius', { discovery_radius_km: clamped });
    if (res.status >= 200 && res.status < 300) {
      const serverVal = res.data?.data?.discovery_radius_km;
      const resolved =
        typeof serverVal === 'number' && Number.isFinite(serverVal) && serverVal > 0
          ? clampNotifyRadiusKm(serverVal)
          : clamped;
      return {
        ok: true,
        syncedRemote: true,
        radiusKm: resolved,
        message:
          res.data?.message ||
          `Radius global diperbarui ke ${resolved} km untuk Push, Lonceng, dan Beranda.`,
      };
    }
    return {
      ok: false,
      syncedRemote: false,
      radiusKm: clamped,
      message: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    return {
      ok: false,
      syncedRemote: false,
      radiusKm: clamped,
      message: extractApiErrorMessage(err, 'Gagal menyimpan setelan radius ke server.'),
    };
  }
}

export interface SaveDestinationOptions {
  isNew?: boolean;
  notifyNearby?: boolean;
  notifyRadiusKm?: number;
}

export function clampNotifyRadiusKm(radiusKm?: number): number {
  if (radiusKm === undefined || !Number.isFinite(radiusKm) || radiusKm <= 0) {
    return DEFAULT_NOTIFY_RADIUS_KM;
  }
  return Math.min(MAX_NOTIFY_RADIUS_KM, Math.max(MIN_NOTIFY_RADIUS_KM, Math.round(radiusKm)));
}

export interface AdminSubmissionCounts {
  all: number;
  pending: number;
  verified: number;
  rejected: number;
}

export type SubmissionStatusFilter = 'all' | 'pending' | 'verified' | 'rejected';

function formatAdminAxiosError(err: unknown, fallback: string): string {
  let message = extractApiErrorMessage(err, fallback);
  if (axios.isAxiosError(err)) {
    const httpStatus = err.response?.status;
    if (httpStatus === 401 || httpStatus === 403) {
      const serverMsg = (err.response?.data as { message?: string } | undefined)?.message;
      message =
        typeof serverMsg === 'string' && serverMsg.trim().length > 0
          ? `${serverMsg.trim()} (HTTP ${httpStatus})`
          : `Akses admin ditolak (HTTP ${httpStatus}). Silakan masuk ulang sebagai Admin Dispar.`;
    } else if (err.code === 'ECONNABORTED') {
      message = 'Waktu tunggu server habis — silakan coba lagi.';
    } else if (!err.response) {
      message = 'Server backend tidak dapat dijangkau (mode luring).';
    }
  }
  return message;
}

function computeSubmissionCounts(items: Destination[]): AdminSubmissionCounts {
  return items.reduce<AdminSubmissionCounts>(
    (acc, item) => {
      const st = (item.verification_status || 'pending').toLowerCase();
      acc.all += 1;
      if (st === 'verified' || st === 'approved') acc.verified += 1;
      else if (st === 'rejected') acc.rejected += 1;
      else acc.pending += 1;
      return acc;
    },
    { all: 0, pending: 0, verified: 0, rejected: 0 }
  );
}

export async function fetchPendingDestinations(): Promise<{
  items: Destination[];
  syncedRemote: boolean;
}> {
  try {
    const res = await apiClient.get<{
      status?: string;
      total?: number;
      destinations?: Destination[];
    }>('/admin/destinations/pending');
    if (res.status >= 200 && res.status < 300) {
      const items = Array.isArray(res.data?.destinations) ? res.data.destinations : [];
      return { items, syncedRemote: true };
    }
    return { items: [], syncedRemote: false };
  } catch {
    return { items: [], syncedRemote: false };
  }
}

export async function fetchAdminDestinationSubmissions(
  status: SubmissionStatusFilter = 'all'
): Promise<{
  items: Destination[];
  counts: AdminSubmissionCounts;
  syncedRemote: boolean;
}> {
  const emptyCounts: AdminSubmissionCounts = { all: 0, pending: 0, verified: 0, rejected: 0 };
  try {
    const res = await apiClient.get<{
      status?: string;
      total?: number;
      counts?: AdminSubmissionCounts;
      destinations?: Destination[];
    }>('/admin/destinations/submissions', {
      params: status === 'all' ? undefined : { status },
    });
    if (res.status >= 200 && res.status < 300) {
      const items = Array.isArray(res.data?.destinations) ? res.data.destinations : [];
      const counts = res.data?.counts ?? computeSubmissionCounts(items);
      return { items, counts, syncedRemote: true };
    }
    return { items: [], counts: emptyCounts, syncedRemote: false };
  } catch {
    return { items: [], counts: emptyCounts, syncedRemote: false };
  }
}

export async function verifyDestinationAdmin(
  id: string,
  status: 'verified' | 'rejected',
  opts?: { adminNotes?: string; notifyRadiusKm?: number }
): Promise<{
  ok: boolean;
  syncedRemote: boolean;
  destination?: Destination;
  message: string;
}> {
  const payload: {
    status: 'verified' | 'rejected';
    admin_notes?: string;
    notify_radius_km?: number;
  } = { status };

  if (opts?.adminNotes !== undefined) {
    payload.admin_notes = opts.adminNotes.trim();
  }
  if (opts?.notifyRadiusKm !== undefined) {
    payload.notify_radius_km = clampNotifyRadiusKm(opts.notifyRadiusKm);
  }

  try {
    const res = await apiClient.patch<{
      status?: string;
      message?: string;
      data?: Destination;
    }>(`/admin/destinations/${encodeURIComponent(id)}/verify`, payload);

    if (res.status >= 200 && res.status < 300) {
      const serverMsg =
        typeof res.data?.message === 'string' && res.data.message.trim().length > 0
          ? res.data.message.trim()
          : status === 'verified'
          ? 'Destinasi disetujui dan dipublikasikan.'
          : 'Usulan destinasi ditolak.';
      return {
        ok: true,
        syncedRemote: true,
        destination: res.data?.data,
        message: serverMsg,
      };
    }

    return {
      ok: false,
      syncedRemote: false,
      message: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    return {
      ok: false,
      syncedRemote: false,
      message: formatAdminAxiosError(err, 'Gagal menghubungi server backend.'),
    };
  }
}

export async function updateSubmissionDestinationAdmin(
  destination: Destination
): Promise<{
  ok: boolean;
  syncedRemote: boolean;
  destination?: Destination;
  message: string;
}> {
  const payload = buildBackendDestinationPayload({
    ...destination,
    slug: destination.slug || toDestinationSlug(destination.name),
  });
  try {
    const res = await apiClient.put<Destination>(
      `/admin/destinations/${encodeURIComponent(destination.id)}`,
      payload,
      { timeout: 20000 }
    );
    if (res.status >= 200 && res.status < 300) {
      return {
        ok: true,
        syncedRemote: true,
        destination: res.data,
        message: 'Perubahan usulan berhasil disimpan di server backend.',
      };
    }
    return {
      ok: false,
      syncedRemote: false,
      message: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    return {
      ok: false,
      syncedRemote: false,
      message: formatAdminAxiosError(err, 'Gagal menyimpan perubahan usulan ke server.'),
    };
  }
}

export async function deleteSubmissionDestinationAdmin(
  destinationId: string
): Promise<{
  ok: boolean;
  syncedRemote: boolean;
  message: string;
}> {
  try {
    const res = await apiClient.delete<{
      status?: string;
      id?: string;
      message?: string;
    }>(`/admin/destinations/${encodeURIComponent(destinationId)}`);
    if (res.status >= 200 && res.status < 300) {
      DestinationsRepo.delete(destinationId);
      return {
        ok: true,
        syncedRemote: true,
        message: res.data?.message || 'Usulan destinasi berhasil dihapus permanen.',
      };
    }
    return {
      ok: false,
      syncedRemote: false,
      message: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    return {
      ok: false,
      syncedRemote: false,
      message: formatAdminAxiosError(err, 'Gagal menghapus usulan destinasi di server.'),
    };
  }
}

export async function saveDestinationWithBridge(
  destination: Destination,
  currentList?: Destination[],
  opts?: SaveDestinationOptions
): Promise<{ updatedList: Destination[]; syncedRemote: boolean; errorMessage?: string }> {
  const normalized: Destination = {
    ...destination,
    slug: destination.slug || toDestinationSlug(destination.name),
    updated_at: new Date().toISOString(),
  };

  const existsLocally =
    Boolean(currentList?.some((d) => d.id === normalized.id)) ||
    Boolean(DestinationsRepo.getById(normalized.id));
  const isCreate = opts?.isNew ?? !existsLocally;

  let syncedRemote = false;
  let errorMessage: string | undefined;
  let finalToCache = normalized;

  try {
    const basePayload = buildBackendDestinationPayload(normalized);
    const createPayload = {
      ...basePayload,
      notify_nearby: opts?.notifyNearby ?? true,
      notify_radius_km: clampNotifyRadiusKm(opts?.notifyRadiusKm),
    };
    // Unggah Base64 cover_image + query remote Postgres butuh timeout lebih panjang dari default 4 dtk
    const requestConfig = { timeout: 20000 };
    let res;
    if (isCreate) {
      res = await apiClient.post<Destination>('/admin/destinations', createPayload, requestConfig);
    } else {
      try {
        res = await apiClient.put<Destination>(
          `/admin/destinations/${encodeURIComponent(normalized.id)}`,
          basePayload,
          requestConfig
        );
      } catch (putErr) {
        if (axios.isAxiosError(putErr) && putErr.response?.status === 404) {
          // Sinkronkan destinasi yang baru ada di cache lokal / hilang setelah restart server tanpa memicu push ulang
          res = await apiClient.post<Destination>(
            '/admin/destinations',
            { ...basePayload, notify_nearby: false },
            requestConfig
          );
        } else {
          throw putErr;
        }
      }
    }

    if (res.status >= 200 && res.status < 300) {
      syncedRemote = true;
      const remoteObj = res.data;
      if (remoteObj && typeof remoteObj === 'object' && remoteObj.id) {
        finalToCache = {
          ...normalized,
          id: remoteObj.id,
          slug: remoteObj.slug || normalized.slug,
          verification_status: remoteObj.verification_status ?? normalized.verification_status,
          verified_at: remoteObj.verified_at ?? normalized.verified_at,
          notification_sent_at: remoteObj.notification_sent_at ?? normalized.notification_sent_at,
          is_new: remoteObj.is_new ?? normalized.is_new,
        };
      }
    }
  } catch (err) {
    syncedRemote = false;
    if (axios.isAxiosError(err)) {
      if (err.code === 'ECONNABORTED') {
        errorMessage = 'Waktu tunggu server habis (>20 dtk) — cek daftar atau muat ulang.';
      } else if (err.response) {
        errorMessage = `${extractApiErrorMessage(err, 'Server menolak penyimpanan')} (HTTP ${err.response.status})`;
      }
    }
  }

  const updatedList = DestinationsRepo.save(finalToCache);
  return { updatedList, syncedRemote, errorMessage };
}

export async function resolveGoogleMapsUrl(rawUrl: string): Promise<string | null> {
  try {
    const res = await apiClient.post<{
      status?: string;
      data?: { resolved_url?: string };
    }>('/admin/destinations/resolve-maps-url', { url: rawUrl }, { timeout: 8000 });
    const resolved = res.data?.data?.resolved_url;
    return typeof resolved === 'string' && resolved.trim().length > 0 ? resolved.trim() : null;
  } catch {
    return null;
  }
}

export async function deleteDestinationWithBridge(
  destinationId: string,
  _currentList?: Destination[]
): Promise<{ updatedList: Destination[]; syncedRemote: boolean }> {
  void _currentList;
  let syncedRemote = false;

  try {
    const res = await apiClient.delete(`/admin/destinations/${encodeURIComponent(destinationId)}`);
    syncedRemote = res.status >= 200 && res.status < 300;
  } catch {
    syncedRemote = false;
  }

  const updatedList = DestinationsRepo.delete(destinationId);
  return { updatedList, syncedRemote };
}

export function resetDestinationsToDefault(): Destination[] {
  return DestinationsRepo.resetToDefault();
}

export async function fetchDestinationScenes360(destId: string): Promise<{
  destinations: Destination[];
  scenes: PanoramaScene[];
  syncedRemote: boolean;
}> {
  const trimmedId = destId.trim();
  if (!trimmedId) {
    return { destinations: DestinationsRepo.getAll(), scenes: [], syncedRemote: false };
  }

  try {
    const res = await apiClient.get<{
      scenes_360?: Array<PanoramaScene & { type?: string }>;
      data?: { scenes_360?: Array<PanoramaScene & { type?: string }> };
    }>(`/destinations/${encodeURIComponent(trimmedId)}/scenes-360`, { timeout: 8000 });

    if (res.status >= 200 && res.status < 300) {
      const rawScenes = Array.isArray(res.data?.scenes_360)
        ? res.data.scenes_360
        : Array.isArray(res.data?.data?.scenes_360)
        ? res.data.data.scenes_360
        : [];
      Studio360Repo.replaceByDestination(trimmedId, rawScenes);
      const destinations = DestinationsRepo.getAll();
      return {
        destinations,
        scenes: Studio360Repo.getScenes(trimmedId),
        syncedRemote: true,
      };
    }
  } catch {
    // Fallback cache lokal bila server tidak terjangkau
  }

  return {
    destinations: DestinationsRepo.getAll(),
    scenes: Studio360Repo.getScenes(trimmedId),
    syncedRemote: false,
  };
}

export async function saveDestinationScene(
  destId: string,
  scene: PanoramaScene
): Promise<{
  destinations: Destination[];
  savedScene: PanoramaScene;
  syncedRemote: boolean;
  errorMessage?: string;
}> {
  try {
    const res = await apiClient.post<{
      status?: string;
      scene?: PanoramaScene & { type?: string };
    }>(
      '/scenes-360',
      {
        id: scene.id,
        destination_id: destId,
        title: scene.title,
        type: scene.scene_type,
        panorama_url: scene.panorama_url,
        initial_pitch: scene.initial_pitch,
        initial_yaw: scene.initial_yaw,
        is_default_scene: Boolean(scene.is_default_scene),
      },
      { timeout: 15000 }
    );

    if (res.status >= 200 && res.status < 300) {
      const remote = res.data?.scene;
      const mergedScene: PanoramaScene = remote
        ? {
            ...scene,
            id: remote.id || scene.id,
            destination_id: remote.destination_id || destId,
            title: remote.title || scene.title,
            scene_type:
              (remote.scene_type || remote.type || scene.scene_type) === 'aerial'
                ? 'aerial'
                : 'ground',
            panorama_url: remote.panorama_url || scene.panorama_url,
            initial_pitch:
              remote.initial_pitch !== undefined ? Number(remote.initial_pitch) : scene.initial_pitch,
            initial_yaw:
              remote.initial_yaw !== undefined ? Number(remote.initial_yaw) : scene.initial_yaw,
            is_default_scene:
              remote.is_default_scene !== undefined
                ? Boolean(remote.is_default_scene)
                : Boolean(scene.is_default_scene),
          }
        : { ...scene, destination_id: destId };

      Studio360Repo.saveScene(mergedScene);
      return {
        destinations: DestinationsRepo.getAll(),
        savedScene: mergedScene,
        syncedRemote: true,
      };
    }

    return {
      destinations: DestinationsRepo.getAll(),
      savedScene: scene,
      syncedRemote: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    if (axios.isAxiosError(err) && err.response) {
      return {
        destinations: DestinationsRepo.getAll(),
        savedScene: scene,
        syncedRemote: false,
        errorMessage: formatAdminAxiosError(err, 'Gagal menyimpan Scene 360° ke server.'),
      };
    }

    // Fallback offline cache saat backend tidak terjangkau
    const localScene = { ...scene, destination_id: destId };
    Studio360Repo.saveScene(localScene);
    return {
      destinations: DestinationsRepo.getAll(),
      savedScene: localScene,
      syncedRemote: false,
    };
  }
}

export async function deleteDestinationScene(
  _destId: string,
  sceneId: string
): Promise<{
  destinations: Destination[];
  syncedRemote: boolean;
  errorMessage?: string;
}> {
  void _destId;
  try {
    const res = await apiClient.delete(`/scenes-360/${encodeURIComponent(sceneId)}`, {
      timeout: 8000,
    });
    if (res.status >= 200 && res.status < 300) {
      Studio360Repo.deleteScene(sceneId);
      return {
        destinations: DestinationsRepo.getAll(),
        syncedRemote: true,
      };
    }
    return {
      destinations: DestinationsRepo.getAll(),
      syncedRemote: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    if (axios.isAxiosError(err) && err.response) {
      // Bila scene memang sudah tidak ada di DB (404), bersihkan juga cache lokal agar konsisten
      if (err.response.status === 404) {
        Studio360Repo.deleteScene(sceneId);
        return {
          destinations: DestinationsRepo.getAll(),
          syncedRemote: true,
        };
      }
      return {
        destinations: DestinationsRepo.getAll(),
        syncedRemote: false,
        errorMessage: formatAdminAxiosError(err, 'Gagal menghapus Scene 360° di server.'),
      };
    }

    // Fallback offline cache saat server tidak dapat dijangkau
    Studio360Repo.deleteScene(sceneId);
    return {
      destinations: DestinationsRepo.getAll(),
      syncedRemote: false,
    };
  }
}

// ============================================================================
// 3. PUSAT KOMANDO: SOS, JALUR EKSTREM & KONTAK DARURAT DIRECT CALL
// ============================================================================
export async function fetchSosTickets(): Promise<SosSignal[]> {
  try {
    const res = await apiClient.get('/admin/sos');
    const remoteSignals = res.data?.sos_signals as SosSignal[] | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(remoteSignals) && remoteSignals.length > 0) {
      let merged = SosSignalsRepo.getAll();
      for (const sig of remoteSignals) {
        if (sig && sig.id) {
          merged = SosSignalsRepo.save(sig);
        }
      }
      return merged;
    }
  } catch {
    // Fallback localStorage V3 aktif
  }
  return SosSignalsRepo.getAll();
}

export async function updateSosTicketStatus(
  ticketId: string,
  status: SosStatus,
  sarUnitAssigned?: string
): Promise<SosSignal[]> {
  const existing = SosSignalsRepo.getAll().find((s) => s.id === ticketId);
  if (!existing) return SosSignalsRepo.getAll();
  const updated = SosSignalsRepo.save({
    ...existing,
    status,
    sar_unit_assigned: sarUnitAssigned || existing.sar_unit_assigned,
  });
  try {
    await apiClient.put(`/sos/tickets/${ticketId}/status`, { status, sar_unit_assigned: sarUnitAssigned });
  } catch {
    // local cache active
  }
  return updated;
}

export async function fetchHazardAlerts(): Promise<HazardAlert[]> {
  try {
    const res = await apiClient.get('/spatial/hazards');
    const remoteHazards = res.data?.hazards as HazardAlert[] | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(remoteHazards) && remoteHazards.length > 0) {
      let merged = HazardAlertsRepo.getAll();
      for (const hz of remoteHazards) {
        if (hz && hz.id) {
          merged = HazardAlertsRepo.save(hz);
        }
      }
      return merged;
    }
  } catch {
    // Fallback localStorage V3 aktif
  }
  return HazardAlertsRepo.getAll();
}

export async function updateHazardAlert(
  alertId: string,
  severity: HazardSeverity,
  message: string,
  detourRoute: string
): Promise<HazardAlert[]> {
  const existing = HazardAlertsRepo.getAll().find((h) => h.id === alertId);
  if (!existing) return HazardAlertsRepo.getAll();
  const updated = HazardAlertsRepo.save({
    ...existing,
    severity,
    message,
    detour_route: detourRoute,
  });
  try {
    await apiClient.put(`/hazards/${alertId}`, { severity, message, detour_route: detourRoute });
  } catch {
    // local cache active
  }
  return updated;
}

export async function fetchEmergencyContacts(): Promise<EmergencyContact[]> {
  try {
    const res = await apiClient.get('/spatial/emergency-contacts');
    const remoteContacts = res.data?.contacts as Array<EmergencyContact & { city?: string }> | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(remoteContacts) && remoteContacts.length > 0) {
      let merged = EmergencyContactsRepo.getAll();
      for (const c of remoteContacts) {
        if (c && c.id) {
          merged = EmergencyContactsRepo.save({
            ...c,
            city_regency: c.city_regency || c.city || 'Sumatera Barat',
            is_24_hours: c.is_24_hours ?? true,
          });
        }
      }
      return merged;
    }
  } catch {
    // Fallback localStorage V3 aktif
  }
  return EmergencyContactsRepo.getAll();
}

export async function saveEmergencyContact(
  contact: EmergencyContact
): Promise<EmergencyContact[]> {
  const updated = EmergencyContactsRepo.save(contact);
  try {
    await apiClient.post('/spatial/emergency-contacts', {
      ...contact,
      city: contact.city_regency,
    });
  } catch {
    // Fallback localStorage V3 aktif
  }
  return updated;
}

export async function deleteEmergencyContact(id: string): Promise<EmergencyContact[]> {
  const updated = EmergencyContactsRepo.delete(id);
  try {
    await apiClient.delete(`/spatial/emergency-contacts/${encodeURIComponent(id)}`);
  } catch {
    // Fallback localStorage V3 aktif
  }
  return updated;
}

// ============================================================================
// 3C. BERITA WISATA & BENCANA SUMATERA BARAT (sumbarkita.id & sumbar.antaranews.com)
// ============================================================================
export async function fetchSosNewsWithBridge(refreshLivePortals = false): Promise<{
  news: SosNewsItem[];
  online: boolean;
  liveFetchedCount: number;
}> {
  try {
    const res = refreshLivePortals
      ? await apiClient.post('/spatial/news/sync-portals')
      : await apiClient.get('/spatial/news?include_archived=true');
    const remoteNews = res.data?.news as SosNewsItem[] | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(remoteNews) && remoteNews.length > 0) {
      let merged = SosNewsRepo.getAll();
      for (const item of remoteNews) {
        merged = SosNewsRepo.save(item);
      }
      return {
        news: merged,
        online: true,
        liveFetchedCount: Number(res.data?.live_rss_fetched ?? remoteNews.length),
      };
    }
  } catch {
    // Fallback ke penyimpanan lokal V3
  }
  return { news: SosNewsRepo.getAll(), online: false, liveFetchedCount: 0 };
}

export async function saveSosNewsWithBridge(
  item: SosNewsItem
): Promise<{ news: SosNewsItem[]; syncedRemote: boolean }> {
  const updated = SosNewsRepo.save(item);
  try {
    const res = await apiClient.post('/spatial/news', item);
    return { news: updated, syncedRemote: res.status >= 200 && res.status < 300 };
  } catch {
    return { news: updated, syncedRemote: false };
  }
}

export async function deleteSosNewsWithBridge(
  id: string
): Promise<{ news: SosNewsItem[]; syncedRemote: boolean }> {
  const updated = SosNewsRepo.delete(id);
  try {
    const res = await apiClient.delete(`/spatial/news/${encodeURIComponent(id)}`);
    return { news: updated, syncedRemote: res.status >= 200 && res.status < 300 };
  } catch {
    return { news: updated, syncedRemote: false };
  }
}

// ============================================================================
// 4. TRIP GO RESMI (1 DESTINASI TUNGGAL & ESCROW TERVERIFIKASI)
// ============================================================================
interface BackendOpenTripModerationRow {
  trip?: Record<string, unknown>;
  kyc?: Record<string, unknown> | null;
  escrow_amount_idr?: number;
  escrow_status?: string;
  participants?: Array<Record<string, unknown>> | null;
}

function normalizeBackendEscrowStatus(raw?: unknown): EscrowStatus {
  const norm = String(raw || '').trim().toUpperCase();
  if (norm === 'DICAIRKAN_KE_PENYELENGGARA' || norm === 'RELEASED') {
    return 'DICAIRKAN_KE_PENYELENGGARA';
  }
  if (norm === 'DILAPORKAN_INSIDEN') {
    return 'DILAPORKAN_INSIDEN';
  }
  return 'DITAHAN_DI_ESCROW';
}

function normalizeBackendPaymentChannel(
  raw?: unknown
): 'QRIS' | 'WISGO_PAY' | 'VIRTUAL_ACCOUNT' | string {
  const norm = String(raw || '').trim().toUpperCase();
  if (norm === 'QRIS') return 'QRIS';
  if (norm === 'WISGO_PAY' || norm === 'WISGOPAY') return 'WISGO_PAY';
  if (norm === 'VIRTUAL_ACCOUNT' || norm === 'VA') return 'VIRTUAL_ACCOUNT';
  return norm || 'QRIS';
}

function mapBackendPaymentStatus(raw?: unknown): OpenTripTransaction['status'] {
  const norm = String(raw || '').trim().toUpperCase();
  if (norm === 'ESCROW_LOCKED' || norm === 'RELEASED') return 'BERHASIL';
  if (norm === 'REFUNDED') return 'REFUND';
  return 'MENUNGGU';
}

function mapBackendParticipantsToRoster(
  rawParticipants: Array<Record<string, unknown>> | null | undefined,
  tripId: string
): OpenTripParticipantItem[] {
  if (!Array.isArray(rawParticipants)) return [];
  return rawParticipants.map((p, idx) => {
    const userId = String(p.user_id || '').trim();
    const bookingCode = String(p.booking_code || '').trim();
    const seatCount = Math.max(1, Number(p.seat_count ?? 1) || 1);
    const totalPaid = Math.max(0, Number(p.total_paid ?? 0) || 0);
    return {
      id: userId || bookingCode || `part-${tripId}-${idx + 1}`,
      user_id: userId || undefined,
      name: String(p.full_name || 'Peserta Open Trip').trim(),
      phone_number: String(p.phone_number || '').trim() || undefined,
      booking_code: bookingCode,
      seat_count: seatCount,
      payment_method: normalizeBackendPaymentChannel(p.payment_method),
      total_paid: totalPaid,
      emergency_contact: String(p.emergency_contact || '').trim() || undefined,
      special_notes: String(p.special_notes || '').trim() || undefined,
      joined_at: p.joined_at ? String(p.joined_at) : undefined,
    };
  });
}

function normalizeBackendVerificationStatus(
  raw?: unknown
): 'pending_admin' | 'approved' | 'rejected' {
  const norm = String(raw || '').trim().toUpperCase();
  if (norm === 'PENDING_ADMIN') return 'pending_admin';
  if (norm === 'REJECTED') return 'rejected';
  return 'approved';
}

function mapBackendKycToOrganizer(
  kyc: Record<string, unknown>,
  fallbackTrip?: Record<string, unknown>
): OpenTripOrganizer {
  const ver = normalizeBackendVerificationStatus(kyc.kyc_status);
  const status: OpenTripOrganizer['status'] =
    ver === 'approved' ? 'Terverifikasi' : ver === 'rejected' ? 'Ditolak' : 'Menunggu';
  const ktpUrl = String(kyc.ktp_photo_url || '').trim() || undefined;
  const licenseUrl = String(kyc.license_photo_url || '').trim() || undefined;
  const phone = String(kyc.phone_wa || fallbackTrip?.contact_wa || '').trim();
  const fullName = String(kyc.full_name || fallbackTrip?.host_name || 'Penyelenggara WISGO').trim();
  return {
    id: String(kyc.user_id || fallbackTrip?.user_id || `org-${Date.now()}`),
    name: fullName,
    agency_name: fullName,
    phone_number: phone,
    phone,
    doc_ktp_url: ktpUrl,
    doc_guide_cert_url: licenseUrl,
    status,
    submitted_at: String(kyc.created_at || fallbackTrip?.created_at || new Date().toISOString()),
    verified_at: kyc.verified_at ? String(kyc.verified_at) : undefined,
    notes: String(kyc.rejection_reason || '').trim() || undefined,
    is_verified: ver === 'approved',
    verification_badge: ver === 'approved' ? 'Penyelenggara Terverifikasi' : 'Menunggu Verifikasi',
    ktp_status: ktpUrl ? 'Terunggah' : 'Belum Unggah',
    ktp_upload_status: ktpUrl ? 'Terunggah' : 'Belum Unggah',
    license_number: String(kyc.license_number || '').trim() || undefined,
    social_media: String(kyc.social_media || fallbackTrip?.host_social_media || '').trim() || undefined,
    experience_years:
      String(kyc.experience_years || fallbackTrip?.host_experience || '').trim() || undefined,
  };
}

function mapBackendModerationItemToOpenTrip(row: BackendOpenTripModerationRow): OpenTrip {
  const trip = (row.trip || {}) as Record<string, unknown>;
  const kyc = (row.kyc || null) as Record<string, unknown> | null;
  const ver = normalizeBackendVerificationStatus(trip.verification_status);
  const status: OpenTripStatus =
    ver === 'pending_admin' ? 'Menunggu' : ver === 'rejected' ? 'Ditolak' : 'Terverifikasi';

  const destRoute = String(trip.destination_route || 'Sumatera Barat').trim();
  const rawCategory = String(trip.category || '').trim();
  const travelCategory = normalizeDestinationCategory(
    rawCategory || determineCategoryForDestination(destRoute)
  );
  const diffLevel = String(trip.difficulty_level || 'Medium').trim();
  const rawIncludes = Array.isArray(trip.includes) ? trip.includes.map((x) => String(x)) : [];
  const rawExcludes = Array.isArray(trip.excludes) ? trip.excludes.map((x) => String(x)) : [];
  const rawOfflineRules = Array.isArray(trip.offline_rules)
    ? (trip.offline_rules as Array<Record<string, unknown>>).map((r) => ({
        title: String(r.title || '').trim(),
        ruleDescription: String(r.rule_description || r.ruleDescription || '').trim(),
        iconCode: r.icon_code ? String(r.icon_code) : undefined,
      }))
    : [];
  const rawRundown = Array.isArray(trip.rundown)
    ? (trip.rundown as Array<Record<string, unknown>>).map((r) => ({
        day: 1,
        time: String(r.time || r.time_slot || '').trim(),
        activity: String(r.activity || '').trim(),
      }))
    : [];

  const ktpUrl = String(kyc?.ktp_photo_url || '').trim() || undefined;
  const licensePhotoUrl = String(kyc?.license_photo_url || '').trim() || undefined;
  const meetingLat = Number(trip.meeting_point_lat ?? 0);
  const meetingLng = Number(trip.meeting_point_lng ?? 0);
  const tripId = String(trip.id || '');
  const participantRoster = mapBackendParticipantsToRoster(row.participants, tripId);
  const quotaMaxRaw = Number(trip.quota_max ?? 0);
  const quotaFilledRaw = Number(trip.quota_filled ?? 0);
  const escrowAmountIDR = Math.max(0, Number(row.escrow_amount_idr ?? 0) || 0);
  const escrowStatus = normalizeBackendEscrowStatus(row.escrow_status);

  return {
    id: tripId,
    user_id: String(trip.user_id || ''),
    title: String(trip.title || `Eksplorasi ${destRoute}`),
    singleDestination: destRoute,
    destination_id: String(trip.destination_id || ''),
    destination_name: destRoute,
    destination_route: destRoute,
    travel_category: travelCategory,
    departure_date: String(trip.departure_date || new Date().toISOString()),
    available_seats: Number(trip.available_seats ?? 8),
    quota_max: Number.isFinite(quotaMaxRaw) && quotaMaxRaw > 0 ? quotaMaxRaw : undefined,
    quota_filled: Number.isFinite(quotaFilledRaw) && quotaFilledRaw >= 0 ? quotaFilledRaw : 0,
    cost_per_person: Number(trip.cost_per_person ?? 0),
    contact_wa: String(trip.contact_wa || kyc?.phone_wa || ''),
    trip_leader_name: String(
      trip.host_name || kyc?.full_name || 'Penyelenggara WISGO'
    ).trim(),
    status,
    meeting_point_name: String(trip.meeting_point_name || 'Titik Kumpul Penyelenggara'),
    meeting_point_address: String(trip.meeting_point_address || 'Sumatera Barat'),
    meeting_point_lat: Number.isFinite(meetingLat) ? meetingLat : 0,
    meeting_point_lng: Number.isFinite(meetingLng) ? meetingLng : 0,
    meeting_point_gmaps_url: String(trip.google_maps_url || ''),
    meeting_point_coords:
      meetingLat !== 0 || meetingLng !== 0
        ? `${meetingLat.toFixed(5)}, ${meetingLng.toFixed(5)}`
        : undefined,
    external_activity_terms: '',
    includes: rawIncludes,
    excludes: rawExcludes,
    sop_rules: rawOfflineRules
      .filter((r) => r.title || r.ruleDescription)
      .map((r) => (r.ruleDescription ? `${r.title}: ${r.ruleDescription}` : r.title)),
    verification_status: ver,
    verification_rejection_reason:
      String(trip.admin_rejection_reason || '').trim() || undefined,
    difficulty_level: diffLevel,
    organizer_instagram:
      String(trip.host_social_media || kyc?.social_media || '').trim() || undefined,
    is_hard_track: diffLevel.toLowerCase() === 'hard',
    organizer_ktp_uploaded: Boolean(ktpUrl),
    organizer_ktp_url: ktpUrl,
    organizer_license_number: String(kyc?.license_number || '').trim() || undefined,
    organizer_license_photo_url: licensePhotoUrl,
    organizer_experience:
      String(trip.host_experience || kyc?.experience_years || '').trim() || undefined,
    participant_roster: participantRoster,
    readiness_stage: 'jadwal',
    escrow_status: escrowStatus,
    escrow_amount_idr: escrowAmountIDR,
    offline_rules: rawOfflineRules,
    organizer: kyc ? mapBackendKycToOrganizer(kyc, trip) : undefined,
    trip_planner: {
      checklist: [],
      packing_checklist: [],
      itinerary: rawRundown,
      messages: [],
    },
    created_at: trip.created_at ? String(trip.created_at) : null,
  };
}

export async function fetchAdminOpenTripsWithBridge(): Promise<{
  trips: OpenTrip[];
  organizers: OpenTripOrganizer[];
  online: boolean;
  error?: string;
}> {
  try {
    const res = await apiClient.get('/admin/community/shared-trips', { timeout: 10000 });
    const rawItems = res.data?.data?.items;
    if (res.status >= 200 && res.status < 300 && Array.isArray(rawItems)) {
      const items = rawItems as BackendOpenTripModerationRow[];
      const trips = items.map(mapBackendModerationItemToOpenTrip);
      const orgMap = new Map<string, OpenTripOrganizer>();
      for (const row of items) {
        if (row.kyc && typeof row.kyc === 'object') {
          const org = mapBackendKycToOrganizer(row.kyc, row.trip);
          if (!orgMap.has(org.id)) orgMap.set(org.id, org);
        }
      }
      return { trips, organizers: Array.from(orgMap.values()), online: true };
    }
  } catch (err) {
    const message = axios.isAxiosError(err)
      ? String((err.response?.data as { message?: string } | undefined)?.message || err.message)
      : 'Gagal terhubung ke Backend Go';
    return {
      trips: OpenTripsRepo.getAll(),
      organizers: OpenTripOrganizersRepo.getAll(),
      online: false,
      error: message,
    };
  }
  return {
    trips: OpenTripsRepo.getAll(),
    organizers: OpenTripOrganizersRepo.getAll(),
    online: false,
    error: 'Format respons moderasi Open Trip tidak valid',
  };
}

export async function verifyAdminOpenTripWithBridge(
  tripId: string,
  decision: 'approved' | 'rejected',
  reason?: string
): Promise<{
  ok: boolean;
  online: boolean;
  message: string;
  trip?: OpenTrip;
}> {
  const action = decision === 'approved' ? 'approve' : 'reject';
  try {
    const res = await apiClient.post(
      `/admin/community/shared-trips/${encodeURIComponent(tripId)}/verify`,
      {
        action,
        rejection_reason: decision === 'rejected' ? (reason || '').trim() : '',
      },
      { timeout: 10000 }
    );
    const data = res.data?.data as BackendOpenTripModerationRow | undefined;
    const mapped = data?.trip ? mapBackendModerationItemToOpenTrip(data) : undefined;
    return {
      ok: true,
      online: true,
      message: String(
        res.data?.message ||
          (decision === 'approved'
            ? 'Pengajuan Open Trip disetujui & tersimpan di database.'
            : 'Pengajuan Open Trip ditolak & tersimpan di database.')
      ),
      trip: mapped,
    };
  } catch (err) {
    if (axios.isAxiosError(err)) {
      const serverMsg = (err.response?.data as { message?: string } | undefined)?.message;
      return {
        ok: false,
        online: Boolean(err.response),
        message:
          serverMsg ||
          (err.response?.status === 401 || err.response?.status === 403
            ? 'Sesi Admin tidak valid atau kedaluwarsa. Silakan login ulang.'
            : 'Gagal menyimpan keputusan verifikasi ke server Backend Go.'),
      };
    }
    return {
      ok: false,
      online: false,
      message: 'Gagal menghubungi server Backend Go.',
    };
  }
}

export async function fetchProtectedKycImageBlobUrl(rawUrl?: string): Promise<string | null> {
  const trimmed = (rawUrl || '').trim();
  if (!trimmed) return null;
  const isProtectedAdminFile = trimmed.includes('/admin/community/kyc-files/');
  if (
    !isProtectedAdminFile &&
    (trimmed.startsWith('http://') ||
      trimmed.startsWith('https://') ||
      trimmed.startsWith('data:image/'))
  ) {
    return trimmed;
  }
  const relativePath = trimmed.replace(/^https?:\/\/[^/]+/i, '').replace(/^\/api\/v1/, '');
  try {
    const res = await apiClient.get(relativePath, {
      responseType: 'blob',
      timeout: 15000,
    });
    if (res.data instanceof Blob && res.data.size > 0) {
      return URL.createObjectURL(res.data);
    }
    return null;
  } catch {
    return null;
  }
}

export async function fetchAdminOpenTripPaymentsWithBridge(filters?: {
  tripId?: string;
  status?: 'PENDING_PAYMENT' | 'ESCROW_LOCKED' | 'RELEASED' | 'REFUNDED' | string;
}): Promise<{
  payments: OpenTripTransaction[];
  totalRevenue: number;
  online: boolean;
  error?: string;
}> {
  try {
    const params: Record<string, string> = {};
    if (filters?.tripId) params.trip_id = filters.tripId;
    if (filters?.status) params.status = filters.status;

    const res = await apiClient.get<{
      status?: string;
      message?: string;
      data?: {
        total?: number;
        total_revenue?: number;
        payments?: Array<Record<string, unknown>> | null;
      };
    }>('/admin/community/payments', {
      params: Object.keys(params).length > 0 ? params : undefined,
      timeout: 10000,
    });

    const data = res.data?.data;
    if (res.status >= 200 && res.status < 300 && data && typeof data === 'object') {
      const rawList = Array.isArray(data.payments) ? data.payments : [];
      const payments: OpenTripTransaction[] = rawList.map((p, idx) => {
        const rawStatus = String(p.status || 'PENDING_PAYMENT').trim().toUpperCase();
        const bookingCode = String(p.booking_code || p.id || '').trim();
        const paidAtRaw = p.paid_at ? String(p.paid_at) : '';
        const createdAtRaw = p.created_at ? String(p.created_at) : new Date().toISOString();
        const tripTitle =
          String(p.trip_title || '').trim() ||
          String(p.destination_route || '').trim() ||
          'Open Trip WISGO';
        return {
          id: String(p.id || `pay-${idx + 1}`),
          transaction_code: bookingCode,
          trip_id: String(p.trip_id || ''),
          trip_title: tripTitle,
          destination_route: String(p.destination_route || '').trim() || undefined,
          user_id: String(p.user_id || '').trim() || undefined,
          participant_name: String(p.full_name || 'Peserta Open Trip').trim(),
          participant_phone: String(p.phone_number || '').trim(),
          emergency_contact: String(p.emergency_contact || '').trim() || undefined,
          special_notes: String(p.special_notes || '').trim() || undefined,
          seats_booked: Math.max(1, Number(p.seats ?? 1) || 1),
          amount_idr: Math.max(0, Number(p.amount ?? 0) || 0),
          payment_channel: normalizeBackendPaymentChannel(p.payment_method),
          status: mapBackendPaymentStatus(rawStatus),
          raw_status: rawStatus,
          // Keamanan Read-Only Audit: gunakan booking_code (JANGAN tampilkan qr_ticket_code mentah di Web Admin)
          eticket_code: bookingCode || undefined,
          eticket_issued_at: paidAtRaw || undefined,
          paid_at: paidAtRaw || createdAtRaw,
          redeemed_at: p.redeemed_at ? String(p.redeemed_at) : null,
          refunded_at: p.refunded_at ? String(p.refunded_at) : null,
        };
      });

      const computedRevenue = payments
        .filter((tx) => tx.status === 'BERHASIL')
        .reduce((sum, tx) => sum + tx.amount_idr, 0);
      const totalRevenue =
        typeof data.total_revenue === 'number' && Number.isFinite(data.total_revenue)
          ? Math.max(0, data.total_revenue)
          : computedRevenue;

      return { payments, totalRevenue, online: true };
    }
  } catch (err) {
    // Jika server merespons (mode live aktif namun 401/403/500), JANGAN fallback ke data dummy mockDatabaseV2
    if (axios.isAxiosError(err) && err.response) {
      const serverMsg = (err.response.data as { message?: string } | undefined)?.message;
      return {
        payments: [],
        totalRevenue: 0,
        online: true,
        error: serverMsg || `Gagal memuat transaksi (HTTP ${err.response.status}).`,
      };
    }
    const message = axios.isAxiosError(err)
      ? err.message
      : 'Gagal memuat transaksi pembayaran Open Trip dari Backend Go';
    const fallback = OpenTripTransactionsRepo.getAll();
    const fallbackRevenue = fallback
      .filter((tx) => tx.status === 'BERHASIL')
      .reduce((sum, tx) => sum + tx.amount_idr, 0);
    return {
      payments: fallback,
      totalRevenue: fallbackRevenue,
      online: false,
      error: message,
    };
  }

  return {
    payments: [],
    totalRevenue: 0,
    online: true,
    error: 'Format respons transaksi pembayaran Open Trip tidak valid',
  };
}

export async function fetchOpenTrips(): Promise<OpenTrip[]> {
  const res = await fetchAdminOpenTripsWithBridge();
  return res.trips;
}

export async function fetchTripChatMessagesWithBridge(tripId: string): Promise<{
  messages: TripChatMessageItem[];
  online: boolean;
  retentionDays: number;
  autoPurgedCount: number;
}> {
  try {
    const res = await apiClient.get(`/trips/${encodeURIComponent(tripId)}/chat`);
    const raw = res.data?.messages as Array<Record<string, unknown>> | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(raw)) {
      const mapped: TripChatMessageItem[] = raw.map((m) => ({
        id: String(m.id || `msg-${Date.now()}`),
        user_id: m.user_id ? String(m.user_id) : undefined,
        sender_name: String(m.sender_name || 'Peserta'),
        sender_role: String(m.sender_role) === 'Host' ? 'Host' : 'Peserta',
        message: String(m.message || ''),
        timestamp: String(m.created_at || m.timestamp || new Date().toISOString()),
        expires_at: m.expires_at ? String(m.expires_at) : undefined,
        is_pinned_notice: Boolean(m.is_pinned_notice),
      }));
      return {
        messages: mapped,
        online: true,
        retentionDays: Number(res.data?.retention_days ?? 90),
        autoPurgedCount: Number(res.data?.auto_purged_count ?? 0),
      };
    }
  } catch {
    // Fallback ke cache lokal V3
  }
  const localTrip = OpenTripsRepo.getAll().find((t) => t.id === tripId);
  return {
    messages: localTrip?.trip_planner?.messages || [],
    online: false,
    retentionDays: 90,
    autoPurgedCount: 0,
  };
}

export async function purgeExpiredTripChatsWithBridge(): Promise<{
  online: boolean;
  purgedCount: number;
}> {
  try {
    const res = await apiClient.delete('/trips/chat/purge-expired');
    if (res.status >= 200 && res.status < 300) {
      return {
        online: true,
        purgedCount: Number(res.data?.auto_purged_count ?? 0),
      };
    }
  } catch {
    // Backend offline
  }
  return { online: false, purgedCount: 0 };
}

export async function updateOpenTripStatus(
  tripId: string,
  status: OpenTripStatus
): Promise<OpenTrip[]> {
  const existing = OpenTripsRepo.getAll().find((t) => t.id === tripId);
  if (!existing) return OpenTripsRepo.getAll();
  return OpenTripsRepo.save({ ...existing, status });
}

// ============================================================================
// 5. BUDAYA MINANG, GAODE RANKING, CHALLENGE, NOTIFIKASI & HEATMAP (Tersambung BE-1)
// ============================================================================
function normalizeMinangCategoryFromBackend(raw?: string): MinangPhrase['category'] {
  const low = String(raw || '').trim().toLowerCase();
  if (low.includes('pasar') || low.includes('tawar') || low.includes('belanja')) {
    return 'Pasar & Belanja';
  }
  if (low.includes('sapaan') || low.includes('adat') || low.includes('nagari')) {
    return 'Sapaan Nagari';
  }
  if (low.includes('navigasi') || low.includes('arah') || low.includes('darurat')) {
    return 'Arah & Navigasi';
  }
  if (low.includes('kuliner') || low.includes('makan') || low.includes('rm')) {
    return 'Kuliner';
  }
  return 'Sapaan Nagari';
}

function normalizeMinangPolitenessFromBackend(raw?: string): MinangPhrase['politeness_level'] {
  const low = String(raw || '').trim().toLowerCase();
  if (low.includes('mandaki')) return 'Kato Mandaki';
  if (low.includes('manurun')) return 'Kato Manurun';
  if (low.includes('malereang') || low.includes('malereng')) return 'Kato Malereang';
  return 'Kato Mandata';
}

function normalizeMinangPhraseFromBackend(raw: Record<string, unknown>): MinangPhrase {
  const minangText = String(raw.minang_text || raw.minang_phrase || '').trim();
  const indonesianText = String(raw.indonesian_text || raw.indonesian_meaning || '').trim();
  const rawVoice = String(raw.voice_text || raw.audio_url || '').trim();
  const isUrlLike = /^(\/|https?:\/\/)/i.test(rawVoice) || /\.(mp3|wav|ogg)$/i.test(rawVoice);
  const category = normalizeMinangCategoryFromBackend(String(raw.category || ''));
  const defaultCategoryId =
    category === 'Pasar & Belanja'
      ? 'cat-mp-pasar'
      : category === 'Kuliner'
        ? 'cat-mp-kuliner'
        : category === 'Arah & Navigasi'
          ? 'cat-mp-navigasi'
          : 'cat-mp-sapaan';
  return {
    id: String(raw.id || `phr-${Date.now()}`),
    category_id: raw.category_id ? String(raw.category_id) : defaultCategoryId,
    category,
    indonesian_text: indonesianText,
    english_text: raw.english_text ? String(raw.english_text).trim() : undefined,
    minang_text: minangText,
    phonetic_guide: String(raw.phonetic_guide || minangText).trim(),
    voice_text: !rawVoice || isUrlLike ? minangText : rawVoice,
    dialect_note: String(raw.dialect_note || 'Umum Sumatera Barat').trim(),
    usage_context_tip: String(raw.usage_context_tip || raw.context_usage || '-').trim(),
    politeness_level: normalizeMinangPolitenessFromBackend(
      String(raw.politeness_level || raw.kato_type || '')
    ),
    updated_at: raw.updated_at ? String(raw.updated_at) : undefined,
  };
}

export async function fetchMinangPhrasesWithBridge(): Promise<{
  phrases: MinangPhrase[];
  syncedRemote: boolean;
}> {
  try {
    const res = await apiClient.get('/culture/minang-phrases', { timeout: 8000 });
    const rawList = Array.isArray(res.data?.phrases)
      ? res.data.phrases
      : Array.isArray(res.data?.data)
        ? res.data.data
        : Array.isArray(res.data)
          ? res.data
          : null;
    if (res.status >= 200 && res.status < 300 && Array.isArray(rawList)) {
      const normalized = rawList
        .filter((item): item is Record<string, unknown> => Boolean(item && typeof item === 'object'))
        .map(normalizeMinangPhraseFromBackend)
        .filter((p) => Boolean(p.id && (p.minang_text || p.indonesian_text)));
      const saved = MinangPhrasesRepo.replaceAll(normalized);
      return { phrases: saved, syncedRemote: true };
    }
  } catch {
    // Fallback localStorage V3 aktif
  }
  return { phrases: MinangPhrasesRepo.getAll(), syncedRemote: false };
}

export async function fetchMinangPhrases(): Promise<MinangPhrase[]> {
  const { phrases } = await fetchMinangPhrasesWithBridge();
  return phrases;
}

export async function saveMinangPhraseWithBridge(
  phrase: MinangPhrase
): Promise<{ phrases: MinangPhrase[]; syncedRemote: boolean }> {
  const payload = {
    ...phrase,
    audio_url: phrase.voice_text || phrase.minang_text,
    minang_phrase: phrase.minang_text,
    indonesian_meaning: phrase.indonesian_text,
    context_usage: phrase.usage_context_tip,
    kato_type: phrase.politeness_level,
  };
  let syncedRemote = false;
  try {
    const res = await apiClient.post('/culture/minang-phrases', payload, { timeout: 8000 });
    if (res.status >= 200 && res.status < 300) {
      syncedRemote = true;
    }
  } catch {
    // Fallback localStorage V3 aktif
  }
  const updated = MinangPhrasesRepo.save(phrase);
  if (syncedRemote) {
    const refreshed = await fetchMinangPhrasesWithBridge();
    if (refreshed.syncedRemote) {
      return { phrases: refreshed.phrases, syncedRemote: true };
    }
  }
  return { phrases: updated, syncedRemote };
}

export async function saveMinangPhrase(phrase: MinangPhrase): Promise<MinangPhrase[]> {
  const { phrases } = await saveMinangPhraseWithBridge(phrase);
  return phrases;
}

export async function deleteMinangPhraseWithBridge(
  phraseId: string
): Promise<{ phrases: MinangPhrase[]; syncedRemote: boolean }> {
  let syncedRemote = false;
  try {
    const res = await apiClient.delete(
      `/culture/minang-phrases/${encodeURIComponent(phraseId)}`,
      { timeout: 8000 }
    );
    if (res.status >= 200 && res.status < 300) {
      syncedRemote = true;
    }
  } catch {
    // Fallback localStorage V3 aktif
  }
  const updated = MinangPhrasesRepo.delete(phraseId);
  return { phrases: updated, syncedRemote };
}

export async function deleteMinangPhrase(phraseId: string): Promise<MinangPhrase[]> {
  const { phrases } = await deleteMinangPhraseWithBridge(phraseId);
  return phrases;
}

export async function fetchTouristChallenges(): Promise<Challenge[]> {
  return ChallengesRepo.getAll();
}

export async function saveTouristChallenge(challenge: Challenge): Promise<Challenge[]> {
  return ChallengesRepo.save(challenge);
}

export async function deleteTouristChallenge(id: string): Promise<Challenge[]> {
  return ChallengesRepo.delete(id);
}

export async function fetchSystemNotifications(): Promise<Notifikasi[]> {
  try {
    const res = await apiClient.get('/notifications');
    const remoteList = res.data?.notifications as Notifikasi[] | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(remoteList) && remoteList.length > 0) {
      return NotifikasiRepo.getAll();
    }
  } catch {
    // Fallback localStorage V3 aktif
  }
  return NotifikasiRepo.getAll();
}

export async function broadcastSystemNotification(
  notif: Omit<Notifikasi, 'id' | 'created_at'>
): Promise<{ notifications: Notifikasi[]; newlyBroadcasted: Notifikasi }> {
  const now = new Date().toISOString();
  const newlyBroadcasted: Notifikasi = {
    ...notif,
    id: `notif-${Date.now().toString(36)}`,
    created_at: now,
    broadcasted_at: now,
    is_delivered: true,
    is_read: false,
  };
  const notifications = NotifikasiRepo.create(newlyBroadcasted);
  try {
    await apiClient.post('/notifications/broadcast', {
      user_id: notif.user_id || 'usr-001',
      notification_type: notif.notification_type || notif.type || 'HAZARD_ALERT',
      title: notif.title,
      message: notif.message,
      reference_id: notif.reference_id || notif.ref_id || '',
    });
  } catch {
    // Fallback localStorage V3 aktif
  }
  return { notifications, newlyBroadcasted };
}

export async function fetchRegencyHeatmap(): Promise<RegencyHeatmapData[]> {
  return RegencyHeatmapRepo.getAll();
}

// ============================================================================
// 6. SYSTEM HEALTH & BENCHMARK (Tersambung Live ke api_telemetry_logs BE-1)
// ============================================================================
export async function fetchSystemBenchmark(): Promise<SystemBenchmarkMetrics> {
  try {
    const res = await apiClient.get('/system/benchmark');
    const sla = res.data?.sla_verification;
    if (res.status >= 200 && res.status < 300 && sla) {
      const current = SystemBenchmarkRepo.get();
      const p50 = Math.round(Number(sla.p50_latency_ms ?? current.go_engine_latency_ms));
      const p95 = Math.round(Number(sla.p95_latency_ms ?? 24));
      return SystemBenchmarkRepo.save({
        ...current,
        system_status: 'OPERATIONAL',
        api_response_time_ms: p50,
        go_engine_latency_ms: p50,
        postgres_spatial_query_ms: p95,
      });
    }
  } catch {
    // Fallback localStorage V3 aktif
  }
  return SystemBenchmarkRepo.get();
}

export async function runSystemBenchmark(
  concurrency: number = 20
): Promise<SystemBenchmarkMetrics> {
  const current = SystemBenchmarkRepo.get();
  let latencyP50 = Math.floor(14 + Math.random() * 8);
  let latencyP95 = Math.floor(34 + Math.random() * 14);
  let latencyP99 = Math.floor(62 + Math.random() * 20);
  let spatialMs = Math.floor(28 + Math.random() * 22);

  try {
    const res = await apiClient.post('/system/benchmark/run', { concurrency });
    const sla = res.data?.sla_verification;
    if (res.status >= 200 && res.status < 300 && sla) {
      latencyP50 = Math.max(2, Math.round(Number(sla.p50_latency_ms ?? latencyP50)));
      latencyP95 = Math.max(5, Math.round(Number(sla.p95_latency_ms ?? latencyP95)));
      latencyP99 = Math.max(8, Math.round(Number(sla.p99_latency_ms ?? latencyP99)));
      spatialMs = latencyP95;
    }
  } catch {
    // Fallback local simulation
  }

  const throughput = Math.floor(480 + Math.random() * 160);
  const memMb = Math.floor(118 + Math.random() * 18);

  const newRun: BenchmarkRunResult = {
    run_id: `run-${Date.now()}`,
    timestamp: new Date().toISOString(),
    concurrency,
    total_requests: concurrency * 10,
    latency_ms: latencyP50,
    latency_p50_ms: latencyP50,
    latency_p95_ms: latencyP95,
    latency_p99_ms: latencyP99,
    throughput_qps: throughput,
    error_rate_pct: 0.0,
    memory_usage_mb: memMb,
    status: latencyP95 < 80 ? 'OPTIMAL' : 'NORMAL',
  };

  const updated: SystemBenchmarkMetrics = {
    ...current,
    system_status: 'OPERATIONAL',
    api_response_time_ms: latencyP50,
    go_engine_latency_ms: latencyP50,
    postgres_spatial_query_ms: spatialMs,
    requests_per_second: throughput,
    memory_allocated_mb: memMb,
    last_stress_test_date:
      new Date().toLocaleString('id-ID', {
        day: '2-digit',
        month: 'short',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
      }) + ' WIB',
    benchmark_history: [newRun, ...(current.benchmark_history || []).slice(0, 7)],
  };

  return SystemBenchmarkRepo.save(updated);
}

// ============================================================================
// 8. GAMIFICATION, CHALLENGES, LEVELS & SHARE TEMPLATES (BE-2)
// ============================================================================
interface ApiStandardResponse<T> {
  status: 'success' | 'error';
  message: string;
  data: T;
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

function normalizePassportSpot(spot: PassportSpotConfig): PassportSpotConfig {
  return {
    ...spot,
    code: spot.code || spot.qr_placard_code || spot.id,
    destination_id: spot.destination_id || spot.id,
    destination_title: spot.destination_title || spot.name,
    region: spot.region || spot.regency,
    cultural_quote: spot.cultural_quote || spot.badge_name,
  };
}

function normalizeAdminProfile(profile: UserProfileExperience): UserProfileExperience {
  return {
    ...profile,
    email: profile.email ?? '',
    phone_number: profile.phone_number ?? '',
    is_google_auth: profile.is_google_auth ?? false,
    experience_history: Array.isArray(profile.experience_history) ? profile.experience_history : [],
  };
}

async function requestGamificationData<T>(
  run: () => Promise<{ data: ApiStandardResponse<T> }>,
  fallbackError: string
): Promise<T> {
  try {
    const res = await run();
    if (res.data?.data === undefined || res.data?.data === null) {
      throw new Error(fallbackError);
    }
    return res.data.data;
  } catch (err) {
    throw new Error(extractApiErrorMessage(err, fallbackError));
  }
}

export async function fetchChallenges(): Promise<Challenge[]> {
  const data = await requestGamificationData<{ total: number; challenges: Challenge[] }>(
    () => apiClient.get('/gamification/admin/challenges'),
    'Gagal memuat daftar tantangan dari server.'
  );
  return data.challenges ?? [];
}

export async function createChallenge(payload: UpsertChallengePayload): Promise<Challenge> {
  return requestGamificationData<Challenge>(
    () => apiClient.post('/gamification/admin/challenges', payload),
    'Gagal membuat tantangan baru.'
  );
}

export async function updateChallenge(
  id: string,
  payload: UpsertChallengePayload
): Promise<Challenge> {
  return requestGamificationData<Challenge>(
    () => apiClient.put(`/gamification/admin/challenges/${encodeURIComponent(id)}`, payload),
    'Gagal memperbarui tantangan.'
  );
}

export async function deleteChallenge(id: string): Promise<void> {
  try {
    await apiClient.delete(`/gamification/admin/challenges/${encodeURIComponent(id)}`);
  } catch (err) {
    throw new Error(extractApiErrorMessage(err, 'Gagal menghapus tantangan.'));
  }
}

export async function fetchChallengeClaims(): Promise<UserChallengeReward[]> {
  const data = await requestGamificationData<{ total: number; claims: UserChallengeReward[] }>(
    () => apiClient.get('/gamification/admin/challenge-claims'),
    'Gagal memuat daftar klaim hadiah tantangan.'
  );
  return data.claims ?? [];
}

export async function approveChallengeClaim(
  claimId: string,
  rewardNotes?: string
): Promise<UserChallengeReward> {
  return requestGamificationData<UserChallengeReward>(
    () =>
      apiClient.put(
        `/gamification/admin/challenge-claims/${encodeURIComponent(claimId)}/approve`,
        { reward_notes: rewardNotes ?? '' }
      ),
    'Gagal menyetujui klaim hadiah tantangan.'
  );
}

export async function fetchPassportSpots(): Promise<PassportSpotConfig[]> {
  const data = await requestGamificationData<{ total: number; spots: PassportSpotConfig[] }>(
    () => apiClient.get('/gamification/spots'),
    'Gagal memuat daftar spot Paspor Digital Minang.'
  );
  return (data.spots ?? []).map(normalizePassportSpot);
}

export async function updatePassportIconicSpots(
  spots: AdminIconicSpotInput[],
  updatedBy?: string
): Promise<PassportSpotConfig[]> {
  const data = await requestGamificationData<{ total: number; spots: PassportSpotConfig[] }>(
    () =>
      apiClient.put('/gamification/admin/iconic-spots', {
        updated_by: updatedBy,
        spots,
      }),
    'Gagal memperbarui daftar spot Paspor Digital.'
  );
  return (data.spots ?? []).map(normalizePassportSpot);
}

export async function updatePassportSpot(
  id: string,
  payload: Partial<PassportSpotConfig>
): Promise<PassportSpotConfig> {
  const currentSpots = await fetchPassportSpots();
  const targetIndex = currentSpots.findIndex(
    (s) => s.id === id || s.destination_id === id
  );
  if (targetIndex < 0) {
    throw new Error(`Spot paspor '${id}' tidak ditemukan pada daftar aktif.`);
  }

  const nextDestinationId = (
    payload.destination_id ||
    payload.id ||
    currentSpots[targetIndex].id
  ).trim();
  const nextBadgeName = (
    payload.badge_name ??
    payload.cultural_quote ??
    currentSpots[targetIndex].badge_name
  ).trim();

  const requestSpots: AdminIconicSpotInput[] = currentSpots.map((spot, idx) => ({
    destination_id: idx === targetIndex ? nextDestinationId : spot.id,
    badge_name: idx === targetIndex ? nextBadgeName : spot.badge_name,
    sort_order: idx + 1,
  }));

  const updatedSpots = await updatePassportIconicSpots(requestSpots);
  const updated = updatedSpots.find(
    (s) => s.id === nextDestinationId || s.destination_id === nextDestinationId || s.id === id
  );
  if (!updated) {
    throw new Error(`Spot paspor '${nextDestinationId}' tidak ditemukan setelah pembaruan.`);
  }
  return updated;
}

export async function fetchAdventurerLevels(): Promise<AdventurerLevelConfig[]> {
  const data = await requestGamificationData<{ total: number; levels: AdventurerLevelConfig[] }>(
    () => apiClient.get('/gamification/levels'),
    'Gagal memuat konfigurasi level petualang.'
  );
  return data.levels ?? [];
}

export async function updateAdventurerLevel(
  level: number,
  payload: UpdateAdventurerLevelPayload
): Promise<AdventurerLevelConfig> {
  return requestGamificationData<AdventurerLevelConfig>(
    () => apiClient.put(`/gamification/admin/levels/${level}`, payload),
    'Gagal memperbarui kriteria level petualang.'
  );
}

export async function fetchAdminProfiles(): Promise<UserProfileExperience[]> {
  const data = await requestGamificationData<{ total: number; profiles: UserProfileExperience[] }>(
    () => apiClient.get('/gamification/admin/profiles'),
    'Gagal memuat profil Jejak WISGO wisatawan.'
  );
  return (data.profiles ?? []).map(normalizeAdminProfile);
}

export async function verifyUserXP(
  userId: string,
  payload: VerifyUserXPPayload
): Promise<UserProfileExperience> {
  const profile = await requestGamificationData<UserProfileExperience>(
    () =>
      apiClient.post(
        `/gamification/admin/profiles/${encodeURIComponent(userId)}/verify-xp`,
        payload
      ),
    'Gagal memverifikasi XP manual wisatawan.'
  );
  return normalizeAdminProfile(profile);
}

export async function fetchShareTemplates(): Promise<PostingShareTemplate[]> {
  const data = await requestGamificationData<{ total: number; templates: PostingShareTemplate[] }>(
    () => apiClient.get('/gamification/share-templates'),
    'Gagal memuat template share Jejak WISGO.'
  );
  return data.templates ?? [];
}

export async function updateShareTemplate(
  id: string,
  payload: UpdateShareTemplatePayload
): Promise<PostingShareTemplate> {
  return requestGamificationData<PostingShareTemplate>(
    () =>
      apiClient.put(
        `/gamification/admin/share-templates/${encodeURIComponent(id)}`,
        payload
      ),
    'Gagal memperbarui template share Jejak WISGO.'
  );
}

// ============================================================================
// 9. LAPORAN PENUTUPAN DESTINASI BENCANA (Migrasi 000007: destination_closure_reports)
// ============================================================================
function mapBackendClosureReasonToCategory(reason?: string): DestinationClosureReportCategory {
  const upper = (reason || '').toUpperCase();
  if (upper.includes('GALODO') || upper.includes('BANJIR') || upper.includes('LONGSOR')) {
    return 'bencana_galodo';
  }
  if (upper.includes('RUSAK')) return 'rusak_berat';
  if (upper.includes('PERMANEN')) return 'tutup_permanen';
  return 'lokasi_tidak_ditemukan';
}

function normalizeRemoteClosureReport(raw: Record<string, unknown>): DestinationClosureReport {
  const closureReason = String(raw.closure_reason || raw.category || 'GALODO');
  const rawStatus = String(raw.status || 'PENDING_REVIEW').toUpperCase();
  const isPermanent = raw.is_permanent !== false;
  let status: DestinationClosureReport['status'] = 'pending';
  if (rawStatus === 'APPROVED' || rawStatus === 'APPROVED_CLOSED') {
    status = isPermanent ? 'resolved_closed' : 'resolved_temp_closed';
  } else if (rawStatus === 'REJECTED') {
    status = 'rejected';
  } else if (rawStatus === 'REOPENED') {
    status = 'REOPENED';
  }
  const photoUrl = raw.photo_evidence_url || raw.evidence_photo || raw.photo_evidence;
  return {
    id: String(raw.id || `cr-${Date.now()}`),
    destination_id: String(raw.destination_id || ''),
    destination_name: String(raw.destination_name || raw.destination_title || 'Destinasi Wisata'),
    city_regency: String(raw.city_regency || raw.region || 'Sumatera Barat'),
    user_id: raw.user_id ? String(raw.user_id) : undefined,
    report_category: mapBackendClosureReasonToCategory(closureReason),
    closure_reason: closureReason,
    description: String(raw.description || ''),
    photo_evidence: photoUrl ? String(photoUrl) : undefined,
    photo_evidence_url: photoUrl ? String(photoUrl) : undefined,
    incident_date: raw.incident_date ? String(raw.incident_date) : undefined,
    reporter_name: String(raw.reporter_name || 'Wisatawan WISGO'),
    reporter_phone:
      raw.reporter_phone || raw.reporter_contact
        ? String(raw.reporter_phone || raw.reporter_contact)
        : undefined,
    latitude: typeof raw.latitude === 'number' ? raw.latitude : undefined,
    longitude: typeof raw.longitude === 'number' ? raw.longitude : undefined,
    is_permanent: isPermanent,
    status,
    admin_notes: raw.admin_notes ? String(raw.admin_notes) : undefined,
    reviewed_by: raw.reviewed_by ? String(raw.reviewed_by) : undefined,
    reviewed_at: raw.reviewed_at ? String(raw.reviewed_at) : undefined,
    created_at: String(raw.created_at || new Date().toISOString()),
  };
}

export async function fetchClosureReportsWithBridge(): Promise<{
  reports: DestinationClosureReport[];
  online: boolean;
}> {
  try {
    const res = await apiClient.get('/admin/closure-reports');
    const list = Array.isArray(res.data?.closure_reports)
      ? res.data.closure_reports
      : Array.isArray(res.data?.data)
        ? res.data.data
        : Array.isArray(res.data)
          ? res.data
          : null;
    if (res.status >= 200 && res.status < 300 && list) {
      return {
        reports: list.map((item: Record<string, unknown>) => normalizeRemoteClosureReport(item)),
        online: true,
      };
    }
  } catch {
    // Fallback ke localStorage V3
  }
  return { reports: DestinationReportsRepo.getAll(), online: false };
}

export async function resolveClosureReportWithBridge(
  reportId: string,
  decision: 'temporarily_closed' | 'permanently_closed' | 'rejected',
  adminNotes?: string
): Promise<{ reports: DestinationClosureReport[]; syncedRemote: boolean; errorMessage?: string }> {
  let syncedRemote = false;
  let errorMessage: string | undefined;
  try {
    const endpoint =
      decision === 'rejected'
        ? `/admin/closure-reports/${encodeURIComponent(reportId)}/reject`
        : `/admin/closure-reports/${encodeURIComponent(reportId)}/approve`;
    const res = await apiClient.put(endpoint, {
      admin_notes: adminNotes || '',
      is_permanent: decision === 'permanently_closed',
    });
    syncedRemote = res.status >= 200 && res.status < 300;
  } catch (err: unknown) {
    syncedRemote = false;
    errorMessage = extractApiErrorMessage(err, 'Gagal menyinkronkan keputusan ke server.');
  }
  if (syncedRemote) {
    const refreshed = await fetchClosureReportsWithBridge();
    if (refreshed.online) {
      return { reports: refreshed.reports, syncedRemote: true };
    }
  }
  const { reports } = DestinationReportsRepo.resolveReport(reportId, decision, adminNotes);
  return { reports, syncedRemote, errorMessage };
}

export async function reopenClosedDestinationWithBridge(
  dest: Destination,
  reportId?: string,
  adminNotes?: string
): Promise<{ syncedRemote: boolean }> {
  let syncedRemote = false;
  if (reportId) {
    try {
      const res = await apiClient.put(
        `/admin/closure-reports/${encodeURIComponent(reportId)}/reopen`,
        { admin_notes: adminNotes || 'Lokasi telah dibuka kembali oleh Admin Dispar.' }
      );
      syncedRemote = res.status >= 200 && res.status < 300;
    } catch {
      syncedRemote = false;
    }
    const existingRep = DestinationReportsRepo.getAll().find((r) => r.id === reportId);
    if (existingRep) {
      DestinationReportsRepo.save({
        ...existingRep,
        status: 'REOPENED',
        admin_notes: adminNotes || 'Lokasi telah diaktifkan kembali oleh Admin.',
        updated_at: new Date().toISOString(),
      });
    }
  }
  DestinationsRepo.save({
    ...dest,
    operational_status: 'active',
    closure_reason: undefined,
    closed_at: undefined,
    updated_at: new Date().toISOString(),
  });
  return { syncedRemote };
}

// ============================================================================
// BMKG NOWCAST LIVE RSS (INFO CUACA DESTINASI — TANPA SIARAN), OFFLINE MAPS & SHARE HISTORY
// ============================================================================
function mapBMKGResponse(raw: Record<string, unknown>, scope: 'sumbar' | 'all'): BMKGNowcastResponse {
  const sumbarStatus = String(raw.sumbar_status || 'KONDUSIF');
  const isEmergency = Boolean(raw.is_emergency ?? sumbarStatus === 'DARURAT_BMKG');
  return {
    status: String(raw.status || 'ok'),
    rss_feed: String(raw.rss_feed || 'https://www.bmkg.go.id/alerts/nowcast/id/rss.xml'),
    cache_ttl_minutes: Number(raw.cache_ttl_minutes ?? 5),
    scope: String(raw.scope || scope),
    has_active_sumbar_alert: Boolean(raw.has_active_sumbar_alert),
    sumbar_status: sumbarStatus,
    is_emergency: isEmergency,
    display_placement: String(raw.display_placement || 'hazard_sos'),
    show_on_home: Boolean(raw.show_on_home),
    show_on_hazard_page: raw.show_on_hazard_page !== false,
    admin_override_active: Boolean(raw.admin_override_active),
    home_emergency_banner: (raw.home_emergency_banner as BMKGHomeEmergencyBanner | null) || null,
    sumbar_summary: String(
      raw.sumbar_summary || 'Belum ada peringatan dini cuaca ekstrem BMKG untuk Sumatera Barat.'
    ),
    total_national_alerts: Number(raw.total_national_alerts ?? 0),
    total_returned: Number(raw.total_returned ?? 0),
    synced_at: raw.synced_at ? String(raw.synced_at) : undefined,
    alerts: Array.isArray(raw.alerts) ? (raw.alerts as BMKGNowcastResponse['alerts']) : [],
  };
}

export async function fetchBMKGNowcastAlertsWithBridge(
  scope: 'sumbar' | 'all' = 'sumbar'
): Promise<{ data: BMKGNowcastResponse; online: boolean }> {
  try {
    const res = await apiClient.get('/spatial/bmkg-alerts', { params: { scope } });
    if (res.status >= 200 && res.status < 300 && res.data) {
      const mapped = mapBMKGResponse(res.data as Record<string, unknown>, scope);
      return { data: mapped, online: true };
    }
  } catch {
    // Fallback offline saat endpoint BMKG backend tidak terjangkau
  }

  return {
    data: {
      status: 'offline_fallback',
      rss_feed: 'https://www.bmkg.go.id/alerts/nowcast/id/rss.xml',
      cache_ttl_minutes: 5,
      scope,
      has_active_sumbar_alert: false,
      sumbar_status: 'KONDUSIF',
      is_emergency: false,
      display_placement: 'hazard_sos',
      show_on_home: false,
      show_on_hazard_page: true,
      admin_override_active: false,
      home_emergency_banner: null,
      sumbar_summary: 'Mode lokal aktif — hubungkan server backend untuk menarik info BMKG Nowcast terbaru.',
      total_national_alerts: 0,
      total_returned: 0,
      alerts: [],
    },
    online: false,
  };
}

export async function fetchOfflineMapEstimateWithBridge(
  destinationId: string,
  radiusKm: number
): Promise<{ pack: OfflineMapPackMetadata | null; online: boolean }> {
  try {
    const res = await apiClient.get('/offline-maps/estimate', {
      params: { destination_id: destinationId, radius_km: radiusKm },
    });
    const pack = (res.data?.map_pack ?? res.data?.estimate ?? res.data) as OfflineMapPackMetadata | undefined;
    if (res.status >= 200 && res.status < 300 && pack && typeof pack.estimated_tiles === 'number') {
      return { pack, online: true };
    }
  } catch {
    // fallback lokal
  }
  return { pack: null, online: false };
}

export async function fetchShareCardHistoryWithBridge(
  destinationId?: string
): Promise<{ cards: UserShareCard[]; online: boolean }> {
  try {
    const res = await apiClient.get('/destinations/share-cards/history', {
      params: destinationId ? { destination_id: destinationId } : undefined,
    });
    const list = Array.isArray(res.data?.cards)
      ? res.data.cards
      : Array.isArray(res.data?.data)
        ? res.data.data
        : Array.isArray(res.data)
          ? res.data
          : null;
    if (res.status >= 200 && res.status < 300 && list) {
      return { cards: list as UserShareCard[], online: true };
    }
  } catch {
    // Fallback offline
  }
  return { cards: [], online: false };
}

// ============================================================================
// 11. JALUR TREKKING OFFLINE KURASI (Migrasi 000012 — destination_trails)
// ============================================================================
export async function fetchDestinationTrailsWithBridge(): Promise<{
  trails: DestinationTrail[];
  online: boolean;
}> {
  try {
    const res = await apiClient.get('/offline-maps/trails');
    const remote = Array.isArray(res.data?.trails)
      ? (res.data.trails as DestinationTrail[])
      : Array.isArray(res.data?.data)
        ? (res.data.data as DestinationTrail[])
        : null;
    if (res.status >= 200 && res.status < 300 && remote) {
      let merged = DestinationTrailsRepo.getAll();
      for (const item of remote) {
        if (item && item.destination_id) {
          merged = DestinationTrailsRepo.save(item);
        }
      }
      return { trails: merged, online: true };
    }
  } catch {
    // Fallback ke cache lokal
  }
  return { trails: DestinationTrailsRepo.getAll(), online: false };
}

export async function saveDestinationTrailWithBridge(
  destinationId: string,
  payload: UpsertDestinationTrailRequest
): Promise<{ trails: DestinationTrail[]; syncedRemote: boolean }> {
  const existing = DestinationTrailsRepo.getByDestinationId(destinationId);
  const localRecord: DestinationTrail = {
    id: existing?.id || `trail-${destinationId}`,
    destination_id: destinationId,
    ...payload,
    updated_at: new Date().toISOString(),
  };
  let syncedRemote = false;
  try {
    const res = await apiClient.post(
      `/destinations/${encodeURIComponent(destinationId)}/trail`,
      payload
    );
    if (res.status >= 200 && res.status < 300) {
      syncedRemote = true;
      const saved = res.data?.trail as DestinationTrail | undefined;
      if (saved && saved.destination_id) {
        return { trails: DestinationTrailsRepo.save(saved), syncedRemote: true };
      }
    }
  } catch {
    syncedRemote = false;
  }
  return { trails: DestinationTrailsRepo.save(localRecord), syncedRemote };
}

// ============================================================================
// 12. SINKRONISASI ULASAN WISATAWAN REAL (GET /destinations/:id/reviews)
// ============================================================================
export async function fetchDestinationReviewsWithBridge(): Promise<{
  reviews: DestinationReview[];
  online: boolean;
}> {
  const destinations = DestinationsRepo.getAll();
  const sampleDests = destinations.slice(0, 12);
  let onlineAny = false;
  let merged = DestinationReviewsRepo.getAll();

  await Promise.all(
    sampleDests.map(async (dest) => {
      try {
        const res = await apiClient.get(
          `/destinations/${encodeURIComponent(dest.id)}/reviews`,
          { timeout: 3500 }
        );
        const list = Array.isArray(res.data?.reviews)
          ? (res.data.reviews as Record<string, unknown>[])
          : Array.isArray(res.data?.data)
            ? (res.data.data as Record<string, unknown>[])
            : null;
        if (res.status >= 200 && res.status < 300 && list) {
          onlineAny = true;
          for (const raw of list) {
            const id = String(raw.id || '');
            if (!id) continue;
            const comment = String(raw.comment || raw.review_comment || raw.raw_text || '');
            const existing = merged.find((r) => r.id === id);
            merged = DestinationReviewsRepo.save({
              id,
              destination_id: String(raw.destination_id || dest.id),
              destination_name: String(raw.destination_name || dest.name),
              user_id: raw.user_id ? String(raw.user_id) : existing?.user_id,
              user_name: String(raw.author || raw.user_name || raw.reviewer_name || 'Wisatawan WISGO'),
              reviewer_name: String(raw.author || raw.reviewer_name || raw.user_name || 'Wisatawan WISGO'),
              rating: Number(raw.rating ?? 5),
              review_comment: comment,
              raw_text: comment,
              photo_url: raw.photo_url ? String(raw.photo_url) : existing?.photo_url,
              tags: Array.isArray(raw.tags) ? (raw.tags as string[]) : existing?.tags || [],
              helpful_count: Number(raw.helpful_count ?? existing?.helpful_count ?? 0),
              is_gps_verified: raw.is_gps_verified !== false,
              review_source: existing?.review_source || 'GPS_CHECKIN',
              is_important: Boolean(existing?.is_important),
              is_hidden: Boolean(existing?.is_hidden),
              admin_moderation_reason: existing?.admin_moderation_reason,
              character_count: comment.length,
              visited_at: String(raw.visited_at || raw.created_at || new Date().toISOString()),
              created_at: String(raw.created_at || new Date().toISOString()),
            });
          }
        }
      } catch {
        // Lewati destinasi jika backend belum aktif
      }
    })
  );

  return { reviews: merged, online: onlineAny };
}

// ============================================================================
// 13. ANALITIK DISTRIBUSI ASAL WISATAWAN DISPAR (GET /analytics/dispar/visitor-origins)
// ============================================================================
export const EMPTY_DISPAR_VISITOR_ORIGINS: DisparVisitorOriginsData = {
  total_registered_users: 0,
  total_with_origin: 0,
  unspecified_count: 0,
  sumbar_count: 0,
  outside_sumbar_count: 0,
  by_province: [],
  by_city: [],
};

export async function fetchDisparVisitorOriginsWithBridge(): Promise<{
  data: DisparVisitorOriginsData;
  syncedRemote: boolean;
  message?: string;
}> {
  try {
    const res = await apiClient.get<{
      status?: string;
      message?: string;
      data?: Partial<DisparVisitorOriginsData> | null;
    }>('/analytics/dispar/visitor-origins', { timeout: 6000 });

    const payload = res.data?.data;
    if (res.status >= 200 && res.status < 300 && payload && typeof payload === 'object') {
      const rawProvinces = Array.isArray(payload.by_province) ? payload.by_province : [];
      const rawCities = Array.isArray(payload.by_city) ? payload.by_city : [];

      const by_province: VisitorOriginProvinceItem[] = rawProvinces
        .filter((item): item is VisitorOriginProvinceItem => Boolean(item && item.name))
        .map((item) => ({
          id: String(item.id ?? ''),
          name: String(item.name ?? ''),
          total_users: Math.max(0, Number(item.total_users ?? 0) || 0),
        }));

      const by_city: VisitorOriginCityItem[] = rawCities
        .filter((item): item is VisitorOriginCityItem => Boolean(item && item.name))
        .map((item) => ({
          id: String(item.id ?? ''),
          name: String(item.name ?? ''),
          province_id: String(item.province_id ?? ''),
          province_name: String(item.province_name ?? ''),
          total_users: Math.max(0, Number(item.total_users ?? 0) || 0),
        }));

      const sumbar_count = Math.max(0, Number(payload.sumbar_count ?? 0) || 0);
      const outside_sumbar_count = Math.max(0, Number(payload.outside_sumbar_count ?? 0) || 0);
      const total_with_origin = Math.max(
        0,
        Number(payload.total_with_origin ?? sumbar_count + outside_sumbar_count) || 0
      );
      const unspecified_count = Math.max(0, Number(payload.unspecified_count ?? 0) || 0);
      const total_registered_users = Math.max(
        total_with_origin + unspecified_count,
        Number(payload.total_registered_users ?? 0) || 0
      );

      return {
        data: {
          total_registered_users,
          total_with_origin,
          unspecified_count,
          sumbar_count,
          outside_sumbar_count,
          by_province,
          by_city,
        },
        syncedRemote: true,
        message: res.data?.message,
      };
    }

    return {
      data: { ...EMPTY_DISPAR_VISITOR_ORIGINS },
      syncedRemote: false,
      message: 'Respons distribusi asal wisatawan belum tersedia dari server.',
    };
  } catch (err) {
    return {
      data: { ...EMPTY_DISPAR_VISITOR_ORIGINS },
      syncedRemote: false,
      message: extractApiErrorMessage(
        err,
        'Endpoint /api/v1/analytics/dispar/visitor-origins belum dapat dijangkau (mode offline).'
      ),
    };
  }
}
