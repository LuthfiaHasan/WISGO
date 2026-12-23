import React, { useEffect, useRef, useState } from 'react';
import {
  Bell,
  CheckCircle2,
  ChevronRight,
  Clock,
  MapPin,
  RefreshCw,
  ShieldAlert,
  Sparkles,
  Trophy,
  Users,
} from 'lucide-react';
import {
  Destination,
  DestinationClosureReport,
  OpenTrip,
  UserChallengeReward,
} from '../types/contract';
import { AdminMenuKey } from './Sidebar';

export type DestinationSubTabTarget =
  | 'directory'
  | 'trails'
  | 'minang_dictionary'
  | 'ugc_submissions'
  | 'reviews_moderation'
  | 'closure_reports';

export interface AdminNotificationTarget {
  menu: AdminMenuKey;
  destSubTab?: DestinationSubTabTarget;
  tripGoSubTab?: 'pending_approvals' | 'monitoring_cards' | 'organizers_verification' | 'transactions_recap' | 'packing_templates';
  challengeView?: 'challenges' | 'claims';
}

export interface AdminPendingInbox {
  pendingSubmissions: Destination[];
  pendingClosureReports: DestinationClosureReport[];
  pendingTrips: OpenTrip[];
  pendingClaims: UserChallengeReward[];
  totalPending: number;
  lastCheckedAt: string | null;
}

interface AdminNotificationBellProps {
  inbox: AdminPendingInbox;
  loading?: boolean;
  canAccessChallenges?: boolean;
  onRefresh: () => void;
  onNavigate: (target: AdminNotificationTarget) => void;
}

function formatShortTime(iso?: string | null): string {
  if (!iso) return 'Baru saja';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return 'Baru saja';
  const diffMin = Math.floor((Date.now() - d.getTime()) / 60000);
  if (diffMin < 1) return 'Baru saja';
  if (diffMin < 60) return `${diffMin} mnt lalu`;
  const diffHours = Math.floor(diffMin / 60);
  if (diffHours < 24) return `${diffHours} jam lalu`;
  return new Intl.DateTimeFormat('id-ID', {
    day: 'numeric',
    month: 'short',
  }).format(d);
}

const CLOSURE_CATEGORY_LABEL: Record<string, string> = {
  bencana_galodo: 'Bencana / Galodo',
  rusak_berat: 'Rusak Berat',
  tutup_permanen: 'Tutup Permanen',
  lokasi_tidak_ditemukan: 'Lokasi Tidak Ada',
};

export const AdminNotificationBell: React.FC<AdminNotificationBellProps> = ({
  inbox,
  loading = false,
  canAccessChallenges = true,
  onRefresh,
  onNavigate,
}) => {
  const [open, setOpen] = useState(false);
  const containerRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const handleClickOutside = (e: MouseEvent) => {
      if (containerRef.current && !containerRef.current.contains(e.target as Node)) {
        setOpen(false);
      }
    };
    const handleEscape = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setOpen(false);
    };
    document.addEventListener('mousedown', handleClickOutside);
    document.addEventListener('keydown', handleEscape);
    return () => {
      document.removeEventListener('mousedown', handleClickOutside);
      document.removeEventListener('keydown', handleEscape);
    };
  }, [open]);

  const handleGo = (target: AdminNotificationTarget) => {
    setOpen(false);
    onNavigate(target);
  };

  const badgeText = inbox.totalPending > 99 ? '99+' : String(inbox.totalPending);

  return (
    <div ref={containerRef} className="relative">
      <button
        type="button"
        onClick={() => setOpen((prev) => !prev)}
        aria-label={
          inbox.totalPending > 0
            ? `Notifikasi masuk: ${inbox.totalPending} antrean menunggu tindakan`
            : 'Notifikasi masuk: tidak ada antrean tertunda'
        }
        aria-expanded={open}
        className={`group wisgo-press relative h-9 px-2.5 rounded-xl border inline-flex items-center gap-1.5 text-xs font-bold ${
          inbox.totalPending > 0
            ? 'bg-white border-[#F26B4B]/45 text-[#1B1F1A] hover:bg-[#FFF6F3] hover:border-[#F26B4B]/70 shadow-xs hover:shadow-sm'
            : 'bg-white/90 border-[#234B24]/15 text-[#234B24] hover:bg-white hover:border-[#234B24]/30'
        }`}
      >
        <Bell
          className={`w-4 h-4 shrink-0 transition-transform duration-200 group-hover:-rotate-12 ${
            inbox.totalPending > 0 ? 'text-[#F26B4B]' : 'text-[#234B24]'
          }`}
          aria-hidden="true"
        />
        <span className="hidden md:inline text-[11px]">Notifikasi</span>
        {inbox.totalPending > 0 && (
          <span className="inline-flex items-center justify-center min-w-[20px] h-5 px-1.5 rounded-full bg-[#F26B4B] text-white text-[10px] font-extrabold leading-none shadow-xs">
            {badgeText}
          </span>
        )}
      </button>

      {open && (
        <div
          role="dialog"
          aria-label="Pusat Notifikasi Masuk Admin WISGO"
          className="wisgo-popover-enter absolute right-0 mt-2 w-[360px] sm:w-[400px] max-w-[calc(100vw-1.5rem)] rounded-2xl bg-white border border-[#234B24]/15 shadow-[0_18px_48px_rgba(27,31,26,0.18)] overflow-hidden z-50"
        >
          {/* Header Forest */}
          <div className="px-4 py-3 bg-[#234B24] text-[#F6F3EC] flex items-center justify-between gap-2">
            <div className="flex items-center gap-2 min-w-0">
              <Bell className="w-4 h-4 text-[#F26B4B] shrink-0" />
              <div className="min-w-0">
                <div className="text-xs font-extrabold leading-tight">
                  Notifikasi Masuk &amp; Antrean Kurasi
                </div>
                <div className="text-[10px] text-[#F6F3EC]/75">
                  {inbox.totalPending > 0
                    ? `${inbox.totalPending} laporan & pengajuan menunggu tindakan`
                    : 'Semua antrean sudah ditangani'}
                </div>
              </div>
            </div>
            <button
              type="button"
              disabled={loading}
              onClick={onRefresh}
              aria-label="Muat ulang notifikasi"
              className="h-7 px-2 rounded-lg bg-white/15 hover:bg-white/25 text-[#F6F3EC] text-[10px] font-bold inline-flex items-center gap-1 transition disabled:opacity-50"
            >
              <RefreshCw className={`w-3 h-3 ${loading ? 'animate-spin' : ''}`} />
              <span>Segarkan</span>
            </button>
          </div>

          {/* Ringkasan 4 Kategori Cepat */}
          <div className="p-3 bg-[#F6F3EC]/70 border-b border-[#234B24]/10 grid grid-cols-2 gap-2">
            <button
              type="button"
              onClick={() => handleGo({ menu: 'destinations', destSubTab: 'ugc_submissions' })}
              className="group wisgo-press p-2.5 rounded-xl bg-white border border-[#234B24]/10 hover:border-[#234B24]/30 hover:shadow-xs text-left flex items-center justify-between gap-2"
            >
              <div className="min-w-0">
                <div className="text-[10px] font-bold text-[#4A5248] truncate">
                  Usulan Destinasi
                </div>
                <div className="text-sm font-black text-[#1B1F1A]">
                  {inbox.pendingSubmissions.length}
                </div>
              </div>
              <span
                className={`w-7 h-7 rounded-lg flex items-center justify-center shrink-0 ${
                  inbox.pendingSubmissions.length > 0
                    ? 'bg-[#FFEDD5] text-[#C2410C]'
                    : 'bg-[#E4E9DA] text-[#234B24]'
                }`}
              >
                <Sparkles className="w-3.5 h-3.5" />
              </span>
            </button>

            <button
              type="button"
              onClick={() => handleGo({ menu: 'destinations', destSubTab: 'closure_reports' })}
              className="group wisgo-press p-2.5 rounded-xl bg-white border border-[#234B24]/10 hover:border-[#234B24]/30 hover:shadow-xs text-left flex items-center justify-between gap-2"
            >
              <div className="min-w-0">
                <div className="text-[10px] font-bold text-[#4A5248] truncate">
                  Laporan Kejadian
                </div>
                <div className="text-sm font-black text-[#1B1F1A]">
                  {inbox.pendingClosureReports.length}
                </div>
              </div>
              <span
                className={`w-7 h-7 rounded-lg flex items-center justify-center shrink-0 ${
                  inbox.pendingClosureReports.length > 0
                    ? 'bg-red-100 text-red-700'
                    : 'bg-[#E4E9DA] text-[#234B24]'
                }`}
              >
                <ShieldAlert className="w-3.5 h-3.5" />
              </span>
            </button>

            <button
              type="button"
              onClick={() => handleGo({ menu: 'trip_go', tripGoSubTab: 'pending_approvals' })}
              className="group wisgo-press p-2.5 rounded-xl bg-white border border-[#234B24]/10 hover:border-[#234B24]/30 hover:shadow-xs text-left flex items-center justify-between gap-2"
            >
              <div className="min-w-0">
                <div className="text-[10px] font-bold text-[#4A5248] truncate">
                  Persetujuan Trip Go
                </div>
                <div className="text-sm font-black text-[#1B1F1A]">
                  {inbox.pendingTrips.length}
                </div>
              </div>
              <span
                className={`w-7 h-7 rounded-lg flex items-center justify-center shrink-0 ${
                  inbox.pendingTrips.length > 0
                    ? 'bg-amber-100 text-amber-800'
                    : 'bg-[#E4E9DA] text-[#234B24]'
                }`}
              >
                <Users className="w-3.5 h-3.5" />
              </span>
            </button>

            {canAccessChallenges && (
              <button
                type="button"
                onClick={() => handleGo({ menu: 'challenges', challengeView: 'claims' })}
                className="group wisgo-press p-2.5 rounded-xl bg-white border border-[#234B24]/10 hover:border-[#234B24]/30 hover:shadow-xs text-left flex items-center justify-between gap-2"
              >
                <div className="min-w-0">
                  <div className="text-[10px] font-bold text-[#4A5248] truncate">
                    Klaim Challenge
                  </div>
                  <div className="text-sm font-black text-[#1B1F1A]">
                    {inbox.pendingClaims.length}
                  </div>
                </div>
                <span
                  className={`w-7 h-7 rounded-lg flex items-center justify-center shrink-0 ${
                    inbox.pendingClaims.length > 0
                      ? 'bg-amber-100 text-amber-800'
                      : 'bg-[#E4E9DA] text-[#234B24]'
                  }`}
                >
                  <Trophy className="w-3.5 h-3.5" />
                </span>
              </button>
            )}
          </div>

          {/* Daftar Item Terbaru Menunggu Aksi */}
          <div className="max-h-[300px] overflow-y-auto overscroll-contain divide-y divide-[#E4E9DA]">
            {inbox.totalPending === 0 ? (
              <div className="p-6 text-center space-y-1.5">
                <CheckCircle2 className="w-8 h-8 text-[#1E9E5A] mx-auto" />
                <div className="text-xs font-extrabold text-[#1B1F1A]">
                  Tidak ada antrean tertunda
                </div>
                <p className="text-[11px] text-[#4A5248]">
                  Usulan destinasi baru, laporan kejadian/bencana, dan pengajuan Trip Go akan muncul otomatis di sini.
                </p>
              </div>
            ) : (
              <>
                {inbox.pendingClosureReports.slice(0, 5).map((rep) => (
                  <button
                    key={`notif-rep-${rep.id}`}
                    type="button"
                    onClick={() => handleGo({ menu: 'destinations', destSubTab: 'closure_reports' })}
                    className="group w-full px-4 py-3 text-left hover:bg-[#FFF6F3] flex items-start gap-3 transition-colors"
                  >
                    <span className="w-8 h-8 rounded-xl bg-red-100 text-red-700 flex items-center justify-center shrink-0 mt-0.5">
                      <ShieldAlert className="w-4 h-4" />
                    </span>
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-[10px] font-extrabold uppercase text-red-700">
                          Laporan Kejadian · {CLOSURE_CATEGORY_LABEL[rep.report_category] || 'Darurat'}
                        </span>
                        <span className="text-[10px] text-[#767676] shrink-0">
                          {formatShortTime(rep.created_at)}
                        </span>
                      </div>
                      <div className="text-xs font-extrabold text-[#1B1F1A] truncate mt-0.5">
                        {rep.destination_name}
                      </div>
                      <p className="text-[11px] text-[#4A5248] line-clamp-1">
                        {rep.reporter_name || 'Wisatawan'}: {rep.description}
                      </p>
                    </div>
                    <ChevronRight className="w-4 h-4 text-[#767676] shrink-0 mt-2 transition-transform duration-150 group-hover:translate-x-0.5" />
                  </button>
                ))}

                {inbox.pendingSubmissions.slice(0, 5).map((sub) => (
                  <button
                    key={`notif-sub-${sub.id}`}
                    type="button"
                    onClick={() => handleGo({ menu: 'destinations', destSubTab: 'ugc_submissions' })}
                    className="group w-full px-4 py-3 text-left hover:bg-[#F6F3EC]/80 flex items-start gap-3 transition-colors"
                  >
                    <span className="w-8 h-8 rounded-xl bg-[#FFEDD5] text-[#C2410C] flex items-center justify-center shrink-0 mt-0.5">
                      <MapPin className="w-4 h-4" />
                    </span>
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-[10px] font-extrabold uppercase text-[#C2410C]">
                          Usulan Destinasi · {sub.category}
                        </span>
                        <span className="text-[10px] text-[#767676] shrink-0">
                          {formatShortTime(sub.created_at)}
                        </span>
                      </div>
                      <div className="text-xs font-extrabold text-[#1B1F1A] truncate mt-0.5">
                        {sub.name}
                      </div>
                      <p className="text-[11px] text-[#4A5248] truncate">
                        {sub.city_regency} · Pengusul: {sub.contributor_name || sub.submitted_by_name || 'Wisatawan'}
                      </p>
                    </div>
                    <ChevronRight className="w-4 h-4 text-[#767676] shrink-0 mt-2 transition-transform duration-150 group-hover:translate-x-0.5" />
                  </button>
                ))}

                {inbox.pendingTrips.slice(0, 3).map((trip) => (
                  <button
                    key={`notif-trip-${trip.id}`}
                    type="button"
                    onClick={() => handleGo({ menu: 'trip_go', tripGoSubTab: 'pending_approvals' })}
                    className="group w-full px-4 py-3 text-left hover:bg-[#F6F3EC]/80 flex items-start gap-3 transition-colors"
                  >
                    <span className="w-8 h-8 rounded-xl bg-amber-100 text-amber-800 flex items-center justify-center shrink-0 mt-0.5">
                      <Users className="w-4 h-4" />
                    </span>
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-[10px] font-extrabold uppercase text-amber-800">
                          Pengajuan Trip Go
                        </span>
                        <span className="text-[10px] text-[#767676] shrink-0">
                          {formatShortTime(trip.created_at)}
                        </span>
                      </div>
                      <div className="text-xs font-extrabold text-[#1B1F1A] truncate mt-0.5">
                        {trip.title}
                      </div>
                      <p className="text-[11px] text-[#4A5248] truncate">
                        Penyelenggara: {trip.trip_leader_name || 'Host Trip Go'}
                      </p>
                    </div>
                    <ChevronRight className="w-4 h-4 text-[#767676] shrink-0 mt-2 transition-transform duration-150 group-hover:translate-x-0.5" />
                  </button>
                ))}

                {canAccessChallenges &&
                  inbox.pendingClaims.slice(0, 3).map((claim) => (
                    <button
                      key={`notif-claim-${claim.id}`}
                      type="button"
                      onClick={() => handleGo({ menu: 'challenges', challengeView: 'claims' })}
                      className="group w-full px-4 py-3 text-left hover:bg-[#F6F3EC]/80 flex items-start gap-3 transition-colors"
                    >
                    <span className="w-8 h-8 rounded-xl bg-[#E4E9DA] text-[#234B24] flex items-center justify-center shrink-0 mt-0.5">
                      <Trophy className="w-4 h-4" />
                    </span>
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-[10px] font-extrabold uppercase text-[#234B24]">
                          Klaim Reward Challenge
                        </span>
                        <span className="text-[10px] text-[#767676] shrink-0">
                          {formatShortTime(claim.claimed_at)}
                        </span>
                      </div>
                      <div className="text-xs font-extrabold text-[#1B1F1A] truncate mt-0.5">
                        {claim.tourist_name || claim.user_name || 'Wisatawan'} — {claim.challenge_title}
                      </div>
                    </div>
                    <ChevronRight className="w-4 h-4 text-[#767676] shrink-0 mt-2 transition-transform duration-150 group-hover:translate-x-0.5" />
                  </button>
                ))}
              </>
            )}
          </div>

          {inbox.lastCheckedAt && (
            <div className="px-4 py-2 bg-[#FAF9F5] border-t border-[#E4E9DA] flex items-center justify-between text-[10px] text-[#5A655A]">
              <span className="inline-flex items-center gap-1">
                <Clock className="w-3 h-3" />
                <span>Terakhir diperiksa: {formatShortTime(inbox.lastCheckedAt)}</span>
              </span>
              <span className="font-bold text-[#234B24]">Auto-cek tiap 30 dtk</span>
            </div>
          )}
        </div>
      )}
    </div>
  );
};
