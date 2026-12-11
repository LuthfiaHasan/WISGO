// ============================================================================
// KONSTANTA KANONIK, HELPER DOMAIN & DATA SEED WISGO V3
// Sinkron 100% Frontend-1 (73a33bb) & Frontend-2 (6911eaf)
// ============================================================================

import {
  AdventurerLevelName,
  DenahPointCategory,
  Destination,
  DestinationTrail,
  DestinationWeatherSnapshot,
  EmergencyAgencyType,
  EmergencyContact,
  HazardAlert,
  HazardSeverity,
  MasterDestinationCategory,
  MinangPhrase,
  Notifikasi,
  OfflineMapRadiusKm,
  OpenTrip,
  RegencyHeatmapData,
  SosSignal,
  SystemBenchmarkMetrics,
  Challenge,
} from '../types/contract';

import {
  SEED_ATURAN_DESTINASI,
  SEED_CHALLENGES,
  SEED_DENAH_POINTS,
  SEED_DESTINATION_TRAILS,
  SEED_DESTINATIONS,
  SEED_EMERGENCY_CONTACTS,
  SEED_HAZARD_ALERTS,
  SEED_INDIKATOR_MEDAN,
  SEED_MINANG_PHRASES,
  SEED_NOTIFIKASI,
  SEED_OPEN_TRIPS,
  SEED_PANORAMA_SCENES,
  SEED_REGENCY_HEATMAP,
  SEED_SOS_SIGNALS,
  SEED_WEATHER_MONITORING,
  categoryNameToId,
  determineCategoryForDestination,
} from './mockDatabaseV2';

export { categoryNameToId, determineCategoryForDestination };

// ============================================================================
// 1. KONSTANTA KANONIK SUMATERA BARAT & 5 MASTER KATEGORI
// ============================================================================
export const SUMBAR_REGENCIES = [
  'Semua Kab/Kota',
  'Kab. Lima Puluh Kota',
  'Kota Bukittinggi',
  'Kab. Tanah Datar',
  'Kab. Agam',
  'Kota Padang',
  'Kota Sawahlunto',
  'Kab. Pesisir Selatan',
  'Kab. Solok',
  'Kota Padang Panjang',
  'Kota Payakumbuh',
  'Kota Pariaman',
  'Kab. Padang Pariaman',
  'Kab. Kepulauan Mentawai',
  'Kab. Sijunjung',
  'Kab. Solok Selatan',
  'Kab. Pasaman',
  'Kab. Pasaman Barat',
  'Kab. Dharmasraya',
  'Kota Solok',
] as const;

export const MASTER_DESTINATION_CATEGORIES: readonly MasterDestinationCategory[] = [
  'Gunung & Alam',
  'Pantai & Bahari',
  'Air Terjun',
  'Budaya & Nagari',
  'Hidden Gem',
  'Religi',
  'Kuliner',
] as const;

export const DESTINATION_CATEGORIES = MASTER_DESTINATION_CATEGORIES;

export const DENAH_POINT_CATEGORIES: readonly DenahPointCategory[] = [
  'PARKIR',
  'TOILET',
  'MUSHOLLA',
  'LOKET',
] as const;

export const DEFAULT_CHECKIN_RADIUS_M = 200;

export const PRESET_FACILITY_ICONS: ReadonlyArray<{ label: string; url: string }> = [
  { label: 'Area Parkir', url: '/assets/icons/ikon-fasilitas/fac_parkir.png' },
  { label: 'Toilet Bersih', url: '/assets/icons/ikon-fasilitas/fac_toilet.png' },
  { label: 'Musholla', url: '/assets/icons/ikon-fasilitas/fac_musholla.png' },
  { label: 'Warung Kuliner', url: '/assets/icons/ikon-fasilitas/fac_kuliner.png' },
  { label: 'Gazebo / Pondok', url: '/assets/icons/ikon-fasilitas/fac_gazebo.png' },
  { label: 'Jalur Trekking', url: '/assets/icons/ikon-fasilitas/fac_trekking.png' },
  { label: 'Pemandu Lokal', url: '/assets/icons/ikon-fasilitas/fac_pemandu.png' },
  { label: 'Spot Foto Alami', url: '/assets/icons/ikon-fasilitas/fac_foto.png' },
  { label: 'Sewa Baju Adat', url: '/assets/icons/ikon-fasilitas/fac_bajuadat.png' },
  { label: 'Rakit Bambu / Sampan', url: '/assets/icons/ikon-fasilitas/fac_rakit.png' },
  { label: 'Dermaga / Kapal', url: '/assets/icons/ikon-fasilitas/fac_kapal.png' },
  { label: 'Pemandian Air Panas', url: '/assets/icons/ikon-fasilitas/fac_airpanas.png' },
  { label: 'Rumah Gadang / Cagar', url: '/assets/icons/ikon-fasilitas/fac_rumahgadang.png' },
  { label: 'Loket Resmi', url: '/assets/icons/ikon-fasilitas/fac_loket.png' },
] as const;

export const HAZARD_SEVERITIES: readonly HazardSeverity[] = [
  'Normal',
  'Waspada',
  'Siaga',
  'Awas Tutup Total',
] as const;

export const OFFLINE_MAP_RADIUS_PRESETS: ReadonlyArray<{
  km: OfflineMapRadiusKm;
  label: string;
  scope: string;
}> = [
  { km: 5, label: '5 km', scope: 'Sekitar Titik Wisata' },
  { km: 15, label: '15 km', scope: 'Area Kecamatan & Akses Jalan (Standar)' },
  { km: 30, label: '30 km', scope: 'Koridor Lintas Kecamatan' },
  { km: 50, label: '50 km', scope: 'Cakupan Kabupaten / Kota' },
  { km: 100, label: '100 km', scope: 'Lintas Kabupaten / Provinsi' },
] as const;

export const EMERGENCY_AGENCY_TYPES: readonly EmergencyAgencyType[] = [
  'BPBD',
  'PMI',
  'Damkar',
  'Basarnas',
  'Kepolisian',
  'Satpol PP / Pengaduan',
  'Medis',
] as const;

export const TOLL_FREE_EMERGENCY_NUMBERS = [
  { number: '112', label: 'Darurat Terpadu Nasional', desc: 'Bebas pulsa, lintas operator' },
  { number: '115', label: 'Basarnas / SAR', desc: 'Evakuasi tebing, hutan & laut' },
  { number: '110', label: 'Polri / Kepolisian', desc: 'Keamanan & Laporan Kejahatan' },
  { number: '118', label: 'Ambulans / Medis', desc: 'Gawat darurat kesehatan' },
] as const;

// ============================================================================
// 2. HELPER NORMALISASI, ASSET SVG & KALKULASI LEVEL PETUALANG
// ============================================================================
export function toDestinationSlug(name: string): string {
  return name
    .toLowerCase()
    .replace(/[^a-z0-9\s-]/g, '')
    .trim()
    .replace(/\s+/g, '-');
}

export function normalizeDestinationCategory(raw?: string | null): MasterDestinationCategory {
  if (!raw) return 'Gunung & Alam';
  const trimmed = raw.trim();
  if ((MASTER_DESTINATION_CATEGORIES as readonly string[]).includes(trimmed)) {
    return trimmed as MasterDestinationCategory;
  }
  const lower = trimmed.toLowerCase();
  if (lower.includes('pantai') || lower.includes('bahari') || lower.includes('pulau') || lower.includes('mandeh')) {
    return 'Pantai & Bahari';
  }
  if (lower.includes('air terjun') || lower.includes('sarasah') || lower.includes('nyarai') || lower.includes('lubuk')) {
    return 'Air Terjun';
  }
  if (lower.includes('religi') || lower.includes('masjid') || lower.includes('surau')) return 'Religi';
  if (lower.includes('kuliner') || lower.includes('agro') || lower.includes('kapau')) return 'Kuliner';
  if (lower.includes('hidden')) return 'Hidden Gem';
  if (lower.includes('budaya') || lower.includes('nagari') || lower.includes('sejarah') || lower.includes('warisan')) {
    return 'Budaya & Nagari';
  }
  return 'Gunung & Alam';
}

export const DEFAULT_LEVEL_STEP_POINT = 100;

export const PRESET_CATEGORY_ICONS: ReadonlyArray<{ label: string; url: string }> = [
  { label: 'Pin Gunung (3D)', url: '/assets/icons/ikon-peta/pin_gunung.png' },
  { label: 'Pin Air Terjun (3D)', url: '/assets/icons/ikon-peta/pin_airterjun.png' },
  { label: 'Pin Pantai (3D)', url: '/assets/icons/ikon-peta/pin_pantai.png' },
  { label: 'Pin Budaya (3D)', url: '/assets/icons/ikon-peta/pin_budaya.png' },
  { label: 'Pin Religi (3D)', url: '/assets/icons/ikon-peta/pin_religi.png' },
  { label: 'Pin Kuliner (3D)', url: '/assets/icons/ikon-peta/pin_kuliner.png' },
  { label: 'Alam & Geopark (SVG)', url: '/assets/synced/cat_alam_geopark.svg' },
  { label: 'Budaya & Nagari (SVG)', url: '/assets/synced/cat_budaya_nagari.svg' },
  { label: 'Hidden Gem (SVG)', url: '/assets/synced/cat_hidden_gem.svg' },
  { label: 'Religi (SVG)', url: '/assets/synced/cat_religi.svg' },
  { label: 'Kuliner (SVG)', url: '/assets/synced/cat_kuliner.svg' },
  { label: 'Titik Lokasi (SVG)', url: '/assets/synced/pin_meeting_point.svg' },
] as const;

export function getRecommendedPointsForDifficulty(
  difficulty: 'Easy' | 'Medium' | 'Hard' | string | undefined
): number {
  switch (difficulty) {
    case 'Hard':
      return 300;
    case 'Medium':
      return 150;
    case 'Easy':
    default:
      return 50;
  }
}

export const CANONICAL_TREKKING_LEVELS = [
  'Datar / Mudah',
  'Sedang',
  'Curam / Ekstrem',
] as const;

export function normalizeCanonicalTrekkingLevel(raw?: string | null): string {
  const trimmed = (raw || '').trim();
  if (!trimmed) return '';
  const lower = trimmed.toLowerCase();
  if (lower === 'datar / mudah' || lower.includes('mudah') || lower.includes('datar') || lower === 'easy') {
    return 'Datar / Mudah';
  }
  if (lower === 'sedang' || lower.includes('sedang') || lower.includes('menengah') || lower === 'medium') {
    return 'Sedang';
  }
  if (
    lower === 'curam / ekstrem' ||
    lower.includes('ekstrem') ||
    lower.includes('curam') ||
    lower.includes('berat') ||
    lower === 'hard'
  ) {
    return 'Curam / Ekstrem';
  }
  return trimmed;
}

export function inferDefaultRequiresTrekking(nameOrSlug?: string | null): boolean {
  const lower = (nameOrSlug || '').trim().toLowerCase();
  if (!lower) return false;
  if (
    lower.includes('kuliner') ||
    lower.includes('religi') ||
    lower.includes('budaya') ||
    lower.includes('nagari') ||
    lower.includes('pantai') ||
    lower.includes('bahari') ||
    lower.includes('museum') ||
    lower.includes('pasar')
  ) {
    return false;
  }
  return (
    lower.includes('gunung') ||
    lower.includes('alam') ||
    lower.includes('geopark') ||
    lower.includes('air terjun') ||
    lower.includes('air-terjun') ||
    lower.includes('hidden gem') ||
    lower.includes('hidden-gem') ||
    lower.includes('pendakian') ||
    lower.includes('bukit') ||
    lower.includes('ngarai') ||
    lower.includes('lembah') ||
    lower.includes('trekking') ||
    lower.includes('hutan') ||
    lower.includes('goa')
  );
}

export function inferDifficultyFromTrekking(
  trekkingLevel?: string | null,
  isHiddenGem?: boolean
): 'Easy' | 'Medium' | 'Hard' {
  const lower = (trekkingLevel || '').toLowerCase();
  if (lower.includes('ekstrem') || lower.includes('curam') || lower.includes('berat')) {
    return 'Hard';
  }
  if (lower.includes('sedang') || isHiddenGem) {
    return 'Medium';
  }
  return 'Easy';
}

export function calculateAdventurerLevel(
  totalXp: number,
  stepPoint?: number
): {
  level: 1 | 2 | 3 | 4 | 5;
  name: 'Pemula' | 'Penjelajah' | 'Petualang' | 'Perintis' | 'Pengelana';
} {
  if (typeof stepPoint === 'number' && stepPoint > 0) {
    if (totalXp > stepPoint * 4) return { level: 5, name: 'Pengelana' };
    if (totalXp > stepPoint * 3) return { level: 4, name: 'Perintis' };
    if (totalXp > stepPoint * 2) return { level: 3, name: 'Petualang' };
    if (totalXp > stepPoint * 1) return { level: 2, name: 'Penjelajah' };
    return { level: 1, name: 'Pemula' };
  }
  if (totalXp >= 2000) return { level: 5, name: 'Pengelana' };
  if (totalXp >= 1200) return { level: 4, name: 'Perintis' };
  if (totalXp >= 700) return { level: 3, name: 'Petualang' };
  if (totalXp >= 300) return { level: 2, name: 'Penjelajah' };
  return { level: 1, name: 'Pemula' };
}

export const CELLULAR_SIGNAL_OPTIONS = [
  '4G Kuat',
  'Sinyal Lemah',
  'Blank Spot',
] as const;

export function normalizeCellularSignal(raw?: string | null): string {
  const trimmed = (raw || '').trim();
  if (!trimmed) return '';
  const lower = trimmed.toLowerCase();
  if (lower.includes('4g') || lower.includes('kuat') || lower.includes('baik')) return '4G Kuat';
  if (lower.includes('blank') || lower.includes('tidak ada') || lower.includes('kosong')) {
    return 'Blank Spot';
  }
  if (lower.includes('lemah') || lower.includes('luring') || lower.includes('terbatas')) {
    return 'Sinyal Lemah';
  }
  return trimmed;
}

export function normalizeGuideNeed(raw?: string | null): string {
  const trimmed = (raw || '').trim();
  if (!trimmed) return 'Mandiri';
  const lower = trimmed.toLowerCase();
  if (lower.includes('wajib')) return 'Wajib Pemandu Lokal';
  if (lower.includes('disarankan') || lower.includes('saran')) return 'Disarankan';
  if (lower.includes('mandiri')) return 'Mandiri';
  return trimmed;
}

export function parseFacilitiesListFromText(
  rawFacilities?: string | null,
  knownNames: string[] = []
): string[] {
  const text = (rawFacilities || '').trim();
  if (!text) return [];
  const lower = text.toLowerCase();
  if (lower === 'belum ada' || lower === '-') return [];

  // Strip wrapper like "Terbatas (Area Parkir, Toilet Bersih)"
  const parenMatch = text.match(/\(([^)]+)\)/);
  const candidateText = parenMatch ? parenMatch[1] : text;
  const tokens = candidateText
    .split(/[,;•|]+/)
    .map((s) => s.trim())
    .filter((s) => s.length > 0 && s.toLowerCase() !== 'belum ada');

  if (knownNames.length === 0) {
    return Array.from(new Set(tokens));
  }
  const matched: string[] = [];
  for (const tok of tokens) {
    const exact = knownNames.find((k) => k.toLowerCase() === tok.toLowerCase());
    if (exact) {
      matched.push(exact);
    } else {
      const partial = knownNames.find(
        (k) => k.toLowerCase().includes(tok.toLowerCase()) || tok.toLowerCase().includes(k.toLowerCase())
      );
      matched.push(partial || tok);
    }
  }
  return Array.from(new Set(matched));
}

export function resolveSafeCategoryIconUrl(
  rawIconUrl?: string | null,
  categoryName?: string | null
): string {
  const url = (rawIconUrl || '').trim();
  const fallback = getCategorySvgPath(categoryName);
  if (!url) return fallback;
  // Data URI (uploaded SVG/PNG from admin) is always valid
  if (url.startsWith('data:image/')) return url;
  // Local web-admin public asset paths
  if (url.startsWith('/assets/')) return url;
  // Reject non-existent seeded CDN placeholder host or raw Flutter asset paths
  if (
    /cdn\.wisgo\.sumbarprov\.go\.id/i.test(url) ||
    url.startsWith('assets/') ||
    !/^https?:\/\//i.test(url)
  ) {
    return fallback;
  }
  return url;
}

export function getCategorySvgPath(category?: string | null): string {
  const normalized = normalizeDestinationCategory(category);
  switch (normalized) {
    case 'Pantai & Bahari':
      return '/assets/icons/ikon-peta/pin_pantai.png';
    case 'Air Terjun':
      return '/assets/icons/ikon-peta/pin_airterjun.png';
    case 'Budaya & Nagari':
      return '/assets/icons/ikon-peta/pin_budaya.png';
    case 'Hidden Gem':
      return '/assets/synced/cat_hidden_gem.svg';
    case 'Religi':
      return '/assets/icons/ikon-peta/pin_religi.png';
    case 'Kuliner':
      return '/assets/icons/ikon-peta/pin_kuliner.png';
    case 'Gunung & Alam':
    case 'Alam & Geopark':
    default:
      return '/assets/icons/ikon-peta/pin_gunung.png';
  }
}

export function calculateContributorStarGrade(contributions: number): {
  stars: 1 | 2 | 3 | 4 | 5;
  name: AdventurerLevelName;
} {
  if (contributions >= 15) return { stars: 5, name: 'Pengelana' };
  if (contributions >= 10) return { stars: 4, name: 'Perintis' };
  if (contributions >= 6) return { stars: 3, name: 'Petualang' };
  if (contributions >= 3) return { stars: 2, name: 'Penjelajah' };
  return { stars: 1, name: 'Pemula' };
}

export function summarizeFacilitiesList(list?: string[]): string {
  if (!list || list.length === 0) return 'Belum Ada';
  if (list.length >= 4) return 'Toilet, Musala & Parkir Lengkap';
  return `Terbatas (${list.slice(0, 3).join(', ')})`;
}

export function normalizeHazardSeverity(raw?: string | null): HazardSeverity {
  if (!raw) return 'Normal';
  const trimmed = raw.trim();
  if ((HAZARD_SEVERITIES as readonly string[]).includes(trimmed)) {
    return trimmed as HazardSeverity;
  }
  const lower = trimmed.toLowerCase();
  if (lower.includes('tutup') || lower.includes('awas') || lower.includes('merah')) return 'Awas Tutup Total';
  if (lower.includes('siaga') || lower.includes('ekstrem')) return 'Siaga';
  if (lower.includes('waspada') || lower.includes('kuning')) return 'Waspada';
  return 'Normal';
}

export function buildWeatherSnapshot(cityRegency: string): DestinationWeatherSnapshot {
  const matched =
    SEED_WEATHER_MONITORING.find(
      (w) => w.city_regency.toLowerCase() === cityRegency.toLowerCase()
    ) || SEED_WEATHER_MONITORING[0];
  return {
    city_regency: matched.city_regency,
    temperature_c: matched.current_temp_c,
    condition: matched.condition,
    weather_status: matched.weather_status,
    humidity_percent: matched.humidity_pct,
    wind_speed_kmh: matched.wind_speed_kmh,
    rain_probability: matched.rain_probability,
    forecast: matched.hourly_forecast?.[0]?.condition || matched.condition,
    alert_note: matched.extreme_warning_text,
    source: matched.source,
    last_updated: matched.updated_at,
  };
}

// ============================================================================
// 3. SEED COMPOSITE DESTINASI & COMPATIBILITY EXPORTS (BEBAS CIRCULAR IMPORT)
// ============================================================================
export const MOCK_20_DESTINATIONS: Destination[] = SEED_DESTINATIONS.map((d) => {
  const rules = SEED_ATURAN_DESTINASI.filter((a) => a.destination_id === d.id);
  const weather = buildWeatherSnapshot(d.city_regency);
  return {
    ...d,
    medan_indicator: SEED_INDIKATOR_MEDAN.find((m) => m.destination_id === d.id),
    aturan_destinasi: rules,
    tips: rules,
    scenes_360: SEED_PANORAMA_SCENES.filter((s) => s.destination_id === d.id),
    denah_points: SEED_DENAH_POINTS.filter((p) => p.destination_id === d.id),
    weather,
    weather_status: d.weather_status || weather.weather_status,
  };
});

export const INITIAL_DESTINATION_TRAILS: DestinationTrail[] = SEED_DESTINATION_TRAILS;
export const INITIAL_SOS_TICKETS: SosSignal[] = SEED_SOS_SIGNALS;
export const INITIAL_HAZARD_ALERTS: HazardAlert[] = SEED_HAZARD_ALERTS;
export const INITIAL_REGENCY_HEATMAP: RegencyHeatmapData[] = SEED_REGENCY_HEATMAP;
export const INITIAL_MINANG_PHRASES: MinangPhrase[] = SEED_MINANG_PHRASES;
export const INITIAL_OPEN_TRIPS: OpenTrip[] = SEED_OPEN_TRIPS;
export const INITIAL_EMERGENCY_CONTACTS: EmergencyContact[] = SEED_EMERGENCY_CONTACTS;
export const INITIAL_TOURIST_CHALLENGES: Challenge[] = SEED_CHALLENGES;
export const INITIAL_SYSTEM_NOTIFICATIONS: Notifikasi[] = SEED_NOTIFIKASI;

// ============================================================================
// 4. TELEMETRI BENCHMARK SISTEM (Komplet Nol Undefined)
// ============================================================================
export const INITIAL_SYSTEM_BENCHMARK: SystemBenchmarkMetrics = {
  server_uptime_pct: 99.98,
  api_response_time_ms: 19.4,
  go_engine_latency_ms: 18.2,
  postgres_spatial_query_ms: 34.6,
  panorama_load_speed_sec: 1.15,
  database_connection_pool: 'Supabase PostgreSQL 16 + PostGIS 3.4 (Pool Active: 15 Conn)',
  cache_hit_rate_pct: 94.8,
  backend_version: 'WISGO Go Gin Engine v2.4.0 (FE-1/FE-2 Sync)',
  memory_allocated_mb: 124,
  requests_per_second: 540,
  last_stress_test_date: '24 Nov 2026, 23:00 WIB',
  system_status: 'OPERATIONAL',
  benchmark_history: [
    {
      run_id: 'run-20261124-01',
      timestamp: '2026-11-24T16:00:00Z',
      concurrency: 50,
      total_requests: 500,
      latency_ms: 18,
      latency_p50_ms: 18,
      latency_p95_ms: 42,
      latency_p99_ms: 71,
      throughput_qps: 540,
      error_rate_pct: 0.0,
      memory_usage_mb: 124,
      status: 'OPTIMAL',
    },
    {
      run_id: 'run-20261123-02',
      timestamp: '2026-11-23T14:30:00Z',
      concurrency: 20,
      total_requests: 200,
      latency_ms: 15,
      latency_p50_ms: 15,
      latency_p95_ms: 36,
      latency_p99_ms: 62,
      throughput_qps: 498,
      error_rate_pct: 0.0,
      memory_usage_mb: 118,
      status: 'OPTIMAL',
    },
  ],
};
