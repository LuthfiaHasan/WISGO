import React, { useMemo } from 'react';
import {
  ArrowRight,
  Award,
  CheckCircle2,
  Edit3,
  HeartHandshake,
  MapPin,
  Plus,
  Sliders,
  Stamp,
  Trash2,
} from 'lucide-react';
import type {
  AdventurerLevelConfig,
  PassportSpotConfig,
  UserProfileExperience,
} from '../../types/contract';
import {
  CONTRIBUTOR_TIERS_3,
  getContributorMetrics,
  getLevelBadgeSvg,
  getSpotCode,
  getSpotId,
  getSpotName,
  getSpotRegion,
  matchesGpsSpot,
} from './challengeHelpers';
import { SearchableSelect } from '../ui/SearchableSelect';

interface ChallengeLevelsAndPassportTabProps {
  adventurerLevels: AdventurerLevelConfig[];
  passportSpots: PassportSpotConfig[];
  userProfiles: UserProfileExperience[];
  selectedPassportUserId: string;
  inspectedPassportUser: UserProfileExperience | null;
  inspectedUserStampCount: number;
  onChangeSelectedPassportUserId: (userId: string) => void;
  onOpenUnifiedLevelEditor: () => void;
  onOpenEditSpot: (spot: PassportSpotConfig, defaultOrder: number) => void;
  onOpenAddSpot: () => void;
  onRemoveSpot: (spot: PassportSpotConfig) => void;
  isSavingSpot?: boolean;
  onOpenContributorsDirectory?: () => void;
}

export const ChallengeLevelsAndPassportTab: React.FC<ChallengeLevelsAndPassportTabProps> = ({
  adventurerLevels,
  passportSpots,
  userProfiles,
  selectedPassportUserId,
  inspectedPassportUser,
  inspectedUserStampCount,
  onChangeSelectedPassportUserId,
  onOpenUnifiedLevelEditor,
  onOpenEditSpot,
  onOpenAddSpot,
  onRemoveSpot,
  isSavingSpot = false,
  onOpenContributorsDirectory,
}) => {
  const contributorSummary = useMemo(() => {
    const countsByTier: Record<1 | 2 | 3, number> = { 1: 0, 2: 0, 3: 0 };
    let activeContributors = 0;
    let totalContributionsAll = 0;
    for (const u of userProfiles) {
      const m = getContributorMetrics(u);
      countsByTier[m.tierNumber] += 1;
      if (m.totalContrib > 0) activeContributors += 1;
      totalContributionsAll += m.totalContrib;
    }
    return {
      countsByTier,
      activeContributors,
      totalContributionsAll,
      totalProfiles: userProfiles.length,
    };
  }, [userProfiles]);

  return (
    <div className="space-y-6">
      <section className="bg-white rounded-2xl p-6 border border-[#234B24]/10 shadow-xs space-y-5">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div>
            <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <Award className="w-5 h-5 text-[#F59E0B]" aria-hidden="true" />
              <span>5 Tingkatan Level Petualang</span>
            </h2>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Cukup 1 kali atur rentang Level 1 — seluruh level dari Beginner sampai Wanderer otomatis menyesuaikan kelipatannya di database.
            </p>
          </div>
          <button
            type="button"
            onClick={onOpenUnifiedLevelEditor}
            className="min-h-[40px] px-4 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold inline-flex items-center gap-2 self-start sm:self-auto shadow-xs shrink-0 transition-colors"
          >
            <Sliders className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Atur Kriteria 5 Level</span>
          </button>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
          {adventurerLevels.map((lvl) => (
            <div
              key={lvl.level}
              className="wisgo-card-interactive p-5 rounded-2xl border border-[#234B24]/15 bg-[#FAF8F3] shadow-[0_2px_12px_rgba(35,75,36,0.04)] hover:shadow-[0_10px_28px_rgba(35,75,36,0.09)] flex flex-col justify-between space-y-4"
            >
              <div className="space-y-3">
                <div className="flex items-center justify-between">
                  <span
                    className="px-3 py-1 rounded-full text-[11px] font-extrabold text-white tabular-nums"
                    style={{ backgroundColor: lvl.badge_color }}
                  >
                    LEVEL {lvl.level}
                  </span>
                  <img
                    src={getLevelBadgeSvg(lvl.level)}
                    alt={lvl.name}
                    width={48}
                    height={56}
                    className="w-12 h-14 object-contain"
                  />
                </div>
                <div>
                  <h3 className="text-base font-extrabold tracking-tight text-[#1B1F1A]">
                    {lvl.name}
                  </h3>
                  <div className="text-xs font-semibold text-[#234B24]">{lvl.title}</div>
                </div>
                <div className="p-3 rounded-2xl bg-white border border-[#234B24]/10 text-xs space-y-1.5 tabular-nums">
                  <div className="flex justify-between gap-2">
                    <span className="text-[#5A655A]">Ambang XP:</span>
                    <strong className="font-mono text-[#234B24]">
                      {lvl.level === 5 ? `${lvl.min_xp}+ XP` : `${lvl.min_xp} – ${lvl.max_xp} XP`}
                    </strong>
                  </div>
                  <div className="flex justify-between gap-2">
                    <span className="text-[#5A655A]">Syarat Jelajah:</span>
                    <strong className="font-mono text-[#1B1F1A]">
                      {lvl.min_trips} Trip · {lvl.min_checkpoints ?? lvl.min_trips} Spot
                    </strong>
                  </div>
                </div>
                <div className="p-3 rounded-xl bg-[#E4E9DA]/50 text-xs text-[#234B24]">
                  <strong>Hak Istimewa:</strong> {lvl.perk_description}
                </div>
              </div>
            </div>
          ))}
        </div>

        {/* 3 TIER KONTRIBUTOR WISGO (Live Agregasi dari Database) */}
        <div className="pt-5 border-t border-[#234B24]/10 space-y-4">
          <div className="flex flex-col md:flex-row md:items-center justify-between gap-3">
            <div className="space-y-1">
              <div className="flex flex-wrap items-center gap-2">
                <h3 className="text-sm font-extrabold text-[#1B1F1A] flex items-center gap-2">
                  <HeartHandshake className="w-4 h-4 text-[#F26B4B]" aria-hidden="true" />
                  <span>3 Tingkatan Tier Kontributor</span>
                </h3>
                <span className="tabular-nums text-[10.5px] font-bold px-2.5 py-0.5 rounded-full bg-[#F26B4B]/15 text-[#C2410C]">
                  {contributorSummary.activeContributors} Kontributor Aktif ·{' '}
                  {contributorSummary.totalContributionsAll} Total Kontribusi
                </span>
              </div>
              <p className="text-xs text-[#4A5248] leading-relaxed">
                Terpisah dari 5 Level Petualang: dihitung otomatis dari usulan destinasi terverifikasi, ulasan &amp; laporan lapangan, serta Trip Go yang diselenggarakan.
              </p>
            </div>

            {onOpenContributorsDirectory && (
              <button
                type="button"
                onClick={onOpenContributorsDirectory}
                className="min-h-[36px] px-3.5 py-1.5 rounded-xl bg-[#F6F3EC] hover:bg-[#E4E9DA] border border-[#234B24]/15 text-[#234B24] text-xs font-bold inline-flex items-center gap-1.5 self-start md:self-auto shrink-0 transition-colors"
              >
                <span>Lihat Direktori Kontributor</span>
                <ArrowRight className="w-3.5 h-3.5" aria-hidden="true" />
              </button>
            )}
          </div>

          <div className="grid grid-cols-1 md:grid-cols-3 gap-3.5">
            {CONTRIBUTOR_TIERS_3.map((ct) => {
              const tierCount = contributorSummary.countsByTier[ct.tier as 1 | 2 | 3] || 0;
              const pct =
                contributorSummary.totalProfiles > 0
                  ? Math.round((tierCount / contributorSummary.totalProfiles) * 100)
                  : 0;
              return (
                <div
                  key={ct.tier}
                  className="p-4 rounded-2xl border border-[#CFD8BE] bg-[#FAF8F3] flex flex-col justify-between gap-3"
                >
                  <div className="space-y-2">
                    <div className="flex items-center justify-between gap-2">
                      <span
                        className="px-2.5 py-0.5 rounded-full text-[10px] font-black text-white tabular-nums"
                        style={{ backgroundColor: ct.badgeColor }}
                      >
                        TIER {ct.tier}
                      </span>
                      <span className="font-mono text-[11px] font-extrabold text-[#234B24] tabular-nums">
                        {ct.rangeLabel}
                      </span>
                    </div>
                    <div className="text-sm font-black text-[#1B1F1A]">{ct.name}</div>
                    <p className="text-[11px] text-[#4A5248] leading-relaxed">
                      {ct.description}
                    </p>
                  </div>

                  <div className="pt-2.5 border-t border-[#234B24]/10 space-y-1.5">
                    <div className="flex items-center justify-between text-[11px] tabular-nums">
                      <span className="font-bold text-[#1B1F1A]">{tierCount} pengguna</span>
                      <span className="font-semibold text-[#5A655A]">{pct}%</span>
                    </div>
                    <div className="h-1.5 w-full rounded-full bg-[#E4E9DA] overflow-hidden">
                      <div
                        className="h-full rounded-full transition-[width] duration-300"
                        style={{
                          width: `${pct}%`,
                          backgroundColor: ct.badgeColor,
                        }}
                      />
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      </section>

      {/* PANEL PASPOR DIGITAL MINANG (10 SPOT RESMI) */}
      <section className="bg-white rounded-2xl p-6 border border-[#234B24]/10 shadow-xs space-y-5">
        <div className="flex flex-col xl:flex-row xl:items-center justify-between gap-3.5 pb-4 border-b border-[#234B24]/10">
          <div className="min-w-0">
            <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <Stamp className="w-5 h-5 text-[#234B24] shrink-0" aria-hidden="true" />
              <span className="tabular-nums">
                Paspor Digital Minang ({passportSpots.length} Spot Stempel Resmi)
              </span>
            </h2>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Admin Dispar menentukan destinasi nyata yang aktif untuk Check-In Paspor Digital beserta lencana, bobot XP, dan urutannya.
            </p>
          </div>

          <div className="flex flex-wrap sm:flex-nowrap items-center gap-2.5 shrink-0">
            <button
              type="button"
              disabled={isSavingSpot}
              onClick={onOpenAddSpot}
              className="min-h-[38px] px-3.5 py-1.5 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-extrabold flex items-center gap-1.5 shrink-0 transition-colors disabled:opacity-60"
            >
              <Plus className="w-3.5 h-3.5" aria-hidden="true" />
              <span>Tambah Destinasi Check-In</span>
            </button>
            <SearchableSelect
              ariaLabel="Pilih wisatawan untuk inspeksi paspor digital"
              value={selectedPassportUserId}
              onChange={(val) => onChangeSelectedPassportUserId(val)}
              disabled={userProfiles.length === 0}
              placeholder="Belum ada profil wisatawan"
              searchPlaceholder="Cari nama wisatawan atau level…"
              emptyText="Profil wisatawan tidak ditemukan."
              align="right"
              className="w-full sm:w-[270px]"
              buttonClassName="min-h-[38px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] hover:border-[#234B24]/40 text-xs font-bold text-[#1B1F1A]"
              options={
                userProfiles.length === 0
                  ? [{ value: '', label: 'Belum ada profil wisatawan' }]
                  : userProfiles.map((u) => ({
                      value: u.user_id,
                      label: `Inspeksi: ${u.full_name} (${u.level_name})`,
                      description: `${u.total_xp.toLocaleString('id-ID')} XP · ${u.visited_count} kunjungan`,
                      keywords: `${u.user_id} ${u.full_name} ${u.level_name}`,
                    }))
              }
            />
            {inspectedPassportUser && (
              <div className="min-h-[38px] px-3 py-1.5 rounded-xl bg-[#FAF8F3] border border-[#CFD8BE] flex items-center gap-2.5 shrink-0">
                <span className="tabular-nums text-xs font-extrabold text-[#234B24] whitespace-nowrap">
                  {inspectedUserStampCount} / {passportSpots.length} Stempel
                </span>
                <div className="w-16 h-1.5 rounded-full bg-[#E4E9DA] overflow-hidden hidden sm:block">
                  <div
                    className="h-full rounded-full bg-[#1E9E5A] transition-[width] duration-300"
                    style={{
                      width: `${
                        passportSpots.length > 0
                          ? Math.min(100, Math.round((inspectedUserStampCount / passportSpots.length) * 100))
                          : 0
                      }%`,
                    }}
                  />
                </div>
              </div>
            )}
          </div>
        </div>

        {passportSpots.length === 0 ? (
          <div className="p-8 rounded-2xl border border-dashed border-[#CFD8BE] bg-[#FAF8F3] text-center space-y-2">
            <div className="text-sm font-extrabold text-[#1B1F1A]">
              Belum ada destinasi check-in yang ditetapkan Admin
            </div>
            <p className="text-xs text-[#4A5248] max-w-md mx-auto">
              Data destinasi dummy sudah dihapus. Klik tombol &ldquo;Tambah Destinasi Check-In&rdquo; di atas untuk memilih destinasi nyata dari database dan menentukan bobot XP-nya.
            </p>
          </div>
        ) : (
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 2xl:grid-cols-5 gap-3.5">
          {passportSpots.map((spot, idx) => {
            const spotId = getSpotId(spot);
            const totalSpotVisits = userProfiles.reduce(
              (count, profile) =>
                count +
                profile.experience_history.filter((item) => matchesGpsSpot(item, spot)).length,
              0
            );
            const hasStamp = inspectedPassportUser
              ? inspectedPassportUser.experience_history.some((item) => matchesGpsSpot(item, spot))
              : false;

            return (
              <div
                key={spotId || idx}
                className={`p-4 rounded-2xl border flex flex-col justify-between transition-colors ${
                  hasStamp
                    ? 'bg-[#DCFCE7]/40 border-[#1E9E5A]/60 shadow-xs'
                    : 'bg-[#FAF8F3] border-[#CFD8BE]'
                }`}
              >
                <div className="space-y-2">
                  <div className="flex items-center justify-between gap-2">
                    <div className="flex items-center gap-1.5 min-w-0">
                      <span className="tabular-nums font-mono text-[10.5px] font-black px-2 py-0.5 rounded-md bg-[#234B24] text-white shrink-0">
                        #{idx + 1}
                      </span>
                      <span className="tabular-nums font-mono text-[10px] font-extrabold px-2 py-0.5 rounded-md bg-[#FEF3C7] text-[#92400E] border border-[#F59E0B]/30 shrink-0">
                        +{spot.xp_reward && spot.xp_reward > 0 ? spot.xp_reward : 50} XP
                      </span>
                    </div>
                    {hasStamp ? (
                      <span className="inline-flex items-center gap-1 text-[10px] font-extrabold px-2 py-0.5 rounded-full bg-[#1E9E5A]/15 text-[#15803D]">
                        <CheckCircle2 className="w-3 h-3 shrink-0" aria-hidden="true" />
                        <span>Tercapai</span>
                      </span>
                    ) : (
                      <span className="text-[10px] font-bold px-2 py-0.5 rounded-full bg-[#E4E9DA]/80 text-[#5A655A]">
                        Belum
                      </span>
                    )}
                  </div>

                  <div>
                    <h4 className="text-[13px] font-extrabold text-[#1B1F1A] leading-snug line-clamp-2">
                      {getSpotName(spot)}
                    </h4>
                    <div className="text-[11px] text-[#4A5248] flex items-center gap-1 mt-1">
                      <MapPin className="w-3 h-3 text-[#F26B4B] shrink-0" aria-hidden="true" />
                      <span className="truncate">{getSpotRegion(spot)}</span>
                    </div>
                    <div
                      translate="no"
                      className="font-mono text-[10px] font-semibold text-[#5A655A] truncate mt-1"
                    >
                      {getSpotCode(spot)}
                    </div>
                  </div>

                  <p className="text-[11px] italic text-[#4A5248] line-clamp-2 leading-relaxed">
                    &ldquo;{spot.badge_name || spot.cultural_quote}&rdquo;
                  </p>
                </div>

                <div className="mt-3 pt-2.5 border-t border-[#234B24]/10 space-y-2">
                  <div className="tabular-nums text-[10.5px] font-bold text-[#234B24] flex items-center justify-between gap-1">
                    <span>Check-in GPS: {totalSpotVisits}</span>
                    <span className="text-[#5A655A] font-mono">
                      ≤ {spot.checkin_radius_m || 200}m
                    </span>
                  </div>
                  <div className="flex items-center gap-1.5">
                    <button
                      type="button"
                      disabled={isSavingSpot}
                      onClick={() => onOpenEditSpot(spot, idx + 1)}
                      className="flex-1 py-1.5 px-2.5 rounded-xl bg-white hover:bg-[#234B24] hover:text-white border border-[#CFD8BE] text-[#234B24] text-[11px] font-bold flex items-center justify-center gap-1.5 transition-colors disabled:opacity-50"
                    >
                      <Edit3 className="w-3 h-3" aria-hidden="true" />
                      <span>Edit</span>
                    </button>
                    <button
                      type="button"
                      disabled={isSavingSpot}
                      onClick={() => onRemoveSpot(spot)}
                      title="Hapus dari daftar Paspor Digital"
                      aria-label={`Hapus ${getSpotName(spot)} dari daftar Paspor Digital`}
                      className="p-1.5 rounded-xl bg-white hover:bg-red-600 hover:text-white border border-red-200 text-red-600 transition-colors shrink-0 disabled:opacity-50"
                    >
                      <Trash2 className="w-3.5 h-3.5" aria-hidden="true" />
                    </button>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
        )}
      </section>
    </div>
  );
};
