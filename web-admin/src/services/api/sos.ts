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
import { apiClient, extractApiErrorMessage } from './client';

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

