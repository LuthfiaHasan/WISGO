// ============================================================================
// DATA REPOSITORY LAYER & LOCALSTORAGE MIGRATION (WISGO V3.0.0)
// Satu Sumber Kebenaran (Single Source of Truth) untuk Seluruh Web Admin
// ============================================================================

import { logSafeClientError } from '../utils/safeErrorLogger';

import {
  AdventurerLevelConfig,
  ApiTelemetryLog,
  AturanDestinasi,
  Category,
  Challenge,
  DenahPoint,
  Destination,
  DestinationClosureReport,
  DestinationContributor,
  DestinationDifficulty,
  DestinationOperationalStatus,
  DestinationReview,
  DestinationTrail,
  DestinationWeatherSnapshot,
  DigitalPassportSpot,
  EmergencyContact,
  HazardAlert,
  IndikatorMedan,
  LevelSettings,
  MinangPhrase,
  NewTour,
  Notifikasi,
  OpenTrip,
  OpenTripOrganizer,
  OpenTripTransaction,
  PackingTemplate,
  PanoramaScene,
  RegencyHeatmapData,
  SavedPlace,
  SosSignal,
  StempVisit,
  SystemBenchmarkMetrics,
  User,
  UserChallengeReward,
  UserProfileExperience,
  WeatherMonitoringItem,
} from '../types/contract';

import {
  SEED_ADVENTURER_LEVELS,
  SEED_API_TELEMETRY_LOGS,
  SEED_ATURAN_DESTINASI,
  SEED_CATEGORIES,
  SEED_CHALLENGES,
  SEED_DENAH_POINTS,
  SEED_DESTINATION_REVIEWS,
  SEED_DESTINATION_REPORTS,
  SEED_DESTINATION_TRAILS,
  SEED_DESTINATIONS,
  SEED_EMERGENCY_CONTACTS,
  SEED_HAZARD_ALERTS,
  SEED_INDIKATOR_MEDAN,
  SEED_MINANG_PHRASES,
  SEED_NEW_TOURS,
  SEED_NOTIFIKASI,
  SEED_OPEN_TRIPS,
  SEED_OPEN_TRIP_TRANSACTIONS,
  SEED_ORGANIZERS,
  SEED_PACKING_TEMPLATES,
  SEED_PANORAMA_SCENES,
  SEED_PASSPORT_SPOTS,
  SEED_REGENCY_HEATMAP,
  SEED_SAVED_PLACES,
  SEED_SHUNLU_POIS,
  SEED_SOS_NEWS,
  SEED_SOS_SIGNALS,
  SEED_STEMP_VISITS,
  SEED_USERS,
  SEED_USER_CHALLENGE_REWARDS,
  SEED_USER_PROFILES,
  SEED_WEATHER_MONITORING,
  categoryNameToId,
} from '../data/mockDatabaseV2';

import {
  DEFAULT_CHECKIN_RADIUS_M,
  DEFAULT_LEVEL_STEP_POINT,
  INITIAL_SYSTEM_BENCHMARK,
  calculateAdventurerLevel,
  calculateContributorStarGrade,
  getCategorySvgPath,
  getRecommendedPointsForDifficulty,
  inferDefaultRequiresTrekking,
  inferDifficultyFromTrekking,
  normalizeCanonicalTrekkingLevel,
  normalizeCellularSignal,
  normalizeDestinationCategory,
  normalizeGuideNeed,
  normalizeHazardSeverity,
  parseFacilitiesListFromText,
  resolveSafeCategoryIconUrl,
  summarizeFacilitiesList,
  toDestinationSlug,
} from '../data/mockDestinations';

import { safeSetLocalStorage } from '../utils/imageOptimizer';
import { resolveDestinationIconItem } from '../data/destinationIcons';

const DB_VERSION_KEY = 'wisgo_v2_db_version';
export const CURRENT_DB_VERSION = '3.5.0';

export const DB_KEYS = {
  CATEGORIES: 'wisgo_v3_db_categories',
  DESTINATIONS: 'wisgo_v3_db_destinations',
  DESTINATION_REPORTS: 'wisgo_v3_db_destination_reports',
  DESTINATION_TRAILS: 'wisgo_v3_db_destination_trails',
  INDIKATOR_MEDAN: 'wisgo_v3_db_indikator_medan',
  ATURAN_DESTINASI: 'wisgo_v3_db_aturan_destinasi',
  PANORAMA_SCENES: 'wisgo_v3_db_panorama_scenes',
  DENAH_POINTS: 'wisgo_v3_db_denah_points',
  DESTINATION_REVIEWS: 'wisgo_v3_db_destination_reviews',
  API_TELEMETRY_LOGS: 'wisgo_v3_db_api_telemetry_logs',
  HAZARD_ALERTS: 'wisgo_v3_db_hazard_alerts',
  SOS_SIGNALS: 'wisgo_v3_db_sos_signals',
  MINANG_PHRASES: 'wisgo_v3_db_minang_phrases',
  EMERGENCY_CONTACTS: 'wisgo_v3_db_emergency_contacts',
  SAVED_PLACES: 'wisgo_v3_db_saved_places',
  STEMP_VISITS: 'wisgo_v3_db_stemp_visits',
  NEW_TOURS: 'wisgo_v3_db_new_tours',
  CHALLENGES: 'wisgo_v3_db_challenges',
  USER_CHALLENGE_REWARDS: 'wisgo_v3_db_user_challenge_rewards',
  USERS: 'wisgo_v3_db_users',
  OPEN_TRIPS: 'wisgo_v3_db_open_trips',
  NOTIFIKASI: 'wisgo_v3_db_notifikasi',
  ORGANIZERS: 'wisgo_v3_db_organizers',
  OPEN_TRIP_TRANSACTIONS: 'wisgo_v3_db_open_trip_transactions',
  PACKING_TEMPLATES: 'wisgo_v3_db_packing_templates',
  WEATHER_MONITORING: 'wisgo_v3_db_weather_monitoring',
  ADVENTURER_LEVELS: 'wisgo_v3_db_adventurer_levels',
  LEVEL_SETTINGS: 'wisgo_v3_db_level_settings',
  USER_PROFILES: 'wisgo_v3_db_user_profiles',
  REGENCY_HEATMAP: 'wisgo_v3_db_regency_heatmap',
  SYSTEM_BENCHMARK: 'wisgo_v3_db_system_benchmark',
  SOS_NEWS: 'wisgo_v3_db_sos_news',
  SHUNLU_POIS: 'wisgo_v3_db_shunlu_pois',
} as const;

const LEGACY_KEYS_TO_PURGE = [
  'wisgo_dispar_destinations_v2',
  'rancakin_dispar_destinations_v2',
  'wisgo_dispar_partners_v2',
  'wisgo_dispar_pungli_v2',
  'wisgo_dispar_sos_v2',
  'wisgo_dispar_hazard_v2',
  'wisgo_dispar_groups_v2',
  'wisgo_community_submissions_v2',
  'wisgo_tourist_challenges',
  'wisgo_checklist_challenges',
  'wisgo_checklist_claims',
  'wisgo_tourist_ugc_submissions',
  'wisgo_tourist_reviews',
  'wisgo_minang_phrases_v1',
  'wisgo_culture_events_v1',
  'wisgo_gaode_rankings_v1',
  'wisgo_gaode_config_v1',
  'wisgo_open_trips_v1',
  'wisgo_emergency_contacts',
  'wisgo_system_benchmark_v1',
  'wisgo_regency_heatmap_v2',
  'wisgo_passport_metrics_v2',
  'wisgo_system_notifications',
  'wisgo_v2_db_categories',
  'wisgo_v2_db_destinations',
  'wisgo_v2_db_indikator_medan',
  'wisgo_v2_db_aturan_destinasi',
  'wisgo_v2_db_official_tariffs',
  'wisgo_v2_db_panorama_scenes',
  'wisgo_v2_db_panorama_hotspots',
  'wisgo_v2_db_offline_bundles',
  'wisgo_v2_db_visit_points',
  'wisgo_v2_db_gaode_rankings',
  'wisgo_v2_db_pungli_reports',
  'wisgo_v2_db_destination_reviews',
  'wisgo_v2_db_api_telemetry_logs',
  'wisgo_v2_db_hazard_alerts',
  'wisgo_v2_db_sos_signals',
  'wisgo_v2_db_minang_phrases',
  'wisgo_v2_db_emergency_contacts',
  'wisgo_v2_db_cultural_events',
  'wisgo_v2_db_saved_places',
  'wisgo_v2_db_stemp_visits',
  'wisgo_v2_db_new_tours',
  'wisgo_v2_db_challenges',
  'wisgo_v2_db_user_challenge_rewards',
  'wisgo_v2_db_users',
  'wisgo_v2_db_open_trips',
  'wisgo_v2_db_notifikasi',
  'wisgo_v2_db_organizers',
  'wisgo_v2_db_open_trip_transactions',
  'wisgo_v2_db_packing_templates',
  'wisgo_v2_db_weather_monitoring',
  'wisgo_v2_db_adventurer_levels',
  'wisgo_v2_db_user_profiles',
  'wisgo_v2_db_posting_templates',
  'wisgo_v2_db_review_settings',
  'wisgo_v3_db_partners',
  'wisgo_v3_db_official_tariffs',
  'wisgo_v3_db_gaode_rankings',
  'wisgo_v3_db_gaode_config',
  'wisgo_v3_db_posting_templates',
  'wisgo_v3_db_review_settings',
  'wisgo_v3_db_cultural_events',
  'wisgo_v3_bmkg_emergency_override',
  'wisgo_v3_db_pungli_reports',
];

function seedFreshV3Tables(): void {
  safeSetLocalStorage(DB_KEYS.CATEGORIES, JSON.stringify(SEED_CATEGORIES));
  safeSetLocalStorage(DB_KEYS.DESTINATIONS, JSON.stringify(SEED_DESTINATIONS));
  safeSetLocalStorage(DB_KEYS.DESTINATION_REPORTS, JSON.stringify(SEED_DESTINATION_REPORTS));
  safeSetLocalStorage(DB_KEYS.DESTINATION_TRAILS, JSON.stringify(SEED_DESTINATION_TRAILS));
  safeSetLocalStorage(DB_KEYS.INDIKATOR_MEDAN, JSON.stringify(SEED_INDIKATOR_MEDAN));
  safeSetLocalStorage(DB_KEYS.ATURAN_DESTINASI, JSON.stringify(SEED_ATURAN_DESTINASI));
  safeSetLocalStorage(DB_KEYS.PANORAMA_SCENES, JSON.stringify(SEED_PANORAMA_SCENES));
  safeSetLocalStorage(DB_KEYS.DENAH_POINTS, JSON.stringify(SEED_DENAH_POINTS));
  safeSetLocalStorage(DB_KEYS.DESTINATION_REVIEWS, JSON.stringify(SEED_DESTINATION_REVIEWS));
  safeSetLocalStorage(DB_KEYS.API_TELEMETRY_LOGS, JSON.stringify(SEED_API_TELEMETRY_LOGS));
  safeSetLocalStorage(DB_KEYS.HAZARD_ALERTS, JSON.stringify(SEED_HAZARD_ALERTS));
  safeSetLocalStorage(DB_KEYS.SOS_SIGNALS, JSON.stringify(SEED_SOS_SIGNALS));
  safeSetLocalStorage(DB_KEYS.MINANG_PHRASES, JSON.stringify(SEED_MINANG_PHRASES));
  safeSetLocalStorage(DB_KEYS.EMERGENCY_CONTACTS, JSON.stringify(SEED_EMERGENCY_CONTACTS));
  safeSetLocalStorage(DB_KEYS.SAVED_PLACES, JSON.stringify(SEED_SAVED_PLACES));
  safeSetLocalStorage(DB_KEYS.STEMP_VISITS, JSON.stringify(SEED_STEMP_VISITS));
  safeSetLocalStorage(DB_KEYS.NEW_TOURS, JSON.stringify(SEED_NEW_TOURS));
  safeSetLocalStorage(DB_KEYS.CHALLENGES, JSON.stringify(SEED_CHALLENGES));
  safeSetLocalStorage(DB_KEYS.USER_CHALLENGE_REWARDS, JSON.stringify(SEED_USER_CHALLENGE_REWARDS));
  safeSetLocalStorage(DB_KEYS.USERS, JSON.stringify(SEED_USERS));
  safeSetLocalStorage(DB_KEYS.OPEN_TRIPS, JSON.stringify(SEED_OPEN_TRIPS));
  safeSetLocalStorage(DB_KEYS.NOTIFIKASI, JSON.stringify(SEED_NOTIFIKASI));
  safeSetLocalStorage(DB_KEYS.ORGANIZERS, JSON.stringify(SEED_ORGANIZERS));
  safeSetLocalStorage(DB_KEYS.OPEN_TRIP_TRANSACTIONS, JSON.stringify(SEED_OPEN_TRIP_TRANSACTIONS));
  safeSetLocalStorage(DB_KEYS.PACKING_TEMPLATES, JSON.stringify(SEED_PACKING_TEMPLATES));
  safeSetLocalStorage(DB_KEYS.WEATHER_MONITORING, JSON.stringify(SEED_WEATHER_MONITORING));
  safeSetLocalStorage(DB_KEYS.ADVENTURER_LEVELS, JSON.stringify(SEED_ADVENTURER_LEVELS));
  safeSetLocalStorage(
    DB_KEYS.LEVEL_SETTINGS,
    JSON.stringify({ level_step_point: DEFAULT_LEVEL_STEP_POINT, updated_at: new Date().toISOString() })
  );
  safeSetLocalStorage(DB_KEYS.USER_PROFILES, JSON.stringify(SEED_USER_PROFILES));
  safeSetLocalStorage(DB_KEYS.REGENCY_HEATMAP, JSON.stringify(SEED_REGENCY_HEATMAP));
  safeSetLocalStorage(DB_KEYS.SYSTEM_BENCHMARK, JSON.stringify(INITIAL_SYSTEM_BENCHMARK));
  safeSetLocalStorage(DB_KEYS.SOS_NEWS, JSON.stringify(SEED_SOS_NEWS));
  safeSetLocalStorage(DB_KEYS.SHUNLU_POIS, JSON.stringify(SEED_SHUNLU_POIS));
}

export function initializeAndMigrateDatabase(forceReset = false): void {
  try {
    const installedVersion = localStorage.getItem(DB_VERSION_KEY);
    if (forceReset || installedVersion !== CURRENT_DB_VERSION) {
      for (const k of LEGACY_KEYS_TO_PURGE) {
        localStorage.removeItem(k);
      }
      seedFreshV3Tables();
      localStorage.setItem(DB_VERSION_KEY, CURRENT_DB_VERSION);
    }
  } catch (err) {
    logSafeClientError('dbRepository.initializeAndMigrateDatabase', err);
  }
}

initializeAndMigrateDatabase();

// ============================================================================
// GENERIC TABLE HELPERS
// ============================================================================
function readTable<T>(key: string, fallback: T[]): T[] {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return fallback;
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : fallback;
  } catch {
    return fallback;
  }
}

function writeTable<T>(key: string, data: T[]): void {
  safeSetLocalStorage(key, JSON.stringify(data));
}

function stripLegacyMedanFields(raw: IndikatorMedan & Record<string, unknown>, destId: string): IndikatorMedan {
  const rawList = Array.isArray(raw.facilities_list)
    ? Array.from(
        new Set(
          raw.facilities_list
            .map((v) => String(v || '').trim())
            .filter(Boolean)
        )
      )
    : undefined;
  const summaryFacilities =
    rawList && rawList.length > 0
      ? summarizeFacilitiesList(rawList)
      : raw.facilities || 'Toilet, Musala & Parkir Lengkap';

  const parsedFromText =
    (!rawList || rawList.length === 0) && raw.facilities
      ? parseFacilitiesListFromText(raw.facilities)
      : rawList;
  return {
    id: raw.id || `med-${destId}`,
    destination_id: destId,
    vehicle_access: raw.vehicle_access || 'Mobil OK',
    trekking_level:
      typeof raw.trekking_level === 'string'
        ? normalizeCanonicalTrekkingLevel(raw.trekking_level)
        : '',
    cellular_signal: normalizeCellularSignal(raw.cellular_signal) || undefined,
    facilities: summaryFacilities,
    facilities_list: parsedFromText,
    guide_need: normalizeGuideNeed(raw.guide_need),
    terrain_note: raw.terrain_note || raw.readiness_notes || '',
    readiness_notes: raw.readiness_notes || raw.terrain_note || '',
  };
}

function resolveDestinationDifficulty(raw: Destination): DestinationDifficulty {
  if (raw.difficulty === 'Easy' || raw.difficulty === 'Medium' || raw.difficulty === 'Hard') {
    return raw.difficulty;
  }
  return inferDifficultyFromTrekking(raw.medan_indicator?.trekking_level, raw.is_hidden_gem);
}

function stripLegacyDestinationFields(raw: Destination & Record<string, unknown>): Destination {
  const destCategories = readTable<Category>(DB_KEYS.CATEGORIES, SEED_CATEGORIES).filter(
    (c) => c.module_type === 'destination'
  );
  const matchedCat = destCategories.find(
    (c) =>
      (raw.category_id && c.id === raw.category_id) ||
      (raw.category && c.name.toLowerCase() === String(raw.category).trim().toLowerCase())
  );
  const resolvedCategoryName = matchedCat
    ? matchedCat.name
    : normalizeDestinationCategory(raw.category);
  const resolvedCategoryId = matchedCat
    ? matchedCat.id
    : raw.category_id && raw.category_id.startsWith('cat-') && !raw.category_id.startsWith('cat-dest-')
      ? raw.category_id
      : categoryNameToId(normalizeDestinationCategory(raw.category));

  const difficulty = resolveDestinationDifficulty(raw);
  const rawPoints = Number(raw.checkin_points);
  const checkin_points =
    Number.isFinite(rawPoints) && rawPoints > 0
      ? Math.round(rawPoints)
      : getRecommendedPointsForDifficulty(difficulty);
  const rawCheckinRadius = Number(raw.checkin_radius_m);
  const checkin_radius_m =
    Number.isFinite(rawCheckinRadius) && rawCheckinRadius >= 50
      ? Math.min(1000, Math.round(rawCheckinRadius))
      : DEFAULT_CHECKIN_RADIUS_M;

  const resolvedIcon = resolveDestinationIconItem(
    raw.icon_key,
    resolvedCategoryName,
    raw.name
  );

  const cleanGallery = Array.isArray(raw.gallery_images)
    ? Array.from(new Set(raw.gallery_images.map((u) => String(u || '').trim()).filter(Boolean)))
    : undefined;

  const clean: Destination = {
    id: raw.id,
    slug: raw.slug || toDestinationSlug(raw.name || raw.id),
    name: raw.name,
    category_id: resolvedCategoryId,
    category: resolvedCategoryName,
    icon_key: resolvedIcon.key,
    icon_asset: resolvedIcon.mobileAssetPath,
    province: raw.province || 'Sumatera Barat',
    province_code: raw.province_code || '13',
    city_regency: raw.city_regency || 'Kota Padang',
    sub_region: raw.sub_region ? String(raw.sub_region) : undefined,
    description: raw.description || '',
    latitude: Number(raw.latitude ?? -0.9471),
    longitude: Number(raw.longitude ?? 100.3543),
    geog: raw.geog || `SRID=4326;POINT(${Number(raw.longitude ?? 100.3543).toFixed(6)} ${Number(raw.latitude ?? -0.9471).toFixed(6)})`,
    elevation_m: raw.elevation_m,
    cover_image: raw.cover_image || '/assets/synced/panorama_sumbar_default.jpg',
    gallery_images: cleanGallery && cleanGallery.length > 0 ? cleanGallery : undefined,
    submitted_by_user_id: raw.submitted_by_user_id,
    submitted_by_name:
      raw.submitted_by_name ||
      (Array.isArray(raw.contributors) && raw.contributors[0]?.name
        ? raw.contributors[0].name
        : undefined),
    contributors: Array.isArray(raw.contributors) ? raw.contributors : undefined,
    distance_km: Number(raw.distance_km ?? 20),
    is_hidden_gem: Boolean(raw.is_hidden_gem || resolvedCategoryName === 'Hidden Gem'),
    verification_status: raw.verification_status,
    verified_at: raw.verified_at,
    notification_sent_at: raw.notification_sent_at,
    admin_notes: raw.admin_notes,
    contributor_name: raw.contributor_name,
    is_new: raw.is_new,
    opening_hours: raw.opening_hours || '08.00 - 17.00 WIB',
    difficulty,
    checkin_points,
    checkin_radius_m,
    operational_status:
      raw.operational_status === 'temporarily_closed' ||
      raw.operational_status === 'permanently_closed'
        ? raw.operational_status
        : 'active',
    closure_reason: raw.closure_reason,
    closed_at: raw.closed_at,
    is_new_highlight: Boolean(raw.is_new_highlight),
    new_until: raw.new_until,
    offline_radius_km:
      Number.isFinite(Number(raw.offline_radius_km)) && Number(raw.offline_radius_km) > 0
        ? Math.round(Number(raw.offline_radius_km))
        : Number.isFinite(Number(raw.offline_radius_m)) && Number(raw.offline_radius_m) >= 1000
          ? Math.round(Number(raw.offline_radius_m) / 1000)
          : 15,
    offline_radius_m:
      Number.isFinite(Number(raw.offline_radius_km)) && Number(raw.offline_radius_km) > 0
        ? Math.round(Number(raw.offline_radius_km) * 1000)
        : Number.isFinite(Number(raw.offline_radius_m)) && Number(raw.offline_radius_m) > 0
          ? Math.round(Number(raw.offline_radius_m))
          : 15000,
    weather_status: raw.weather_status,
    rating: typeof raw.rating === 'number' ? raw.rating : undefined,
    reviews_count: typeof raw.reviews_count === 'number' ? raw.reviews_count : undefined,
    created_at: raw.created_at,
    updated_at: raw.updated_at,
  };
  return clean;
}

// ============================================================================
// 1. CATEGORIES REPO (CRUD Penuh + Ikon Dinamis + Safe Delete)
// ============================================================================
export const CategoriesRepo = {
  getAll: (): Category[] =>
    readTable<Category>(DB_KEYS.CATEGORIES, SEED_CATEGORIES).map((c) => {
      if (c.module_type !== 'destination') return c;
      return {
        ...c,
        icon_url: resolveSafeCategoryIconUrl(c.icon_url, c.name),
        requires_trekking:
          typeof c.requires_trekking === 'boolean'
            ? c.requires_trekking
            : inferDefaultRequiresTrekking(c.name || c.slug),
        is_active: c.is_active !== false,
      };
    }),
  getByModule: (moduleType: string): Category[] =>
    CategoriesRepo.getAll().filter((c) => c.module_type === moduleType),
  getActiveByModule: (moduleType: string): Category[] =>
    CategoriesRepo.getAll().filter(
      (c) => c.module_type === moduleType && c.is_active !== false
    ),
  getById: (id: string): Category | undefined =>
    CategoriesRepo.getAll().find((c) => c.id === id),
  syncDestinationCategoriesFromBackend: (remoteCats: Category[]): Category[] => {
    const others = CategoriesRepo.getAll().filter((c) => c.module_type !== 'destination');
    const existingDest = CategoriesRepo.getAll().filter((c) => c.module_type === 'destination');
    const normalizedRemote: Category[] = remoteCats.map((cat) => {
      const existing = existingDest.find(
        (e) =>
          e.id === cat.id ||
          (cat.slug && e.slug && e.slug.toLowerCase() === cat.slug.toLowerCase())
      );
      return {
        ...existing,
        ...cat,
        module_type: 'destination',
        slug: cat.slug || existing?.slug || toDestinationSlug(cat.name),
        icon_url: resolveSafeCategoryIconUrl(cat.icon_url || existing?.icon_url, cat.name),
        requires_trekking:
          typeof cat.requires_trekking === 'boolean'
            ? cat.requires_trekking
            : inferDefaultRequiresTrekking(cat.name || cat.slug),
        is_active: cat.is_active !== false,
        destination_count:
          typeof cat.destination_count === 'number'
            ? cat.destination_count
            : existing?.destination_count,
      };
    });
    const combined = [...normalizedRemote, ...others];
    writeTable(DB_KEYS.CATEGORIES, combined);
    return normalizedRemote;
  },
  resolveIconForDestination: (categoryId?: string, categoryName?: string): string => {
    const destCats = CategoriesRepo.getByModule('destination');
    const matched = destCats.find(
      (c) =>
        (categoryId && c.id === categoryId) ||
        (categoryName && c.name.toLowerCase() === categoryName.trim().toLowerCase())
    );
    return matched?.icon_url || getCategorySvgPath(categoryName);
  },
  save: (cat: Category): Category[] => {
    const list = CategoriesRepo.getAll();
    const trimmedName = cat.name.trim();
    const slug = (cat.slug || toDestinationSlug(trimmedName) || `cat-${Date.now()}`).trim();
    const id = cat.id?.trim() || `cat-${slug}`;
    const moduleType = cat.module_type || 'destination';
    const normalized: Category = {
      ...cat,
      id,
      slug,
      name: trimmedName,
      icon_url: cat.icon_url || '/assets/synced/cat_alam_geopark.svg',
      module_type: moduleType,
      requires_trekking:
        moduleType === 'destination'
          ? typeof cat.requires_trekking === 'boolean'
            ? cat.requires_trekking
            : inferDefaultRequiresTrekking(trimmedName || slug)
          : cat.requires_trekking,
      is_active: cat.is_active !== false,
      created_at: cat.created_at || new Date().toISOString(),
    };
    const idx = list.findIndex((c) => c.id === id);
    const updated = [...list];
    const previousName = idx >= 0 ? list[idx].name : null;
    if (idx >= 0) updated[idx] = normalized;
    else updated.push(normalized);
    writeTable(DB_KEYS.CATEGORIES, updated);

    // Sinkronkan nama kategori / fasilitas di destinasi jika nama diubah
    if (normalized.module_type === 'destination' && previousName && previousName !== trimmedName) {
      const dests = readTable<Destination>(DB_KEYS.DESTINATIONS, SEED_DESTINATIONS);
      let changed = false;
      const updatedDests = dests.map((d) => {
        if (d.category_id === id || d.category === previousName) {
          changed = true;
          return { ...d, category_id: id, category: trimmedName };
        }
        return d;
      });
      if (changed) {
        writeTable(DB_KEYS.DESTINATIONS, updatedDests);
      }
    } else if (normalized.module_type === 'facility' && previousName && previousName !== trimmedName) {
      const medans = IndikatorMedanRepo.getAll();
      let changed = false;
      const updatedMedans = medans.map((m) => {
        if (m.facilities_list?.includes(previousName)) {
          changed = true;
          const nextList = Array.from(
            new Set(m.facilities_list.map((f) => (f === previousName ? trimmedName : f)))
          );
          return { ...m, facilities_list: nextList, facilities: summarizeFacilitiesList(nextList) };
        }
        return m;
      });
      if (changed) {
        writeTable(DB_KEYS.INDIKATOR_MEDAN, updatedMedans);
      }
    }
    return updated;
  },
  countDestinationsUsing: (categoryId: string): number => {
    const cat = CategoriesRepo.getById(categoryId);
    if (cat?.module_type === 'facility') {
      const medans = IndikatorMedanRepo.getAll();
      return medans.filter((m) =>
        (m.facilities_list || []).some((f) => f.toLowerCase() === cat.name.toLowerCase())
      ).length;
    }
    const dests = readTable<Destination>(DB_KEYS.DESTINATIONS, SEED_DESTINATIONS);
    return dests.filter(
      (d) =>
        d.category_id === categoryId ||
        (cat && d.category.toLowerCase() === cat.name.toLowerCase())
    ).length;
  },
  delete: (
    categoryId: string,
    reassignToCategoryId?: string
  ): { ok: boolean; error?: string; usedCount?: number; categories: Category[] } => {
    const list = CategoriesRepo.getAll();
    const target = list.find((c) => c.id === categoryId);
    if (!target) {
      return { ok: false, error: 'Item tidak ditemukan.', categories: list };
    }
    const usedCount = CategoriesRepo.countDestinationsUsing(categoryId);

    if (target.module_type === 'facility') {
      if (usedCount > 0) {
        const replacement = reassignToCategoryId
          ? list.find((c) => c.id === reassignToCategoryId && c.module_type === 'facility')
          : undefined;
        const medans = IndikatorMedanRepo.getAll().map((m) => {
          const cur = m.facilities_list || [];
          if (!cur.some((f) => f.toLowerCase() === target.name.toLowerCase())) return m;
          const nextList = Array.from(
            new Set(
              cur
                .map((f) =>
                  f.toLowerCase() === target.name.toLowerCase() ? replacement?.name || '' : f
                )
                .filter(Boolean)
            )
          );
          return { ...m, facilities_list: nextList, facilities: summarizeFacilitiesList(nextList) };
        });
        writeTable(DB_KEYS.INDIKATOR_MEDAN, medans);
      }
      const remaining = list.filter((c) => c.id !== categoryId);
      writeTable(DB_KEYS.CATEGORIES, remaining);
      return { ok: true, categories: remaining };
    }

    if (usedCount > 0) {
      if (!reassignToCategoryId || reassignToCategoryId === categoryId) {
        return {
          ok: false,
          usedCount,
          error: `Kategori "${target.name}" masih dipakai oleh ${usedCount} destinasi aktif. Pindahkan destinasi ke kategori lain terlebih dahulu.`,
          categories: list,
        };
      }
      const replacement = list.find((c) => c.id === reassignToCategoryId);
      if (!replacement) {
        return {
          ok: false,
          usedCount,
          error: 'Kategori tujuan pemindahan tidak ditemukan.',
          categories: list,
        };
      }
      const dests = readTable<Destination>(DB_KEYS.DESTINATIONS, SEED_DESTINATIONS);
      const reassigned = dests.map((d) =>
        d.category_id === categoryId || d.category.toLowerCase() === target.name.toLowerCase()
          ? { ...d, category_id: replacement.id, category: replacement.name }
          : d
      );
      writeTable(DB_KEYS.DESTINATIONS, reassigned);
    }
    const remaining = list.filter((c) => c.id !== categoryId);
    writeTable(DB_KEYS.CATEGORIES, remaining);
    return { ok: true, categories: remaining };
  },
};

// ============================================================================
// 2. INDIKATOR MEDAN REPO (4 Indikator Kanonik)
// ============================================================================
export const IndikatorMedanRepo = {
  getAll: (): IndikatorMedan[] =>
    readTable<IndikatorMedan>(DB_KEYS.INDIKATOR_MEDAN, SEED_INDIKATOR_MEDAN).map((m) =>
      stripLegacyMedanFields(m as IndikatorMedan & Record<string, unknown>, m.destination_id)
    ),
  getByDestinationId: (destId: string): IndikatorMedan | undefined =>
    IndikatorMedanRepo.getAll().find((m) => m.destination_id === destId),
  save: (item: IndikatorMedan): void => {
    const clean = stripLegacyMedanFields(
      item as IndikatorMedan & Record<string, unknown>,
      item.destination_id
    );
    const list = IndikatorMedanRepo.getAll();
    const idx = list.findIndex((m) => m.destination_id === clean.destination_id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = clean;
    else updated.push(clean);
    writeTable(DB_KEYS.INDIKATOR_MEDAN, updated);
  },
};

// ============================================================================
// 3. ATURAN DESTINASI REPO (Sinkron Dua Arah dengan tips)
// ============================================================================
export const AturanDestinasiRepo = {
  getAll: (): AturanDestinasi[] => readTable<AturanDestinasi>(DB_KEYS.ATURAN_DESTINASI, SEED_ATURAN_DESTINASI),
  getByDestinationId: (destId: string): AturanDestinasi[] =>
    AturanDestinasiRepo.getAll().filter((a) => a.destination_id === destId),
  save: (item: AturanDestinasi): void => {
    const list = AturanDestinasiRepo.getAll();
    const idx = list.findIndex((a) => a.id === item.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = item;
    else updated.push(item);
    writeTable(DB_KEYS.ATURAN_DESTINASI, updated);
  },
  replaceForDestination: (destId: string, items: AturanDestinasi[]): void => {
    const others = AturanDestinasiRepo.getAll().filter((a) => a.destination_id !== destId);
    const normalized = items.map((a, index) => ({
      ...a,
      id: a.id || `art-${destId}-${Date.now()}-${index}`,
      destination_id: destId,
    }));
    writeTable(DB_KEYS.ATURAN_DESTINASI, [...others, ...normalized]);
  },
  delete: (id: string): void => {
    writeTable(
      DB_KEYS.ATURAN_DESTINASI,
      AturanDestinasiRepo.getAll().filter((a) => a.id !== id)
    );
  },
};

// ============================================================================
// 4. STUDIO PANORAMA 360° REPO (Pure Panorama — Nol Hotspot)
// ============================================================================
function normalizePanoramaScene(
  scene: PanoramaScene & { type?: string },
  fallbackDestId?: string
): PanoramaScene {
  const rawType = (scene.scene_type || scene.type || '').toLowerCase().trim();
  return {
    id: String(scene.id || '').trim(),
    destination_id: String(scene.destination_id || fallbackDestId || '').trim(),
    title: String(scene.title || '').trim(),
    scene_type: rawType === 'aerial' ? 'aerial' : 'ground',
    view_mode: scene.view_mode || 'photo_panorama',
    image_resolution: scene.image_resolution || '4K Equirectangular Panorama',
    panorama_url: scene.panorama_url || '/assets/synced/panorama_sumbar_default.jpg',
    upload_format: scene.upload_format || 'equirectangular',
    initial_pitch: Number.isFinite(Number(scene.initial_pitch)) ? Number(scene.initial_pitch) : 0,
    initial_yaw: Number.isFinite(Number(scene.initial_yaw)) ? Number(scene.initial_yaw) : 0,
    is_default_scene: Boolean(scene.is_default_scene),
    created_at: scene.created_at || new Date().toISOString(),
  };
}

export const Studio360Repo = {
  getScenes: (destId?: string): PanoramaScene[] => {
    const scenes = readTable<PanoramaScene>(DB_KEYS.PANORAMA_SCENES, SEED_PANORAMA_SCENES);
    if (!destId) return scenes;
    const norm = destId.trim().toLowerCase();
    return scenes.filter((s) => s.destination_id.trim().toLowerCase() === norm);
  },
  saveScene: (scene: PanoramaScene & { type?: string }): PanoramaScene[] => {
    const list = readTable<PanoramaScene>(DB_KEYS.PANORAMA_SCENES, SEED_PANORAMA_SCENES);
    const normalized = normalizePanoramaScene(scene);
    const idx = list.findIndex((s) => s.id.toLowerCase() === normalized.id.toLowerCase());
    const updated = [...list];
    if (idx >= 0) updated[idx] = normalized;
    else updated.push(normalized);
    writeTable(DB_KEYS.PANORAMA_SCENES, updated);
    return updated;
  },
  replaceByDestination: (
    destId: string,
    incomingScenes: Array<PanoramaScene & { type?: string }>
  ): PanoramaScene[] => {
    const norm = destId.trim().toLowerCase();
    const existing = readTable<PanoramaScene>(DB_KEYS.PANORAMA_SCENES, SEED_PANORAMA_SCENES);
    const others = existing.filter((s) => s.destination_id.trim().toLowerCase() !== norm);
    const normalizedIncoming = incomingScenes
      .filter((s) => s && typeof s.id === 'string' && s.id.trim().length > 0)
      .map((s) => normalizePanoramaScene(s, destId));
    const merged = [...others, ...normalizedIncoming];
    writeTable(DB_KEYS.PANORAMA_SCENES, merged);
    return merged;
  },
  deleteScene: (sceneId: string): PanoramaScene[] => {
    const target = sceneId.trim().toLowerCase();
    const filtered = readTable<PanoramaScene>(DB_KEYS.PANORAMA_SCENES, SEED_PANORAMA_SCENES).filter(
      (s) => s.id.trim().toLowerCase() !== target
    );
    writeTable(DB_KEYS.PANORAMA_SCENES, filtered);
    return filtered;
  },
};

// ============================================================================
// 6. DENAH KAWASAN 2D REPO (PARKIR, TOILET, MUSHOLLA, LOKET)
// ============================================================================
export const DenahPointsRepo = {
  getAll: (): DenahPoint[] => readTable<DenahPoint>(DB_KEYS.DENAH_POINTS, SEED_DENAH_POINTS),
  getByDestinationId: (destId: string): DenahPoint[] =>
    DenahPointsRepo.getAll().filter((p) => p.destination_id === destId),
  save: (point: DenahPoint): DenahPoint[] => {
    const list = DenahPointsRepo.getAll();
    const idx = list.findIndex((p) => p.id === point.id);
    const updated = [...list];
    const normalized: DenahPoint = {
      ...point,
      x: Math.max(2, Math.min(98, Number(point.x ?? 50))),
      y: Math.max(2, Math.min(98, Number(point.y ?? 50))),
    };
    if (idx >= 0) updated[idx] = normalized;
    else updated.push(normalized);
    writeTable(DB_KEYS.DENAH_POINTS, updated);
    return updated;
  },
  delete: (id: string): DenahPoint[] => {
    const filtered = DenahPointsRepo.getAll().filter((p) => p.id !== id);
    writeTable(DB_KEYS.DENAH_POINTS, filtered);
    return filtered;
  },
};

// ============================================================================
// 7. WEATHER MONITORING REPO (Open-Meteo Live + Sync Hazard Alerts)
// ============================================================================
function mapWmoCodeToIndonesian(code: number): {
  condition: string;
  weather_status: 'Aman' | 'Waspada Hujan' | 'Siaga Cuaca Ekstrem';
  is_extreme: boolean;
} {
  if (code === 0) return { condition: 'Cerah', weather_status: 'Aman', is_extreme: false };
  if (code <= 3) return { condition: 'Cerah Berawan', weather_status: 'Aman', is_extreme: false };
  if (code === 45 || code === 48) return { condition: 'Berkabut Tebal', weather_status: 'Waspada Hujan', is_extreme: false };
  if (code >= 51 && code <= 63) return { condition: 'Hujan Ringan – Sedang', weather_status: 'Waspada Hujan', is_extreme: false };
  if (code >= 65 && code <= 82) return { condition: 'Hujan Lebat', weather_status: 'Siaga Cuaca Ekstrem', is_extreme: true };
  if (code >= 95) return { condition: 'Badai Petir & Angin Kencang', weather_status: 'Siaga Cuaca Ekstrem', is_extreme: true };
  return { condition: 'Berawan', weather_status: 'Aman', is_extreme: false };
}

export const WeatherMonitoringRepo = {
  getAll: (): WeatherMonitoringItem[] =>
    readTable<WeatherMonitoringItem>(DB_KEYS.WEATHER_MONITORING, SEED_WEATHER_MONITORING),
  getSnapshotForRegency: (cityRegency: string): DestinationWeatherSnapshot => {
    const list = WeatherMonitoringRepo.getAll();
    const matched =
      list.find((w) => w.city_regency.toLowerCase() === cityRegency.toLowerCase()) ||
      list[0] ||
      SEED_WEATHER_MONITORING[0];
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
  },
  updateCondition: (
    id: string,
    condition: string,
    temp_c: number,
    is_extreme: boolean,
    warning_text?: string
  ): WeatherMonitoringItem[] => {
    const list = WeatherMonitoringRepo.getAll();
    const status: WeatherMonitoringItem['weather_status'] = is_extreme
      ? 'Siaga Cuaca Ekstrem'
      : condition.toLowerCase().includes('hujan')
      ? 'Waspada Hujan'
      : 'Aman';
    const updated = list.map((w) =>
      w.id === id
        ? {
            ...w,
            condition,
            current_temp_c: temp_c,
            weather_status: status,
            is_extreme_weather: is_extreme,
            extreme_warning_text: warning_text !== undefined ? warning_text : w.extreme_warning_text,
            updated_at: new Date().toISOString(),
          }
        : w
    );
    writeTable(DB_KEYS.WEATHER_MONITORING, updated);
    return updated;
  },
  refreshFromOpenMeteo: async (): Promise<{
    items: WeatherMonitoringItem[];
    liveSuccessCount: number;
  }> => {
    const list = WeatherMonitoringRepo.getAll();
    let liveSuccessCount = 0;

    const refreshed = await Promise.all(
      list.map(async (item) => {
        const controller = new AbortController();
        const timeout = setTimeout(() => controller.abort(), 3000);
        try {
          const url = `https://api.open-meteo.com/v1/forecast?latitude=${item.latitude}&longitude=${item.longitude}&current=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m&hourly=temperature_2m,precipitation_probability,weather_code&forecast_days=1&timezone=Asia%2FJakarta`;
          const res = await fetch(url, { signal: controller.signal });
          if (!res.ok) throw new Error(`HTTP ${res.status}`);
          const data = await res.json();
          const current = data?.current;
          if (!current) throw new Error('Missing current payload');

          const mapped = mapWmoCodeToIndonesian(Number(current.weather_code ?? 1));
          const hourlyTimes: string[] = data?.hourly?.time || [];
          const hourlyTemps: number[] = data?.hourly?.temperature_2m || [];
          const hourlyRain: number[] = data?.hourly?.precipitation_probability || [];
          const hourlyCodes: number[] = data?.hourly?.weather_code || [];

          const nowHour = new Date().getHours();
          const startIdx = Math.max(0, Math.min(Math.max(0, hourlyTimes.length - 6), nowHour));
          const hourly_forecast = hourlyTimes.slice(startIdx, startIdx + 6).map((t, i) => {
            const idx = startIdx + i;
            const slotCode = mapWmoCodeToIndonesian(Number(hourlyCodes[idx] ?? current.weather_code ?? 1));
            return {
              hour: String(t).slice(11, 16) || `${String((nowHour + i) % 24).padStart(2, '0')}:00`,
              temp_c: Math.round(Number(hourlyTemps[idx] ?? current.temperature_2m)),
              condition: slotCode.condition,
              rain_prob: Math.round(Number(hourlyRain[idx] ?? 20)),
            };
          });

          liveSuccessCount += 1;
          return {
            ...item,
            current_temp_c: Math.round(Number(current.temperature_2m ?? item.current_temp_c)),
            humidity_pct: Math.round(Number(current.relative_humidity_2m ?? item.humidity_pct)),
            wind_speed_kmh: Math.round(Number(current.wind_speed_10m ?? item.wind_speed_kmh)),
            rain_probability: hourly_forecast[0]?.rain_prob ?? item.rain_probability,
            condition: mapped.condition,
            weather_status: mapped.weather_status,
            is_extreme_weather: mapped.is_extreme,
            extreme_warning_text: mapped.is_extreme
              ? `Peringatan Open-Meteo: ${mapped.condition} di kawasan ${item.destination_name}.`
              : item.extreme_warning_text,
            hourly_forecast: hourly_forecast.length > 0 ? hourly_forecast : item.hourly_forecast,
            source: 'Open-Meteo Live' as const,
            updated_at: new Date().toISOString(),
          };
        } catch {
          return {
            ...item,
            source: 'Regional Cache' as const,
          };
        } finally {
          clearTimeout(timeout);
        }
      })
    );

    writeTable(DB_KEYS.WEATHER_MONITORING, refreshed);
    return { items: refreshed, liveSuccessCount };
  },
};

// ============================================================================
// 9. DESTINATIONS REPO (Join 4 Indikator Medan, Aturan/Tips, 360°, Denah 2D, Cuaca)
// ============================================================================
export const DestinationsRepo = {
  getAll: (): Destination[] => {
    const dests = readTable<Destination>(DB_KEYS.DESTINATIONS, SEED_DESTINATIONS);
    const medans = IndikatorMedanRepo.getAll();
    const aturans = AturanDestinasiRepo.getAll();
    const scenes = Studio360Repo.getScenes();
    const denahPoints = DenahPointsRepo.getAll();

    return dests.map((rawDest) => {
      const d = stripLegacyDestinationFields(rawDest as Destination & Record<string, unknown>);
      const rules = aturans.filter((a) => a.destination_id === d.id);
      const weather = WeatherMonitoringRepo.getSnapshotForRegency(d.city_regency);
      const medan =
        medans.find((m) => m.destination_id === d.id) ||
        stripLegacyMedanFields(
          {
            id: `med-${d.id}`,
            destination_id: d.id,
            vehicle_access: 'Mobil OK',
            trekking_level: 'Datar / Mudah',
            facilities: 'Toilet, Musala & Parkir Lengkap',
            facilities_list: ['Area Parkir', 'Toilet Bersih', 'Musholla'],
            guide_need: 'Mandiri',
            terrain_note: 'Akses standar terpantau Dinas Pariwisata.',
          },
          d.id
        );

      return {
        ...d,
        weather,
        weather_status: d.weather_status || weather.weather_status,
        medan_indicator: medan,
        aturan_destinasi: rules,
        tips: rules,
        scenes_360: scenes.filter((s) => s.destination_id === d.id),
        denah_points: denahPoints.filter((p) => p.destination_id === d.id),
      };
    });
  },
  getById: (id: string): Destination | undefined =>
    DestinationsRepo.getAll().find((d) => d.id === id),
  getBySlug: (slug: string): Destination | undefined =>
    DestinationsRepo.getAll().find((d) => d.slug === slug || d.id === slug),
  save: (item: Destination): Destination[] => {
    const currentRaw = readTable<Destination>(DB_KEYS.DESTINATIONS, SEED_DESTINATIONS);
    const idx = currentRaw.findIndex((d) => d.id === item.id);
    const updated = [...currentRaw];
    const timestamp = new Date().toISOString();

    const cleanCore = stripLegacyDestinationFields({
      ...(item as Destination & Record<string, unknown>),
      updated_at: timestamp,
      created_at: item.created_at || timestamp,
    });

    if (idx >= 0) updated[idx] = cleanCore;
    else updated.unshift(cleanCore);
    writeTable(DB_KEYS.DESTINATIONS, updated);

    // 1. Sinkronisasi 4 Indikator Medan + Multi-Select Fasilitas
    if (item.medan_indicator) {
      IndikatorMedanRepo.save({
        ...item.medan_indicator,
        id: item.medan_indicator.id || `med-${item.id}`,
        destination_id: item.id,
      });
    }

    // 2. Sinkronisasi Dua Arah: tips <-> aturan_destinasi
    const existingRules = AturanDestinasiRepo.getByDestinationId(item.id);
    const hasTips = Array.isArray(item.tips);
    const hasAturan = Array.isArray(item.aturan_destinasi);
    if (hasTips || hasAturan) {
      const existingSig = JSON.stringify(existingRules);
      const tipsSig = hasTips ? JSON.stringify(item.tips) : existingSig;
      const aturanSig = hasAturan ? JSON.stringify(item.aturan_destinasi) : existingSig;

      if (hasTips && tipsSig !== existingSig) {
        AturanDestinasiRepo.replaceForDestination(item.id, item.tips!);
      } else if (hasAturan && aturanSig !== existingSig) {
        AturanDestinasiRepo.replaceForDestination(item.id, item.aturan_destinasi!);
      } else if (idx < 0) {
        AturanDestinasiRepo.replaceForDestination(item.id, item.tips || item.aturan_destinasi || []);
      }
    }

    return DestinationsRepo.getAll();
  },
  delete: (id: string): Destination[] => {
    const filtered = readTable<Destination>(DB_KEYS.DESTINATIONS, SEED_DESTINATIONS).filter(
      (d) => d.id !== id
    );
    writeTable(DB_KEYS.DESTINATIONS, filtered);
    writeTable(
      DB_KEYS.INDIKATOR_MEDAN,
      IndikatorMedanRepo.getAll().filter((m) => m.destination_id !== id)
    );
    writeTable(
      DB_KEYS.ATURAN_DESTINASI,
      AturanDestinasiRepo.getAll().filter((a) => a.destination_id !== id)
    );
    writeTable(
      DB_KEYS.PANORAMA_SCENES,
      Studio360Repo.getScenes().filter((s) => s.destination_id !== id)
    );
    writeTable(
      DB_KEYS.DENAH_POINTS,
      DenahPointsRepo.getAll().filter((p) => p.destination_id !== id)
    );
    return DestinationsRepo.getAll();
  },
  resetToDefault: (): Destination[] => {
    safeSetLocalStorage(DB_KEYS.DESTINATIONS, JSON.stringify(SEED_DESTINATIONS));
    safeSetLocalStorage(DB_KEYS.DESTINATION_REPORTS, JSON.stringify(SEED_DESTINATION_REPORTS));
    safeSetLocalStorage(DB_KEYS.INDIKATOR_MEDAN, JSON.stringify(SEED_INDIKATOR_MEDAN));
    safeSetLocalStorage(DB_KEYS.ATURAN_DESTINASI, JSON.stringify(SEED_ATURAN_DESTINASI));
    safeSetLocalStorage(DB_KEYS.PANORAMA_SCENES, JSON.stringify(SEED_PANORAMA_SCENES));
    safeSetLocalStorage(DB_KEYS.DENAH_POINTS, JSON.stringify(SEED_DENAH_POINTS));
    return DestinationsRepo.getAll();
  },
  syncFromBackend: (remoteDestinations: Destination[]): Destination[] => {
    if (!Array.isArray(remoteDestinations) || remoteDestinations.length === 0) {
      return DestinationsRepo.getAll();
    }

    const existingLocal = DestinationsRepo.getAll();
    const localById = new Map(existingLocal.map((d) => [d.id, d]));
    const localBySlug = new Map(existingLocal.map((d) => [d.slug, d]));

    const nextCores: Destination[] = [];
    const existingMedans = IndikatorMedanRepo.getAll();
    const medanMap = new Map(existingMedans.map((m) => [m.destination_id, m]));
    const existingRules = AturanDestinasiRepo.getAll();
    const rulesByDest = new Map<string, AturanDestinasi[]>();
    existingRules.forEach((r) => {
      const arr = rulesByDest.get(r.destination_id) || [];
      arr.push(r);
      rulesByDest.set(r.destination_id, arr);
    });
    const existingScenes = Studio360Repo.getScenes();
    const scenesByDest = new Map<string, PanoramaScene[]>();
    existingScenes.forEach((sc) => {
      const arr = scenesByDest.get(sc.destination_id) || [];
      arr.push(sc);
      scenesByDest.set(sc.destination_id, arr);
    });

    for (const raw of remoteDestinations) {
      const localMatch = localById.get(raw.id) || (raw.slug ? localBySlug.get(raw.slug) : undefined);
      const cleanCore = stripLegacyDestinationFields({
        ...(localMatch || {}),
        ...(raw as Destination & Record<string, unknown>),
        contributors: raw.contributors || localMatch?.contributors,
        gallery_images:
          Array.isArray(raw.gallery_images) && raw.gallery_images.length > 0
            ? raw.gallery_images
            : localMatch?.gallery_images,
      });
      nextCores.push(cleanCore);

      if (raw.medan_indicator) {
        const localMedan = medanMap.get(cleanCore.id);
        const incomingFacList =
          Array.isArray(raw.medan_indicator.facilities_list) &&
          raw.medan_indicator.facilities_list.length > 0
            ? raw.medan_indicator.facilities_list
            : localMedan?.facilities_list;
        medanMap.set(
          cleanCore.id,
          stripLegacyMedanFields(
            {
              ...(raw.medan_indicator as IndikatorMedan & Record<string, unknown>),
              facilities_list: incomingFacList,
            },
            cleanCore.id
          )
        );
      }

      const incomingTips = Array.isArray(raw.tips) && raw.tips.length > 0
        ? raw.tips
        : Array.isArray(raw.aturan_destinasi) && raw.aturan_destinasi.length > 0
        ? raw.aturan_destinasi
        : null;
      if (incomingTips) {
        rulesByDest.set(
          cleanCore.id,
          incomingTips.map((t, idx) => ({
            ...t,
            id: t.id || `art-${cleanCore.id}-${idx}`,
            destination_id: cleanCore.id,
          }))
        );
      }

      if (Array.isArray(raw.scenes_360)) {
        scenesByDest.set(
          cleanCore.id,
          raw.scenes_360
            .filter((sc): sc is PanoramaScene => Boolean(sc && typeof sc.id === 'string' && sc.id.trim().length > 0))
            .map((sc) => normalizePanoramaScene(sc as PanoramaScene & { type?: string }, cleanCore.id))
        );
      }
    }

    writeTable(DB_KEYS.DESTINATIONS, nextCores);
    writeTable(DB_KEYS.INDIKATOR_MEDAN, Array.from(medanMap.values()));
    writeTable(DB_KEYS.ATURAN_DESTINASI, Array.from(rulesByDest.values()).flat());
    writeTable(DB_KEYS.PANORAMA_SCENES, Array.from(scenesByDest.values()).flat());

    return DestinationsRepo.getAll();
  },
};

// ============================================================================
// 10. JALUR TREKKING OFFLINE KURASI REPO (Migrasi 000012 — destination_trails)
// ============================================================================
export const DestinationTrailsRepo = {
  getAll: (): DestinationTrail[] =>
    readTable<DestinationTrail>(DB_KEYS.DESTINATION_TRAILS, SEED_DESTINATION_TRAILS),
  getByDestinationId: (destId: string): DestinationTrail | undefined => {
    const norm = destId.trim().toLowerCase().replace(/-/g, '_');
    return DestinationTrailsRepo.getAll().find(
      (t) =>
        t.destination_id.toLowerCase() === destId.trim().toLowerCase() ||
        t.destination_id.toLowerCase().replace(/-/g, '_') === norm
    );
  },
  save: (trail: DestinationTrail): DestinationTrail[] => {
    const list = DestinationTrailsRepo.getAll();
    const idx = list.findIndex(
      (t) => t.id === trail.id || t.destination_id === trail.destination_id
    );
    const updated = [...list];
    const normalized: DestinationTrail = {
      ...trail,
      id: trail.id || `trail-${trail.destination_id}`,
      waypoints:
        trail.waypoints && trail.waypoints.length >= 2
          ? trail.waypoints
          : [[trail.trailhead_lat, trail.trailhead_lng]],
      checkpoints: trail.checkpoints || [],
      updated_at: new Date().toISOString(),
    };
    if (idx >= 0) updated[idx] = normalized;
    else updated.unshift(normalized);
    writeTable(DB_KEYS.DESTINATION_TRAILS, updated);
    return updated;
  },
  delete: (idOrDestId: string): DestinationTrail[] => {
    const filtered = DestinationTrailsRepo.getAll().filter(
      (t) => t.id !== idOrDestId && t.destination_id !== idOrDestId
    );
    writeTable(DB_KEYS.DESTINATION_TRAILS, filtered);
    return filtered;
  },
};

// ============================================================================
// 11. MODERASI ULASAN & KONDISI LAPANGAN REPO
// ============================================================================
export const DestinationReviewsRepo = {
  getAll: (): DestinationReview[] =>
    readTable<DestinationReview>(DB_KEYS.DESTINATION_REVIEWS, SEED_DESTINATION_REVIEWS),
  save: (review: DestinationReview): DestinationReview[] => {
    const list = DestinationReviewsRepo.getAll();
    const idx = list.findIndex((r) => r.id === review.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = review;
    else updated.unshift(review);
    writeTable(DB_KEYS.DESTINATION_REVIEWS, updated);
    return updated;
  },
  toggleVisibility: (reviewId: string, reason?: string): DestinationReview[] => {
    const updated = DestinationReviewsRepo.getAll().map((r) =>
      r.id === reviewId
        ? {
            ...r,
            is_hidden: !r.is_hidden,
            admin_moderation_reason: !r.is_hidden
              ? reason || r.admin_moderation_reason || 'Diturunkan oleh administrator karena melanggar panduan komunitas.'
              : undefined,
          }
        : r
    );
    writeTable(DB_KEYS.DESTINATION_REVIEWS, updated);
    return updated;
  },
  deleteWithNotice: (reviewId: string, adminReason?: string): DestinationReview[] => {
    const list = DestinationReviewsRepo.getAll();
    const target = list.find((r) => r.id === reviewId);
    const filtered = list.filter((r) => r.id !== reviewId);
    writeTable(DB_KEYS.DESTINATION_REVIEWS, filtered);
    if (target) {
      NotifikasiRepo.create({
        id: `notif-${Date.now()}`,
        user_id: target.user_id,
        notification_type: 'review_moderation',
        title: 'Ulasan Anda Telah Dimoderasi',
        message: adminReason
          ? `Ulasan Anda dihapus oleh administrator: ${adminReason}`
          : 'Ulasan Anda tidak memenuhi panduan komunitas WISGO.',
        reference_id: target.id,
        is_read: false,
        created_at: new Date().toISOString(),
      });
    }
    return filtered;
  },
};

// ============================================================================
// 12. USULAN DESTINASI BARU REPO (Deteksi Duplikat, Gabung Usulan & Kontributor)
// ============================================================================
function haversineMeters(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const R = 6371000;
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) * Math.sin(dLng / 2);
  return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function normalizeTourTokens(name: string): string[] {
  const stopWords = new Set(['air', 'terjun', 'wisata', 'pantai', 'bukit', 'danau', 'desa', 'nagari', 'tersembunyi', 'dan', 'di']);
  return name
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, ' ')
    .split(/\s+/)
    .filter((w) => w.length >= 3 && !stopWords.has(w));
}

function isLikelyDuplicateTour(a: NewTour, b: NewTour): boolean {
  if (a.id === b.id) return false;
  const sameRegency = a.city_regency.toLowerCase() === b.city_regency.toLowerCase();
  const distMeters = haversineMeters(a.latitude, a.longitude, b.latitude, b.longitude);
  if (distMeters <= 500) return true;
  if (!sameRegency) return false;

  const normA = a.name.trim().toLowerCase();
  const normB = b.name.trim().toLowerCase();
  if (normA === normB || normA.includes(normB) || normB.includes(normA)) return true;

  const tokensA = normalizeTourTokens(a.name);
  const tokensB = new Set(normalizeTourTokens(b.name));
  const shared = tokensA.filter((t) => tokensB.has(t));
  return shared.length >= 2 || (shared.length === 1 && tokensA.length <= 2 && tokensB.size <= 2);
}

export const NewTourRepo = {
  getAll: (): NewTour[] => readTable<NewTour>(DB_KEYS.NEW_TOURS, SEED_NEW_TOURS),
  save: (item: NewTour): NewTour[] => {
    const destCats = CategoriesRepo.getByModule('destination');
    const matchedCat = destCats.find(
      (c) =>
        (item.category_id && c.id === item.category_id) ||
        (item.category && c.name.toLowerCase() === item.category.trim().toLowerCase())
    );
    const resolvedName = matchedCat ? matchedCat.name : item.category || 'Alam & Geopark';
    const resolvedId = matchedCat ? matchedCat.id : item.category_id || categoryNameToId(normalizeDestinationCategory(resolvedName));
    const normalized: NewTour = {
      ...item,
      category: resolvedName,
      category_id: resolvedId,
    };
    const list = NewTourRepo.getAll();
    const idx = list.findIndex((n) => n.id === normalized.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = normalized;
    else updated.unshift(normalized);
    writeTable(DB_KEYS.NEW_TOURS, updated);
    return updated;
  },
  findDuplicateGroups: (sourceList?: NewTour[]): NewTour[][] => {
    const pending = (sourceList || NewTourRepo.getAll()).filter((n) => n.status === 'pending');
    const visited = new Set<string>();
    const groups: NewTour[][] = [];

    for (const item of pending) {
      if (visited.has(item.id)) continue;
      const cluster: NewTour[] = [item];
      visited.add(item.id);
      for (const other of pending) {
        if (visited.has(other.id)) continue;
        if (cluster.some((member) => isLikelyDuplicateTour(member, other))) {
          cluster.push(other);
          visited.add(other.id);
        }
      }
      if (cluster.length >= 2) {
        groups.push(cluster);
      }
    }
    return groups;
  },
  rejectWithNotice: (id: string, reason: string): NewTour[] => {
    const list = NewTourRepo.getAll();
    const target = list.find((n) => n.id === id);
    const updated = list.map((n) =>
      n.id === id ? { ...n, status: 'rejected' as const, admin_notes: reason } : n
    );
    writeTable(DB_KEYS.NEW_TOURS, updated);
    if (target) {
      NotifikasiRepo.create({
        id: `notif-${Date.now()}`,
        user_id: target.user_id,
        notification_type: 'new_tour_rejected',
        title: `Usulan Tempat "${target.name}" Belum Dapat Disetujui`,
        message: `Alasan kurator Dispar Sumbar: ${reason}`,
        reference_id: target.id,
        is_read: false,
        created_at: new Date().toISOString(),
      });
    }
    return updated;
  },
  approveToDestinations: (tour: NewTour): Destination => {
    const newId = `dest-${Date.now()}`;
    const list = NewTourRepo.getAll().map((n) =>
      n.id === tour.id
        ? {
            ...n,
            status: 'approved' as const,
            merged_into_destination_id: newId,
            merged_role: 'Pengusul Utama',
          }
        : n
    );
    writeTable(DB_KEYS.NEW_TOURS, list);

    const destCats = CategoriesRepo.getByModule('destination');
    const matchedCat = destCats.find(
      (c) =>
        (tour.category_id && c.id === tour.category_id) ||
        (tour.category && c.name.toLowerCase() === tour.category.trim().toLowerCase())
    );
    const resolvedCategory = matchedCat ? matchedCat.name : tour.category || 'Alam & Geopark';
    const resolvedCategoryId = matchedCat ? matchedCat.id : tour.category_id || categoryNameToId(normalizeDestinationCategory(resolvedCategory));
    const tourLat = Number(tour.latitude ?? -0.9471);
    const tourLng = Number(tour.longitude ?? 100.3543);
    const facilitiesList = tour.facilities || [];
    const facilitiesLevel = summarizeFacilitiesList(facilitiesList);

    const contributors: DestinationContributor[] = [
      {
        name: tour.submitter_name,
        phone: tour.submitter_phone,
        role: 'Pengusul Utama',
        submission_id: tour.id,
      },
    ];

    const coverImage =
      tour.photo_url ||
      tour.gallery_images?.[0] ||
      'https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=1200&q=80';
    const galleryImages = Array.from(
      new Set((tour.gallery_images || []).filter((u) => Boolean(u) && u !== coverImage))
    );

    const newDest: Destination = {
      id: newId,
      slug: toDestinationSlug(tour.name),
      name: tour.name,
      category_id: resolvedCategoryId,
      category: resolvedCategory,
      city_regency: tour.city_regency,
      description: tour.description || 'Destinasi yang diusulkan oleh komunitas wisatawan WISGO.',
      latitude: tourLat,
      longitude: tourLng,
      geog: `SRID=4326;POINT(${tourLng.toFixed(6)} ${tourLat.toFixed(6)})`,
      elevation_m: 250,
      cover_image: coverImage,
      gallery_images: galleryImages.length > 0 ? galleryImages : undefined,
      contributors,
      distance_km: 35,
      checkin_radius_m: DEFAULT_CHECKIN_RADIUS_M,
      is_hidden_gem: resolvedCategory === 'Hidden Gem' || tour.is_sensitive,
      opening_hours: '08.00 - 17.00 WIB',
      medan_indicator: {
        id: `med-${newId}`,
        destination_id: newId,
        vehicle_access:
          tour.vehicle_access || (facilitiesList.includes('Area Parkir') ? 'Mobil OK' : 'Hanya Motor'),
        trekking_level:
          tour.trail_level || (facilitiesList.includes('Jalur Trekking') ? 'Sedang' : 'Datar / Mudah'),
        facilities: facilitiesLevel,
        facilities_list: facilitiesList,
        guide_need:
          tour.guide_need || (facilitiesList.includes('Pemandu Lokal') ? 'Disarankan' : 'Mandiri'),
        terrain_note: `Hasil kurasi usulan komunitas oleh ${tour.submitter_name}.${tour.signal_level ? ` Sinyal seluler: ${tour.signal_level}.` : ''} Fasilitas terpantau: ${facilitiesList.join(', ') || 'Alami'}.`,
      },
      tips: [
        {
          id: `art-${Date.now()}`,
          destination_id: newId,
          category_id: 'cat-rule-lingkungan',
          title: 'Tips Menjaga Tempat Ini',
          content: tour.tips_menjaga || 'Jaga kebersihan lingkungan wisata dan hormati kearifan lokal.',
          is_important: true,
        },
      ],
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };

    DestinationsRepo.save(newDest);
    if (tour.photo_360_url?.trim()) {
      Studio360Repo.saveScene({
        id: `scn-${Date.now()}`,
        destination_id: newId,
        title: `Panorama Utama ${tour.name}`,
        scene_type: 'ground',
        panorama_url: tour.photo_360_url.trim(),
        upload_format: 'equirectangular',
        initial_pitch: 0,
        initial_yaw: 0,
        is_default_scene: true,
        created_at: new Date().toISOString(),
      });
    }
    return DestinationsRepo.getById(newId) || newDest;
  },
  mergeAndApproveToDestination: (params: {
    submissions: NewTour[];
    primaryDataSubmissionId: string;
    coverPhotoSubmissionId: string;
    customName?: string;
    customDescription?: string;
    customTips?: string;
  }): Destination => {
    const { submissions, primaryDataSubmissionId, coverPhotoSubmissionId } = params;
    const primarySub =
      submissions.find((s) => s.id === primaryDataSubmissionId) || submissions[0];
    const photoSub =
      submissions.find((s) => s.id === coverPhotoSubmissionId) || primarySub;

    const newId = `dest-${Date.now()}`;
    const finalName = (params.customName || primarySub.name).trim();
    const finalDescription = (params.customDescription || primarySub.description).trim();
    const destCats = CategoriesRepo.getByModule('destination');
    const matchedCat = destCats.find(
      (c) =>
        (primarySub.category_id && c.id === primarySub.category_id) ||
        (primarySub.category && c.name.toLowerCase() === primarySub.category.trim().toLowerCase())
    );
    const resolvedCategory = matchedCat ? matchedCat.name : primarySub.category || 'Alam & Geopark';
    const resolvedCategoryId = matchedCat ? matchedCat.id : primarySub.category_id || categoryNameToId(normalizeDestinationCategory(resolvedCategory));
    const tourLat = Number(primarySub.latitude ?? -0.9471);
    const tourLng = Number(primarySub.longitude ?? 100.3543);

    // Gabungkan seluruh fasilitas unik dari semua pengusul
    const mergedFacilities = Array.from(
      new Set(submissions.flatMap((s) => s.facilities || []))
    );
    const facilitiesLevel = summarizeFacilitiesList(mergedFacilities);

    // Kumpulkan foto cover + galeri tambahan dari seluruh kontributor
    const coverImage =
      photoSub.photo_url ||
      primarySub.photo_url ||
      'https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=1200&q=80';
    const galleryImages = Array.from(
      new Set(
        submissions
          .flatMap((s) => [s.photo_url, ...(s.gallery_images || [])])
          .filter((url): url is string => Boolean(url) && url !== coverImage)
      )
    );

    // Susun kredit kontributor yang adil untuk seluruh pengusul
    const contributors: DestinationContributor[] = submissions.map((s) => {
      const isPrimaryData = s.id === primarySub.id;
      const isCoverPhoto = s.id === photoSub.id;
      let role: DestinationContributor['role'] = 'Pengusul Bersama';
      if (isPrimaryData && isCoverPhoto) role = 'Pengusul Utama';
      else if (isPrimaryData) role = 'Kontributor Data & Tips';
      else if (isCoverPhoto) role = 'Kontributor Foto';
      return {
        name: s.submitter_name,
        phone: s.submitter_phone,
        role,
        submission_id: s.id,
      };
    });

    // Gabungkan Tips Menjaga Tempat Ini dari semua pengusul
    const tipsEntries: AturanDestinasi[] = params.customTips?.trim()
      ? [
          {
            id: `art-${Date.now()}-0`,
            destination_id: newId,
            category_id: 'cat-rule-lingkungan',
            title: 'Tips Menjaga Tempat Ini (Gabungan Kontributor)',
            content: params.customTips.trim(),
            is_important: true,
          },
        ]
      : submissions
          .filter((s) => s.tips_menjaga?.trim())
          .map((s, idx) => ({
            id: `art-${Date.now()}-${idx}`,
            destination_id: newId,
            category_id: 'cat-rule-lingkungan',
            title: `Tips Menjaga (oleh ${s.submitter_name})`,
            content: s.tips_menjaga.trim(),
            is_important: idx === 0,
          }));

    const contributorNames = contributors.map((c) => `${c.name} (${c.role})`).join(', ');

    const newDest: Destination = {
      id: newId,
      slug: toDestinationSlug(finalName),
      name: finalName,
      category_id: resolvedCategoryId,
      category: resolvedCategory,
      city_regency: primarySub.city_regency,
      description: finalDescription || 'Destinasi hasil kolaborasi usulan komunitas WISGO.',
      latitude: tourLat,
      longitude: tourLng,
      geog: `SRID=4326;POINT(${tourLng.toFixed(6)} ${tourLat.toFixed(6)})`,
      elevation_m: 250,
      cover_image: coverImage,
      gallery_images: galleryImages.length > 0 ? galleryImages : undefined,
      contributors,
      distance_km: 35,
      checkin_radius_m: DEFAULT_CHECKIN_RADIUS_M,
      is_hidden_gem: resolvedCategory === 'Hidden Gem' || submissions.some((s) => s.is_sensitive),
      opening_hours: '08.00 - 17.00 WIB',
      medan_indicator: {
        id: `med-${newId}`,
        destination_id: newId,
        vehicle_access:
          primarySub.vehicle_access || (mergedFacilities.includes('Area Parkir') ? 'Mobil OK' : 'Hanya Motor'),
        trekking_level:
          primarySub.trail_level || (mergedFacilities.includes('Jalur Trekking') ? 'Sedang' : 'Datar / Mudah'),
        facilities: facilitiesLevel,
        facilities_list: mergedFacilities,
        guide_need:
          primarySub.guide_need || (mergedFacilities.includes('Pemandu Lokal') ? 'Disarankan' : 'Mandiri'),
        terrain_note: `Kurasi gabungan komunitas oleh ${contributorNames}.${primarySub.signal_level ? ` Sinyal seluler: ${primarySub.signal_level}.` : ''} Fasilitas terpantau: ${mergedFacilities.join(', ') || 'Alami'}.`,
      },
      tips: tipsEntries,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    };

    DestinationsRepo.save(newDest);
    const mergedPhoto360 =
      photoSub.photo_360_url?.trim() ||
      primarySub.photo_360_url?.trim() ||
      submissions.find((s) => s.photo_360_url?.trim())?.photo_360_url?.trim();
    if (mergedPhoto360) {
      Studio360Repo.saveScene({
        id: `scn-${Date.now()}`,
        destination_id: newId,
        title: `Panorama Utama ${finalName}`,
        scene_type: 'ground',
        panorama_url: mergedPhoto360,
        upload_format: 'equirectangular',
        initial_pitch: 0,
        initial_yaw: 0,
        is_default_scene: true,
        created_at: new Date().toISOString(),
      });
    }

    // Tandai SEMUA usulan yang digabung sebagai approved (tidak ada yang ditolak) & kirim notifikasi apresiasi
    const roleBySubId = new Map(contributors.map((c) => [c.submission_id, c.role]));
    const updatedList = NewTourRepo.getAll().map((n) => {
      const assignedRole = roleBySubId.get(n.id);
      if (!assignedRole) return n;
      return {
        ...n,
        status: 'approved' as const,
        merged_into_destination_id: newId,
        merged_role: assignedRole,
        admin_notes: `Digabungkan menjadi destinasi "${finalName}" sebagai ${assignedRole}.`,
      };
    });
    writeTable(DB_KEYS.NEW_TOURS, updatedList);

    const now = new Date().toISOString();
    submissions.forEach((s, idx) => {
      const role = roleBySubId.get(s.id) || 'Pengusul Bersama';
      NotifikasiRepo.create({
        id: `notif-mrg-${Date.now()}-${idx}`,
        user_id: s.user_id,
        notification_type: 'system',
        title: `Usulan "${finalName}" Resmi Terbit!`,
        message:
          role === 'Kontributor Foto'
            ? `Terima kasih ${s.submitter_name}! Foto Anda terpilih sebagai Foto Utama destinasi "${finalName}" dan nama Anda tercantum sebagai Kontributor Foto.`
            : `Terima kasih ${s.submitter_name}! Usulan Anda untuk "${finalName}" telah diterbitkan bersama kontributor lain (${role}).`,
        reference_id: newId,
        is_read: false,
        created_at: now,
      });
    });

    return DestinationsRepo.getById(newId) || newDest;
  },
};

// ============================================================================
// 13. CHALLENGES, REWARDS & PASPOR DIGITAL REPO
// ============================================================================
export const ChallengesRepo = {
  getAll: (): Challenge[] => readTable<Challenge>(DB_KEYS.CHALLENGES, SEED_CHALLENGES),
  save: (item: Challenge): Challenge[] => {
    const list = ChallengesRepo.getAll();
    const idx = list.findIndex((c) => c.id === item.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = { ...item, updated_at: new Date().toISOString() };
    else updated.unshift({ ...item, created_at: item.created_at || new Date().toISOString() });
    writeTable(DB_KEYS.CHALLENGES, updated);
    return updated;
  },
  delete: (id: string): Challenge[] => {
    const filtered = ChallengesRepo.getAll().filter((c) => c.id !== id);
    writeTable(DB_KEYS.CHALLENGES, filtered);
    return filtered;
  },
};

export const UserChallengeRewardsRepo = {
  getAll: (): UserChallengeReward[] => {
    const raw = readTable<UserChallengeReward>(DB_KEYS.USER_CHALLENGE_REWARDS, SEED_USER_CHALLENGE_REWARDS);
    // Pastikan reward non-sertifikat (Voucher / Badge) tidak membawa nomor sertifikat dari cache lama
    return raw.map((claim) => {
      const isCert = (claim.jenis_reward || '').toLowerCase().includes('sertifikat');
      if (!isCert && claim.certificate_code) {
        return {
          ...claim,
          certificate_code: null,
          certificate_url: null,
          reward_notes:
            claim.reward_notes?.replace(/^E-Sertifikat & /i, 'Kode Voucher: VCR-TENUN-8311 · ') ||
            'Hadiah telah dikirimkan ke akun wisatawan.',
        };
      }
      return claim;
    });
  },
  save: (item: UserChallengeReward): UserChallengeReward[] => {
    const list = UserChallengeRewardsRepo.getAll();
    const idx = list.findIndex((u) => u.id === item.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = item;
    else updated.unshift(item);
    writeTable(DB_KEYS.USER_CHALLENGE_REWARDS, updated);
    return updated;
  },
  validateAndSendReward: (claimId: string, notes?: string): UserChallengeReward[] => {
    const list = UserChallengeRewardsRepo.getAll();
    const timestamp = new Date().toISOString();
    const suffix = Date.now().toString().slice(-5);
    const updated = list.map((claim) => {
      if (claim.id !== claimId) return claim;
      const rewardType = (claim.jenis_reward || '').toLowerCase();
      const isCert = rewardType.includes('sertifikat');
      const isVoucher = rewardType.includes('voucher');
      const certCode = isCert ? claim.certificate_code || `WISGO-GUB-SB-${suffix}` : null;
      const defaultNote = isCert
        ? 'E-Sertifikat Gubernur & hadiah diterbitkan resmi oleh Dinas Pariwisata Sumbar.'
        : isVoucher
          ? `Kode Voucher: VCR-WISGO-${suffix} · Berlaku di destinasi & Pokdarwis resmi terdaftar.`
          : 'Lencana & poin XP otomatis terbuka pada profil Jejak WISGO wisatawan.';
      return {
        ...claim,
        status: 'HADIAH_TERKIRIM' as const,
        certificate_code: certCode,
        certificate_url: certCode
          ? claim.certificate_url || `https://wisgo.sumbarprov.go.id/certs/${certCode}.pdf`
          : null,
        completed_at: claim.completed_at || timestamp,
        reward_notes: notes || claim.reward_notes || defaultNote,
      };
    });
    writeTable(DB_KEYS.USER_CHALLENGE_REWARDS, updated);
    return updated;
  },
};

export const PassportSpotsRepo = {
  getAll: (): DigitalPassportSpot[] => SEED_PASSPORT_SPOTS,
};

export const StempVisitsRepo = {
  getAll: (): StempVisit[] => readTable<StempVisit>(DB_KEYS.STEMP_VISITS, SEED_STEMP_VISITS),
  save: (visit: StempVisit): StempVisit[] => {
    const list = StempVisitsRepo.getAll();
    const updated = [visit, ...list];
    writeTable(DB_KEYS.STEMP_VISITS, updated);
    return updated;
  },
  getByUserId: (userId: string): StempVisit[] =>
    StempVisitsRepo.getAll().filter((s) => s.user_id === userId),
  countValidPersonalVisits: (): number =>
    StempVisitsRepo.getAll().filter((s) => s.is_gps_valid).length,
};

// ============================================================================
// 14. NOTIFIKASI REPO
// ============================================================================
export const NotifikasiRepo = {
  getAll: (): Notifikasi[] => readTable<Notifikasi>(DB_KEYS.NOTIFIKASI, SEED_NOTIFIKASI),
  create: (item: Notifikasi): Notifikasi[] => {
    const updated = [item, ...NotifikasiRepo.getAll()];
    writeTable(DB_KEYS.NOTIFIKASI, updated);
    return updated;
  },
  broadcastNewDestination: (
    dest: Destination,
    options: { scope: 'province' | 'radius'; province?: string; radiusKm?: number }
  ): Notifikasi => {
    const now = new Date().toISOString();
    const targetProvince = options.province || dest.province || 'Sumatera Barat';
    const radiusKm = options.radiusKm || 50;
    const scopeLabel =
      options.scope === 'radius'
        ? `Radius ${radiusKm} km dari ${dest.city_regency}`
        : `Provinsi ${targetProvince}`;
    const proposerNote = dest.submitted_by_name ? ` (diusulkan oleh ${dest.submitted_by_name})` : '';
    const notif: Notifikasi = {
      id: `notif-newdest-${Date.now().toString(36)}`,
      notification_type: 'new_destination_popup',
      title: `Lokasi Wisata Baru: ${dest.name}`,
      message: `${dest.name} di ${dest.city_regency}${proposerNote} kini tersedia di WISGO! Target Pop-Up: ${scopeLabel}.`,
      reference_id: dest.id,
      is_read: false,
      is_delivered: true,
      target_scope: options.scope,
      target_province: targetProvince,
      target_radius_km: options.scope === 'radius' ? radiusKm : undefined,
      target_lat: dest.latitude,
      target_lng: dest.longitude,
      broadcasted_at: now,
      created_at: now,
    };
    NotifikasiRepo.create(notif);
    return notif;
  },
  markAsRead: (id: string): void => {
    const updated = NotifikasiRepo.getAll().map((n) => (n.id === id ? { ...n, is_read: true } : n));
    writeTable(DB_KEYS.NOTIFIKASI, updated);
  },
};

// ============================================================================
// 14B. LAPORAN KONDISI & PENUTUPAN LOKASI WISATA (BENCANA / GALODO / TUTUP)
// ============================================================================
export const DestinationReportsRepo = {
  getAll: (): DestinationClosureReport[] =>
    readTable<DestinationClosureReport>(DB_KEYS.DESTINATION_REPORTS, SEED_DESTINATION_REPORTS),
  save: (report: DestinationClosureReport): DestinationClosureReport[] => {
    const list = DestinationReportsRepo.getAll();
    const idx = list.findIndex((r) => r.id === report.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = report;
    else updated.unshift(report);
    writeTable(DB_KEYS.DESTINATION_REPORTS, updated);
    return updated;
  },
  resolveReport: (
    reportId: string,
    decision: 'temporarily_closed' | 'permanently_closed' | 'rejected',
    adminNotes?: string
  ): { reports: DestinationClosureReport[]; updatedDestination?: Destination } => {
    const now = new Date().toISOString();
    const list = DestinationReportsRepo.getAll();
    const targetReport = list.find((r) => r.id === reportId);
    if (!targetReport) return { reports: list };

    const nextReportStatus: DestinationClosureReport['status'] =
      decision === 'temporarily_closed'
        ? 'resolved_temp_closed'
        : decision === 'permanently_closed'
          ? 'resolved_closed'
          : 'rejected';

    const updatedReports = list.map((r) =>
      r.id === reportId
        ? { ...r, status: nextReportStatus, admin_notes: adminNotes || r.admin_notes, updated_at: now }
        : r
    );
    writeTable(DB_KEYS.DESTINATION_REPORTS, updatedReports);

    let updatedDestination: Destination | undefined;
    if (decision === 'temporarily_closed' || decision === 'permanently_closed') {
      const dest = DestinationsRepo.getById(targetReport.destination_id);
      if (dest) {
        const nextOpStatus: DestinationOperationalStatus = decision;
        const savedList = DestinationsRepo.save({
          ...dest,
          operational_status: nextOpStatus,
          closure_reason: adminNotes || targetReport.description,
          closed_at: now,
          updated_at: now,
        });
        updatedDestination = savedList.find((d) => d.id === dest.id);
      }
    }

    return { reports: updatedReports, updatedDestination };
  },
};

// ============================================================================
// 15. KOMANDO SOS: HAZARDS, SOS LOGS & 6 KONTAK DARURAT REAL
// ============================================================================
export const HazardAlertsRepo = {
  getAll: (): HazardAlert[] =>
    readTable<HazardAlert>(DB_KEYS.HAZARD_ALERTS, SEED_HAZARD_ALERTS).map((h) => ({
      ...h,
      severity: normalizeHazardSeverity(h.severity),
    })),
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
// 16. TRIP GO, PENYELENGGARA, ESCROW & PACKING TEMPLATES
// ============================================================================
export const OpenTripsRepo = {
  getAll: (): OpenTrip[] => {
    const raw = readTable<OpenTrip>(DB_KEYS.OPEN_TRIPS, SEED_OPEN_TRIPS);
    // Pastikan seed trp-004 (pending_admin) tersedia untuk pengujian alur verifikasi 5-langkah jika belum ada di cache lama
    const hasPendingSeed = raw.some((t) => t.id === 'trp-004');
    const merged = hasPendingSeed
      ? raw
      : [...raw, ...SEED_OPEN_TRIPS.filter((s) => s.id === 'trp-004')];
    return merged.map((t) => ({
      ...t,
      verification_status:
        t.verification_status ||
        (t.status === 'Menunggu' ? 'pending_admin' : t.status === 'Ditolak' ? 'rejected' : 'approved'),
      readiness_stage: t.readiness_stage || (t.is_finalized ? 'terfinalisasi' : 'persiapan'),
    }));
  },
  save: (trip: OpenTrip): OpenTrip[] => {
    const list = OpenTripsRepo.getAll();
    const idx = list.findIndex((t) => t.id === trip.id);
    const updated = [...list];
    const normalized: OpenTrip = {
      ...trip,
      travel_category: normalizeDestinationCategory(trip.travel_category),
      verification_status: trip.verification_status || 'approved',
      readiness_stage: trip.readiness_stage || 'jadwal',
      created_at: trip.created_at || new Date().toISOString(),
    };
    if (idx >= 0) updated[idx] = normalized;
    else updated.unshift(normalized);
    writeTable(DB_KEYS.OPEN_TRIPS, updated);
    return updated;
  },
  delete: (id: string): OpenTrip[] => {
    const filtered = OpenTripsRepo.getAll().filter((t) => t.id !== id);
    writeTable(DB_KEYS.OPEN_TRIPS, filtered);
    return filtered;
  },
  verifyTripSubmission: (
    id: string,
    decision: 'approved' | 'rejected',
    reason?: string
  ): OpenTrip[] => {
    let targetTrip: OpenTrip | undefined;
    const updated = OpenTripsRepo.getAll().map((t) => {
      if (t.id !== id) return t;
      targetTrip = {
        ...t,
        verification_status: decision,
        status: decision === 'approved' ? 'Terverifikasi' : 'Ditolak',
        verification_rejection_reason: decision === 'rejected' ? reason || 'Dokumen verifikasi belum lengkap.' : undefined,
        readiness_stage: decision === 'approved' ? 'jadwal' : t.readiness_stage,
      };
      return targetTrip;
    });
    writeTable(DB_KEYS.OPEN_TRIPS, updated);

    if (targetTrip) {
      // Saling berhubungan: sinkronkan status penyelenggara + kirim notifikasi otomatis ke aplikasi
      const matchingOrg = OpenTripOrganizersRepo.getAll().find(
        (o) =>
          o.name.toLowerCase() === targetTrip!.trip_leader_name.toLowerCase() ||
          o.phone_number === targetTrip!.contact_wa
      );
      if (matchingOrg && decision === 'approved' && matchingOrg.status !== 'Terverifikasi') {
        OpenTripOrganizersRepo.updateStatus(
          matchingOrg.id,
          'Terverifikasi',
          `Diverifikasi bersamaan dengan persetujuan Open Trip "${targetTrip.title}".`
        );
      }

      NotifikasiRepo.create({
        id: `notif-tg-${Date.now()}`,
        user_id: targetTrip.user_id,
        notification_type: 'system',
        title:
          decision === 'approved'
            ? `Open Trip Disetujui: ${targetTrip.title}`
            : `Open Trip Ditolak: ${targetTrip.title}`,
        message:
          decision === 'approved'
            ? 'Pengajuan Open Trip Anda lolos verifikasi Admin WISGO! Silakan lanjut ke Langkah 5: Atur Rencana & Persiapan.'
            : `Pengajuan ditolak oleh Admin WISGO. Alasan: ${reason || 'Dokumen KTP/Lisensi belum lengkap.'}`,
        reference_id: targetTrip.id,
        is_read: false,
        created_at: new Date().toISOString(),
      });
    }
    return updated;
  },
  advanceReadinessStage: (
    id: string,
    stage: import('../types/contract').TripReadinessStage
  ): OpenTrip[] => {
    let finalizedTrip: OpenTrip | undefined;
    const updated = OpenTripsRepo.getAll().map((t) => {
      if (t.id !== id) return t;
      const next: OpenTrip = {
        ...t,
        readiness_stage: stage,
        is_finalized: stage === 'terfinalisasi',
      };
      if (stage === 'terfinalisasi') finalizedTrip = next;
      return next;
    });
    writeTable(DB_KEYS.OPEN_TRIPS, updated);

    if (finalizedTrip) {
      NotifikasiRepo.create({
        id: `notif-ready-${Date.now()}`,
        user_id: finalizedTrip.user_id,
        notification_type: 'system',
        title: `Keberangkatan Terfinalisasi: ${finalizedTrip.title}`,
        message: `Jadwal, Persiapan, dan Barang Bawaan sudah terfinalisasi. Pengingat keberangkatan & e-Tiket aktif dikirim ke seluruh peserta.`,
        reference_id: finalizedTrip.id,
        is_read: false,
        created_at: new Date().toISOString(),
      });
    }
    return updated;
  },
  updateEscrowStatus: (
    id: string,
    escrow_status: 'DITAHAN_DI_ESCROW' | 'DICAIRKAN_KE_PENYELENGGARA' | 'DILAPORKAN_INSIDEN'
  ): OpenTrip[] => {
    const updated = OpenTripsRepo.getAll().map((t) =>
      t.id === id ? { ...t, escrow_status } : t
    );
    writeTable(DB_KEYS.OPEN_TRIPS, updated);
    return updated;
  },
};

export const OpenTripOrganizersRepo = {
  getAll: (): OpenTripOrganizer[] =>
    readTable<OpenTripOrganizer>(DB_KEYS.ORGANIZERS, SEED_ORGANIZERS),
  updateStatus: (
    id: string,
    status: 'Menunggu' | 'Terverifikasi' | 'Ditolak',
    notes?: string
  ): OpenTripOrganizer[] => {
    const updated = OpenTripOrganizersRepo.getAll().map((org) =>
      org.id === id
        ? {
            ...org,
            status,
            is_verified: status === 'Terverifikasi',
            verification_badge:
              status === 'Terverifikasi'
                ? 'Penyelenggara Terverifikasi WISGO'
                : status === 'Ditolak'
                ? 'Verifikasi Ditolak'
                : 'Menunggu Verifikasi Legalitas',
            notes: notes !== undefined ? notes : org.notes,
            verified_at: status === 'Terverifikasi' ? new Date().toISOString() : org.verified_at,
          }
        : org
    );
    writeTable(DB_KEYS.ORGANIZERS, updated);
    return updated;
  },
  save: (organizer: OpenTripOrganizer): OpenTripOrganizer[] => {
    const list = OpenTripOrganizersRepo.getAll();
    const idx = list.findIndex((o) => o.id === organizer.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = organizer;
    else updated.unshift(organizer);
    writeTable(DB_KEYS.ORGANIZERS, updated);
    return updated;
  },
};

export const OpenTripTransactionsRepo = {
  getAll: (): OpenTripTransaction[] =>
    readTable<OpenTripTransaction>(DB_KEYS.OPEN_TRIP_TRANSACTIONS, SEED_OPEN_TRIP_TRANSACTIONS).map(
      (tx, idx) =>
        tx.status === 'BERHASIL' && !tx.eticket_code
          ? {
              ...tx,
              eticket_code: `ETK-WISGO-${String(idx + 1).padStart(3, '0')}`,
              eticket_issued_at: tx.paid_at,
            }
          : tx
    ),
  save: (tx: OpenTripTransaction): OpenTripTransaction[] => {
    const list = OpenTripTransactionsRepo.getAll();
    const idx = list.findIndex((t) => t.id === tx.id);
    const updated = [...list];
    const enriched: OpenTripTransaction =
      tx.status === 'BERHASIL' && !tx.eticket_code
        ? {
            ...tx,
            eticket_code: `ETK-WISGO-${Date.now().toString().slice(-4)}`,
            eticket_issued_at: new Date().toISOString(),
          }
        : tx;
    if (idx >= 0) updated[idx] = enriched;
    else updated.unshift(enriched);
    writeTable(DB_KEYS.OPEN_TRIP_TRANSACTIONS, updated);
    return updated;
  },
  getTotalRevenueIdr: (): number =>
    OpenTripTransactionsRepo.getAll()
      .filter((t) => t.status === 'BERHASIL')
      .reduce((sum, t) => sum + t.amount_idr, 0),
};

export const PackingTemplatesRepo = {
  getAll: (): PackingTemplate[] =>
    readTable<PackingTemplate>(DB_KEYS.PACKING_TEMPLATES, SEED_PACKING_TEMPLATES),
  getByCategory: (categoryName: string): PackingTemplate[] =>
    PackingTemplatesRepo.getAll().filter((p) => p.category_name === categoryName),
  save: (template: PackingTemplate): PackingTemplate[] => {
    const list = PackingTemplatesRepo.getAll();
    const idx = list.findIndex((p) => p.id === template.id);
    const updated = [...list];
    const normalized: PackingTemplate = {
      ...template,
      category_name: normalizeDestinationCategory(template.category_name),
    };
    if (idx >= 0) updated[idx] = normalized;
    else updated.unshift(normalized);
    writeTable(DB_KEYS.PACKING_TEMPLATES, updated);
    return updated;
  },
  delete: (id: string): PackingTemplate[] => {
    const filtered = PackingTemplatesRepo.getAll().filter((p) => p.id !== id);
    writeTable(DB_KEYS.PACKING_TEMPLATES, filtered);
    return filtered;
  },
};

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

// ============================================================================
// 18. GRADING BINTANG KONTRIBUTOR (1–5 ★) & PROFIL JEJAK WISGO
// ============================================================================
const LEVEL_NAME_ID_MAP: Record<
  number,
  { name: AdventurerLevelConfig['name']; title: string; minContributions: number }
> = {
  1: { name: 'Pemula', title: 'Bintang 1 – Pemula', minContributions: 0 },
  2: { name: 'Penjelajah', title: 'Bintang 2 – Penjelajah', minContributions: 3 },
  3: { name: 'Petualang', title: 'Bintang 3 – Petualang', minContributions: 6 },
  4: { name: 'Perintis', title: 'Bintang 4 – Perintis', minContributions: 10 },
  5: { name: 'Pengelana', title: 'Bintang 5 – Pengelana', minContributions: 15 },
};

function buildLevelsFromStepPoint(
  baseLevels: AdventurerLevelConfig[],
  stepPoint: number
): AdventurerLevelConfig[] {
  const safeStep = Math.max(10, Math.round(stepPoint || DEFAULT_LEVEL_STEP_POINT));
  return baseLevels.map((lvl) => {
    const canonical = LEVEL_NAME_ID_MAP[lvl.level];
    const minXp = lvl.level === 1 ? 0 : (lvl.level - 1) * safeStep + 1;
    const maxXp = lvl.level === 5 ? safeStep * 5 : lvl.level * safeStep;
    const { min_checkpoints: _dropCp, ...cleanLvl } = lvl as AdventurerLevelConfig & {
      min_checkpoints?: unknown;
    };
    void _dropCp;
    return {
      ...cleanLvl,
      star_grade: (lvl.star_grade || lvl.level) as 1 | 2 | 3 | 4 | 5,
      min_contributions:
        typeof lvl.min_contributions === 'number'
          ? lvl.min_contributions
          : canonical?.minContributions ?? 0,
      name: canonical ? canonical.name : lvl.name,
      title: canonical ? canonical.title : lvl.title,
      min_xp: minXp,
      max_xp: maxXp,
    };
  });
}

export const AdventurerLevelsRepo = {
  getSettings: (): LevelSettings => {
    try {
      const raw = localStorage.getItem(DB_KEYS.LEVEL_SETTINGS);
      if (raw) {
        const parsed = JSON.parse(raw) as LevelSettings;
        if (parsed && Number.isFinite(parsed.level_step_point) && parsed.level_step_point >= 10) {
          return parsed;
        }
      }
    } catch {
      // fallback
    }
    return { level_step_point: DEFAULT_LEVEL_STEP_POINT };
  },
  getStepPoint: (): number => AdventurerLevelsRepo.getSettings().level_step_point,
  setStepPoint: (stepPoint: number): { settings: LevelSettings; levels: AdventurerLevelConfig[] } => {
    const safeStep = Math.max(10, Math.round(Number(stepPoint) || DEFAULT_LEVEL_STEP_POINT));
    const settings: LevelSettings = {
      level_step_point: safeStep,
      updated_at: new Date().toISOString(),
    };
    safeSetLocalStorage(DB_KEYS.LEVEL_SETTINGS, JSON.stringify(settings));
    const base = readTable<AdventurerLevelConfig>(DB_KEYS.ADVENTURER_LEVELS, SEED_ADVENTURER_LEVELS);
    const computed = buildLevelsFromStepPoint(base, safeStep);
    writeTable(DB_KEYS.ADVENTURER_LEVELS, computed);
    return { settings, levels: computed };
  },
  getAll: (): AdventurerLevelConfig[] => {
    const base = readTable<AdventurerLevelConfig>(DB_KEYS.ADVENTURER_LEVELS, SEED_ADVENTURER_LEVELS);
    const step = AdventurerLevelsRepo.getStepPoint();
    return buildLevelsFromStepPoint(base, step);
  },
  updateLevel: (updatedConfig: AdventurerLevelConfig): AdventurerLevelConfig[] => {
    const list = AdventurerLevelsRepo.getAll();
    const idx = list.findIndex((l) => l.level === updatedConfig.level);
    const updated = [...list];
    if (idx >= 0) updated[idx] = updatedConfig;
    else updated.push(updatedConfig);
    writeTable(DB_KEYS.ADVENTURER_LEVELS, updated);
    return updated;
  },
};

export const UserProfilesRepo = {
  getAll: (): UserProfileExperience[] => {
    const step = AdventurerLevelsRepo.getStepPoint();
    return readTable<UserProfileExperience>(DB_KEYS.USER_PROFILES, SEED_USER_PROFILES).map((u) => {
      const contributions = (u.visited_count || 0) + (u.approved_proposals || 0);
      const starCalc = calculateContributorStarGrade(contributions);
      const xpCalc = calculateAdventurerLevel(u.total_xp, step);
      const {
        total_distance_km: _dropDist,
        total_checkpoints: _dropCp,
        ...clean
      } = u as UserProfileExperience & {
        total_distance_km?: unknown;
        total_checkpoints?: unknown;
      };
      void _dropDist;
      void _dropCp;
      return {
        ...clean,
        current_level: xpCalc.level,
        star_grade: starCalc.stars,
        level_name: starCalc.name,
        approved_proposals: u.approved_proposals ?? 0,
      };
    });
  },
  getById: (id: string): UserProfileExperience | undefined =>
    UserProfilesRepo.getAll().find((u) => u.id === id || u.user_id === id),
  save: (profile: UserProfileExperience): UserProfileExperience[] => {
    const contributions = (profile.visited_count || 0) + (profile.approved_proposals || 0);
    const starCalc = calculateContributorStarGrade(contributions);
    const xpCalc = calculateAdventurerLevel(profile.total_xp, AdventurerLevelsRepo.getStepPoint());
    const {
      total_distance_km: _dropDist,
      total_checkpoints: _dropCp,
      ...clean
    } = profile as UserProfileExperience & {
      total_distance_km?: unknown;
      total_checkpoints?: unknown;
    };
    void _dropDist;
    void _dropCp;
    const normalized: UserProfileExperience = {
      ...clean,
      current_level: xpCalc.level,
      star_grade: starCalc.stars,
      level_name: starCalc.name,
      approved_proposals: profile.approved_proposals ?? 0,
    };
    const list = UserProfilesRepo.getAll();
    const idx = list.findIndex((u) => u.id === normalized.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = normalized;
    else updated.unshift(normalized);
    writeTable(DB_KEYS.USER_PROFILES, updated);
    return updated;
  },
};

export const SavedPlacesRepo = {
  getAll: (): SavedPlace[] => readTable<SavedPlace>(DB_KEYS.SAVED_PLACES, SEED_SAVED_PLACES),
};

export const UsersRepo = {
  getAll: (): User[] => readTable<User>(DB_KEYS.USERS, SEED_USERS),
};

// ============================================================================
// 19. BERITA WISATA & BENCANA SUMBAR (Sinkron FE-1 hazard_sos_screen.dart)
// ============================================================================
export const SosNewsRepo = {
  getAll: (): import('../types/contract').SosNewsItem[] =>
    readTable<import('../types/contract').SosNewsItem>(DB_KEYS.SOS_NEWS, SEED_SOS_NEWS),
  save: (item: import('../types/contract').SosNewsItem): import('../types/contract').SosNewsItem[] => {
    const list = SosNewsRepo.getAll();
    const idx = list.findIndex((n) => n.id === item.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = item;
    else updated.unshift(item);
    writeTable(DB_KEYS.SOS_NEWS, updated);
    return updated;
  },
  delete: (id: string): import('../types/contract').SosNewsItem[] => {
    const updated = SosNewsRepo.getAll().filter((n) => n.id !== id);
    writeTable(DB_KEYS.SOS_NEWS, updated);
    return updated;
  },
  togglePublish: (id: string): import('../types/contract').SosNewsItem[] => {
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
  getAll: (): import('../types/contract').ShunluPoiItem[] =>
    readTable<import('../types/contract').ShunluPoiItem>(DB_KEYS.SHUNLU_POIS, SEED_SHUNLU_POIS),
  save: (item: import('../types/contract').ShunluPoiItem): import('../types/contract').ShunluPoiItem[] => {
    const list = ShunluPoisRepo.getAll();
    const idx = list.findIndex((p) => p.id === item.id);
    const updated = [...list];
    if (idx >= 0) updated[idx] = item;
    else updated.unshift(item);
    writeTable(DB_KEYS.SHUNLU_POIS, updated);
    return updated;
  },
  delete: (id: string): import('../types/contract').ShunluPoiItem[] => {
    const updated = ShunluPoisRepo.getAll().filter((p) => p.id !== id);
    writeTable(DB_KEYS.SHUNLU_POIS, updated);
    return updated;
  },
};
