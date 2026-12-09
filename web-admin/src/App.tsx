import React, { useCallback, useEffect, useState } from 'react';
import {
  AlertTriangle,
  CheckCircle2,
  Info,
  Menu,
  X,
  XCircle,
} from 'lucide-react';
import {
  AdminAuthResponse,
  Destination,
} from './types/contract';
import {
  DEFAULT_NOTIFY_RADIUS_KM,
  SaveDestinationOptions,
  checkBackendHealth,
  deleteDestinationWithBridge,
  fetchDestinationsWithBridge,
  getStoredAdminSession,
  logoutAdminJWT,
  saveDestinationWithBridge,
} from './services/api';
import {
  HazardAlertsRepo,
  OpenTripsRepo,
  SosSignalsRepo,
} from './services/dbRepository';
import { MOCK_20_DESTINATIONS } from './data/mockDestinations';
import { Sidebar, AdminMenuKey } from './components/Sidebar';
import { LoginPage } from './pages/LoginPage';
import { DestinationsPage } from './pages/DestinationsPage';
import { Studio360Page } from './pages/Studio360Page';
import { ChallengePage } from './pages/ChallengePage';
import { CommandCenterPage } from './pages/CommandCenterPage';
import { TripGoPage } from './pages/TripGoPage';
import { PublicLandingPage } from './pages/PublicLandingPage';
import { ExecutiveAnalyticsPage } from './pages/ExecutiveAnalyticsPage';
import { WisgoDialogHost } from './components/ui/WisgoDialogHost';

function computeLiveEmergencyBadge(): number {
  const activeSos = SosSignalsRepo.getAll().filter(
    (s) => s.status !== 'Evakuasi Selesai'
  ).length;
  const activeHazards = HazardAlertsRepo.getAll().filter(
    (h) => h.severity === 'Siaga' || h.severity === 'Awas Tutup Total'
  ).length;
  return activeSos + activeHazards;
}

export const App: React.FC = () => {
  const [session, setSession] = useState<AdminAuthResponse | null>(() =>
    getStoredAdminSession()
  );
  const [activeMenu, setActiveMenu] = useState<AdminMenuKey>('destinations');
  const [backendOnline, setBackendOnline] = useState<boolean>(false);
  const [destinations, setDestinations] = useState<Destination[]>(MOCK_20_DESTINATIONS);

  const [activeEmergencyCount, setActiveEmergencyCount] = useState<number>(() =>
    computeLiveEmergencyBadge()
  );
  const [tripGoCount, setTripGoCount] = useState<number>(() => OpenTripsRepo.getAll().length);

  const [publicView, setPublicView] = useState<'landing' | 'login' | null>(() => {
    const path = window.location.pathname;
    const hash = window.location.hash;
    if (path.includes('/login') || hash.includes('/login')) return 'login';
    if (path.includes('/admin') || hash.includes('/admin')) return null;
    const stored = getStoredAdminSession();
    return stored ? null : 'landing';
  });

  const [studioNavTarget] = useState<{
    destId?: string;
    tab?: 'panorama';
  } | null>(null);
  const [analyticsSubTab, setAnalyticsSubTab] = useState<'intel_heatmap' | 'system_benchmark'>(
    'intel_heatmap'
  );
  const [mobileSidebarOpen, setMobileSidebarOpen] = useState<boolean>(false);

  const [loading, setLoading] = useState<boolean>(false);
  const [toastMessage, setToastMessage] = useState<string>('');
  const [toastType, setToastType] = useState<'success' | 'info' | 'warning' | 'error'>('info');
  const [toastPaused, setToastPaused] = useState<boolean>(false);

  const showToast = useCallback(
    (msg: string, type: 'success' | 'info' | 'warning' | 'error' = 'success') => {
      setToastMessage(msg);
      setToastType(type);
      const navDoc = document as Document & { ariaNotify?: (text: string) => void };
      if (typeof navDoc.ariaNotify === 'function') {
        navDoc.ariaNotify(msg);
      }
    },
    []
  );

  useEffect(() => {
    if (!toastMessage || toastPaused) return;
    const timer = setTimeout(() => setToastMessage(''), 4500);
    return () => clearTimeout(timer);
  }, [toastMessage, toastPaused]);

  const loadSystemData = useCallback(
    async (notify = false) => {
      setLoading(true);
      try {
        const [health, destResult] = await Promise.all([
          checkBackendHealth(),
          fetchDestinationsWithBridge(),
        ]);
        const isOnline = health.online || destResult.online;
        setBackendOnline(isOnline);
        setDestinations(destResult.destinations);
        setActiveEmergencyCount(computeLiveEmergencyBadge());
        setTripGoCount(OpenTripsRepo.getAll().length);
        if (notify) {
          showToast(
            isOnline
              ? 'Data berhasil disinkronkan dengan server utama WISGO.'
              : 'Data dimuat dari penyimpanan lokal (mode offline).',
            'info'
          );
        }
      } finally {
        setLoading(false);
      }
    },
    [showToast]
  );

  useEffect(() => {
    loadSystemData(false);
  }, [loadSystemData]);

  useEffect(() => {
    const path = window.location.pathname;
    const hash = window.location.hash;
    if (path.includes('/login') || hash.includes('/login')) {
      setPublicView('login');
    }
  }, []);

  const handleSaveDestination = async (
    updated: Destination,
    message: string,
    opts?: SaveDestinationOptions
  ) => {
    const res = await saveDestinationWithBridge(updated, destinations, opts);
    setDestinations(res.updatedList);
    if (res.syncedRemote) {
      setBackendOnline(true);
      const pushSuffix =
        opts?.isNew && opts?.notifyNearby === true
          ? ` · Antrean push radius ${opts.notifyRadiusKm ?? DEFAULT_NOTIFY_RADIUS_KM} km diproses`
          : '';
      showToast(`${message} (Tersinkron ke Backend Go${pushSuffix})`, 'success');
    } else {
      const offlineNote =
        res.errorMessage ||
        (opts?.isNew && opts?.notifyNearby === true
          ? 'Tersimpan lokal — backend offline, push notifikasi TIDAK dikirim'
          : 'Tersimpan lokal — backend offline');
      showToast(
        `${message} (${offlineNote})`,
        res.errorMessage || (opts?.isNew && opts?.notifyNearby === true) ? 'warning' : 'success'
      );
    }
  };

  const handleDeleteDestination = async (target: Destination, message: string) => {
    const res = await deleteDestinationWithBridge(target.id, destinations);
    setDestinations(res.updatedList);
    showToast(
      res.syncedRemote
        ? `${message} (Dihapus dari server)`
        : `${message} (Dihapus lokal)`,
      'info'
    );
  };

  const handleLogout = () => {
    logoutAdminJWT();
    setSession(null);
  };

  if (publicView === 'landing') {
    return (
      <PublicLandingPage
        destinations={destinations}
        onNavigateToLogin={() => setPublicView('login')}
      />
    );
  }

  if (publicView === 'login' || !session) {
    return (
      <LoginPage
        onLoginSuccess={(newSession) => {
          setSession(newSession);
          setPublicView(null);
          showToast(
            `Selamat datang, ${newSession.user.full_name}. Sesi otoritas tunggal aktif.`,
            'success'
          );
        }}
        onBackToLanding={() => setPublicView('landing')}
        backendOnline={backendOnline}
      />
    );
  }

  // Tema Toast Resmi WISGO (Hijau Hutan #234B24, Krem Hangat #F6F3EC, Sage #CFD8BE, Coral #F26B4B)
  const toastStyles: Record<
    'success' | 'info' | 'warning' | 'error',
    { bg: string; badge: string; closeBtn: string; icon: React.ReactNode }
  > = {
    success: {
      bg: 'bg-[#234B24] border-[#1E9E5A]/60 text-[#F6F3EC]',
      badge: 'bg-[#1E9E5A]/25 text-[#A7F3D0]',
      closeBtn: 'hover:bg-white/15 text-[#F6F3EC]',
      icon: <CheckCircle2 className="w-4 h-4 shrink-0" aria-hidden="true" />,
    },
    info: {
      bg: 'bg-[#F6F3EC] border-[#234B24]/30 text-[#1B1F1A]',
      badge: 'bg-[#234B24] text-[#F6F3EC]',
      closeBtn: 'hover:bg-[#234B24]/10 text-[#234B24]',
      icon: <Info className="w-4 h-4 shrink-0" aria-hidden="true" />,
    },
    warning: {
      bg: 'bg-[#FFF9ED] border-[#D97706]/45 text-[#78350F]',
      badge: 'bg-[#F59E0B]/20 text-[#B45309]',
      closeBtn: 'hover:bg-[#D97706]/15 text-[#78350F]',
      icon: <AlertTriangle className="w-4 h-4 shrink-0" aria-hidden="true" />,
    },
    error: {
      bg: 'bg-[#FFF3EE] border-[#F26B4B]/60 text-[#7F1D1D]',
      badge: 'bg-[#F26B4B]/20 text-[#C2410C]',
      closeBtn: 'hover:bg-[#F26B4B]/15 text-[#7F1D1D]',
      icon: <XCircle className="w-4 h-4 shrink-0" aria-hidden="true" />,
    },
  };

  const renderMainContent = () => {
    switch (activeMenu) {
      case 'destinations':
        return (
          <div className="p-4 sm:p-6 lg:p-8">
            <DestinationsPage
              destinations={destinations}
              backendOnline={backendOnline}
              loading={loading}
              onRefresh={() => loadSystemData(true)}
              onSaveDestination={handleSaveDestination}
              onDeleteDestination={handleDeleteDestination}
              showToast={showToast}
            />
          </div>
        );
      case 'cms_360':
        return (
          <div className="p-4 sm:p-6 lg:p-8">
            <Studio360Page
              destinations={destinations}
              onUpdateDestinations={setDestinations}
              showToast={showToast}
              initialDestId={studioNavTarget?.destId}
              initialTab={studioNavTarget?.tab}
            />
          </div>
        );
      case 'challenges':
        return (
          <div className="p-4 sm:p-6 lg:p-8">
            <ChallengePage destinations={destinations} showToast={showToast} />
          </div>
        );
      case 'command_center':
        return (
          <div className="p-4 sm:p-6 lg:p-8">
            <CommandCenterPage
              showToast={showToast}
              onUpdateBadgeCount={(activeSos, activeHazardCount) => {
                setActiveEmergencyCount(activeSos + activeHazardCount);
              }}
            />
          </div>
        );
      case 'trip_go':
        return (
          <div className="p-4 sm:p-6 lg:p-8">
            <TripGoPage
              destinations={destinations}
              onTripsChanged={() => setTripGoCount(OpenTripsRepo.getAll().length)}
              onShowToast={showToast}
            />
          </div>
        );
      case 'dispar_analytics':
        return (
          <div className="p-4 sm:p-6 lg:p-8">
            <ExecutiveAnalyticsPage
              destinations={destinations}
              showToast={showToast}
              initialSubTab={analyticsSubTab}
            />
          </div>
        );
      default:
        return null;
    }
  };

  const activeLabelMap: Record<AdminMenuKey, string> = {
    destinations: 'Destinasi',
    cms_360: 'Panorama 360°',
    challenges: 'Challenge',
    command_center: 'Komando SOS',
    trip_go: 'Trip Go',
    dispar_analytics: 'Analitik',
  };

  return (
    <div className="min-h-screen bg-[#F6F3EC] text-[#1B1F1A] flex flex-col lg:flex-row font-sans">
      <Sidebar
        activeMenu={activeMenu}
        onSelectMenu={(menu) => {
          setActiveMenu(menu);
          if (menu === 'dispar_analytics') {
            setAnalyticsSubTab('intel_heatmap');
          }
          setActiveEmergencyCount(computeLiveEmergencyBadge());
        }}
        session={session}
        backendOnline={backendOnline}
        totalDestinations={destinations.length}
        totalTrips={tripGoCount}
        activeEmergencyCount={activeEmergencyCount}
        onOpenLandingPage={() => setPublicView('landing')}
        onLogout={handleLogout}
        isMobileOpen={mobileSidebarOpen}
        onCloseMobile={() => setMobileSidebarOpen(false)}
      />

      <main className="flex-1 min-w-0 overflow-x-clip relative flex flex-col">
        <header className="no-print sticky top-0 z-20 h-14 bg-[#F6F3EC]/95 backdrop-blur-md border-b border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)] px-4 sm:px-6 lg:px-8 flex items-center justify-between gap-3 shrink-0 transition-all">
          <div className="flex items-center gap-3 min-w-0">
            <button
              type="button"
              onClick={() => setMobileSidebarOpen(true)}
              className="lg:hidden p-1.5 rounded-lg bg-[#234B24] text-[#F6F3EC] hover:bg-[#1B3B1C] active:scale-95 transition-all"
              aria-label="Buka Menu Navigasi"
            >
              <Menu className="w-4 h-4" />
            </button>
            <div className="flex lg:hidden items-center gap-2">
              <div className="w-7 h-7 rounded-lg bg-[#234B24] p-1 flex items-center justify-center shrink-0">
                <img
                  src="/assets/synced/logo_icon.png"
                  alt="WISGO"
                  onError={(e) => {
                    (e.target as HTMLImageElement).src = '/logo_icon.png';
                  }}
                  className="w-full h-full object-contain brightness-0 invert"
                />
              </div>
              <span className="font-extrabold text-sm tracking-tight text-[#234B24]">
                WISGO
              </span>
            </div>
            <div className="hidden lg:flex items-center gap-2 text-xs min-w-0">
              <span className="font-semibold text-[#5A655A]">Portal Admin WISGO</span>
              <span className="text-[#234B24]/30">/</span>
              <span className="font-extrabold text-[#234B24] truncate">
                {activeLabelMap[activeMenu]}
              </span>
            </div>
          </div>

          <div className="flex items-center gap-2.5 shrink-0">
            <span className="hidden sm:inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-white/90 border border-[#234B24]/12 text-[11px] font-bold text-[#234B24]">
              <span
                className={`w-1.5 h-1.5 rounded-full ${
                  backendOnline ? 'bg-[#1E9E5A] animate-pulse' : 'bg-[#F59E0B]'
                }`}
              />
              <span>{backendOnline ? 'Server Terhubung' : 'Mode Offline'}</span>
            </span>
            <span className="lg:hidden px-2.5 py-1 rounded-full bg-[#234B24] text-[#F6F3EC] font-bold text-[11px]">
              {activeLabelMap[activeMenu]}
            </span>
          </div>
        </header>

        {/* Kontainer Toast Konsisten Bertema WISGO */}
        <div
          role="region"
          aria-label="Pemberitahuan WISGO"
          aria-live="polite"
          className="no-print fixed bottom-6 right-6 z-50 max-w-md pointer-events-none"
        >
          {toastMessage && (
            <div
              onMouseEnter={() => setToastPaused(true)}
              onMouseLeave={() => setToastPaused(false)}
              onFocusCapture={() => setToastPaused(true)}
              onBlurCapture={() => setToastPaused(false)}
              className={`pointer-events-auto px-4 py-3 rounded-2xl shadow-[0_14px_34px_rgba(35,75,36,0.18)] border flex items-center gap-3 ${toastStyles[toastType].bg}`}
            >
              <span
                className={`w-7 h-7 rounded-xl flex items-center justify-center shrink-0 ${toastStyles[toastType].badge}`}
              >
                {toastStyles[toastType].icon}
              </span>
              <span className="text-xs font-bold leading-snug">{toastMessage}</span>
              <button
                type="button"
                aria-label="Tutup pemberitahuan"
                onClick={() => {
                  setToastPaused(false);
                  setToastMessage('');
                }}
                className={`ml-1 p-1.5 rounded-lg opacity-80 hover:opacity-100 transition ${toastStyles[toastType].closeBtn}`}
              >
                <X className="w-4 h-4" aria-hidden="true" />
              </button>
            </div>
          )}
        </div>

        <WisgoDialogHost />

        <div className="flex-1">{renderMainContent()}</div>
      </main>
    </div>
  );
};

export default App;
