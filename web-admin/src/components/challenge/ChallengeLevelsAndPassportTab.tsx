import React from 'react';
import {
  Award,
  CheckCircle2,
  Edit3,
  HeartHandshake,
  MapPin,
  Sliders,
  Stamp,
} from 'lucide-react';
import type {
  AdventurerLevelConfig,
  PassportSpotConfig,
  UserProfileExperience,
} from '../../types/contract';
import {
  CONTRIBUTOR_TIERS_3,
  getLevelBadgeSvg,
  getSpotCode,
  getSpotId,
  getSpotName,
  getSpotRegion,
  matchesGpsSpot,
} from './challengeHelpers';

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
}) => {
  return (
    <div className="space-y-6">
      <section className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-xs space-y-5">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div>
            <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <Award className="w-5 h-5 text-[#F59E0B]" />
              <span>5 Tingkatan Level Petualang</span>
            </h2>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Cukup 1 kali atur rentang Level 1 — seluruh level dari Beginner sampai Wanderer otomatis menyesuaikan kelipatannya di database.
            </p>
          </div>
          <button
            type="button"
            onClick={onOpenUnifiedLevelEditor}
            className="min-h-[40px] px-4 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold inline-flex items-center gap-2 self-start sm:self-auto shadow-xs shrink-0 transition"
          >
            <Sliders className="w-3.5 h-3.5" />
            <span>Atur Kriteria 5 Level</span>
          </button>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
          {adventurerLevels.map((lvl) => (
            <div
              key={lvl.level}
              className="p-5 rounded-3xl border-2 border-[#CFD8BE] bg-[#F6F3EC]/50 flex flex-col justify-between space-y-4"
            >
              <div className="space-y-3">
                <div className="flex items-center justify-between">
                  <span
                    className="px-3 py-1 rounded-full text-xs font-black text-white"
                    style={{ backgroundColor: lvl.badge_color }}
                  >
                    LEVEL {lvl.level}
                  </span>
                  <img
                    src={getLevelBadgeSvg(lvl.level)}
                    alt={lvl.name}
                    className="w-12 h-14 object-contain"
                  />
                </div>
                <div>
                  <h3 className="text-lg font-black text-[#1B1F1A]">{lvl.name}</h3>
                  <div className="text-xs font-bold text-[#234B24]">{lvl.title}</div>
                </div>
                <div className="p-3 rounded-2xl bg-white border border-[#234B24]/10 text-xs space-y-1.5">
                  <div className="flex justify-between">
                    <span className="text-[#767676]">Ambang XP:</span>
                    <strong className="font-mono text-[#234B24]">
                      {lvl.level === 5 ? `${lvl.min_xp}+ XP` : `${lvl.min_xp} – ${lvl.max_xp} XP`}
                    </strong>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-[#767676]">Min. Trip / Kontribusi:</span>
                    <strong className="font-mono">
                      {lvl.min_trips} Trip · {lvl.min_contributions ?? lvl.min_trips} Kontribusi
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

        {/* 3 TIER KONTRIBUTOR WISGO */}
        <div className="pt-4 border-t border-[#234B24]/10 space-y-3">
          <div>
            <h3 className="text-sm font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <HeartHandshake className="w-4 h-4 text-[#F26B4B]" />
              <span>3 Tingkatan Tier Kontributor</span>
            </h3>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Terpisah dari 5 Level Penjelajah: dihitung dari total usulan destinasi, ulasan/laporan lapangan, dan foto kontribusi terverifikasi.
            </p>
          </div>
          <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
            {CONTRIBUTOR_TIERS_3.map((ct) => (
              <div
                key={ct.tier}
                className="p-4 rounded-2xl border border-[#CFD8BE] bg-[#F6F3EC]/70 space-y-2"
              >
                <div className="flex items-center justify-between gap-2">
                  <span
                    className="px-2.5 py-0.5 rounded-full text-[10px] font-black text-white"
                    style={{ backgroundColor: ct.badgeColor }}
                  >
                    TIER {ct.tier}
                  </span>
                  <span className="font-mono text-[11px] font-extrabold text-[#234B24]">
                    {ct.rangeLabel}
                  </span>
                </div>
                <div className="text-sm font-black text-[#1B1F1A]">{ct.name}</div>
                <p className="text-[11px] text-[#4A5248] leading-relaxed">
                  {ct.description}
                </p>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* PANEL PASPOR DIGITAL MINANG (10 SPOT RESMI) */}
      <section className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-xs space-y-5">
        <div className="flex flex-col md:flex-row md:items-center justify-between gap-3 pb-3 border-b border-[#234B24]/10">
          <div>
            <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
              <Stamp className="w-5 h-5 text-[#234B24]" />
              <span>Paspor Digital Minang ({passportSpots.length} Spot Stempel Resmi)</span>
            </h2>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Admin Dispar dapat mengubah nama lencana &amp; urutan stempel; koordinat GPS &amp; kode QR mengikuti master BE-1.
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <select
              value={selectedPassportUserId}
              onChange={(e) => onChangeSelectedPassportUserId(e.target.value)}
              className="min-h-[38px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
            >
              {userProfiles.length === 0 ? (
                <option value="">Belum ada profil wisatawan</option>
              ) : (
                userProfiles.map((u) => (
                  <option key={u.user_id} value={u.user_id}>
                    Inspeksi: {u.full_name} ({u.level_name})
                  </option>
                ))
              )}
            </select>
            {inspectedPassportUser && (
              <span className="px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-extrabold text-[#234B24]">
                {inspectedUserStampCount} / {passportSpots.length} Stempel GPS
              </span>
            )}
          </div>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-3">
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
                className={`p-4 rounded-2xl border-2 flex flex-col justify-between transition ${
                  hasStamp
                    ? 'bg-[#DCFCE7]/50 border-[#1E9E5A]'
                    : 'bg-[#F6F3EC]/60 border-[#CFD8BE]'
                }`}
              >
                <div>
                  <div className="flex items-center justify-between gap-1">
                    <span className="font-mono text-[10px] font-black px-2 py-0.5 rounded bg-[#234B24] text-white">
                      #{idx + 1} · {getSpotCode(spot)}
                    </span>
                    {hasStamp ? (
                      <CheckCircle2 className="w-4 h-4 text-[#1E9E5A]" />
                    ) : (
                      <span className="text-[10px] text-[#767676] font-bold">Belum</span>
                    )}
                  </div>
                  <h4 className="text-xs font-extrabold text-[#1B1F1A] mt-2 leading-snug">
                    {getSpotName(spot)}
                  </h4>
                  <div className="text-[10px] text-[#4A5248] flex items-center gap-1 mt-1">
                    <MapPin className="w-3 h-3 text-[#F26B4B]" /> {getSpotRegion(spot)}
                  </div>
                  <p className="text-[10px] italic text-[#4A5248] mt-1.5 line-clamp-2">
                    &ldquo;{spot.badge_name || spot.cultural_quote}&rdquo;
                  </p>
                </div>

                <div className="mt-3 pt-2 border-t border-black/5 space-y-2">
                  <div className="text-[10px] font-bold text-[#234B24]">
                    Check-in GPS Valid: {totalSpotVisits} wisatawan
                  </div>
                  <button
                    type="button"
                    onClick={() => onOpenEditSpot(spot, idx + 1)}
                    className="w-full py-1.5 px-2.5 rounded-xl bg-white hover:bg-[#234B24] hover:text-white border border-[#CFD8BE] text-[#234B24] text-[10px] font-bold flex items-center justify-center gap-1 transition"
                  >
                    <Edit3 className="w-3 h-3" />
                    <span>Edit Lencana &amp; Urutan</span>
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      </section>
    </div>
  );
};
