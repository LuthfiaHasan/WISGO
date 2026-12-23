import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { TablePagination, usePagination } from './ui/TablePagination';
import {
  AlertTriangle,
  Award,
  Bell,
  Camera,
  Check,
  CheckCircle2,
  Clock,
  Edit3,
  Eye,
  Image as ImageIcon,
  MapPin,
  RefreshCw,
  RotateCcw,
  Search,
  Sparkles,
  Trash2,
  User,
  WifiOff,
  X,
  XCircle,
} from 'lucide-react';
import { Destination } from '../types/contract';
import { wisgoPrompt } from './ui/WisgoDialogHost';
import { SearchableSelect } from './ui/SearchableSelect';
import { SUMBAR_REGENCIES, resolveSafeCategoryIconUrl } from '../data/mockDestinations';
import {
  AdminSubmissionCounts,
  DEFAULT_NOTIFY_RADIUS_KM,
  SubmissionStatusFilter,
  fetchAdminDestinationSubmissions,
  fetchDiscoveryRadiusSetting,
  verifyDestinationAdmin,
} from '../services/api';
import { DiscoveryRadiusControl } from './DiscoveryRadiusControl';

interface UgcSubmissionsSubTabProps {
  onRefreshDestinations: () => void;
  onInboxChanged?: () => void;
  onEditSubmission: (dest: Destination) => void;
  onViewSubmission: (dest: Destination) => void;
  onDeleteSubmission: (dest: Destination) => void;
  canDelete?: boolean;
  refreshKey?: number;
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

type NormalizedSubmissionStatus = 'pending' | 'verified' | 'rejected';

function normalizeSubmissionStatus(raw?: string): NormalizedSubmissionStatus {
  const st = (raw || '').trim().toLowerCase();
  if (st === 'verified' || st === 'approved') return 'verified';
  if (st === 'rejected') return 'rejected';
  return 'pending';
}

function formatSubmissionDate(iso?: string): string {
  if (!iso) return '-';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '-';
  return new Intl.DateTimeFormat('id-ID', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  }).format(d);
}

function formatTipCategoryLabel(category?: string, fallbackTitle?: string): string {
  switch (category) {
    case 'kelestarian_alam':
      return 'Kelestarian Alam';
    case 'etika_adat':
      return 'Etika Adat';
    case 'keselamatan_medan':
      return 'Keselamatan Medan';
    default:
      return fallbackTitle || category || 'Tips Menjaga Tempat';
  }
}

export const UgcSubmissionsSubTab: React.FC<UgcSubmissionsSubTabProps> = ({
  onRefreshDestinations,
  onInboxChanged,
  onEditSubmission,
  onViewSubmission,
  onDeleteSubmission,
  canDelete = true,
  refreshKey = 0,
  showToast,
}) => {
  const [submissions, setSubmissions] = useState<Destination[]>([]);
  const [counts, setCounts] = useState<AdminSubmissionCounts>({
    all: 0,
    pending: 0,
    verified: 0,
    rejected: 0,
  });
  const [activeStatusTab, setActiveStatusTab] = useState<SubmissionStatusFilter>('pending');
  const [syncedRemote, setSyncedRemote] = useState<boolean>(false);
  const [loadingSubmissions, setLoadingSubmissions] = useState<boolean>(true);
  const [notifyRadiusKm, setNotifyRadiusKm] = useState<number>(DEFAULT_NOTIFY_RADIUS_KM);
  const [processingId, setProcessingId] = useState<string | null>(null);
  const [liveSearchTerm, setLiveSearchTerm] = useState('');
  const [liveRegencyFilter, setLiveRegencyFilter] = useState('Semua Kab/Kota');
  const [liveActionWarning, setLiveActionWarning] = useState<string | null>(null);

  const loadSubmissions = useCallback(
    async (notifyOnRefresh = false) => {
      setLoadingSubmissions(true);
      try {
        const res = await fetchAdminDestinationSubmissions('all');
        setSubmissions(res.items);
        setCounts(res.counts);
        setSyncedRemote(res.syncedRemote);
        if (res.syncedRemote) {
          setLiveActionWarning(null);
        }
        if (notifyOnRefresh) {
          showToast(
            res.syncedRemote
              ? `Histori usulan diperbarui (${res.counts.pending} menunggu, ${res.counts.verified} disetujui, ${res.counts.rejected} ditolak).`
              : 'Mode Luring — gagal memuat daftar usulan dari server backend.',
            res.syncedRemote ? 'info' : 'warning'
          );
        }
      } finally {
        setLoadingSubmissions(false);
      }
    },
    [showToast]
  );

  useEffect(() => {
    void loadSubmissions(false);
  }, [loadSubmissions, refreshKey]);

  useEffect(() => {
    let active = true;
    void fetchDiscoveryRadiusSetting().then((res) => {
      if (active) setNotifyRadiusKm(res.radiusKm);
    });
    return () => {
      active = false;
    };
  }, []);

  const handleApproveOrReapprove = async (dest: Destination, isReapprove = false) => {
    setProcessingId(dest.id);
    setLiveActionWarning(null);
    try {
      const res = await verifyDestinationAdmin(dest.id, 'verified', {
        notifyRadiusKm,
        adminNotes: '',
      });
      if (res.ok && res.syncedRemote) {
        setSyncedRemote(true);
        await loadSubmissions(false);
        onRefreshDestinations();
        onInboxChanged?.();
        const has360 = (dest.scenes_360?.length || 0) > 0;
        showToast(
          isReapprove
            ? `Usulan "${dest.name}" disetujui ulang & diterbitkan ke Direktori${has360 ? ' + Studio 360°' : ''} (notifikasi radius ${notifyRadiusKm} km diproses).`
            : `Destinasi disetujui${has360 ? ' bersama Panorama 360°' : ''} & antrean notifikasi radius ${notifyRadiusKm} km diproses.`,
          'success'
        );
      } else {
        if (!res.syncedRemote) setSyncedRemote(false);
        const warningText = `Persetujuan "${dest.name}" gagal — notifikasi push TIDAK dikirim. ${res.message}`;
        setLiveActionWarning(warningText);
        showToast(warningText, 'warning');
      }
    } finally {
      setProcessingId(null);
    }
  };

  const handleRejectSubmission = async (dest: Destination) => {
    const reason = await wisgoPrompt({
      title: 'Tolak Usulan Destinasi',
      message: `Masukkan alasan penolakan untuk usulan "${dest.name}" (wajib diisi agar pengusul mendapat catatan jelas):`,
      defaultValue: dest.admin_notes || '',
      placeholder: 'Contoh: Titik koordinat kurang akurat atau foto lokasi belum jelas...',
      confirmLabel: 'Tolak Usulan',
      required: true,
      tone: 'danger',
    });
    if (reason === null) return;

    const trimmed = reason.trim();
    if (!trimmed) {
      showToast(
        'Alasan penolakan wajib diisi sebelum menolak usulan destinasi.',
        'warning'
      );
      return;
    }

    setProcessingId(dest.id);
    setLiveActionWarning(null);
    try {
      const res = await verifyDestinationAdmin(dest.id, 'rejected', {
        adminNotes: trimmed,
      });
      if (res.ok && res.syncedRemote) {
        setSyncedRemote(true);
        await loadSubmissions(false);
        onRefreshDestinations();
        onInboxChanged?.();
        showToast(
          `Usulan "${dest.name}" ditolak dan masuk ke histori penolakan.`,
          'info'
        );
      } else {
        if (!res.syncedRemote) setSyncedRemote(false);
        const warningText = `Penolakan "${dest.name}" tidak tersimpan di server backend. ${res.message}`;
        setLiveActionWarning(warningText);
        showToast(warningText, 'error');
      }
    } finally {
      setProcessingId(null);
    }
  };

  const filteredSubmissions = useMemo(() => {
    const q = liveSearchTerm.trim().toLowerCase();
    return submissions.filter((dest) => {
      const st = normalizeSubmissionStatus(dest.verification_status);
      const matchesStatus = activeStatusTab === 'all' || st === activeStatusTab;
      const matchesSearch =
        !q ||
        dest.name.toLowerCase().includes(q) ||
        dest.city_regency.toLowerCase().includes(q) ||
        (dest.description || '').toLowerCase().includes(q) ||
        (dest.category || '').toLowerCase().includes(q) ||
        (dest.contributor_name || '').toLowerCase().includes(q) ||
        (dest.submitted_by_user_id || '').toLowerCase().includes(q) ||
        (dest.admin_notes || '').toLowerCase().includes(q);
      const matchesRegency =
        liveRegencyFilter === 'Semua Kab/Kota' || dest.city_regency === liveRegencyFilter;
      return matchesStatus && matchesSearch && matchesRegency;
    });
  }, [submissions, activeStatusTab, liveSearchTerm, liveRegencyFilter]);

  const ugcPagination = usePagination(filteredSubmissions, 10);

  const statusTabs: Array<{
    key: SubmissionStatusFilter;
    label: string;
    count: number;
    badgeClass: string;
  }> = [
      {
        key: 'pending',
        label: 'Menunggu Kurasi',
        count: counts.pending,
        badgeClass: 'bg-[#FFEDD5] text-[#C2410C]',
      },
      {
        key: 'verified',
        label: 'Disetujui',
        count: counts.verified,
        badgeClass: 'bg-[#DCFCE7] text-[#166534]',
      },
      {
        key: 'rejected',
        label: 'Ditolak',
        count: counts.rejected,
        badgeClass: 'bg-red-100 text-red-700',
      },
      {
        key: 'all',
        label: 'Semua',
        count: counts.all,
        badgeClass: 'bg-[#E4E9DA] text-[#234B24]',
      },
    ];

  const emptyStateMessage = !syncedRemote
    ? 'Histori usulan tidak tersedia dalam mode luring. Nyalakan server backend lalu klik Muat Ulang.'
    : activeStatusTab === 'pending'
      ? 'Tidak ada usulan destinasi pending yang menunggu kurasi saat ini.'
      : activeStatusTab === 'verified'
        ? 'Belum ada usulan wisatawan yang disetujui pada histori pengajuan.'
        : activeStatusTab === 'rejected'
          ? 'Belum ada usulan wisatawan yang ditolak.'
          : 'Belum ada histori pengajuan usulan destinasi dari wisatawan.';

  return (
    <div className="space-y-6">
      {/* HEADER KURASI & HISTORI PENGAJUAN */}
      <div className="bg-white rounded-2xl p-3 border border-[#234B24]/10 shadow-sm flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-1.5 flex-wrap">
          {statusTabs.map((tab) => {
            const active = activeStatusTab === tab.key;
            return (
              <button
                key={tab.key}
                type="button"
                onClick={() => setActiveStatusTab(tab.key)}
                className={`min-h-[38px] px-3 py-1.5 rounded-xl text-xs font-bold inline-flex items-center gap-2 transition ${active
                    ? 'bg-[#234B24] text-white shadow-sm'
                    : 'bg-[#F6F3EC] hover:bg-[#E4E9DA] text-[#4A5248] hover:text-[#234B24]'
                  }`}
              >
                <span>{tab.label}</span>
                <span
                  className={`px-2 py-0.5 rounded-full text-[10px] font-black ${active ? 'bg-white/20 text-white' : tab.badgeClass
                    }`}
                >
                  {tab.count}
                </span>
              </button>
            );
          })}
        </div>

        <button
          type="button"
          onClick={() => void loadSubmissions(true)}
          disabled={loadingSubmissions}
          className="min-h-[38px] px-3.5 py-1.5 rounded-xl bg-[#F6F3EC] hover:bg-[#E4E9DA] border border-[#CFD8BE] text-[#234B24] text-xs font-bold inline-flex items-center gap-1.5 transition disabled:opacity-60"
        >
          <RefreshCw className={`w-3.5 h-3.5 ${loadingSubmissions ? 'animate-spin' : ''}`} />
          <span>Muat Ulang Histori</span>
        </button>
      </div>

      {/* BANNER STATUS LURING (OFFLINE) */}
      {!loadingSubmissions && !syncedRemote && (
        <div
          role="alert"
          className="p-4 rounded-2xl bg-amber-50 border border-amber-300 flex flex-col sm:flex-row sm:items-center justify-between gap-3"
        >
          <div className="flex items-start gap-3">
            <div className="w-9 h-9 rounded-xl bg-amber-500 text-white flex items-center justify-center shrink-0">
              <WifiOff className="w-4 h-4" />
            </div>
            <div className="text-xs">
              <div className="font-extrabold text-amber-950">
                Mode Luring — kurasi &amp; histori usulan membutuhkan server backend aktif
              </div>
              <p className="text-amber-900/90 mt-0.5 leading-relaxed">
                Endpoint <span className="font-mono font-bold">/api/v1/admin/destinations/submissions</span> tidak dapat dijangkau atau sesi admin ditolak. Persetujuan, edit, hapus, &amp; pengiriman push notifikasi radius tidak akan diproses sampai server aktif kembali.
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={() => void loadSubmissions(true)}
            className="min-h-[36px] px-3.5 py-1.5 rounded-xl bg-amber-600 hover:bg-amber-700 text-white text-xs font-bold inline-flex items-center gap-1.5 shrink-0 transition"
          >
            <RefreshCw className="w-3.5 h-3.5" />
            <span>Coba Sambungkan</span>
          </button>
        </div>
      )}

      {/* BANNER PERINGATAN EKSPLISIT SAAT AKSI VERIFIKASI GAGAL */}
      {liveActionWarning && (
        <div
          role="alert"
          className="p-4 rounded-2xl bg-red-50 border border-red-300 flex items-start justify-between gap-3"
        >
          <div className="flex items-start gap-3 text-xs">
            <AlertTriangle className="w-5 h-5 text-red-600 shrink-0 mt-0.5" />
            <div>
              <div className="font-extrabold text-red-900">
                Verifikasi Server Gagal — Push Notifikasi Tidak Dikirim
              </div>
              <p className="text-red-800 mt-0.5 leading-relaxed">{liveActionWarning}</p>
            </div>
          </div>
          <button
            type="button"
            aria-label="Tutup peringatan"
            onClick={() => setLiveActionWarning(null)}
            className="p-1 rounded-lg text-red-700 hover:bg-red-100"
          >
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {/* RINGKASAN KPI KURASI & HISTORI */}
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
        <div className="p-4 rounded-2xl bg-[#FFEDD5]/60 border border-[#FDBA74] flex items-center justify-between">
          <div>
            <span className="text-[11px] font-extrabold text-[#C2410C] uppercase tracking-wider">
              Menunggu Kurasi
            </span>
            <div className="text-2xl font-black text-[#C2410C] mt-1">
              {loadingSubmissions ? '...' : `${counts.pending} Destinasi`}
            </div>
            <p className="text-[11px] text-[#9A3412] mt-0.5">
              Disetujui: {counts.verified} · Ditolak: {counts.rejected}
            </p>
          </div>
          <div className="w-10 h-10 rounded-xl bg-[#F26B4B] text-white flex items-center justify-center shadow-sm">
            <Clock className="w-5 h-5" />
          </div>
        </div>

        <div className="p-4 rounded-2xl bg-[#CCFBF1]/60 border border-[#99F6E4] flex items-center justify-between">
          <div>
            <span className="text-[11px] font-extrabold text-[#0D9488] uppercase tracking-wider">
              Radius Push Aktif
            </span>
            <div className="text-2xl font-black text-[#0D9488] mt-1">{notifyRadiusKm} km</div>
            <p className="text-[11px] text-[#0F766E] mt-0.5">
              Dikirim otomatis saat admin klik Setujui &amp; Terbitkan
            </p>
          </div>
          <div className="w-10 h-10 rounded-xl bg-[#0D9488] text-white flex items-center justify-center shadow-sm">
            <Bell className="w-5 h-5" />
          </div>
        </div>

        <div className="p-4 rounded-2xl bg-white border border-[#234B24]/10 flex items-center justify-between">
          <div>
            <span className="text-[11px] font-extrabold text-[#4A5248] uppercase tracking-wider">
              Status Sinkronisasi Backend
            </span>
            <div
              className={`text-lg font-black mt-1 ${syncedRemote ? 'text-[#1E9E5A]' : 'text-amber-700'
                }`}
            >
              {loadingSubmissions ? 'Memeriksa...' : syncedRemote ? 'Terhubung (Live)' : 'Mode Luring'}
            </div>
            <p className="text-[11px] text-[#4A5248] mt-0.5">
              {syncedRemote
                ? 'Sinkron dengan database & antrean push FCM'
                : 'Hubungkan server backend agar aksi dapat diproses'}
            </p>
          </div>
          <div
            className={`w-10 h-10 rounded-xl flex items-center justify-center ${syncedRemote ? 'bg-[#1E9E5A]/15 text-[#1E9E5A]' : 'bg-amber-100 text-amber-700'
              }`}
          >
            {syncedRemote ? <CheckCircle2 className="w-5 h-5" /> : <WifiOff className="w-5 h-5" />}
          </div>
        </div>
      </div>

      {/* FILTER & KONFIGURASI RADIUS */}
      <div className="bg-white rounded-2xl p-4 border border-[#234B24]/10 flex flex-col lg:flex-row lg:items-center justify-between gap-3">
        <div className="flex items-center gap-2 flex-wrap flex-1">
          <div className="relative min-w-[220px] flex-1 max-w-sm">
            <Search className="w-3.5 h-3.5 text-[#767676] absolute left-3 top-1/2 -translate-y-1/2" />
            <input
              type="text"
              value={liveSearchTerm}
              onChange={(e) => setLiveSearchTerm(e.target.value)}
              placeholder="Cari nama destinasi, pengusul, kab/kota, atau catatan..."
              className="w-full min-h-[40px] pl-9 pr-3.5 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
            />
          </div>

          <SearchableSelect
            ariaLabel="Filter wilayah kabupaten atau kota usulan"
            value={liveRegencyFilter}
            onChange={(val) => setLiveRegencyFilter(val)}
            searchPlaceholder="Cari kab/kota…"
            emptyText="Wilayah tidak ditemukan."
            align="right"
            className="w-full sm:w-56"
            buttonClassName="min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] hover:border-[#234B24]/40 text-xs font-bold text-[#1B1F1A]"
            options={SUMBAR_REGENCIES.map((reg) => ({
              value: reg,
              label: reg,
            }))}
          />
        </div>

        <DiscoveryRadiusControl
          compact
          label="Radius Push & Beranda:"
          radiusKm={notifyRadiusKm}
          onChange={setNotifyRadiusKm}
          showToast={showToast}
        />
      </div>

      {/* TABEL ANTREAN & HISTORI PENGAJUAN */}
      <div className="bg-white rounded-2xl border border-[#234B24]/10 overflow-hidden shadow-sm">
        {/* Head Tabel dengan Indikator Notifikasi Usulan Masuk */}
        <div className="px-4 py-3 bg-[#FAF9F5] border-b border-[#CFD8BE] flex flex-wrap items-center justify-between gap-2.5">
          <div className="flex items-center gap-2 flex-wrap">
            <span className="text-xs font-extrabold text-[#1B1F1A]">
              Daftar Usulan Destinasi Wisatawan
            </span>
            {counts.pending > 0 ? (
              <button
                type="button"
                onClick={() => setActiveStatusTab('pending')}
                className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-[#F26B4B] hover:bg-[#D95637] text-white text-[11px] font-extrabold shadow-xs transition"
              >
                <span className="w-2 h-2 rounded-full bg-white animate-pulse" />
                <Bell className="w-3 h-3 shrink-0" />
                <span>{counts.pending} Usulan Baru Menunggu Kurasi</span>
              </button>
            ) : (
              <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-[#E4E9DA] text-[#234B24] text-[11px] font-bold">
                <CheckCircle2 className="w-3 h-3 shrink-0" />
                <span>Semua usulan sudah ditinjau</span>
              </span>
            )}
          </div>
          <span className="text-[11px] font-semibold text-[#5A655A]">
            Menampilkan {filteredSubmissions.length} dari {counts.all} pengajuan
          </span>
        </div>

        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="bg-[#F6F3EC] text-[#234B24] font-extrabold uppercase text-[10px] tracking-wider border-b border-[#CFD8BE]">
              <tr>
                <th className="py-3.5 px-4">Destinasi</th>
                <th className="py-3.5 px-4">Wilayah, Kategori &amp; Poin</th>
                <th className="py-3.5 px-4">Tips &amp; Indikator Medan</th>
                <th className="py-3.5 px-4">Status &amp; Histori</th>
                <th className="py-3.5 px-4 text-right">Aksi Pengelolaan</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#E4E9DA]">
              {loadingSubmissions ? (
                <tr>
                  <td colSpan={5} className="py-10 text-center text-[#4A5248] font-medium">
                    Memuat daftar usulan &amp; histori pengajuan dari server backend...
                  </td>
                </tr>
              ) : filteredSubmissions.length === 0 ? (
                <tr>
                  <td colSpan={5} className="py-10 text-center text-[#767676]">
                    {emptyStateMessage}
                  </td>
                </tr>
              ) : (
                ugcPagination.paginatedItems.map((dest) => {
                  const status = normalizeSubmissionStatus(dest.verification_status);
                  const allTips =
                    (dest.tips && dest.tips.length > 0
                      ? dest.tips
                      : dest.aturan_destinasi) || [];
                  const contributorLabel =
                    dest.contributor_name || dest.submitted_by_user_id || '-';
                  const isBusy = processingId === dest.id;
                  const medan = dest.medan_indicator;

                  return (
                    <tr key={dest.id} className="hover:bg-[#F6F3EC]/40 transition align-top">
                      <td className="py-3.5 px-4 max-w-xs">
                        <div className="flex items-start gap-3">
                          <div className="w-16 h-14 rounded-lg overflow-hidden bg-gray-100 shrink-0 border border-black/5">
                            {dest.cover_image ? (
                              <img
                                src={dest.cover_image}
                                alt={dest.name}
                                className="w-full h-full object-cover"
                              />
                            ) : (
                              <div className="w-full h-full flex items-center justify-center text-gray-400">
                                <ImageIcon className="w-4 h-4" />
                              </div>
                            )}
                          </div>
                          <div className="min-w-0">
                            <div className="font-extrabold text-[#1B1F1A]">{dest.name}</div>
                            <div className="text-[11px] text-[#4A5248] mt-0.5 leading-relaxed line-clamp-3">
                              {dest.description || 'Belum ada deskripsi.'}
                            </div>
                            <div className="mt-1.5 flex flex-wrap items-center gap-1.5">
                              <span className="inline-flex items-center gap-1 text-[10.5px] font-bold text-[#234B24] bg-[#E4E9DA]/60 px-2 py-0.5 rounded-md">
                                <User className="w-3 h-3 shrink-0" />
                                <span>Pengusul: {contributorLabel}</span>
                              </span>
                              {(dest.scenes_360?.length || 0) > 0 && (
                                <span className="inline-flex items-center gap-1 text-[10.5px] font-bold text-[#146C3A] bg-[#DCFCE7] border border-[#1E9E5A]/30 px-2 py-0.5 rounded-md">
                                  <Camera className="w-3 h-3 shrink-0" />
                                  <span>360° ({dest.scenes_360?.length} Scene)</span>
                                </span>
                              )}
                            </div>
                            <div className="text-[10px] font-mono text-[#767676] mt-1">
                              ID: {dest.id}
                            </div>
                          </div>
                        </div>
                      </td>

                      <td className="py-3.5 px-4">
                        <div className="font-semibold text-[#1B1F1A]">{dest.city_regency}</div>
                        <div className="inline-flex items-center gap-1.5 text-[10.5px] text-[#234B24] font-bold mt-1">
                          <img
                            src={resolveSafeCategoryIconUrl('', dest.category)}
                            alt=""
                            className="w-3.5 h-3.5 object-contain shrink-0"
                          />
                          <span>{dest.category}</span>
                        </div>
                        <div className="mt-1 inline-flex items-center gap-1 text-[10px] font-mono text-[#4A5248]">
                          <MapPin className="w-3 h-3 text-[#F26B4B]" />
                          {Number(dest.latitude ?? 0).toFixed(4)},{' '}
                          {Number(dest.longitude ?? 0).toFixed(4)}
                        </div>
                        <div className="mt-1.5 text-[11px] font-bold text-[#1B1F1A]">
                          Radius Check-In:{' '}
                          <span className="text-[#234B24]">
                            {dest.checkin_radius_m || 200} m
                          </span>
                        </div>
                        <div className="mt-1 inline-flex items-center gap-1 px-2 py-0.5 rounded-full bg-[#E4E9DA] text-[#234B24] text-[10.5px] font-extrabold">
                          <Award className="w-3 h-3 shrink-0" />
                          <span>+{dest.checkin_points || 50} Poin Check-In</span>
                        </div>
                      </td>

                      <td className="py-3.5 px-4 max-w-sm">
                        {allTips.length > 0 ? (
                          <div className="space-y-1.5">
                            {allTips.map((tip, idx) => (
                              <div
                                key={tip.id || `${dest.id}-tip-${idx}`}
                                className="p-2 rounded-xl bg-[#E4E9DA]/60 border border-[#CFD8BE] text-[11px] text-[#1B1F1A]"
                              >
                                <div className="font-bold text-[#234B24] flex items-center gap-1 mb-0.5">
                                  <Sparkles className="w-3 h-3 shrink-0" />
                                  <span>
                                    {formatTipCategoryLabel(tip.category, tip.title)}
                                  </span>
                                </div>
                                <p className="leading-relaxed">
                                  {tip.content || tip.aturan || '-'}
                                </p>
                              </div>
                            ))}
                          </div>
                        ) : (
                          <span className="text-[11px] text-[#767676]">
                            Belum ada tips tercatat
                          </span>
                        )}

                        {medan && (
                          <div className="flex flex-wrap gap-1 mt-2">
                            {medan.vehicle_access && (
                              <span className="px-1.5 py-0.5 rounded bg-[#F6F3EC] border border-[#CFD8BE] text-[10px] font-semibold text-[#4A5248]">
                                Akses: {medan.vehicle_access}
                              </span>
                            )}
                            {medan.trekking_level && (
                              <span className="px-1.5 py-0.5 rounded bg-[#F6F3EC] border border-[#CFD8BE] text-[10px] font-semibold text-[#4A5248]">
                                Trekking: {medan.trekking_level}
                              </span>
                            )}
                            {medan.cellular_signal && (
                              <span className="px-1.5 py-0.5 rounded bg-[#F6F3EC] border border-[#CFD8BE] text-[10px] font-semibold text-[#4A5248]">
                                Sinyal: {medan.cellular_signal}
                              </span>
                            )}
                            {medan.guide_need && (
                              <span className="px-1.5 py-0.5 rounded bg-[#F6F3EC] border border-[#CFD8BE] text-[10px] font-semibold text-[#4A5248]">
                                Pemandu: {medan.guide_need}
                              </span>
                            )}
                            {medan.facilities && (
                              <span className="px-1.5 py-0.5 rounded bg-[#E4E9DA]/50 border border-[#CFD8BE] text-[10px] font-semibold text-[#234B24]">
                                Fasilitas: {medan.facilities}
                              </span>
                            )}
                          </div>
                        )}
                      </td>

                      <td className="py-3.5 px-4 min-w-[200px]">
                        {status === 'pending' && (
                          <span className="px-2.5 py-1 rounded-full text-[10px] font-extrabold bg-[#FFEDD5] text-[#C2410C] inline-flex items-center gap-1">
                            <Clock className="w-3 h-3" /> Menunggu Kurasi
                          </span>
                        )}
                        {status === 'verified' && (
                          <span className="px-2.5 py-1 rounded-full text-[10px] font-extrabold bg-[#DCFCE7] text-[#166534] inline-flex items-center gap-1">
                            <CheckCircle2 className="w-3 h-3" /> Disetujui
                          </span>
                        )}
                        {status === 'rejected' && (
                          <span className="px-2.5 py-1 rounded-full text-[10px] font-extrabold bg-red-100 text-red-700 inline-flex items-center gap-1">
                            <XCircle className="w-3 h-3" /> Ditolak
                          </span>
                        )}

                        <div className="mt-2 space-y-0.5 text-[10.5px] text-[#4A5248]">
                          <div>Diajukan: {formatSubmissionDate(dest.created_at)}</div>
                          {status === 'verified' && dest.verified_at && (
                            <div className="text-[#166534] font-semibold">
                              Disetujui: {formatSubmissionDate(dest.verified_at)}
                            </div>
                          )}
                          {status === 'rejected' && (
                            <div className="text-red-700 font-semibold">
                              Ditolak: {formatSubmissionDate(dest.updated_at || dest.created_at)}
                            </div>
                          )}
                        </div>

                        {status === 'rejected' && dest.admin_notes && (
                          <div className="mt-2 p-2 rounded-lg bg-red-50 border border-red-200 text-[10.5px] text-red-900 leading-snug">
                            <span className="font-extrabold">Alasan Penolakan:</span>{' '}
                            {dest.admin_notes}
                          </div>
                        )}
                      </td>

                      <td className="py-3.5 px-4 text-right">
                        <div className="flex items-center justify-end gap-1.5 flex-wrap">
                          {status === 'pending' && (
                            <>
                              <button
                                type="button"
                                disabled={isBusy}
                                onClick={() => void handleApproveOrReapprove(dest, false)}
                                className="px-3 py-1.5 rounded-lg bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-white font-bold text-[11px] inline-flex items-center gap-1 transition"
                              >
                                <Check className="w-3.5 h-3.5" />
                                <span>{isBusy ? 'Memproses...' : 'Setujui & Terbitkan'}</span>
                              </button>
                              <button
                                type="button"
                                disabled={isBusy}
                                onClick={() => void handleRejectSubmission(dest)}
                                className="px-2.5 py-1.5 rounded-lg bg-red-100 hover:bg-red-200 disabled:opacity-60 text-red-700 font-bold text-[11px] inline-flex items-center gap-1 transition"
                              >
                                <X className="w-3.5 h-3.5" />
                                <span>Tolak</span>
                              </button>
                              <button
                                type="button"
                                disabled={isBusy}
                                onClick={() => onEditSubmission(dest)}
                                className="px-2.5 py-1.5 rounded-lg bg-[#F6F3EC] hover:bg-[#E4E9DA] disabled:opacity-60 text-[#234B24] border border-[#CFD8BE] font-bold text-[11px] inline-flex items-center gap-1 transition"
                              >
                                <Edit3 className="w-3.5 h-3.5 text-[#F26B4B]" />
                                <span>Edit</span>
                              </button>
                            </>
                          )}

                          {status === 'verified' && (
                            <>
                              <button
                                type="button"
                                disabled={isBusy}
                                onClick={() => onViewSubmission(dest)}
                                className="px-2.5 py-1.5 rounded-lg bg-stone-50 hover:bg-[#234B24]/10 disabled:opacity-60 text-[#234B24] border border-[#234B24]/15 font-bold text-[11px] inline-flex items-center gap-1 transition"
                              >
                                <Eye className="w-3.5 h-3.5" />
                                <span>Detail</span>
                              </button>
                              <button
                                type="button"
                                disabled={isBusy}
                                onClick={() => onEditSubmission(dest)}
                                className="px-2.5 py-1.5 rounded-lg bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-white font-bold text-[11px] inline-flex items-center gap-1 transition"
                              >
                                <Edit3 className="w-3.5 h-3.5 text-[#F26B4B]" />
                                <span>Edit</span>
                              </button>
                              {canDelete && (
                                <button
                                  type="button"
                                  disabled={isBusy}
                                  onClick={() => onDeleteSubmission(dest)}
                                  className="px-2.5 py-1.5 rounded-lg bg-[#F26B4B]/10 hover:bg-[#F26B4B] hover:text-white disabled:opacity-60 text-[#D95637] border border-[#F26B4B]/20 font-bold text-[11px] inline-flex items-center gap-1 transition"
                                >
                                  <Trash2 className="w-3.5 h-3.5" />
                                  <span>Hapus</span>
                                </button>
                              )}
                            </>
                          )}

                          {status === 'rejected' && (
                            <>
                              <button
                                type="button"
                                disabled={isBusy}
                                onClick={() => onEditSubmission(dest)}
                                className="px-2.5 py-1.5 rounded-lg bg-[#F6F3EC] hover:bg-[#E4E9DA] disabled:opacity-60 text-[#234B24] border border-[#CFD8BE] font-bold text-[11px] inline-flex items-center gap-1 transition"
                              >
                                <Edit3 className="w-3.5 h-3.5 text-[#F26B4B]" />
                                <span>Edit</span>
                              </button>
                              <button
                                type="button"
                                disabled={isBusy}
                                onClick={() => void handleApproveOrReapprove(dest, true)}
                                className="px-2.5 py-1.5 rounded-lg bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-white font-bold text-[11px] inline-flex items-center gap-1 transition"
                              >
                                <RotateCcw className="w-3.5 h-3.5" />
                                <span>{isBusy ? 'Memproses...' : 'Setujui Ulang'}</span>
                              </button>
                              {canDelete && (
                                <button
                                  type="button"
                                  disabled={isBusy}
                                  onClick={() => onDeleteSubmission(dest)}
                                  className="px-2.5 py-1.5 rounded-lg bg-[#F26B4B]/10 hover:bg-[#F26B4B] hover:text-white disabled:opacity-60 text-[#D95637] border border-[#F26B4B]/20 font-bold text-[11px] inline-flex items-center gap-1 transition"
                                >
                                  <Trash2 className="w-3.5 h-3.5" />
                                  <span>Hapus</span>
                                </button>
                              )}
                            </>
                          )}
                        </div>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
        {!loadingSubmissions && (
          <TablePagination
            currentPage={ugcPagination.currentPage}
            pageSize={ugcPagination.pageSize}
            totalItems={ugcPagination.totalItems}
            totalPages={ugcPagination.totalPages}
            startIndex={ugcPagination.startIndex}
            endIndex={ugcPagination.endIndex}
            onPageChange={ugcPagination.setCurrentPage}
            onPageSizeChange={ugcPagination.setPageSize}
            itemLabel="usulan destinasi"
          />
        )}
      </div>
    </div>
  );
};
