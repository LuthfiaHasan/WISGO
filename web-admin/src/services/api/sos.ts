// ============================================================================
// API KOMANDO SOS, JALUR EKSTREM, KONTAK DARURAT, BERITA & BMKG NOWCAST
// ============================================================================

import type {
  BMKGHomeEmergencyBanner,
  BMKGNowcastResponse,
  EmergencyContact,
  HazardAlert,
  HazardSeverity,
  SosNewsItem,
  SosSignal,
  SosStatus,
} from '../../types/contract';
import {
  EmergencyContactsRepo,
  HazardAlertsRepo,
  SosNewsRepo,
  SosSignalsRepo,
} from '../dbRepository';
import { logSafeError } from '../../utils/safeErrorLogger';
import { apiClient, extractApiErrorMessage } from './client';

export interface SosTicketsFetchResult {
  signals: SosSignal[];
  online: boolean;
  errorMessage?: string;
}

export interface SosTicketsMutationResult {
  signals: SosSignal[];
  syncedRemote: boolean;
  errorMessage?: string;
}

export interface HazardAlertsFetchResult {
  hazards: HazardAlert[];
  online: boolean;
  errorMessage?: string;
}

export interface HazardAlertsMutationResult {
  hazards: HazardAlert[];
  syncedRemote: boolean;
  errorMessage?: string;
}

export interface EmergencyContactsFetchResult {
  contacts: EmergencyContact[];
  online: boolean;
  errorMessage?: string;
}

export interface EmergencyContactsMutationResult {
  contacts: EmergencyContact[];
  syncedRemote: boolean;
  errorMessage?: string;
}

function normalizeRemoteContact(
  remote: EmergencyContact & { city?: string },
  existingById: Map<string, EmergencyContact>
): EmergencyContact {
  const prev = existingById.get(remote.id);
  return {
    ...(prev || {}),
    ...remote,
    city_regency: remote.city_regency || remote.city || prev?.city_regency || 'Sumatera Barat',
    whatsapp_number:
      remote.whatsapp_number !== undefined
        ? remote.whatsapp_number
        : prev?.whatsapp_number ?? null,
    is_24_hours: remote.is_24_hours ?? prev?.is_24_hours ?? true,
    is_active: remote.is_active ?? true,
  };
}

// ============================================================================
// 3. PUSAT KOMANDO: SOS, JALUR EKSTREM & KONTAK DARURAT DIRECT CALL
// ============================================================================
export async function fetchSosTickets(): Promise<SosTicketsFetchResult> {
  try {
    const res = await apiClient.get('/admin/sos', { timeout: 8000 });
    const remoteSignals = res.data?.sos_signals as SosSignal[] | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(remoteSignals)) {
      const validSignals = remoteSignals.filter((sig) => Boolean(sig && sig.id));
      const replaced = SosSignalsRepo.replaceAll(validSignals);
      return { signals: replaced, online: true };
    }
    return {
      signals: SosSignalsRepo.getAll(),
      online: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    logSafeError('sos.fetchSosTickets', err);
    return {
      signals: SosSignalsRepo.getAll(),
      online: false,
      errorMessage: extractApiErrorMessage(err, 'Gagal memuat antrean sinyal SOS dari server.'),
    };
  }
}

export async function updateSosTicketStatus(
  ticketId: string,
  status: SosStatus,
  sarUnitAssigned?: string
): Promise<SosTicketsMutationResult> {
  const existing = SosSignalsRepo.getAll().find((s) => s.id === ticketId);
  if (!existing) {
    return {
      signals: SosSignalsRepo.getAll(),
      syncedRemote: false,
      errorMessage: 'Tiket SOS tidak ditemukan.',
    };
  }

  try {
    const res = await apiClient.put(
      `/sos/tickets/${encodeURIComponent(ticketId)}/status`,
      {
        status,
        sar_unit_assigned: sarUnitAssigned,
      },
      { timeout: 8000 }
    );
    if (res.status >= 200 && res.status < 300) {
      const remoteSignal = res.data?.sos_signal as Partial<SosSignal> | undefined;
      const updated = SosSignalsRepo.save({
        ...existing,
        ...(remoteSignal || {}),
        status,
        sar_unit_assigned: sarUnitAssigned || existing.sar_unit_assigned,
      });
      return { signals: updated, syncedRemote: true };
    }
    return {
      signals: SosSignalsRepo.getAll(),
      syncedRemote: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    logSafeError('sos.updateSosTicketStatus', err);
    return {
      signals: SosSignalsRepo.getAll(),
      syncedRemote: false,
      errorMessage: extractApiErrorMessage(
        err,
        'Gagal memperbarui status tiket SOS di server. Perubahan dibatalkan.'
      ),
    };
  }
}

export async function fetchHazardAlerts(): Promise<HazardAlertsFetchResult> {
  try {
    const res = await apiClient.get('/spatial/hazards', { timeout: 8000 });
    const remoteHazards = res.data?.hazards as HazardAlert[] | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(remoteHazards)) {
      const validHazards = remoteHazards.filter((hz) => Boolean(hz && hz.id));
      const replaced = HazardAlertsRepo.replaceAll(validHazards);
      return { hazards: replaced, online: true };
    }
    return {
      hazards: HazardAlertsRepo.getAll(),
      online: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    logSafeError('sos.fetchHazardAlerts', err);
    return {
      hazards: HazardAlertsRepo.getAll(),
      online: false,
      errorMessage: extractApiErrorMessage(err, 'Gagal memuat status jalur rawan dari server.'),
    };
  }
}

export async function updateHazardAlert(
  alertId: string,
  severity: HazardSeverity,
  message: string,
  detourRoute: string,
  corridorCode?: string
): Promise<HazardAlertsMutationResult> {
  const existing = HazardAlertsRepo.getAll().find(
    (h) => h.id === alertId || (corridorCode && h.corridor_code === corridorCode)
  );
  if (!existing) {
    return {
      hazards: HazardAlertsRepo.getAll(),
      syncedRemote: false,
      errorMessage: 'Data koridor jalur rawan tidak ditemukan.',
    };
  }

  const targetIdentifier = corridorCode || existing.corridor_code || alertId;
  try {
    const res = await apiClient.put(
      `/hazards/${encodeURIComponent(targetIdentifier)}`,
      {
        corridor_code: targetIdentifier,
        severity,
        message,
        detour_route: detourRoute,
      },
      { timeout: 8000 }
    );
    if (res.status >= 200 && res.status < 300) {
      const remoteHazard = res.data?.hazard_alert as Partial<HazardAlert> | undefined;
      const updated = HazardAlertsRepo.save({
        ...existing,
        ...(remoteHazard || {}),
        severity,
        message,
        detour_route: detourRoute,
      });
      return { hazards: updated, syncedRemote: true };
    }
    return {
      hazards: HazardAlertsRepo.getAll(),
      syncedRemote: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    logSafeError('sos.updateHazardAlert', err);
    return {
      hazards: HazardAlertsRepo.getAll(),
      syncedRemote: false,
      errorMessage: extractApiErrorMessage(
        err,
        'Gagal memperbarui status jalur rawan di server. Perubahan dibatalkan.'
      ),
    };
  }
}

export async function fetchEmergencyContacts(): Promise<EmergencyContactsFetchResult> {
  try {
    const res = await apiClient.get('/spatial/emergency-contacts', {
      params: { include_inactive: true },
      timeout: 8000,
    });
    const remoteContacts = res.data?.contacts as Array<EmergencyContact & { city?: string }> | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(remoteContacts)) {
      const existingById = new Map(EmergencyContactsRepo.getAll().map((c) => [c.id, c]));
      const normalized = remoteContacts
        .filter((c) => Boolean(c && c.id))
        .map((c) => normalizeRemoteContact(c, existingById));
      const replaced = EmergencyContactsRepo.replaceAll(normalized);
      return { contacts: replaced, online: true };
    }
    return {
      contacts: EmergencyContactsRepo.getAll(),
      online: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    logSafeError('sos.fetchEmergencyContacts', err);
    return {
      contacts: EmergencyContactsRepo.getAll(),
      online: false,
      errorMessage: extractApiErrorMessage(err, 'Gagal memuat daftar kontak darurat dari server.'),
    };
  }
}

export async function saveEmergencyContact(
  contact: EmergencyContact
): Promise<EmergencyContactsMutationResult> {
  try {
    const res = await apiClient.post(
      '/spatial/emergency-contacts',
      {
        ...contact,
        city: contact.city_regency,
        is_active: contact.is_active,
      },
      { timeout: 8000 }
    );
    if (res.status >= 200 && res.status < 300) {
      const remoteSaved = res.data?.contact as (EmergencyContact & { city?: string }) | undefined;
      const mergedContact: EmergencyContact = {
        ...contact,
        ...(remoteSaved || {}),
        city_regency: remoteSaved?.city_regency || remoteSaved?.city || contact.city_regency,
        is_active: remoteSaved?.is_active ?? contact.is_active,
      };
      const updated = EmergencyContactsRepo.save(mergedContact);
      return { contacts: updated, syncedRemote: true };
    }
    return {
      contacts: EmergencyContactsRepo.getAll(),
      syncedRemote: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    logSafeError('sos.saveEmergencyContact', err);
    return {
      contacts: EmergencyContactsRepo.getAll(),
      syncedRemote: false,
      errorMessage: extractApiErrorMessage(
        err,
        'Gagal menyimpan kontak darurat ke server. Pastikan koneksi dan sesi admin aktif.'
      ),
    };
  }
}

export async function deleteEmergencyContact(
  id: string
): Promise<EmergencyContactsMutationResult> {
  try {
    const res = await apiClient.delete(`/spatial/emergency-contacts/${encodeURIComponent(id)}`, {
      timeout: 8000,
    });
    if (res.status >= 200 && res.status < 300) {
      const updated = EmergencyContactsRepo.delete(id);
      return { contacts: updated, syncedRemote: true };
    }
    return {
      contacts: EmergencyContactsRepo.getAll(),
      syncedRemote: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    logSafeError('sos.deleteEmergencyContact', err);
    return {
      contacts: EmergencyContactsRepo.getAll(),
      syncedRemote: false,
      errorMessage: extractApiErrorMessage(
        err,
        'Gagal menghapus kontak darurat di server. Perubahan dibatalkan.'
      ),
    };
  }
}

// ============================================================================
// 3C. BERITA WISATA & BENCANA SUMATERA BARAT (sumbarkita.id & sumbar.antaranews.com)
// ============================================================================
export async function fetchSosNewsWithBridge(refreshLivePortals = false): Promise<{
  news: SosNewsItem[];
  online: boolean;
  liveFetchedCount: number;
  errorMessage?: string;
}> {
  try {
    const res = refreshLivePortals
      ? await apiClient.post('/spatial/news/sync-portals', undefined, { timeout: 15000 })
      : await apiClient.get('/spatial/news?include_archived=true', { timeout: 8000 });
    const remoteNews = res.data?.news as SosNewsItem[] | undefined;
    if (res.status >= 200 && res.status < 300 && Array.isArray(remoteNews)) {
      const validNews = remoteNews.filter((item) => Boolean(item && item.id));
      const replaced = SosNewsRepo.replaceAll(validNews);
      return {
        news: replaced,
        online: true,
        liveFetchedCount: Number(res.data?.live_rss_fetched ?? validNews.length),
      };
    }
    return {
      news: SosNewsRepo.getAll(),
      online: false,
      liveFetchedCount: 0,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    logSafeError('sos.fetchSosNewsWithBridge', err);
    return {
      news: SosNewsRepo.getAll(),
      online: false,
      liveFetchedCount: 0,
      errorMessage: extractApiErrorMessage(err, 'Gagal memuat berita dari server.'),
    };
  }
}

export async function saveSosNewsWithBridge(
  item: SosNewsItem
): Promise<{ news: SosNewsItem[]; syncedRemote: boolean; errorMessage?: string }> {
  try {
    const res = await apiClient.post('/spatial/news', item, { timeout: 8000 });
    if (res.status >= 200 && res.status < 300) {
      const updated = SosNewsRepo.save(item);
      return { news: updated, syncedRemote: true };
    }
    return {
      news: SosNewsRepo.getAll(),
      syncedRemote: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    logSafeError('sos.saveSosNewsWithBridge', err);
    return {
      news: SosNewsRepo.getAll(),
      syncedRemote: false,
      errorMessage: extractApiErrorMessage(err, 'Gagal menyimpan berita ke server.'),
    };
  }
}

export async function deleteSosNewsWithBridge(
  id: string
): Promise<{ news: SosNewsItem[]; syncedRemote: boolean; errorMessage?: string }> {
  try {
    const res = await apiClient.delete(`/spatial/news/${encodeURIComponent(id)}`, {
      timeout: 8000,
    });
    if (res.status >= 200 && res.status < 300) {
      const updated = SosNewsRepo.delete(id);
      return { news: updated, syncedRemote: true };
    }
    return {
      news: SosNewsRepo.getAll(),
      syncedRemote: false,
      errorMessage: `Server mengembalikan status HTTP ${res.status}.`,
    };
  } catch (err) {
    logSafeError('sos.deleteSosNewsWithBridge', err);
    return {
      news: SosNewsRepo.getAll(),
      syncedRemote: false,
      errorMessage: extractApiErrorMessage(err, 'Gagal menghapus berita di server.'),
    };
  }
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
  scope: 'sumbar' | 'all' = 'sumbar',
  refresh = false
): Promise<{ data: BMKGNowcastResponse; online: boolean }> {
  try {
    const res = await apiClient.get('/spatial/bmkg-alerts', {
      params: refresh ? { scope, refresh: 'true' } : { scope },
    });
    if (res.status >= 200 && res.status < 300 && res.data) {
      const mapped = mapBMKGResponse(res.data as Record<string, unknown>, scope);
      return { data: mapped, online: true };
    }
  } catch (err) {
    logSafeError('sos.fetchBMKGNowcastAlertsWithBridge', err);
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
export async function setBMKGEmergencyOverrideWithBridge(payload: {
  active: boolean;
  title?: string;
  description?: string;
  affected_areas?: string;
  valid_until?: string;
  triggered_by?: string;
}): Promise<{
  data: BMKGNowcastResponse | null;
  syncedRemote: boolean;
  message?: string;
}> {
  try {
    const res = await apiClient.post('/admin/spatial/bmkg-emergency', payload, {
      timeout: 6000,
    });
    if (res.status >= 200 && res.status < 300 && res.data) {
      const inner = (res.data?.data ?? res.data) as Record<string, unknown>;
      return {
        data: mapBMKGResponse(inner, 'sumbar'),
        syncedRemote: true,
        message: typeof res.data?.message === 'string' ? res.data.message : undefined,
      };
    }
  } catch (err: unknown) {
    logSafeError('sos.setBMKGEmergencyOverrideWithBridge', err);
    return {
      data: null,
      syncedRemote: false,
      message: extractApiErrorMessage(
        err,
        'Gagal memperbarui status darurat BMKG di server.'
      ),
    };
  }
  return {
    data: null,
    syncedRemote: false,
    message: 'Server tidak mengembalikan respons valid untuk mode darurat BMKG.',
  };
}
