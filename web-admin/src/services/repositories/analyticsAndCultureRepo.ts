// ============================================================================
// REPOSITORY: TELEMETRI, KAMUS MINANG, HEATMAP & BENCHMARK SISTEM
// ============================================================================

import type {
  ApiTelemetryLog,
  MinangPhrase,
  RegencyHeatmapData,
  SystemBenchmarkMetrics,
} from '../../types/contract';
import {
  SEED_API_TELEMETRY_LOGS,
  SEED_MINANG_PHRASES,
  SEED_REGENCY_HEATMAP,
} from '../../data/mockDatabaseV2';
import { INITIAL_SYSTEM_BENCHMARK } from '../../data/mockDestinations';
import { safeSetLocalStorage } from '../../utils/imageOptimizer';
import { DB_KEYS, readTable, writeTable } from './storage';

// ============================================================================
// 17. KAMUS MINANG, TELEMETRI & HEATMAP
// ============================================================================
export const ApiTelemetryLogsRepo = {
  getAll: (): ApiTelemetryLog[] =>
    readTable<ApiTelemetryLog>(DB_KEYS.API_TELEMETRY_LOGS, SEED_API_TELEMETRY_LOGS),
};

export const MinangPhrasesRepo = {
  getAll: (): MinangPhrase[] => readTable<MinangPhrase>(DB_KEYS.MINANG_PHRASES, SEED_MINANG_PHRASES),
  replaceAll: (items: MinangPhrase[]): MinangPhrase[] => {
    writeTable(DB_KEYS.MINANG_PHRASES, items);
    return items;
  },
  save: (phrase: MinangPhrase): MinangPhrase[] => {
    const list = MinangPhrasesRepo.getAll();
    const idx = list.findIndex((p) => p.id === phrase.id);
    const updated = [...list];
    const normalized = { ...phrase, updated_at: new Date().toISOString() };
    if (idx >= 0) updated[idx] = normalized;
    else updated.unshift(normalized);
    writeTable(DB_KEYS.MINANG_PHRASES, updated);
    return updated;
  },
  delete: (id: string): MinangPhrase[] => {
    const filtered = MinangPhrasesRepo.getAll().filter((p) => p.id !== id);
    writeTable(DB_KEYS.MINANG_PHRASES, filtered);
    return filtered;
  },
};

export const RegencyHeatmapRepo = {
  getAll: (): RegencyHeatmapData[] =>
    readTable<RegencyHeatmapData>(DB_KEYS.REGENCY_HEATMAP, SEED_REGENCY_HEATMAP),
};

export const SystemBenchmarkRepo = {
  get: (): SystemBenchmarkMetrics => {
    try {
      const raw = localStorage.getItem(DB_KEYS.SYSTEM_BENCHMARK);
      if (raw) {
        const parsed = JSON.parse(raw);
        if (parsed && typeof parsed.go_engine_latency_ms === 'number') {
          return parsed;
        }
      }
    } catch {
      // fallback
    }
    return INITIAL_SYSTEM_BENCHMARK;
  },
  save: (metrics: SystemBenchmarkMetrics): SystemBenchmarkMetrics => {
    safeSetLocalStorage(DB_KEYS.SYSTEM_BENCHMARK, JSON.stringify(metrics));
    return metrics;
  },
};

