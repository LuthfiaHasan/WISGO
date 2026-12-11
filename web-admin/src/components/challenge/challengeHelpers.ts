import type {
  JejakHistoryItem,
  JejakWisgoSource,
  PassportSpotConfig,
  UserProfileExperience,
} from '../../types/contract';

export const SOURCE_LABELS: Record<JejakWisgoSource, { label: string; color: string }> = {
  GPS_CHECKIN: { label: 'Check-in GPS', color: 'bg-emerald-100 text-emerald-800' },
  CHALLENGE_REWARD: { label: 'Hadiah Tantangan', color: 'bg-purple-100 text-purple-800' },
  ADMIN_VERIFY: { label: 'Verifikasi Admin', color: 'bg-indigo-100 text-indigo-800' },
  TRIP_GO: { label: 'Trip Go', color: 'bg-blue-100 text-blue-800' },
  TICKET_SCAN: { label: 'Scan Tiket QR', color: 'bg-amber-100 text-amber-800' },
};

// 3 Tingkatan Tier Kontributor WISGO (Sinkron 1:1 dengan FE-2 gamification_model.dart)
export const CONTRIBUTOR_TIERS_3 = [
  {
    tier: 1,
    name: 'Kontributor Pemula',
    rangeLabel: '0 – 2 Kontribusi',
    badgeColor: '#234B24',
    description:
      'Baru mulai berkontribusi mengusulkan lokasi, foto destinasi, atau info kondisi lapangan.',
  },
  {
    tier: 2,
    name: 'Kontributor Aktif',
    rangeLabel: '3 – 7 Kontribusi',
    badgeColor: '#2563EB',
    description:
      'Rutin memperkaya foto per destinasi, usulan hidden gem, dan laporan lapangan terverifikasi.',
  },
  {
    tier: 3,
    name: 'Kontributor Utama',
    rangeLabel: '8+ Kontribusi',
    badgeColor: '#D97706',
    description:
      'Kontributor terpercaya & kurator utama rekomendasi wisata Sumatera Barat.',
  },
] as const;

export function getContributorMetrics(user: UserProfileExperience | null) {
  const proposedCount = Math.max(0, Number(user?.approved_proposals ?? 0) || 0);
  const reviewAndReportCount = Math.max(0, Number(user?.review_report_count ?? 0) || 0);
  const hostedTripsCount = Math.max(
    0,
    Number(user?.hosted_trips_count ?? (user?.total_trips ? Math.min(user.total_trips, 1) : 0)) || 0
  );
  const totalContrib = proposedCount + reviewAndReportCount + hostedTripsCount;
  const tierLabel =
    user?.contributor_tier ||
    (totalContrib >= 8
      ? 'Kontributor Utama'
      : totalContrib >= 3
      ? 'Kontributor Aktif'
      : 'Kontributor Pemula');
  return {
    proposedCount,
    reviewAndReportCount,
    hostedTripsCount,
    totalContrib,
    tierLabel,
  };
}

export function getSpotId(spot: PassportSpotConfig): string {
  return spot.id || spot.destination_id || '';
}

export function getSpotName(spot: PassportSpotConfig): string {
  return spot.name || spot.destination_title || '';
}

export function getSpotCode(spot: PassportSpotConfig): string {
  return spot.code || spot.qr_placard_code || spot.id;
}

export function getSpotRegion(spot: PassportSpotConfig): string {
  return spot.regency || spot.region || '-';
}

export function matchesGpsSpot(item: JejakHistoryItem, spot: PassportSpotConfig): boolean {
  if (item.source !== 'GPS_CHECKIN') return false;
  const spotId = getSpotId(spot).toLowerCase();
  const spotName = getSpotName(spot).toLowerCase();
  const itemDestId = (item.destination_id || '').trim().toLowerCase();
  const itemDestName = (item.destination_name || '').trim().toLowerCase();
  return (
    (itemDestId !== '' &&
      (itemDestId === spotId || itemDestId === (spot.destination_id || '').toLowerCase())) ||
    (itemDestName !== '' && itemDestName === spotName)
  );
}

export function getLevelBadgeSvg(level: number): string {
  switch (level) {
    case 1:
      return '/assets/synced/badge_level_1_beginner.svg';
    case 2:
      return '/assets/synced/badge_level_2_explorer.svg';
    case 3:
      return '/assets/synced/badge_level_3_adventurer.svg';
    case 4:
      return '/assets/synced/badge_level_4_trailblazer.svg';
    case 5:
    default:
      return '/assets/synced/badge_level_5_wanderer.svg';
  }
}
