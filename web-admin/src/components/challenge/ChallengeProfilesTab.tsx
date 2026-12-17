import React from 'react';
import { FileCheck, HeartHandshake, Search, Shield, Users } from 'lucide-react';
import { TablePagination, usePagination } from '../ui/TablePagination';
import type {
  Destination,
  JejakWisgoSource,
  PassportSpotConfig,
  UserProfileExperience,
} from '../../types/contract';
import {
  SOURCE_LABELS,
  getContributorMetrics,
  getLevelBadgeSvg,
} from './challengeHelpers';

interface ChallengeProfilesTabProps {
  filteredProfiles: UserProfileExperience[];
  passportSpots: PassportSpotConfig[];
  destinations: Destination[];
  profileRoleFilter: 'ALL' | 'PENJELAJAH' | 'KONTRIBUTOR';
  profileSearchTerm: string;
  sourceFilter: 'ALL' | JejakWisgoSource;
  onChangeRoleFilter: (role: 'ALL' | 'PENJELAJAH' | 'KONTRIBUTOR') => void;
  onChangeSearchTerm: (term: string) => void;
  onChangeSourceFilter: (source: 'ALL' | JejakWisgoSource) => void;
  onOpenProfileDetail: (user: UserProfileExperience) => void;
}

export const ChallengeProfilesTab: React.FC<ChallengeProfilesTabProps> = ({
  filteredProfiles,
  passportSpots,
  destinations,
  profileRoleFilter,
  profileSearchTerm,
  sourceFilter,
  onChangeRoleFilter,
  onChangeSearchTerm,
  onChangeSourceFilter,
  onOpenProfileDetail,
}) => {
  const profilesPagination = usePagination(filteredProfiles, 9);

  return (
    <section className="bg-white rounded-2xl p-6 border border-[#234B24]/10 shadow-xs space-y-6">
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-3 pb-3 border-b border-[#234B24]/10">
        <div>
          <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
            <Users className="w-5 h-5 text-[#3B82F6]" aria-hidden="true" />
            <span>Direktori Profil (+Penjelajah &amp; +Kontributor) &amp; Verifikasi XP</span>
          </h2>
          <p className="text-xs text-[#4A5248] mt-0.5">
            Data profil peran wisatawan (+Penjelajah &amp; +Kontributor), status tier kontributor, riwayat Check-in GPS, dan verifikasi XP manual.
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <div
            role="group"
            aria-label="Filter peran profil"
            className="inline-flex items-center p-1 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] gap-1"
          >
            {(
              [
                { key: 'ALL', label: 'Semua Peran' },
                { key: 'PENJELAJAH', label: '+Penjelajah' },
                { key: 'KONTRIBUTOR', label: '+Kontributor' },
              ] as const
            ).map((roleBtn) => (
              <button
                key={roleBtn.key}
                type="button"
                onClick={() => onChangeRoleFilter(roleBtn.key)}
                className={`px-2.5 py-1 rounded-lg text-[11px] font-bold transition-colors ${
                  profileRoleFilter === roleBtn.key
                    ? 'bg-[#234B24] text-white shadow-xs'
                    : 'text-[#4A5248] hover:text-[#234B24]'
                }`}
              >
                {roleBtn.label}
              </button>
            ))}
          </div>
          <div className="relative">
            <Search className="w-4 h-4 absolute left-3 top-2.5 text-[#767676] pointer-events-none" aria-hidden="true" />
            <input
              type="search"
              autoComplete="off"
              aria-label="Cari profil berdasarkan nama, user ID, atau telepon"
              value={profileSearchTerm}
              onChange={(e) => onChangeSearchTerm(e.target.value)}
              placeholder="Cari nama, user ID, atau telepon…"
              className="pl-9 pr-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
            />
          </div>
          <select
            aria-label="Filter sumber aktivitas"
            value={sourceFilter}
            onChange={(e) => onChangeSourceFilter(e.target.value as 'ALL' | JejakWisgoSource)}
            className="px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
          >
            <option value="ALL">Semua Sumber Aktivitas</option>
            <option value="GPS_CHECKIN">Check-in GPS</option>
            <option value="CHALLENGE_REWARD">Hadiah Tantangan</option>
            <option value="ADMIN_VERIFY">Verifikasi Admin</option>
            <option value="TRIP_GO">Trip Go</option>
            <option value="TICKET_SCAN">Scan Tiket QR</option>
          </select>
        </div>
      </div>

      {filteredProfiles.length === 0 ? (
        <div className="p-8 rounded-2xl bg-[#F6F3EC]/60 border border-dashed border-[#CFD8BE] text-center text-xs text-[#4A5248]">
          Tidak ada profil wisatawan yang cocok dengan pencarian/filter.
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-5">
          {profilesPagination.paginatedItems.map((user) => {
            const initials = (user.full_name || user.user_id || 'W')
              .trim()
              .slice(0, 2)
              .toUpperCase();
            const contrib = getContributorMetrics(user);
            const tierBadgeClass =
              contrib.tierNumber === 3
                ? 'bg-amber-100 text-amber-900 border border-amber-300/70'
                : contrib.tierNumber === 2
                  ? 'bg-blue-100 text-blue-800 border border-blue-200'
                  : 'bg-[#F26B4B]/15 text-[#C2410C] border border-[#F26B4B]/25';

            return (
              <div
                key={user.id || user.user_id}
                className="p-5 rounded-3xl border border-[#CFD8BE] bg-[#F6F3EC]/50 flex flex-col justify-between space-y-4"
              >
                <div className="space-y-3.5">
                  <div className="flex items-start gap-3">
                    {user.google_avatar ? (
                      <img
                        src={user.google_avatar}
                        alt={user.full_name}
                        width={48}
                        height={48}
                        className="w-12 h-12 rounded-2xl object-cover border-2 border-[#234B24] shrink-0"
                      />
                    ) : (
                      <div className="w-12 h-12 rounded-2xl bg-[#234B24] text-white font-black text-sm flex items-center justify-center shrink-0">
                        {initials}
                      </div>
                    )}
                    <div className="flex-1 min-w-0">
                      <div className="flex items-center gap-1.5 flex-wrap">
                        <h3 className="text-sm font-black truncate">{user.full_name}</h3>
                        {user.is_google_auth && (
                          <span className="px-1.5 py-0.5 rounded text-[9px] font-black bg-blue-100 text-blue-700 inline-flex items-center gap-0.5">
                            <Shield className="w-2.5 h-2.5" aria-hidden="true" /> Terverifikasi
                          </span>
                        )}
                        {user.deletion_scheduled_at && (
                          <span className="px-1.5 py-0.5 rounded text-[9px] font-black bg-amber-100 text-amber-800">
                            Jadwal Hapus 7 Hari
                          </span>
                        )}
                      </div>
                      <span className="text-[11px] text-[#767676] block truncate">
                        {user.email || user.phone_number || user.user_id}
                      </span>
                      <div className="flex flex-wrap items-center gap-1.5 mt-1.5">
                        <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-[#234B24]/10 text-[#234B24] tabular-nums">
                          <img
                            src={getLevelBadgeSvg(user.current_level)}
                            alt=""
                            width={14}
                            height={16}
                            className="w-3.5 h-4 shrink-0"
                          />
                          Penjelajah · Lv.{user.current_level} {user.level_name}
                        </span>
                        <span
                          className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-extrabold tabular-nums ${tierBadgeClass}`}
                        >
                          <HeartHandshake className="w-3 h-3 shrink-0" aria-hidden="true" />
                          Tier {contrib.tierNumber} · {contrib.tierLabel}
                        </span>
                      </div>
                    </div>
                  </div>

                  {/* 4 Metrik Ringkas Identitas Hero */}
                  <div className="grid grid-cols-4 gap-1.5 text-center tabular-nums">
                    <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                      <span className="text-[9px] text-[#767676] block">Check-In</span>
                      <strong className="text-xs font-black text-[#234B24]">
                        {user.visited_count}/{passportSpots.length || destinations.length}
                      </strong>
                    </div>
                    <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                      <span className="text-[9px] text-[#767676] block">Kontribusi</span>
                      <strong className="text-xs font-black text-[#C2410C]">
                        {contrib.totalContrib}
                      </strong>
                    </div>
                    <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                      <span className="text-[9px] text-[#767676] block">Trip Go</span>
                      <strong className="text-xs font-black text-[#1B1F1A]">
                        {user.total_trips}
                      </strong>
                    </div>
                    <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                      <span className="text-[9px] text-[#767676] block">XP</span>
                      <strong className="text-xs font-black text-[#F26B4B]">
                        {user.total_xp}
                      </strong>
                    </div>
                  </div>

                  {contrib.totalContrib > 0 && (
                    <div className="px-3 py-1.5 rounded-xl bg-white/80 border border-[#CFD8BE] text-[10.5px] text-[#4A5248] flex flex-wrap items-center justify-between gap-1 tabular-nums">
                      <span>Usulan: <strong className="text-[#1B1F1A]">{contrib.proposedCount}</strong></span>
                      <span>Ulasan/Laporan: <strong className="text-[#1B1F1A]">{contrib.reviewAndReportCount}</strong></span>
                      <span>Host Trip: <strong className="text-[#1B1F1A]">{contrib.hostedTripsCount}</strong></span>
                    </div>
                  )}

                  <div className="space-y-1.5">
                    <span className="text-[10px] font-black uppercase text-[#4A5248] block">
                      Jejak Terakhir:
                    </span>
                    {user.experience_history.length === 0 ? (
                      <div className="p-2.5 rounded-xl bg-white border border-[#234B24]/10 text-[11px] text-[#767676]">
                        Belum ada catatan jejak aktivitas.
                      </div>
                    ) : (
                      user.experience_history.slice(0, 2).map((exp, idx) => (
                        <div
                          key={exp.id || idx}
                          className="p-2.5 rounded-xl bg-white border border-[#234B24]/10 text-xs flex items-center justify-between gap-2"
                        >
                          <div className="min-w-0">
                            <strong className="block truncate">{exp.destination_name}</strong>
                            <div className="flex items-center gap-1.5 mt-0.5">
                              <span
                                className={`px-1.5 py-0.5 rounded text-[9px] font-bold ${
                                  SOURCE_LABELS[exp.source]?.color || 'bg-gray-100'
                                }`}
                              >
                                {SOURCE_LABELS[exp.source]?.label || exp.source}
                              </span>
                              <span className="text-[10px] text-[#767676]">
                                Stempel #{exp.stamp_number}
                              </span>
                            </div>
                          </div>
                          <span className="font-extrabold text-[11px] text-[#234B24] shrink-0">
                            +{exp.xp_earned} XP
                          </span>
                        </div>
                      ))
                    )}
                  </div>
                </div>

                <button
                  type="button"
                  onClick={() => onOpenProfileDetail(user)}
                  className="w-full min-h-[40px] px-3 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold flex items-center justify-center gap-1.5 transition-colors tabular-nums"
                >
                  <FileCheck className="w-3.5 h-3.5" aria-hidden="true" />
                  <span>Detail Paspor &amp; Verifikasi XP ({user.experience_history.length})</span>
                </button>
              </div>
            );
          })}
        </div>
      )}

      {filteredProfiles.length > 0 && (
        <div className="rounded-2xl border border-[#234B24]/10 overflow-hidden">
          <TablePagination
            currentPage={profilesPagination.currentPage}
            pageSize={profilesPagination.pageSize}
            totalItems={profilesPagination.totalItems}
            totalPages={profilesPagination.totalPages}
            startIndex={profilesPagination.startIndex}
            endIndex={profilesPagination.endIndex}
            onPageChange={profilesPagination.setCurrentPage}
            onPageSizeChange={profilesPagination.setPageSize}
            itemLabel="profil wisatawan"
            pageSizeOptions={[9, 18, 36]}
            className="border-t-0"
          />
        </div>
      )}
    </section>
  );
};
