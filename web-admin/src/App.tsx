import React, { Suspense, lazy, useCallback, useEffect, useRef, useState } from 'react';
import {
  AlertTriangle,
  CheckCircle2,
  Info,
  Loader2,
  Menu,
  X,
  XCircle,
} from 'lucide-react';
import {
  AdminAuthResponse,
  Destination,
  DestinationClosureReport,
  OpenTrip,
  UserChallengeReward,
} from './types/contract';
import {
  DEFAULT_NOTIFY_RADIUS_KM,
  SESSION_EXPIRED_EVENT,
  SaveDestinationOptions,
  checkBackendHealth,
  deleteDestinationWithBridge,
  fetchAdminDestinationSubmissions,
  fetchAdminOpenTripsWithBridge,
  fetchChallengeClaims,
  fetchClosureReportsWithBridge,
  fetchDestinationsWithBridge,
  getStoredAdminSession,
  logoutAdminJWT,
  logoutAllAdminDevices,
  saveDestinationWithBridge,
  verifyActiveAdminSession,
} from './services/api';
import {
  canAccessAdminMenu,
  getDefaultMenuForRole,
} from './utils/rbac';
import {
  HazardAlertsRepo,
  OpenTripsRepo,
  SosSignalsRepo,
} from './services/dbRepository';
import { MOCK_20_DESTINATIONS } from './data/mockDestinations';
import { Sidebar, AdminMenuKey } from './components/Sidebar';
import {
  AdminNotificationBell,
  AdminNotificationTarget,
  AdminPendingInbox,
  DestinationSubTabTarget,
} from './components/AdminNotificationBell';
import { WisgoDialogHost, wisgoConfirm } from './components/ui/WisgoDialogHost';

// Lazy-load 8 halaman utama agar bundle awal ringan & cepat dimuat
const LoginPage = lazy(() =>
  import('./pages/LoginPage').then((m) => ({ default: m.LoginPage }))
);
const DestinationsPage = lazy(() =>
  import('./pages/DestinationsPage').then((m) => ({ default: m.DestinationsPage }))
);
const Studio360Page = lazy(() =>
  import('./pages/Studio360Page').then((m) => ({ default: m.Studio360Page }))
);
const ChallengePage = lazy(() =>
  import('./pages/ChallengePage').then((m) => ({ default: m.ChallengePage }))
);
const CommandCenterPage = lazy(() =>
  import('./pages/CommandCenterPage').then((m) => ({ default: m.CommandCenterPage }))
);
const TripGoPage = lazy(() =>
  import('./pages/TripGoPage').then((m) => ({ default: m.TripGoPage }))
);
const PublicLandingPage = lazy(() =>
  import('./pages/PublicLandingPage').then((m) => ({ default: m.PublicLandingPage }))
);
const ExecutiveAnalyticsPage = lazy(() =>
  import('./pages/ExecutiveAnalyticsPage').then((m) => ({ default: m.ExecutiveAnalyticsPage }))
);

const PageLoadingFallback: React.FC<{ fullScreen?: boolean }> = ({ fullScreen = false }) => (
  <div
    className={`flex items-center justify-center bg-[#F6F3EC] text-[#234B24] ${fullScreen ? 'min-h-screen' : 'min-h-[360px] rounded-2xl'
      }`}
  >
    <div className="flex items-center gap-2.5 px-4 py-2.5 rounded-2xl bg-white border border-[#234B24]/15 shadow-sm text-xs font-bold">
      <Loader2 className="w-4 h-4 animate-spin text-[#234B24]" aria-hidden="true" />
      <span>Memuat halaman WISGO…</span>
    </div>
  </div>
);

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

  const resolvePublicViewFromUrl = useCallback((): 'landing' | 'login' | null => {
    const path = window.location.pathname.toLowerCase();
    const hash = window.location.hash.toLowerCase();
    const stored = getStoredAdminSession();
    if (path.includes('/login') || hash.includes('/login')) {
      return stored ? null : 'login';
    }
    if (path.includes('/admin') || hash.includes('/admin')) {
      return stored ? null : 'login';
    }
    return 'landing';
  }, []);

  const [publicView, setPublicView] = useState<'landing' | 'login' | null>(() =>
    resolvePublicViewFromUrl()
  );

  const navigatePublicView = useCallback((nextView: 'landing' | 'login' | null) => {
    setPublicView(nextView);
    const targetPath =
      nextView === 'landing' ? '/' : nextView === 'login' ? '/login' : '/admin';
    if (window.location.pathname !== targetPath) {
      window.history.pushState(null, '', targetPath);
    }
  }, []);

  useEffect(() => {
    const handlePopState = () => {
      setPublicView(resolvePublicViewFromUrl());
    };
    window.addEventListener('popstate', handlePopState);
    return () => window.removeEventListener('popstate', handlePopState);
  }, [resolvePublicViewFromUrl]);

  const [studioNavTarget] = useState<{
    destId?: string;
    tab?: 'panorama';
  } | null>(null);
  const [analyticsSubTab, setAnalyticsSubTab] = useState<'intel_heatmap' | 'system_benchmark'>(
    'intel_heatmap'
  );
  const [destSubTabRequest, setDestSubTabRequest] = useState<{
    tab: DestinationSubTabTarget;
    seq: number;
  } | null>(null);
  const [mobileSidebarOpen, setMobileSidebarOpen] = useState<boolean>(false);

  const [pendingInbox, setPendingInbox] = useState<AdminPendingInbox>({
    pendingSubmissions: [],
    pendingClosureReports: [],
    pendingTrips: [],
    pendingClaims: [],
    totalPending: 0,
    lastCheckedAt: null,
  });
  const [loadingInbox, setLoadingInbox] = useState<boolean>(false);
  const prevInboxTotalRef = useRef<number | null>(null);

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

  const loadPendingInbox = useCallback(
    async (notifyIfIncreased = false) => {
      if (!session) return;
      setLoadingInbox(true);
      try {
        const canSeeChallenges = canAccessAdminMenu(session.user.role, 'challenges');
        const [subRes, closureRes, tripsRes, claimsRes] = await Promise.allSettled([
          fetchAdminDestinationSubmissions('pending'),
          fetchClosureReportsWithBridge(),
          fetchAdminOpenTripsWithBridge(),
          canSeeChallenges ? fetchChallengeClaims() : Promise.resolve([]),
        ]);

        const pendingSubmissions: Destination[] =
          subRes.status === 'fulfilled'
            ? subRes.value.items.filter(
              (item) =>
                !item.verification_status ||
                item.verification_status.toLowerCase() === 'pending'
            )
            : [];

        const pendingClosureReports: DestinationClosureReport[] =
          closureRes.status === 'fulfilled'
            ? closureRes.value.reports.filter(
              (r) => r.status === 'pending' || r.status === 'PENDING_REVIEW'
            )
            : [];

        const allTrips: OpenTrip[] =
          tripsRes.status === 'fulfilled' ? tripsRes.value.trips : OpenTripsRepo.getAll();
        if (tripsRes.status === 'fulfilled') {
          setTripGoCount(allTrips.length);
        }
        const pendingTrips: OpenTrip[] = allTrips.filter((t) => {
          const st = (t.status || '').toLowerCase();
          return st === 'menunggu' || st === 'pending' || st === 'menunggu verifikasi';
        });

        const pendingClaims: UserChallengeReward[] =
          claimsRes.status === 'fulfilled'
            ? claimsRes.value.filter((c) => {
              const st = (c.status || '').toUpperCase();
              return st === 'SIAP_KLAIM' || st === 'MENUNGGU_VERIFIKASI' || st === 'PENDING';
            })
            : [];

        const totalPending =
          pendingSubmissions.length +
          pendingClosureReports.length +
          pendingTrips.length +
          pendingClaims.length;

        setPendingInbox({
          pendingSubmissions,
          pendingClosureReports,
          pendingTrips,
          pendingClaims,
          totalPending,
          lastCheckedAt: new Date().toISOString(),
        });

        if (
          notifyIfIncreased &&
          prevInboxTotalRef.current !== null &&
          totalPending > prevInboxTotalRef.current
        ) {
          const added = totalPending - prevInboxTotalRef.current;
          showToast(
            `${added} notifikasi masuk baru (usulan destinasi / laporan kejadian) — klik lonceng Notifikasi untuk meninjau.`,
            'warning'
          );
        }
        prevInboxTotalRef.current = totalPending;
      } finally {
        setLoadingInbox(false);
      }
    },
    [session, showToast]
  );

  useEffect(() => {
    if (!session) return;
    void loadPendingInbox(false);
    const interval = window.setInterval(() => {
      void loadPendingInbox(true);
    }, 30000);
    return () => window.clearInterval(interval);
  }, [session, loadPendingInbox]);

  const handleNotificationNavigate = useCallback(
    (target: AdminNotificationTarget) => {
      if (session && !canAccessAdminMenu(session.user.role, target.menu)) {
        showToast(
          'Akun Anda tidak memiliki hak akses ke menu tersebut.',
          'warning'
        );
        return;
      }
      setActiveMenu(target.menu);
      if (target.menu === 'destinations' && target.destSubTab) {
        setDestSubTabRequest({ tab: target.destSubTab, seq: Date.now() });
      }
    },
    [session, showToast]
  );

  // Dengarkan event sesi kedaluwarsa / dicabut dari interceptor 401 di api.ts
  useEffect(() => {
    const onSessionExpired = (event: Event) => {
      const custom = event as CustomEvent<{ reason?: string }>;
      setSession(null);
      navigatePublicView('login');
      showToast(
        custom.detail?.reason ||
        'Sesi administrator telah berakhir. Silakan masuk kembali.',
        'warning'
      );
    };
    window.addEventListener(SESSION_EXPIRED_EVENT, onSessionExpired);
    return () => window.removeEventListener(SESSION_EXPIRED_EVENT, onSessionExpired);
  }, [navigatePublicView, showToast]);

  // Validasi sesi aktif ke GET /api/v1/auth/me setiap kali sesi dimuat
  const verifiedTokenRef = useRef<string | null>(null);
  useEffect(() => {
    if (!session) {
      verifiedTokenRef.current = null;
      return;
    }
    if (verifiedTokenRef.current === session.token) return;
    verifiedTokenRef.current = session.token;

    let cancelled = false;
    void verifyActiveAdminSession().then((res) => {
      if (cancelled) return;
      if (!res.valid) {
        setSession(null);
        navigatePublicView('login');
        showToast(
          res.reason || 'Sesi tidak valid atau telah dicabut. Silakan login kembali.',
          'warning'
        );
      } else if (res.session && !res.offline) {
        verifiedTokenRef.current = res.session.token;
        setSession(res.session);
      }
    });
    return () => {
      cancelled = true;
    };
  }, [session, showToast]);

  // Pastikan activeMenu selalu sesuai hak akses role aktif (admin_dispar vs pokdarwis)
  useEffect(() => {
    if (!session) return;
    if (!canAccessAdminMenu(session.user.role, activeMenu)) {
      setActiveMenu(getDefaultMenuForRole(session.user.role));
    }
  }, [session, activeMenu]);

  useEffect(() => {
    loadSystemData(false);
  }, [loadSystemData]);

  useEffect(() => {
    const path = window.location.pathname;
    const hash = window.location.hash;
    if (path.includes('/login') || hash.includes('/login')) {
      if (session) {
        navigatePublicView(null);
      } else {
        setPublicView('login');
      }
    }
  }, [session, navigatePublicView]);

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

  const handleLogout = async () => {
    const res = await logoutAdminJWT();
    setSession(null);
    navigatePublicView('login');
    showToast(
      res.revokedRemote
        ? 'Anda berhasil keluar dan sesi telah dicabut di server.'
        : 'Sesi lokal ditutup. Anda telah keluar dari Portal Admin.',
      'info'
    );
  };

  const handleLogoutAllDevices = async () => {
    const confirmed = await wisgoConfirm({
      title: 'Keluar dari Semua Perangkat?',
      message:
        'Tindakan ini akan mencabut seluruh sesi aktif akun Anda di semua browser dan perangkat lain secara langsung melalui server.',
      confirmLabel: 'Ya, Cabut Semua Sesi',
      cancelLabel: 'Batal',
      tone: 'danger',
    });
    if (!confirmed) return;

    const res = await logoutAllAdminDevices();
    setSession(null);
    navigatePublicView('login');
    showToast(res.message, res.revokedRemote ? 'success' : 'warning');
  };

  if (publicView === 'landing') {
    return (
      <Suspense fallback={<PageLoadingFallback fullScreen />}>
        <PublicLandingPage destinations={destinations} />
      </Suspense>
    );
  }

  if (publicView === 'login' || !session) {
    return (
      <Suspense fallback={<PageLoadingFallback fullScreen />}>
        <LoginPage
          onLoginSuccess={(newSession) => {
            setSession(newSession);
            setActiveMenu(getDefaultMenuForRole(newSession.user.role));
            navigatePublicView(null);
            showToast(
              `Selamat datang, ${newSession.user.full_name}. Sesi terverifikasi aktif.`,
              'success'
            );
          }}
          onBackToLanding={() => navigatePublicView('landing')}
          backendOnline={backendOnline}
        />
      </Suspense>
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

  const effectiveMenu: AdminMenuKey = canAccessAdminMenu(session.user.role, activeMenu)
    ? activeMenu
    : getDefaultMenuForRole(session.user.role);

  const renderMainContent = () => {
    switch (effectiveMenu) {
      case 'destinations':
        return (
          <div className="px-4 pt-3 pb-6 sm:px-6 sm:pt-4 sm:pb-6 lg:px-8 lg:pt-5 lg:pb-8">
            <DestinationsPage
              destinations={destinations}
              backendOnline={backendOnline}
              loading={loading}
              onRefresh={() => {
                void loadSystemData(true);
                void loadPendingInbox(false);
              }}
              onSaveDestination={handleSaveDestination}
              onDeleteDestination={handleDeleteDestination}
              showToast={showToast}
              subTabRequest={destSubTabRequest}
              livePendingSubmissionsCount={pendingInbox.pendingSubmissions.length}
              livePendingClosureCount={pendingInbox.pendingClosureReports.length}
              onInboxChanged={() => void loadPendingInbox(false)}
            />
          </div>
        );
      case 'cms_360':
        return (
          <div className="px-4 pt-3 pb-6 sm:px-6 sm:pt-4 sm:pb-6 lg:px-8 lg:pt-5 lg:pb-8">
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
          <div className="px-4 pt-3 pb-6 sm:px-6 sm:pt-4 sm:pb-6 lg:px-8 lg:pt-5 lg:pb-8">
            <ChallengePage destinations={destinations} showToast={showToast} />
          </div>
        );
      case 'command_center':
        return (
          <div className="px-4 pt-3 pb-6 sm:px-6 sm:pt-4 sm:pb-6 lg:px-8 lg:pt-5 lg:pb-8">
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
          <div className="px-4 pt-3 pb-6 sm:px-6 sm:pt-4 sm:pb-6 lg:px-8 lg:pt-5 lg:pb-8">
            <TripGoPage
              destinations={destinations}
              onTripsChanged={() => {
                setTripGoCount(OpenTripsRepo.getAll().length);
                void loadPendingInbox(false);
              }}
              onShowToast={showToast}
            />
          </div>
        );
      case 'dispar_analytics':
        return (
          <div className="px-4 pt-3 pb-6 sm:px-6 sm:pt-4 sm:pb-6 lg:px-8 lg:pt-5 lg:pb-8">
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
      <a
        href="#main-content"
        className="sr-only focus:not-sr-only focus:fixed focus:top-3 focus:left-3 focus:z-[60] focus:px-4 focus:py-2 focus:rounded-xl focus:bg-[#234B24] focus:text-white focus:text-xs focus:font-bold focus:shadow-lg"
      >
        Lewati ke konten utama
      </a>
      <Sidebar
        activeMenu={effectiveMenu}
        onSelectMenu={(menu) => {
          if (!canAccessAdminMenu(session.user.role, menu)) {
            showToast(
              'Menu ini hanya tersedia untuk Administrator Dinas Pariwisata.',
              'warning'
            );
            return;
          }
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
        pendingDestAlerts={
          pendingInbox.pendingSubmissions.length + pendingInbox.pendingClosureReports.length
        }
        pendingTripAlerts={pendingInbox.pendingTrips.length}
        pendingChallengeAlerts={pendingInbox.pendingClaims.length}
        activeEmergencyCount={activeEmergencyCount}
        onOpenLandingPage={() => navigatePublicView('landing')}
        onLogout={() => void handleLogout()}
        onLogoutAllDevices={() => void handleLogoutAllDevices()}
        isMobileOpen={mobileSidebarOpen}
        onCloseMobile={() => setMobileSidebarOpen(false)}
      />

      <main id="main-content" className="flex-1 min-w-0 overflow-x-clip relative flex flex-col">
        <header className="no-print sticky top-0 z-20 h-14 bg-[#F6F3EC]/95 backdrop-blur-md border-b border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)] px-4 sm:px-6 lg:px-8 flex items-center justify-between gap-3 shrink-0 transition-colors">
          <div className="flex items-center gap-3 min-w-0">
            <button
              type="button"
              onClick={() => setMobileSidebarOpen(true)}
              className="lg:hidden p-1.5 rounded-lg bg-[#234B24] text-[#F6F3EC] hover:bg-[#1B3B1C] active:scale-95 transition-[background-color,transform]"
              aria-label="Buka Menu Navigasi"
            >
              <Menu className="w-4 h-4" aria-hidden="true" />
            </button>
            <div className="flex lg:hidden items-center gap-2">
              <div className="w-7 h-7 rounded-lg bg-[#234B24] p-1 flex items-center justify-center shrink-0">
                <img
                  src="/assets/synced/logo_icon.png"
                  alt="WISGO"
                  width={20}
                  height={20}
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
                {activeLabelMap[effectiveMenu]}
              </span>
            </div>
          </div>

          <div className="flex items-center gap-2.5 shrink-0">
            <AdminNotificationBell
              inbox={pendingInbox}
              loading={loadingInbox}
              onRefresh={() => void loadPendingInbox(false)}
              onNavigate={handleNotificationNavigate}
            />
            <span className="hidden sm:inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-white/90 border border-[#234B24]/12 text-[11px] font-bold text-[#234B24]">
              <span
                className={`w-1.5 h-1.5 rounded-full ${backendOnline ? 'bg-[#1E9E5A] animate-pulse' : 'bg-[#F59E0B]'
                  }`}
              />
              <span>{backendOnline ? 'Server Terhubung' : 'Mode Offline'}</span>
            </span>
            <span className="lg:hidden px-2.5 py-1 rounded-full bg-[#234B24] text-[#F6F3EC] font-bold text-[11px]">
              {activeLabelMap[effectiveMenu]}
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

        <div className="flex-1">
          <Suspense fallback={<PageLoadingFallback />}>{renderMainContent()}</Suspense>
        </div>
      </main>
    </div>
  );
};

export default App;
