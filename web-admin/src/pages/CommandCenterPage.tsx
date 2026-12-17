import React, { useCallback, useEffect, useRef, useState } from 'react';
import {
  Battery,
  ExternalLink,
  Flashlight,
  LifeBuoy,
  Phone,
  RefreshCw,
  Truck,
  Volume2,
} from 'lucide-react';
import {
  HazardAlert,
  HazardSeverity,
  SosNewsItem,
  SosSignal,
  SosStatus,
} from '../types/contract';
import {
  HAZARD_SEVERITIES,
  TOLL_FREE_EMERGENCY_NUMBERS,
} from '../data/mockDestinations';
import {
  HazardAlertsRepo,
  SosNewsRepo,
  SosSignalsRepo,
} from '../services/dbRepository';
import {
  fetchHazardAlerts,
  fetchSosTickets,
  updateHazardAlert,
  updateSosTicketStatus,
} from '../services/api';
import { EmergencyContactsManager } from '../components/EmergencyContactsManager';
import { SosNewsSubTab } from '../components/SosNewsSubTab';
import { StatusBadge, TabCountBadge } from '../components/ui/StatusBadge';
import { buildGoogleMapsUrl } from '../utils/formatters';
import { sanitizeMultilineText, sanitizePlainText } from '../utils/inputSecurity';

interface CommandCenterPageProps {
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
  onUpdateBadgeCount?: (activeSosCount: number, activeHazardCount: number) => void;
}

export const CommandCenterPage: React.FC<CommandCenterPageProps> = ({
  showToast,
  onUpdateBadgeCount,
}) => {
  const [activeTab, setActiveTab] = useState<'sos' | 'news'>('sos');

  const [sosSignals, setSosSignals] = useState<SosSignal[]>(() => SosSignalsRepo.getAll());
  const [hazardAlerts, setHazardAlerts] = useState<HazardAlert[]>(() =>
    HazardAlertsRepo.getAll()
  );
  const [sosNews, setSosNews] = useState<SosNewsItem[]>(() => SosNewsRepo.getAll());

  const [selectedSos, setSelectedSos] = useState<SosSignal | null>(null);
  const [assignedSarUnit, setAssignedSarUnit] = useState('');
  const [selectedSosStatus, setSelectedSosStatus] = useState<SosStatus>('Tim SAR Meluncur');

  const [selectedHazard, setSelectedHazard] = useState<HazardAlert | null>(null);
  const [hazardSeverity, setHazardSeverity] = useState<HazardSeverity>('Normal');
  const [hazardMessage, setHazardMessage] = useState('');
  const [hazardDetour, setHazardDetour] = useState('');
  const [isRefreshingLive, setIsRefreshingLive] = useState(false);
  const [isSavingAction, setIsSavingAction] = useState(false);

  const onUpdateBadgeCountRef = useRef(onUpdateBadgeCount);
  onUpdateBadgeCountRef.current = onUpdateBadgeCount;

  const syncSidebarBadge = useCallback((signals: SosSignal[], hazards: HazardAlert[]) => {
    const activeSos = signals.filter((s) => s.status !== 'Evakuasi Selesai').length;
    const activeHazards = hazards.filter(
      (h) => h.severity === 'Siaga' || h.severity === 'Awas Tutup Total'
    ).length;
    onUpdateBadgeCountRef.current?.(activeSos, activeHazards);
  }, []);

  const loadLiveCommandCenterData = useCallback(
    async (notifyUser = false) => {
      setIsRefreshingLive(true);
      try {
        const [sosRes, hazardRes] = await Promise.all([
          fetchSosTickets(),
          fetchHazardAlerts(),
        ]);
        setSosSignals(sosRes.signals);
        setHazardAlerts(hazardRes.hazards);
        syncSidebarBadge(sosRes.signals, hazardRes.hazards);

        if (notifyUser) {
          if (sosRes.online && hazardRes.online) {
            showToast(
              `Data Pusat Komando disinkronkan dari server (${sosRes.signals.length} tiket SOS, ${hazardRes.hazards.length} koridor).`,
              'success'
            );
          } else {
            showToast(
              sosRes.errorMessage ||
                hazardRes.errorMessage ||
                'Server belum terjangkau — menampilkan cache lokal terakhir.',
              'warning'
            );
          }
        }
      } finally {
        setIsRefreshingLive(false);
      }
    },
    [showToast, syncSidebarBadge]
  );

  useEffect(() => {
    void loadLiveCommandCenterData(false);
  }, [loadLiveCommandCenterData]);

  const handleUpdateSosStatus = async () => {
    if (!selectedSos || isSavingAction) return;
    setIsSavingAction(true);
    try {
      const cleanUnit =
        sanitizePlainText(assignedSarUnit, 140) || selectedSos.sar_unit_assigned || '';
      const res = await updateSosTicketStatus(
        selectedSos.id,
        selectedSosStatus,
        cleanUnit
      );
      if (!res.syncedRemote) {
        showToast(
          res.errorMessage || 'Gagal memperbarui status SOS ke server.',
          'error'
        );
        return;
      }
      setSosSignals(res.signals);
      setSelectedSos(null);
      syncSidebarBadge(res.signals, hazardAlerts);
      showToast(
        `Log koordinasi SOS ${selectedSos.sos_code} diperbarui di server: ${selectedSosStatus}`,
        'success'
      );
    } finally {
      setIsSavingAction(false);
    }
  };

  const handleSaveHazardAlert = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedHazard || isSavingAction) return;
    setIsSavingAction(true);
    try {
      const cleanMsg = sanitizeMultilineText(hazardMessage, 600);
      const cleanDetour = sanitizePlainText(hazardDetour, 280);
      const res = await updateHazardAlert(
        selectedHazard.id,
        hazardSeverity,
        cleanMsg,
        cleanDetour,
        selectedHazard.corridor_code
      );
      if (!res.syncedRemote) {
        showToast(
          res.errorMessage || 'Gagal memperbarui status koridor ke server.',
          'error'
        );
        return;
      }
      setHazardAlerts(res.hazards);
      setSelectedHazard(null);
      syncSidebarBadge(sosSignals, res.hazards);
      showToast(
        `Status koridor "${selectedHazard.location}" diperbarui di server: ${hazardSeverity}`,
        'success'
      );
    } finally {
      setIsSavingAction(false);
    }
  };

  const activeSosCount = sosSignals.filter((s) => s.status !== 'Evakuasi Selesai').length;

  return (
    <div className="space-y-6">
      <header className="flex flex-col lg:flex-row lg:items-center lg:justify-between gap-3.5">
        <div className="min-w-0 space-y-1">
          <h1 className="text-xl lg:text-2xl font-extrabold text-[#1B1F1A] tracking-tight leading-tight">
            Pusat Komando SOS &amp; Kontak Darurat
          </h1>
          <p className="text-xs text-[#4A5248] leading-relaxed">
            Kelola direktori nomor darurat Direct Call, antrean sinyal SOS GPS, dan berita bencana terkini.
          </p>
        </div>
        <div className="flex items-center gap-2 shrink-0 flex-wrap">
          <button
            type="button"
            disabled={isRefreshingLive}
            onClick={() => void loadLiveCommandCenterData(true)}
            className="h-9 px-3 rounded-xl bg-white hover:bg-[#F6F3EC] disabled:opacity-60 border border-[#234B24]/15 text-[#234B24] text-xs font-bold inline-flex items-center gap-1.5 shadow-sm transition"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${isRefreshingLive ? 'animate-spin' : ''}`} />
            <span>{isRefreshingLive ? 'Menyegarkan...' : 'Segarkan Live'}</span>
          </button>
          <div className="flex items-center gap-2 text-xs font-semibold text-[#234B24] bg-white px-3 py-1.5 rounded-xl border border-[#234B24]/10 shadow-sm shrink-0">
            <span className="w-2 h-2 rounded-full bg-[#1E9E5A] animate-pulse" />
            <span>Siaga 24/7 · Polisi, Satpol PP &amp; BPBD</span>
          </div>
        </div>
      </header>

      <nav
        aria-label="Tab Pusat Komando"
        className="flex overflow-x-auto no-scrollbar whitespace-nowrap shrink-0 gap-2 p-1.5 bg-white rounded-xl border border-[#234B24]/10 shadow-sm"
      >
        <button
          type="button"
          onClick={() => setActiveTab('sos')}
          className={`h-9 px-3.5 rounded-lg text-xs font-bold flex items-center gap-2 shrink-0 transition ${
            activeTab === 'sos'
              ? 'bg-[#234B24] text-white shadow-sm'
              : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
          }`}
        >
          <img
            src="/assets/icons/ikon-kategori/cat_darurat.png"
            alt=""
            className="w-4 h-4 object-contain shrink-0"
          />
          <span>SOS &amp; Kontak Darurat (Direct Call)</span>
          <TabCountBadge
            count={activeSosCount > 0 ? `${activeSosCount} Aktif` : sosSignals.length}
            active={activeTab === 'sos'}
            highlight={activeSosCount > 0 ? 'danger' : 'none'}
          />
        </button>

        <button
          type="button"
          onClick={() => setActiveTab('news')}
          className={`h-9 px-3.5 rounded-lg text-xs font-bold flex items-center gap-2 shrink-0 transition ${
            activeTab === 'news'
              ? 'bg-[#234B24] text-white shadow-sm'
              : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
          }`}
        >
          <img
            src="/assets/icons/ikon-kategori/cat_shunlu.png"
            alt=""
            className="w-4 h-4 object-contain shrink-0"
          />
          <span>Berita Wisata &amp; Bencana</span>
          <TabCountBadge
            count={sosNews.filter((n) => n.is_published).length}
            active={activeTab === 'news'}
          />
        </button>
      </nav>

      {/* ==================================================================== */}
      {/* TAB 1: HOTLINE + DIREKTORI DIRECT CALL (SOS SEARCH) + ANTREAN SOS    */}
      {/* ==================================================================== */}
      {activeTab === 'sos' && (
        <div className="space-y-6">
          {/* 4 Hotline Bebas Pulsa Nasional */}
          <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
            {TOLL_FREE_EMERGENCY_NUMBERS.map((item) => (
              <a
                key={item.number}
                href={`tel:${item.number}`}
                className="p-4 rounded-2xl bg-[#234B24] text-[#F6F3EC] hover:bg-[#1B3B1C] transition flex items-center justify-between gap-3 shadow-sm"
              >
                <div>
                  <span className="text-[10px] font-bold uppercase text-[#A7F3D0]">
                    Bebas Pulsa 24/7
                  </span>
                  <div className="text-2xl font-black font-mono text-white">{item.number}</div>
                  <div className="text-xs font-bold">{item.label}</div>
                  <div className="text-[10px] text-white/70">{item.desc}</div>
                </div>
                <Phone className="w-6 h-6 text-[#F26B4B] shrink-0" />
              </a>
            ))}
          </div>

          {/* DIREKTORI KONTAK DARURAT & PENGADUAN HAL NEGATIF (DIRECT CALL SOS SEARCH MOBILE) */}
          <EmergencyContactsManager showToast={showToast} />

          {/* ANTREAN SINYAL DARURAT SOS (ONLINE GPS) */}
          <section className="bg-white rounded-2xl p-5 border border-[#234B24]/10 shadow-sm space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 pb-3 border-b border-[#234B24]/10">
              <div>
                <div className="flex items-center gap-2 flex-wrap">
                  <h3 className="font-extrabold text-sm text-[#1B1F1A] flex items-center gap-2">
                    <LifeBuoy className="w-4 h-4 text-[#F26B4B]" />
                    <span>Antrean Sinyal Darurat SOS Lapangan</span>
                  </h3>
                  <StatusBadge tone="danger">Prioritas 1 · Online GPS</StatusBadge>
                </div>
                <p className="text-xs text-[#4A5248] mt-0.5">
                  Pantau sinyal darurat wisatawan yang terhubung GPS secara langsung dan tugaskan tim SAR/BPBD terdekat.
                </p>
              </div>
              <StatusBadge tone="neutral">{sosSignals.length} Catatan</StatusBadge>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {sosSignals.map((sig) => (
                <div
                  key={sig.id}
                  className="p-4 rounded-2xl bg-[#F6F3EC]/70 border border-[#234B24]/12 space-y-2.5 text-xs"
                >
                  <div className="flex items-start justify-between gap-2">
                    <div>
                      <span className="font-mono font-bold text-[#234B24]">{sig.sos_code}</span>
                      <h4 className="font-extrabold text-[#1B1F1A] text-sm">{sig.tourist_name}</h4>
                      <div className="text-[11px] text-[#4A5248]">
                        {sig.phone_number} · {sig.passengers_count} Orang · {sig.emergency_type}
                      </div>
                    </div>
                    <StatusBadge
                      tone={
                        sig.status === 'Evakuasi Selesai'
                          ? 'success'
                          : sig.status === 'Tim SAR Meluncur'
                            ? 'info'
                            : 'danger'
                      }
                    >
                      {sig.status}
                    </StatusBadge>
                  </div>

                  <div className="pt-2.5 border-t border-[#234B24]/10 space-y-1">
                    <div className="flex items-center justify-between gap-2">
                      <span className="font-bold text-[#1B1F1A]">
                        {sig.destination_name || sig.nearest_corridor} ({sig.city_regency || 'Sumbar'})
                      </span>
                      <a
                        href={buildGoogleMapsUrl(sig.latitude, sig.longitude)}
                        target="_blank"
                        rel="noopener noreferrer"
                        title={`Koordinat: ${sig.latitude}, ${sig.longitude}`}
                        className="text-[#234B24] hover:underline font-bold inline-flex items-center gap-1 whitespace-nowrap shrink-0"
                      >
                        Buka Maps <ExternalLink className="w-3 h-3" />
                      </a>
                    </div>
                    <div className="flex items-center justify-between text-[11px] text-[#4A5248]">
                      <span className="inline-flex items-center gap-1 font-mono">
                        <Battery className="w-3.5 h-3.5 text-emerald-600" /> Baterai {sig.battery_percent}%
                      </span>
                      <span>
                        Posko: {sig.nearest_rescue_post} ({sig.distance_to_rescue_km} km · ETA {sig.eta_rescue_minutes} mnt)
                      </span>
                    </div>
                  </div>

                  <p className="text-[11px] text-[#1B1F1A]">{sig.notes}</p>
                  {sig.sar_unit_assigned && (
                    <div className="text-[11px] font-bold text-blue-800 flex items-center gap-1">
                      <Truck className="w-3.5 h-3.5" /> Unit: {sig.sar_unit_assigned}
                    </div>
                  )}

                  <div className="pt-2 border-t border-[#234B24]/10 flex justify-end">
                    <button
                      type="button"
                      onClick={() => {
                        setSelectedSos(sig);
                        setAssignedSarUnit(sig.sar_unit_assigned || '');
                        setSelectedSosStatus(sig.status);
                      }}
                      className="px-3.5 py-1.5 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold whitespace-nowrap transition"
                    >
                      Perbarui Koordinasi
                    </button>
                  </div>
                </div>
              ))}
            </div>
          </section>

          {/* MODE OFFLINE FALLBACK (SIRENE & SENTER MORSE) */}
          <div className="bg-white rounded-2xl p-5 border border-[#234B24]/10 shadow-sm space-y-3">
            <div className="flex items-center justify-between gap-2 flex-wrap">
              <h3 className="text-sm font-extrabold text-[#1B1F1A]">
                Alat Darurat Fisik Wisatawan (Mode Offline Fallback)
              </h3>
              <StatusBadge tone="neutral">Bekerja Tanpa Sinyal</StatusBadge>
            </div>
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              <div className="p-4 rounded-2xl bg-[#F6F3EC] border border-[#234B24]/10 flex items-start gap-3">
                <div className="w-10 h-10 rounded-xl bg-[#F26B4B] text-white flex items-center justify-center shrink-0">
                  <Volume2 className="w-5 h-5" />
                </div>
                <div>
                  <h4 className="text-xs font-extrabold text-[#1B1F1A]">
                    Sirine Audio Darurat 110dB
                  </h4>
                  <p className="text-[11px] text-[#4A5248] mt-1">
                    Membunyikan frekuensi peluit penyelamatan secara luring untuk menarik perhatian warga atau tim penyelamat di sekitar lokasi.
                  </p>
                </div>
              </div>
              <div className="p-4 rounded-2xl bg-[#F6F3EC] border border-[#234B24]/10 flex items-start gap-3">
                <div className="w-10 h-10 rounded-xl bg-[#234B24] text-white flex items-center justify-center shrink-0">
                  <Flashlight className="w-5 h-5" />
                </div>
                <div>
                  <h4 className="text-xs font-extrabold text-[#1B1F1A]">
                    Senter Isyarat Kode Morse S-O-S (· · · — — — · · ·)
                  </h4>
                  <p className="text-[11px] text-[#4A5248] mt-1">
                    Kedipan lampu kilat LED otomatis sesuai standar penyelamatan internasional untuk visibilitas malam hari di medan alam.
                  </p>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* ==================================================================== */}
      {/* TAB 2: BERITA WISATA & BENCANA SUMBAR                                */}
      {/* ==================================================================== */}
      {activeTab === 'news' && (
        <SosNewsSubTab
          newsList={sosNews}
          onChangeNews={setSosNews}
          showToast={showToast}
        />
      )}

      {/* MODAL UPDATE SOS LOG */}
      {selectedSos && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <div className="bg-white rounded-[28px] w-full max-w-md p-6 shadow-2xl space-y-4">
            <h3 className="text-base font-extrabold">Perbarui Log SOS {selectedSos.sos_code}</h3>
            <div className="space-y-3 text-xs">
              <div>
                <label className="block font-bold mb-1">Unit BPBD / Basarnas Ditugaskan</label>
                <input
                  type="text"
                  value={assignedSarUnit}
                  onChange={(e) => setAssignedSarUnit(e.target.value)}
                  className="w-full px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                />
              </div>
              <div className="grid grid-cols-3 gap-2">
                {(['Dipancarkan', 'Tim SAR Meluncur', 'Evakuasi Selesai'] as const).map((st) => (
                  <button
                    key={st}
                    type="button"
                    onClick={() => setSelectedSosStatus(st)}
                    className={`py-2 px-2 rounded-xl font-bold border text-[11px] ${
                      selectedSosStatus === st
                        ? 'bg-[#234B24] text-white border-[#234B24]'
                        : 'bg-[#F6F3EC] text-[#4A5248] border-[#CFD8BE]'
                    }`}
                  >
                    {st}
                  </button>
                ))}
              </div>
            </div>
            <div className="flex justify-end gap-2 pt-2 border-t">
              <button
                type="button"
                onClick={() => setSelectedSos(null)}
                className="px-4 py-2 text-xs font-bold text-[#4A5248]"
              >
                Batal
              </button>
              <button
                type="button"
                disabled={isSavingAction}
                onClick={() => void handleUpdateSosStatus()}
                className="px-5 py-2 rounded-xl bg-[#234B24] disabled:opacity-60 text-white text-xs font-bold"
              >
                {isSavingAction ? 'Menyimpan...' : 'Simpan'}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* MODAL UBAH STATUS JALUR RAWAN */}
      {selectedHazard && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <form
            onSubmit={handleSaveHazardAlert}
            className="bg-white rounded-[28px] w-full max-w-lg p-6 shadow-2xl space-y-4"
          >
            <h3 className="text-base font-extrabold">
              Ubah Status Koridor: {selectedHazard.location}
            </h3>
            <div className="space-y-3 text-xs">
              <div>
                <label className="block font-bold mb-1">Tingkat Siaga Jalur</label>
                <select
                  value={hazardSeverity}
                  onChange={(e) => setHazardSeverity(e.target.value as HazardSeverity)}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-bold"
                >
                  {HAZARD_SEVERITIES.map((sev) => (
                    <option key={sev} value={sev}>
                      {sev}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="block font-bold mb-1">Pesan Peringatan Wisatawan</label>
                <textarea
                  rows={2}
                  value={hazardMessage}
                  onChange={(e) => setHazardMessage(e.target.value)}
                  className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                />
              </div>
              <div>
                <label className="block font-bold mb-1">Rute Alternatif / Pengalihan</label>
                <input
                  type="text"
                  value={hazardDetour}
                  onChange={(e) => setHazardDetour(e.target.value)}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                />
              </div>
            </div>
            <div className="flex justify-end gap-2 pt-2 border-t">
              <button
                type="button"
                onClick={() => setSelectedHazard(null)}
                className="px-4 py-2 text-xs font-bold text-[#4A5248]"
              >
                Batal
              </button>
              <button
                type="submit"
                disabled={isSavingAction}
                className="px-5 py-2 rounded-xl bg-[#234B24] disabled:opacity-60 text-white text-xs font-bold"
              >
                {isSavingAction ? 'Menyimpan...' : 'Simpan Status'}
              </button>
            </div>
          </form>
        </div>
      )}
    </div>
  );
};
