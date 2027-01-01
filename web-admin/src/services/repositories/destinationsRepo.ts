// ============================================================================
// REPOSITORY: KATEGORI, MEDAN, ATURAN, 360°, DENAH, CUACA, DESTINASI & TRAILS
// ============================================================================

import type {
  AturanDestinasi,
  Category,
  DenahPoint,
  Destination,
  DestinationTrail,
  DestinationWeatherSnapshot,
  IndikatorMedan,
  PanoramaScene,
  WeatherMonitoringItem,
} from '../../types/contract';
import {
  SEED_ATURAN_DESTINASI,
  SEED_CATEGORIES,
  SEED_DENAH_POINTS,
  SEED_DESTINATION_REPORTS,
  SEED_DESTINATION_TRAILS,
  SEED_DESTINATIONS,
  SEED_INDIKATOR_MEDAN,
  SEED_PANORAMA_SCENES,
  SEED_WEATHER_MONITORING,
} from '../../data/mockDatabaseV2';
import {
  DEFAULT_CHECKIN_RADIUS_M,
  getCategorySvgPath,
  inferDefaultRequiresTrekking,
  normalizeCanonicalTrekkingLevel,
  normalizeCellularSignal,
  normalizeDestinationCategory,
  resolveSafeCategoryIconUrl,
  summarizeFacilitiesList,
  toDestinationSlug,
} from '../../data/mockDestinations';
import { safeSetLocalStorage } from '../../utils/imageOptimizer';
import {
  DB_KEYS,
  readTable,
  stripLegacyDestinationFields,
  stripLegacyMedanFields,
  writeTable,
} from './storage';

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
  const rawType = String(scene.scene_type || scene.type || 'ground').toLowerCase();
  const sceneType: 'ground' | 'aerial' =
    rawType === 'aerial' || rawType === 'drone' ? 'aerial' : 'ground';
  return {
    id: scene.id,
    destination_id: scene.destination_id || fallbackDestId || '',
    title: scene.title,
    scene_type: sceneType,
    view_mode: scene.view_mode || 'photo_panorama',
    image_resolution: scene.image_resolution || '4K Equirectangular Panorama',
    panorama_url: scene.panorama_url || '/assets/synced/panorama_sumbar_default.jpg',
    upload_format: scene.upload_format || 'equirectangular',
    initial_pitch: Number(scene.initial_pitch ?? 0),
    initial_yaw: Number(scene.initial_yaw ?? 0),
    is_default_scene: Boolean(scene.is_default_scene),
    created_at: scene.created_at || new Date().toISOString(),
  };
}

export const Studio360Repo = {
  getScenes: (destId?: string): PanoramaScene[] => {
    const scenes = readTable<PanoramaScene>(DB_KEYS.PANORAMA_SCENES, SEED_PANORAMA_SCENES).map(
      (s) => normalizePanoramaScene(s)
    );
    return destId ? scenes.filter((s) => s.destination_id === destId) : scenes;
  },
  saveScene: (scene: PanoramaScene & { type?: string }): PanoramaScene[] => {
    const list = readTable<PanoramaScene>(DB_KEYS.PANORAMA_SCENES, SEED_PANORAMA_SCENES);
    const idx = list.findIndex((s) => s.id === scene.id);
    const updated = [...list];
    const normalized = normalizePanoramaScene(scene);
    if (idx >= 0) updated[idx] = normalized;
    else updated.push(normalized);
    writeTable(DB_KEYS.PANORAMA_SCENES, updated);
    return updated;
  },
  replaceByDestination: (
    destId: string,
    remoteScenes: Array<PanoramaScene & { type?: string }>
  ): PanoramaScene[] => {
    const others = readTable<PanoramaScene>(DB_KEYS.PANORAMA_SCENES, SEED_PANORAMA_SCENES).filter(
      (s) => s.destination_id !== destId
    );
    const normalized = remoteScenes
      .filter((s) => s && s.id)
      .map((s) => normalizePanoramaScene(s, destId));
    const merged = [...others, ...normalized];
    writeTable(DB_KEYS.PANORAMA_SCENES, merged);
    return merged;
  },
  deleteScene: (sceneId: string): PanoramaScene[] => {
    const filtered = readTable<PanoramaScene>(DB_KEYS.PANORAMA_SCENES, SEED_PANORAMA_SCENES).filter(
      (s) => s.id !== sceneId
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
    if (!Array.isArray(remoteDestinations)) {
      return DestinationsRepo.getAll();
    }
    if (remoteDestinations.length === 0) {
      writeTable(DB_KEYS.DESTINATIONS, []);
      return [];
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
    existingScenes.forEach((s) => {
      const arr = scenesByDest.get(s.destination_id) || [];
      arr.push(s);
      scenesByDest.set(s.destination_id, arr);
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
            .filter((s) => s && s.id)
            .map((s) => normalizePanoramaScene(s as PanoramaScene & { type?: string }, cleanCore.id))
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

