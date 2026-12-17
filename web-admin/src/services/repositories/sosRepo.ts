// ============================================================================
// REPOSITORY: HAZARD ALERTS, SINYAL SOS, KONTAK DARURAT, BERITA & SHUNLU POIS
// ============================================================================

import type {
  EmergencyContact,
  HazardAlert,
  HazardSeverity,
  ShunluPoiItem,
  SosNewsItem,
  SosSignal,
  SosStatus,
} from '../../types/contract';
import {
  SEED_EMERGENCY_CONTACTS,
  SEED_HAZARD_ALERTS,
  SEED_SHUNLU_POIS,
  SEED_SOS_NEWS,
  SEED_SOS_SIGNALS,
} from '../../data/mockDatabaseV2';
import { normalizeHazardSeverity } from '../../data/mockDestinations';
import { DB_KEYS, readTable, writeTable } from './storage';

// ============================================================================
// 15. KOMANDO SOS: HAZARDS, SOS LOGS & KONTAK DARURAT REAL
// ============================================================================
export const HazardAlertsRepo = {
  getAll: (): HazardAlert[] =>
    readTable<HazardAlert>(DB_KEYS.HAZARD_ALERTS, SEED_HAZARD_ALERTS).map((h) => ({
      ...h,
      severity: normalizeHazardSeverity(h.severity),
    })),
  replaceAll: (items: HazardAlert[]): HazardAlert[] => {
    const normalized = items.map((h) => ({
      ...h,
      severity: normalizeHazardSeverity(h.severity),
    }));
    writeTable(DB_KEYS.HAZARD_ALERTS, normalized);
    return normalized;
  },
  save: (alert: HazardAlert): HazardAlert[] => {
    const list = HazardAlertsRepo.getAll();
    const idx = list.findIndex((h) => h.id === alert.id || h.corridor_code === alert.corridor_code);
    const updated = [...list];
    const normalized: HazardAlert = {
      ...alert,
      severity: normalizeHazardSeverity(alert.severity),
      updated_at: new Date().toISOString(),
    };
    if (idx >= 0) updated[idx] = normalized;
    else updated.unshift(normalized);
    writeTable(DB_KEYS.HAZARD_ALERTS, updated);
    return updated;
  },
};

export const SosSignalsRepo = {
  getAll: (): SosSignal[] => readTable<SosSignal>(DB_KEYS.SOS_SIGNALS, SEED_SOS_SIGNALS),
  replaceAll: (items: SosSignal[]): SosSignal[] => {
    writeTable(DB_KEYS.SOS_SIGNALS, items);
    return items;
  },
  save: (signal: SosSignal): SosSignal[] => {
    const list = SosSignalsRepo.getAll();
    const idx = list.findIndex((s) => s.id === signal.id || s.sos_code === signal.sos_code);
    const updated = [...list];
    if (idx >= 0) updated[idx] = signal;
    else updated.unshift(signal);
    writeTable(DB_KEYS.SOS_SIGNALS, updated);
    return updated;
  },
};

export const EmergencyContactsRepo = {
  getAll: (): EmergencyContact[] =>
    readTable<EmergencyContact>(DB_KEYS.EMERGENCY_CONTACTS, SEED_EMERGENCY_CONTACTS),
  replaceAll: (items: EmergencyContact[]): EmergencyContact[] => {
    writeTable(DB_KEYS.EMERGENCY_CONTACTS, items);
    return items;
  },
  save: (contact: EmergencyContact): EmergencyContact[] => {
    const list = EmergencyContactsRepo.getAll();
    const idx = list.findIndex((c) => c.id === contact.id);
    const updated = [...list];
    const normalized: EmergencyContact = {
      ...contact,
      updated_at: new Date().toISOString(),
    };
    if (idx >= 0) updated[idx] = normalized;
    else updated.push(normalized);
    writeTable(DB_KEYS.EMERGENCY_CONTACTS, updated);
    return updated;
  },
  delete: (id: string): EmergencyContact[] => {
    const filtered = EmergencyContactsRepo.getAll().filter((c) => c.id !== id);
    writeTable(DB_KEYS.EMERGENCY_CONTACTS, filtered);
    return filtered;
  },
};


// ============================================================================
// 19. BERITA WISATA & BENCANA SUMBAR (Sinkron FE-1 hazard_sos_screen.dart)
// ============================================================================
export const SosNewsRepo = {
  getAll: (): import('../../types/contract').SosNewsItem[] =>
    readTable<import('../../types/contract').SosNewsItem>(DB_KEYS.SOS_NEWS, SEED_SOS_NEWS),
  replaceAll: (
    items: import('../../types/contract').SosNewsItem[]
  ): import('../../types/contract').SosNewsItem[] => {
    writeTable(DB_KEYS.SOS_NEWS, items);
    return items;
  },
  save: (item: import('../../types/contract').SosNewsItem): import('../../types/contract').SosNewsItem[] => {
    const list = SosNewsRepo.getAll();
    const idx = list.findIndex((n) => n.id === item.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = item;
    else updated.unshift(item);
    writeTable(DB_KEYS.SOS_NEWS, updated);
    return updated;
  },
  delete: (id: string): import('../../types/contract').SosNewsItem[] => {
    const updated = SosNewsRepo.getAll().filter((n) => n.id !== id);
    writeTable(DB_KEYS.SOS_NEWS, updated);
    return updated;
  },
  togglePublish: (id: string): import('../../types/contract').SosNewsItem[] => {
    const updated = SosNewsRepo.getAll().map((n) =>
      n.id === id ? { ...n, is_published: !n.is_published } : n
    );
    writeTable(DB_KEYS.SOS_NEWS, updated);
    return updated;
  },
};

// ============================================================================
// 20. POI SEARAH RUTE (SHUNLU) (Sinkron FE-1 map_explore_pois_data.dart)
// ============================================================================
export const ShunluPoisRepo = {
  getAll: (): import('../../types/contract').ShunluPoiItem[] =>
    readTable<import('../../types/contract').ShunluPoiItem>(DB_KEYS.SHUNLU_POIS, SEED_SHUNLU_POIS),
  save: (item: import('../../types/contract').ShunluPoiItem): import('../../types/contract').ShunluPoiItem[] => {
    const list = ShunluPoisRepo.getAll();
    const idx = list.findIndex((p) => p.id === item.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = item;
    else updated.unshift(item);
    writeTable(DB_KEYS.SHUNLU_POIS, updated);
    return updated;
  },
  delete: (id: string): import('../../types/contract').ShunluPoiItem[] => {
    const updated = ShunluPoisRepo.getAll().filter((p) => p.id !== id);
    writeTable(DB_KEYS.SHUNLU_POIS, updated);
    return updated;
  },
};

