// ============================================================================
// REPOSITORY: CHALLENGES, KLAIM HADIAH, PASPOR, 5 LEVEL & PROFIL WISATAWAN
// ============================================================================

import type {
  AdventurerLevelConfig,
  Challenge,
  DigitalPassportSpot,
  LevelSettings,
  SavedPlace,
  StempVisit,
  User,
  UserChallengeReward,
  UserProfileExperience,
} from '../../types/contract';
import {
  SEED_ADVENTURER_LEVELS,
  SEED_CHALLENGES,
  SEED_PASSPORT_SPOTS,
  SEED_SAVED_PLACES,
  SEED_STEMP_VISITS,
  SEED_USERS,
  SEED_USER_CHALLENGE_REWARDS,
  SEED_USER_PROFILES,
} from '../../data/mockDatabaseV2';
import {
  DEFAULT_LEVEL_STEP_POINT,
  calculateAdventurerLevel,
  calculateContributorStarGrade,
} from '../../data/mockDestinations';
import { safeSetLocalStorage } from '../../utils/imageOptimizer';
import { DB_KEYS, readTable, writeTable } from './storage';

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

