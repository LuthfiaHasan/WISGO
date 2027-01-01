// ============================================================================
// API GAMIFIKASI, CHALLENGE GPS, 5 LEVEL, PASPOR DIGITAL & SHARE CARD
// ============================================================================

import type {
  AdminIconicSpotInput,
  AdventurerLevelConfig,
  Challenge,
  PassportSpotConfig,
  PostingShareTemplate,
  UpdateAdventurerLevelPayload,
  UpdateShareTemplatePayload,
  UpsertChallengePayload,
  UserChallengeReward,
  UserProfileExperience,
  UserShareCard,
  VerifyUserXPPayload,
} from '../../types/contract';
import { ChallengesRepo } from '../dbRepository';
import { apiClient, extractApiErrorMessage } from './client';

export async function fetchTouristChallenges(): Promise<Challenge[]> {
  return ChallengesRepo.getAll();
}

export async function saveTouristChallenge(challenge: Challenge): Promise<Challenge[]> {
  return ChallengesRepo.save(challenge);
}

export async function deleteTouristChallenge(id: string): Promise<Challenge[]> {
  return ChallengesRepo.delete(id);
}


// ============================================================================
// 8. GAMIFICATION, CHALLENGES, LEVELS & SHARE TEMPLATES (BE-2)
// ============================================================================
interface ApiStandardResponse<T> {
  status: 'success' | 'error';
  message: string;
  data: T;
}


function normalizePassportSpot(spot: PassportSpotConfig): PassportSpotConfig {
  const parsedXp = Number(spot.xp_reward);
  const parsedRadius = Number(spot.checkin_radius_m);
  return {
    ...spot,
    xp_reward: Number.isFinite(parsedXp) && parsedXp > 0 ? Math.floor(parsedXp) : 50,
    checkin_radius_m:
      Number.isFinite(parsedRadius) && parsedRadius >= 50 && parsedRadius <= 2000
        ? Math.floor(parsedRadius)
        : 200,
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

  const nextXpReward =
    typeof payload.xp_reward === 'number' && payload.xp_reward > 0
      ? Math.floor(payload.xp_reward)
      : currentSpots[targetIndex].xp_reward ?? 50;

  const requestSpots: AdminIconicSpotInput[] = currentSpots.map((spot, idx) => ({
    destination_id: idx === targetIndex ? nextDestinationId : spot.id,
    badge_name: idx === targetIndex ? nextBadgeName : spot.badge_name,
    sort_order: idx + 1,
    xp_reward: idx === targetIndex ? nextXpReward : spot.xp_reward ?? 50,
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

