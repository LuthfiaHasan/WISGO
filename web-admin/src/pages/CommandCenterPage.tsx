import React, { useCallback, useEffect, useRef, useState } from 'react';
import {
  AlertTriangle,
  Battery,
  CloudLightning,
  ExternalLink,
  Flashlight,
  LifeBuoy,
  Phone,
  RefreshCw,
  ShieldAlert,
  Truck,
  Volume2,
} from 'lucide-react';
import {
  BMKGNowcastResponse,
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
  fetchBMKGNowcastAlertsWithBridge,
  fetchHazardAlerts,
  fetchSosTickets,
  setBMKGEmergencyOverrideWithBridge,
  updateHazardAlert,
  updateSosTicketStatus,
} from '../services/api';
import { EmergencyContactsManager } from '../components/EmergencyContactsManager';
import { SosNewsSubTab } from '../components/SosNewsSubTab';
import { StatusBadge, TabCountBadge } from '../components/ui/StatusBadge';
import { buildGoogleMapsUrl } from '../utils/formatters';
import { useTabUnreadCount } from '../utils/tabUnread';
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

  const [bmkgData, setBmkgData] = useState<BMKGNowcastResponse | null>(null);
  const [bmkgOnline, setBmkgOnline] = useState<boolean>(false);
  const [showBmkgOverrideModal, setShowBmkgOverrideModal] = useState<boolean>(false);
  const [bmkgTitle, setBmkgTitle] = useState(
    'Peringatan Dini Cuaca Ekstrem & Galodo di Sumatera Barat'
  );
  const [bmkgDescription, setBmkgDescription] = useState(
    'Hujan lebat disertai angin kencang dan potensi longsor/galodo. Wisatawan diimbau menunda perjalanan ke kawasan lembah, sungai, dan jalur ekstrem.'
  );
  const [bmkgAffectedAreas, setBmkgAffectedAreas] = useState(
    'Kab. Agam, Tanah Datar, Padang Panjang, Lima Puluh Kota'
  );
  const [savingBmkgOverride, setSavingBmkgOverride] = useState<boolean>(false);

  const onUpdateBadgeCountRef = useRef(onUpdateBadgeCount);
  onUpdateBadgeCountRef.current = onUpdateBadgeCount;

  const syncSidebarBadge = useCallback((signals: SosSignal[], hazards: HazardAlert[]) => {
    const activeSos = signals.filter((s) => s.status !== 'Evakuasi Selesai').length;
    const activeHazards = hazards.filter(
      (h) => h.severity === 'Siaga' || h.severity === 'Awas Tutup Total'
    ).length;
    onUpdateBadgeCountRef.current?.(activeSos, activeHazards);
  }, []);

  const loadCommandCenterLive = useCallback(
    async (forceRefreshBmkg = false, notifyUser = false) => {
      setIsRefreshingLive(true);
      try {
        const [sosRes, hazardRes, bmkgRes] = await Promise.all([
          fetchSosTickets(),
          fetchHazardAlerts(),
          fetchBMKGNowcastAlertsWithBridge('sumbar', forceRefreshBmkg),
        ]);
        setSosSignals(sosRes.signals);
        setHazardAlerts(hazardRes.hazards);
        setBmkgData(bmkgRes.data);
        setBmkgOnline(bmkgRes.online);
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
    void loadCommandCenterLive(false, false);
  }, [loadCommandCenterLive]);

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

  const handleToggleBmkgOverride = async (activate: boolean) => {
    if (savingBmkgOverride) return;
    setSavingBmkgOverride(true);
    try {
      const res = await setBMKGEmergencyOverrideWithBridge(
        activate
          ? {
              active: true,
              title: bmkgTitle.trim(),
              description: bmkgDescription.trim(),
              affected_areas: bmkgAffectedAreas.trim(),
              triggered_by: 'Admin Dispar Sumbar',
            }
          : { active: false }
      );
      if (res.syncedRemote && res.data) {
        setBmkgData(res.data);
        setBmkgOnline(true);
        setShowBmkgOverrideModal(false);
        showToast(
          activate
            ? 'Mode Darurat BMKG AKTIF — Banner darurat kini tampil di Beranda Aplikasi Mobile.'
            : 'Mode Darurat BMKG dinonaktifkan — Beranda Mobile kembali normal.',
          activate ? 'warning' : 'success'
        );
      } else {
        showToast(
          res.message || 'Gagal menghubungi server untuk mengubah status darurat BMKG.',
          'error'
        );
      }
    } finally {
      setSavingBmkgOverride(false);
    }
  };

  const activeSosSignals = sosSignals.filter((s) => s.status !== 'Evakuasi Selesai');
  const activeSosCount = activeSosSignals.length;
  const unreadActiveSosCount = useTabUnreadCount(
    'sos:active_signals',
    activeSosSignals.map((s) => s.id),
    activeTab === 'sos'
  );

  return (
    <div className="space-y-6">
      <header className="flex flex-col lg:flex-row lg:items-center lg:justify-between gap-3.5">
        <div className="min-w-0 space-y-1">
          <h1 className="text-xl lg:text-2xl font-extrabold text-[#1B1F1A] tracking-[-0.02em] leading-tight">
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
            onClick={() => void loadCommandCenterLive(true, true)}
            className="h-9 px-3 rounded-xl bg-white hover:bg-[#F6F3EC] disabled:opacity-60 border border-[#234B24]/15 text-[#234B24] text-xs font-bold inline-flex items-center gap-1.5 shadow-xs transition-colors"
          >
            <RefreshCw
              className={`w-3.5 h-3.5 ${isRefreshingLive ? 'animate-spin' : ''}`}
              aria-hidden="true"
            />
            <span>{isRefreshingLive ? 'Menyinkronkan…' : 'Sinkron Server'}</span>
          </button>
          <div className="flex items-center gap-2 text-xs font-semibold text-[#234B24] bg-white px-3 py-1.5 rounded-xl border border-[#234B24]/10 shadow-xs shrink-0">
            <span className="w-2 h-2 rounded-full bg-[#1E9E5A] animate-pulse" aria-hidden="true" />
            <span>Siaga 24/7 · Polisi, Satpol PP &amp; BPBD</span>
          </div>
        </div>
      </header>

      <nav
        aria-label="Tab Pusat Komando"
        className="flex overflow-x-auto no-scrollbar whitespace-nowrap shrink-0 gap-2 p-1.5 bg-white rounded-2xl border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)]"
      >
        <button
          type="button"
          onClick={() => setActiveTab('sos')}
          className={`h-9 px-3.5 rounded-xl text-xs font-bold flex items-center gap-2 shrink-0 transition-colors ${
            activeTab === 'sos'
              ? 'bg-[#234B24] text-white shadow-xs'
              : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
          }`}
        >
          <img
            src="/assets/icons/ikon-kategori/cat_darurat.png"
            alt=""
            width={16}
            height={16}
            className="w-4 h-4 object-contain shrink-0"
          />
          <span>SOS &amp; Kontak Darurat (Direct Call)</span>
          {unreadActiveSosCount > 0 && (
            <TabCountBadge
              count={unreadActiveSosCount}
              active={activeTab === 'sos'}
              highlight="danger"
            />
          )}
        </button>

        <button
          type="button"
          onClick={() => setActiveTab('news')}
          className={`h-9 px-3.5 rounded-xl text-xs font-bold flex items-center gap-2 shrink-0 transition-colors ${
            activeTab === 'news'
              ? 'bg-[#234B24] text-white shadow-xs'
              : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
          }`}
        >
          <img
            src="/assets/icons/ikon-kategori/cat_shunlu.png"
            alt=""
            width={16}
            height={16}
            className="w-4 h-4 object-contain shrink-0"
          />
          <span>Berita Wisata &amp; Bencana</span>
        </button>
      </nav>

      {/* ==================================================================== */}
      {/* TAB 1: HOTLINE + DIREKTORI DIRECT CALL (SOS SEARCH) + ANTREAN SOS    */}
      {/* ==================================================================== */}
      {activeTab === 'sos' && (
        <div className="wisgo-page-enter space-y-6">
          {/* 4 Hotline Bebas Pulsa Nasional */}
          <div className="grid grid-cols-2 lg:grid-cols-4 gap-3.5">
            {TOLL_FREE_EMERGENCY_NUMBERS.map((item) => (
              <a
                key={item.number}
                href={`tel:${item.number}`}
                className="wisgo-card-interactive p-4 rounded-2xl bg-gradient-to-br from-[#234B24] to-[#193D22] text-[#F6F3EC] border border-[#234B24]/20 shadow-[0_6px_20px_rgba(35,75,36,0.14)] hover:shadow-[0_12px_28px_rgba(35,75,36,0.22)] flex items-center justify-between gap-3"
              >
                <div className="min-w-0">
                  <span className="text-[10px] font-bold uppercase tracking-wider text-[#A7F3D0]">
                    Bebas Pulsa 24/7
                  </span>
                  <div className="tabular-nums text-2xl font-extrabold font-mono text-white leading-tight mt-0.5">
                    {item.number}
                  </div>
                  <div className="text-xs font-bold truncate">{item.label}</div>
                  <div className="text-[10.5px] text-white/75 truncate">{item.desc}</div>
                </div>
                <div className="w-10 h-10 rounded-xl bg-white/10 flex items-center justify-center shrink-0">
                  <Phone className="w-5 h-5 text-[#F26B4B]" aria-hidden="true" />
                </div>
              </a>
            ))}
          </div>

          {/* DIREKTORI KONTAK DARURAT & PENGADUAN HAL NEGATIF (DIRECT CALL SOS SEARCH MOBILE) */}
          <EmergencyContactsManager showToast={showToast} />

          {/* BMKG NOWCAST LIVE & OVERRIDE BANNER DARURAT BERANDA MOBILE */}
          <section className="bg-white rounded-2xl p-5 border border-[#234B24]/10 shadow-sm space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-[#234B24]/10">
              <div>
                <div className="flex items-center gap-2 flex-wrap">
                  <h3 className="font-extrabold text-sm text-[#1B1F1A] flex items-center gap-2">
                    <CloudLightning className="w-4 h-4 text-[#D95637]" />
                    <span>BMKG Nowcast Sumbar &amp; Banner Darurat Mobile</span>
                  </h3>
                  <StatusBadge
                    tone={
                      bmkgData?.is_emergency || bmkgData?.admin_override_active
                        ? 'danger'
                        : bmkgData?.has_active_sumbar_alert
                          ? 'warning'
                          : 'success'
                    }
                  >
                    {bmkgData?.sumbar_status || 'KONDUSIF'}
                  </StatusBadge>
                  <StatusBadge tone={bmkgOnline ? 'info' : 'neutral'}>
                    {bmkgOnline ? 'RSS BMKG Live' : 'Offline Fallback'}
                  </StatusBadge>
                </div>
                <p className="text-xs text-[#4A5248] mt-1">
                  {bmkgData?.sumbar_summary ||
                    'Pantau peringatan dini cuaca ekstrem BMKG dan aktifkan override banner darurat di Beranda Aplikasi Mobile bila terjadi bencana mendadak.'}
                </p>
              </div>
              <div className="flex items-center gap-2 shrink-0 flex-wrap">
                {bmkgData?.admin_override_active ? (
                  <button
                    type="button"
                    disabled={savingBmkgOverride}
                    onClick={() => void handleToggleBmkgOverride(false)}
                    className="h-9 px-3.5 rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white text-xs font-bold inline-flex items-center gap-1.5 transition disabled:opacity-60"
                  >
                    <ShieldAlert className="w-3.5 h-3.5" />
                    <span>Nonaktifkan Mode Darurat</span>
                  </button>
                ) : (
                  <button
                    type="button"
                    onClick={() => setShowBmkgOverrideModal(true)}
                    className="h-9 px-3.5 rounded-xl bg-[#D95637] hover:bg-[#BF4426] text-white text-xs font-bold inline-flex items-center gap-1.5 transition"
                  >
                    <AlertTriangle className="w-3.5 h-3.5" />
                    <span>Aktifkan Banner Darurat Mobile</span>
                  </button>
                )}
              </div>
            </div>

            {bmkgData && bmkgData.alerts.length > 0 && (
              <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
                {bmkgData.alerts.slice(0, 4).map((alert) => (
                  <div
                    key={alert.id}
                    className="p-3.5 rounded-xl bg-[#FFF6F3] border border-[#F26B4B]/25 text-xs space-y-1"
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="font-extrabold text-[#9A3412]">{alert.title}</span>
                      <StatusBadge tone={alert.is_emergency ? 'danger' : 'warning'}>
                        {alert.severity}
                      </StatusBadge>
                    </div>
                    <p className="text-[11px] text-[#4A5248] leading-relaxed">
                      {alert.description}
                    </p>
                    {alert.affected_areas && (
                      <div className="text-[10px] font-bold text-[#7C2D12]">
                        Wilayah terdampak: {alert.affected_areas}
                      </div>
                    )}
                  </div>
                ))}
              </div>
            )}
          </section>

          {/* STATUS KORIDOR JALUR RAWAN EKSTREM SUMBAR */}
          <section className="bg-white rounded-2xl p-5 border border-[#234B24]/10 shadow-sm space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 pb-3 border-b border-[#234B24]/10">
              <div>
                <div className="flex items-center gap-2 flex-wrap">
                  <h3 className="font-extrabold text-sm text-[#1B1F1A] flex items-center gap-2">
                    <AlertTriangle className="w-4 h-4 text-amber-600" />
                    <span>Status Koridor Jalur Rawan Ekstrem</span>
                  </h3>
                  <StatusBadge tone="neutral">{hazardAlerts.length} Koridor</StatusBadge>
                </div>
                <p className="text-xs text-[#4A5248] mt-0.5">
                  Perbarui status siaga jalur (Sitinjau Lauik, Lembah Anai, Kelok 9, Kelok 44) agar langsung tersinkron ke server.
                </p>
              </div>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-3.5">
              {hazardAlerts.map((hz) => (
                <div
                  key={hz.id}
                  className="wisgo-card-interactive p-4 rounded-2xl bg-[#FAF8F3] border border-[#234B24]/15 hover:shadow-[0_8px_22px_rgba(35,75,36,0.08)] space-y-2 text-xs"
                >
                  <div className="flex items-start justify-between gap-2">
                    <div>
                      <div className="font-extrabold text-sm text-[#1B1F1A]">{hz.location}</div>
                      <div className="text-[11px] text-[#4A5248]">
                        {hz.city_regency} · {hz.hazard_type}
                      </div>
                    </div>
                    <StatusBadge
                      tone={
                        hz.severity === 'Awas Tutup Total'
                          ? 'danger'
                          : hz.severity === 'Siaga'
                            ? 'warning'
                            : hz.severity === 'Waspada'
                              ? 'info'
                              : 'success'
                      }
                    >
                      {hz.severity}
                    </StatusBadge>
                  </div>
                  <p className="text-[11px] text-[#1B1F1A] leading-relaxed">{hz.message}</p>
                  {hz.detour_route && (
                    <div className="text-[11px] text-[#234B24] font-semibold">
                      Rute Alternatif: {hz.detour_route}
                    </div>
                  )}
                  <div className="pt-2 border-t border-[#234B24]/10 flex justify-end">
                    <button
                      type="button"
                      onClick={() => {
                        setSelectedHazard(hz);
                        setHazardSeverity(hz.severity);
                        setHazardMessage(hz.message || '');
                        setHazardDetour(hz.detour_route || '');
                      }}
                      className="px-3 py-1.5 rounded-xl bg-white hover:bg-[#234B24] text-[#234B24] hover:text-white border border-[#234B24]/20 text-xs font-bold transition-colors"
                    >
                      Ubah Status Jalur
                    </button>
                  </div>
                </div>
              ))}
            </div>
          </section>

          {/* ANTREAN SINYAL DARURAT SOS (ONLINE GPS) */}
          <section className="bg-white rounded-2xl p-5 border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)] space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 pb-3 border-b border-[#234B24]/10">
              <div>
                <div className="flex items-center gap-2 flex-wrap">
                  <h3 className="font-extrabold text-sm text-[#1B1F1A] flex items-center gap-2">
                    <LifeBuoy className="w-4 h-4 text-[#F26B4B]" aria-hidden="true" />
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
                  className="wisgo-card-interactive p-4 rounded-2xl bg-[#FAF8F3] border border-[#234B24]/15 hover:shadow-[0_8px_24px_rgba(35,75,36,0.08)] space-y-2.5 text-xs"
                >
                  <div className="flex items-start justify-between gap-2">
                    <div>
                      <span translate="no" className="font-mono font-bold text-[#234B24] tabular-nums">
                        {sig.sos_code}
                      </span>
                      <h4 className="font-extrabold text-[#1B1F1A] text-sm">{sig.tourist_name}</h4>
                      <div className="text-[11px] text-[#4A5248] tabular-nums">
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
                        Buka Maps <ExternalLink className="w-3 h-3" aria-hidden="true" />
                      </a>
                    </div>
                    <div className="flex items-center justify-between text-[11px] text-[#4A5248] tabular-nums">
                      <span className="inline-flex items-center gap-1 font-mono">
                        <Battery className="w-3.5 h-3.5 text-emerald-600" aria-hidden="true" /> Baterai {sig.battery_percent}%
                      </span>
                      <span>
                        Posko: {sig.nearest_rescue_post} ({sig.distance_to_rescue_km} km · ETA {sig.eta_rescue_minutes} mnt)
                      </span>
                    </div>
                  </div>

                  <p className="text-[11px] text-[#1B1F1A]">{sig.notes}</p>
                  {sig.sar_unit_assigned && (
                    <div className="text-[11px] font-bold text-blue-800 flex items-center gap-1">
                      <Truck className="w-3.5 h-3.5" aria-hidden="true" /> Unit: {sig.sar_unit_assigned}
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
                      className="px-3.5 py-1.5 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold whitespace-nowrap transition-colors"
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

      {/* MODAL AKTIFKAN OVERRIDE BANNER DARURAT BMKG */}
      {showBmkgOverrideModal && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <form
            onSubmit={(e) => {
              e.preventDefault();
              void handleToggleBmkgOverride(true);
            }}
            className="bg-white rounded-[28px] w-full max-w-lg p-6 shadow-2xl space-y-4"
          >
            <div>
              <h3 className="text-base font-extrabold text-[#9A3412]">
                Aktifkan Banner Darurat BMKG di Beranda Mobile
              </h3>
              <p className="text-xs text-[#4A5248] mt-1">
                Peringatan ini akan langsung muncul sebagai banner prioritas merah di halaman Beranda seluruh pengguna aplikasi WISGO.
              </p>
            </div>
            <div className="space-y-3 text-xs">
              <div>
                <label className="block font-bold mb-1">Judul Peringatan Darurat</label>
                <input
                  type="text"
                  required
                  value={bmkgTitle}
                  onChange={(e) => setBmkgTitle(e.target.value)}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                />
              </div>
              <div>
                <label className="block font-bold mb-1">Wilayah Terdampak</label>
                <input
                  type="text"
                  value={bmkgAffectedAreas}
                  onChange={(e) => setBmkgAffectedAreas(e.target.value)}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                />
              </div>
              <div>
                <label className="block font-bold mb-1">Pesan Imbauan Keselamatan</label>
                <textarea
                  rows={3}
                  required
                  value={bmkgDescription}
                  onChange={(e) => setBmkgDescription(e.target.value)}
                  className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                />
              </div>
            </div>
            <div className="flex justify-end gap-2 pt-2 border-t">
              <button
                type="button"
                onClick={() => setShowBmkgOverrideModal(false)}
                className="px-4 py-2 text-xs font-bold text-[#4A5248]"
              >
                Batal
              </button>
              <button
                type="submit"
                disabled={savingBmkgOverride}
                className="px-5 py-2 rounded-xl bg-[#D95637] hover:bg-[#BF4426] text-white text-xs font-bold disabled:opacity-60"
              >
                {savingBmkgOverride ? 'Mengaktifkan...' : 'Siarkan Darurat BMKG'}
              </button>
            </div>
          </form>
        </div>
      )}
    </div>
  );
};
