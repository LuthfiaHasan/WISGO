import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  AlertTriangle,
  Bell,
  Check,
  CheckCircle2,
  Clock,
  Image as ImageIcon,
  MapPin,
  RefreshCw,
  Search,
  Sparkles,
  User,
  WifiOff,
  X,
} from 'lucide-react';
import { Destination } from '../types/contract';
import { SUMBAR_REGENCIES } from '../data/mockDestinations';
import {
  DEFAULT_NOTIFY_RADIUS_KM,
  fetchPendingDestinations,
  verifyDestinationAdmin,
} from '../services/api';

interface UgcSubmissionsSubTabProps {
  onRefreshDestinations: () => void;
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

const NOTIFY_RADIUS_OPTIONS = [100, 150, 200, 250] as const;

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
  showToast,
}) => {
  const [pendingDestinations, setPendingDestinations] = useState<Destination[]>([]);
  const [syncedRemote, setSyncedRemote] = useState<boolean>(false);
  const [loadingPending, setLoadingPending] = useState<boolean>(true);
  const [notifyRadiusKm, setNotifyRadiusKm] = useState<number>(DEFAULT_NOTIFY_RADIUS_KM);
  const [processingId, setProcessingId] = useState<string | null>(null);
  const [liveSearchTerm, setLiveSearchTerm] = useState('');
  const [liveRegencyFilter, setLiveRegencyFilter] = useState('Semua Kab/Kota');
  const [liveActionWarning, setLiveActionWarning] = useState<string | null>(null);

  const loadPendingDestinations = useCallback(
    async (notifyOnRefresh = false) => {
      setLoadingPending(true);
      try {
        const res = await fetchPendingDestinations();
        setPendingDestinations(res.items);
        setSyncedRemote(res.syncedRemote);
        if (res.syncedRemote) {
          setLiveActionWarning(null);
        }
        if (notifyOnRefresh) {
          showToast(
            res.syncedRemote
              ? `Antrean kurasi live diperbarui (${res.items.length} destinasi pending).`
              : 'Mode Luring — gagal memuat antrean live dari server backend.',
            res.syncedRemote ? 'info' : 'warning'
          );
        }
      } finally {
        setLoadingPending(false);
      }
    },
    [showToast]
  );

  useEffect(() => {
    loadPendingDestinations(false);
  }, [loadPendingDestinations]);

  const handleApprovePendingDestination = async (dest: Destination) => {
    setProcessingId(dest.id);
    setLiveActionWarning(null);
    try {
      const res = await verifyDestinationAdmin(dest.id, 'verified', {
        notifyRadiusKm,
      });
      if (res.ok && res.syncedRemote) {
        setPendingDestinations((prev) => prev.filter((item) => item.id !== dest.id));
        setSyncedRemote(true);
        onRefreshDestinations();
        showToast(
          `Destinasi disetujui & antrean notifikasi radius ${notifyRadiusKm} km diproses`,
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

  const handleRejectPendingDestination = async (dest: Destination) => {
    const reason = window.prompt(
      `Masukkan alasan penolakan untuk usulan "${dest.name}" (wajib diisi):`,
      ''
    );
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
        setPendingDestinations((prev) => prev.filter((item) => item.id !== dest.id));
        setSyncedRemote(true);
        onRefreshDestinations();
        showToast(
          `Usulan "${dest.name}" ditolak dan status diperbarui di server backend.`,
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

  const filteredPendingDestinations = useMemo(() => {
    const q = liveSearchTerm.trim().toLowerCase();
    return pendingDestinations.filter((dest) => {
      const matchesSearch =
        !q ||
        dest.name.toLowerCase().includes(q) ||
        dest.city_regency.toLowerCase().includes(q) ||
        (dest.description || '').toLowerCase().includes(q) ||
        (dest.category || '').toLowerCase().includes(q) ||
        (dest.contributor_name || '').toLowerCase().includes(q) ||
        (dest.submitted_by_user_id || '').toLowerCase().includes(q);
      const matchesRegency =
        liveRegencyFilter === 'Semua Kab/Kota' || dest.city_regency === liveRegencyFilter;
      return matchesSearch && matchesRegency;
    });
  }, [pendingDestinations, liveSearchTerm, liveRegencyFilter]);

  return (
    <div className="space-y-6">
      {/* HEADER ANTREAN KURASI LIVE BACKEND */}
      <div className="bg-white rounded-2xl p-3 border border-[#234B24]/10 shadow-sm flex flex-wrap items-center justify-between gap-2">
        <div className="flex items-center gap-2 px-2">
          <Bell className="w-4 h-4 text-[#F26B4B]" />
          <span className="text-xs font-extrabold text-[#234B24]">
            Antrean Verifikasi Live (Push Radius)
          </span>
          <span className="px-2 py-0.5 rounded-full text-[10px] font-black bg-[#FFEDD5] text-[#C2410C]">
            {pendingDestinations.length}
          </span>
        </div>

        <button
          type="button"
          onClick={() => loadPendingDestinations(true)}
          disabled={loadingPending}
          className="min-h-[38px] px-3.5 py-1.5 rounded-xl bg-[#F6F3EC] hover:bg-[#E4E9DA] border border-[#CFD8BE] text-[#234B24] text-xs font-bold inline-flex items-center gap-1.5 transition disabled:opacity-60"
        >
          <RefreshCw className={`w-3.5 h-3.5 ${loadingPending ? 'animate-spin' : ''}`} />
          <span>Muat Ulang Antrean Live</span>
        </button>
      </div>

      {/* BANNER STATUS LURING (OFFLINE) */}
      {!loadingPending && !syncedRemote && (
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
                Mode Luring — persetujuan push membutuhkan server backend aktif
              </div>
              <p className="text-amber-900/90 mt-0.5 leading-relaxed">
                Endpoint <span className="font-mono font-bold">/api/v1/admin/destinations/pending</span> tidak dapat dijangkau atau sesi admin ditolak. Persetujuan &amp; pengiriman push notifikasi radius tidak akan diproses sampai server aktif kembali.
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={() => loadPendingDestinations(true)}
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

      {/* RINGKASAN KPI ANTREAN LIVE */}
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
        <div className="p-4 rounded-2xl bg-[#FFEDD5]/60 border border-[#FDBA74] flex items-center justify-between">
          <div>
            <span className="text-[11px] font-extrabold text-[#C2410C] uppercase tracking-wider">
              Antrean Live Pending
            </span>
            <div className="text-2xl font-black text-[#C2410C] mt-1">
              {loadingPending ? '...' : `${pendingDestinations.length} Destinasi`}
            </div>
            <p className="text-[11px] text-[#9A3412] mt-0.5">
              Langsung dari endpoint BE-1 pending submissions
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
              className={`text-lg font-black mt-1 ${
                syncedRemote ? 'text-[#1E9E5A]' : 'text-amber-700'
              }`}
            >
              {loadingPending ? 'Memeriksa...' : syncedRemote ? 'Terhubung (Live)' : 'Mode Luring'}
            </div>
            <p className="text-[11px] text-[#4A5248] mt-0.5">
              {syncedRemote
                ? 'Siap memverifikasi & memicu antrean push FCM'
                : 'Hubungkan server backend agar push dapat terkirim'}
            </p>
          </div>
          <div
            className={`w-10 h-10 rounded-xl flex items-center justify-center ${
              syncedRemote ? 'bg-[#1E9E5A]/15 text-[#1E9E5A]' : 'bg-amber-100 text-amber-700'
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
              placeholder="Cari nama destinasi, pengusul, kab/kota, atau deskripsi..."
              className="w-full min-h-[40px] pl-9 pr-3.5 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
            />
          </div>

          <select
            value={liveRegencyFilter}
            onChange={(e) => setLiveRegencyFilter(e.target.value)}
            className="min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
          >
            {SUMBAR_REGENCIES.map((reg) => (
              <option key={reg} value={reg}>
                {reg}
              </option>
            ))}
          </select>
        </div>

        <div className="flex items-center gap-2 flex-wrap bg-[#F6F3EC] px-3 py-1.5 rounded-xl border border-[#CFD8BE]">
          <label
            htmlFor="ugc-notify-radius"
            className="text-xs font-extrabold text-[#234B24] inline-flex items-center gap-1.5"
          >
            <Bell className="w-3.5 h-3.5 text-[#F26B4B]" />
            <span>Radius Push Persetujuan:</span>
          </label>
          <select
            id="ugc-notify-radius"
            value={notifyRadiusKm}
            onChange={(e) => setNotifyRadiusKm(Number(e.target.value))}
            className="min-h-[34px] px-2.5 py-1 rounded-lg bg-white border border-[#CFD8BE] text-xs font-extrabold text-[#1B1F1A]"
          >
            {NOTIFY_RADIUS_OPTIONS.map((km) => (
              <option key={km} value={km}>
                {km} km{km === DEFAULT_NOTIFY_RADIUS_KM ? ' (Default)' : ''}
              </option>
            ))}
          </select>
        </div>
      </div>

      {/* TABEL ANTREAN KURASI LIVE */}
      <div className="bg-white rounded-2xl border border-[#234B24]/10 overflow-hidden shadow-sm">
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="bg-[#F6F3EC] text-[#234B24] font-extrabold uppercase text-[10px] tracking-wider border-b border-[#CFD8BE]">
              <tr>
                <th className="py-3.5 px-4">Destinasi</th>
                <th className="py-3.5 px-4">Wilayah, Kategori &amp; Tarif</th>
                <th className="py-3.5 px-4">Tips &amp; 4 Indikator Medan</th>
                <th className="py-3.5 px-4">Status</th>
                <th className="py-3.5 px-4 text-right">Kurasi &amp; Push ({notifyRadiusKm} km)</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#E4E9DA]">
              {loadingPending ? (
                <tr>
                  <td colSpan={5} className="py-10 text-center text-[#4A5248] font-medium">
                    Memuat antrean usulan destinasi dari server backend...
                  </td>
                </tr>
              ) : filteredPendingDestinations.length === 0 ? (
                <tr>
                  <td colSpan={5} className="py-10 text-center text-[#767676]">
                    {syncedRemote
                      ? 'Tidak ada usulan destinasi pending yang menunggu kurasi saat ini.'
                      : 'Antrean live tidak tersedia dalam mode luring. Nyalakan server backend lalu klik Muat Ulang.'}
                  </td>
                </tr>
              ) : (
                filteredPendingDestinations.map((dest) => {
                  const allTips =
                    (dest.tips && dest.tips.length > 0
                      ? dest.tips
                      : dest.aturan_destinasi) || [];
                  const estimatedCost = Number(dest.estimated_cost ?? 0);
                  const costLabel =
                    estimatedCost > 0
                      ? `Rp ${estimatedCost.toLocaleString('id-ID')}`
                      : 'Gratis / Rp 0';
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
                            <div className="text-[11px] text-[#4A5248] mt-0.5 leading-relaxed">
                              {dest.description || 'Belum ada deskripsi.'}
                            </div>
                            <div className="mt-1.5 inline-flex items-center gap-1 text-[10.5px] font-bold text-[#234B24] bg-[#E4E9DA]/60 px-2 py-0.5 rounded-md">
                              <User className="w-3 h-3 shrink-0" />
                              <span>Pengusul: {contributorLabel}</span>
                            </div>
                            <div className="text-[10px] font-mono text-[#767676] mt-1">
                              ID: {dest.id}
                            </div>
                          </div>
                        </div>
                      </td>

                      <td className="py-3.5 px-4">
                        <div className="font-semibold text-[#1B1F1A]">{dest.city_regency}</div>
                        <div className="text-[10px] text-[#234B24] font-bold mt-0.5">
                          {dest.category}
                        </div>
                        <div className="mt-1 inline-flex items-center gap-1 text-[10px] font-mono text-[#4A5248]">
                          <MapPin className="w-3 h-3 text-[#F26B4B]" />
                          {Number(dest.latitude ?? 0).toFixed(4)},{' '}
                          {Number(dest.longitude ?? 0).toFixed(4)}
                        </div>
                        <div className="mt-1.5 text-[11px] font-bold text-[#1B1F1A]">
                          Tiket: <span className="text-[#234B24]">{costLabel}</span>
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

                      <td className="py-3.5 px-4">
                        <span className="px-2.5 py-1 rounded-full text-[10px] font-extrabold bg-[#FFEDD5] text-[#C2410C] inline-flex items-center gap-1">
                          <Clock className="w-3 h-3" /> {dest.verification_status || 'pending'}
                        </span>
                      </td>

                      <td className="py-3.5 px-4 text-right">
                        <div className="flex items-center justify-end gap-1.5 flex-wrap">
                          <button
                            type="button"
                            disabled={isBusy}
                            onClick={() => handleApprovePendingDestination(dest)}
                            className="px-3 py-1.5 rounded-lg bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-white font-bold text-[11px] inline-flex items-center gap-1 transition"
                          >
                            <Check className="w-3.5 h-3.5" />
                            <span>{isBusy ? 'Memproses...' : 'Setujui & Terbitkan'}</span>
                          </button>
                          <button
                            type="button"
                            disabled={isBusy}
                            onClick={() => handleRejectPendingDestination(dest)}
                            className="px-2.5 py-1.5 rounded-lg bg-red-100 hover:bg-red-200 disabled:opacity-60 text-red-700 font-bold text-[11px] inline-flex items-center gap-1 transition"
                          >
                            <X className="w-3.5 h-3.5" />
                            <span>Tolak</span>
                          </button>
                        </div>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};
