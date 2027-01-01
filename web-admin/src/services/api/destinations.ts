// ============================================================================
// API DESTINASI, KATEGORI, USULAN, 360°, DENAH, TRAILS, PENUTUPAN & KAMUS
// ============================================================================

import axios from 'axios';
import type {
  Category,
  Destination,
  DestinationClosureReport,
  DestinationClosureReportCategory,
  DestinationTrail,
  MinangPhrase,
  OfflineMapPackMetadata,
  PanoramaScene,
  UpsertDestinationTrailRequest,
} from '../../types/contract';
import {
  determineCategoryForDestination,
  getCategorySvgPath,
  inferDefaultRequiresTrekking,
  normalizeCanonicalTrekkingLevel,
  normalizeCellularSignal,
  normalizeDestinationCategory,
  resolveSafeCategoryIconUrl,
  toDestinationSlug,
} from '../../data/mockDestinations';
import {
  CategoriesRepo,
  DestinationReportsRepo,
  DestinationTrailsRepo,
  DestinationsRepo,
  MinangPhrasesRepo,
  Studio360Repo,
} from '../dbRepository';
import { apiClient, extractApiErrorMessage } from './client';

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
    checkin_enabled: Boolean(destination.checkin_enabled),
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
    if (res.status >= 200 && res.status < 300 && Array.isArray(res.data)) {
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
  currentList?: Destination[]
): Promise<{ updatedList: Destination[]; syncedRemote: boolean; errorMessage?: string }> {
  let syncedRemote = false;
  let errorMessage: string | undefined;

  try {
    const res = await apiClient.delete(`/admin/destinations/${encodeURIComponent(destinationId)}`);
    syncedRemote = res.status >= 200 && res.status < 300;
  } catch (err: unknown) {
    syncedRemote = false;
    const status = (err as { response?: { status?: number } })?.response?.status;
    if (status && status >= 400 && status < 500) {
      // Penolakan eksplisit dari server (mis. 403 Forbidden untuk role pokdarwis) — jangan hapus data lokal
      errorMessage = extractApiErrorMessage(
        err,
        status === 403
          ? 'Hanya Administrator Utama (Dispar) yang diizinkan menghapus destinasi.'
          : 'Penghapusan destinasi ditolak oleh server.'
      );
      return {
        updatedList: currentList || DestinationsRepo.getAll(),
        syncedRemote: false,
        errorMessage,
      };
    }
  }

  const updatedList = DestinationsRepo.delete(destinationId);
  return { updatedList, syncedRemote, errorMessage };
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
    // Fallback cache lokal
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
      const remoteScene = res.data?.scene;
      const mergedScene: PanoramaScene = {
        ...scene,
        ...(remoteScene || {}),
        destination_id: destId,
        scene_type:
          (remoteScene?.scene_type || remoteScene?.type || scene.scene_type) === 'aerial'
            ? 'aerial'
            : 'ground',
      };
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
    return {
      destinations: DestinationsRepo.getAll(),
      savedScene: scene,
      syncedRemote: false,
      errorMessage: extractApiErrorMessage(err, 'Gagal menyimpan scene panorama 360° ke server.'),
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
    return {
      destinations: DestinationsRepo.getAll(),
      syncedRemote: false,
      errorMessage: extractApiErrorMessage(err, 'Gagal menghapus scene panorama 360° di server.'),
    };
  }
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

