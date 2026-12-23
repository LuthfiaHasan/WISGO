import React, { Suspense, lazy, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { flushSync } from 'react-dom';
import {
  AlertTriangle,
  ArrowRight,
  BarChart3,
  Camera,
  CheckCircle2,
  Compass,
  Info,
  Loader2,
  MapPin,
  Menu,
  Radio,
  RefreshCw,
  Search,
  Trophy,
  Users,
  WifiOff,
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
import { ErrorBoundary } from './components/ui/ErrorBoundary';
import { ThemeToggleButton } from './components/ThemeToggle';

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

const PageLoadingFallback: React.FC<{ fullScreen?: boolean }> = ({ fullScreen = false }) => {
  if (fullScreen) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#F6F3EC] text-[#234B24]">
        <div className="wisgo-modal-panel flex items-center gap-3 px-5 py-3 rounded-2xl bg-white border border-[#234B24]/15 shadow-md text-xs font-bold">
          <Loader2 className="w-4 h-4 animate-spin text-[#234B24]" aria-hidden="true" />
          <span>Memuat portal WISGO…</span>
        </div>
      </div>
    );
  }

  return (
    <div
      aria-busy="true"
      aria-label="Memuat modul admin WISGO"
      className="px-4 pt-4 pb-8 sm:px-6 lg:px-8 space-y-5"
    >
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div className="space-y-2">
          <div className="wisgo-skeleton h-7 w-64" />
          <div className="wisgo-skeleton h-4 w-96 max-w-[75vw]" />
        </div>
        <div className="flex items-center gap-2">
          <div className="wisgo-skeleton h-10 w-28 rounded-xl" />
          <div className="wisgo-skeleton h-10 w-36 rounded-xl" />
        </div>
      </div>
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-4">
        {[0, 1, 2, 3].map((idx) => (
          <div
            key={idx}
            className="p-5 rounded-2xl bg-white border border-[#234B24]/10 space-y-3"
          >
            <div className="wisgo-skeleton h-3.5 w-28" />
            <div className="wisgo-skeleton h-8 w-20" />
            <div className="wisgo-skeleton h-3 w-40" />
          </div>
        ))}
      </div>
      <div className="p-5 rounded-2xl bg-white border border-[#234B24]/10 space-y-3">
        <div className="wisgo-skeleton h-5 w-48" />
        <div className="wisgo-skeleton h-12 w-full rounded-xl" />
        <div className="wisgo-skeleton h-12 w-full rounded-xl" />
        <div className="wisgo-skeleton h-12 w-full rounded-xl" />
      </div>
    </div>
  );
};

function runViewTransition(update: () => void): void {
  const doc = document as Document & {
    startViewTransition?: (cb: () => void) => { finished: Promise<void> };
  };
  if (typeof doc.startViewTransition === 'function') {
    try {
      const root = document.documentElement;
      root.dataset.wisgoVt = '1';
      const vt = doc.startViewTransition(() => {
        flushSync(update);
      });
      void vt.finished.finally(() => {
        delete root.dataset.wisgoVt;
      });
      return;
    } catch {
      delete document.documentElement.dataset.wisgoVt;
      // Fallback langsung bila transisi lain sedang berjalan
    }
  }
  update();
}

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

  const [studioNavTarget, setStudioNavTarget] = useState<{
    destId?: string;
    tab?: 'panorama';
  } | null>(null);
  const [commandOpen, setCommandOpen] = useState<boolean>(false);
  const [commandQuery, setCommandQuery] = useState<string>('');
  const commandDialogRef = useRef<HTMLDialogElement>(null);
  const commandInputRef = useRef<HTMLInputElement>(null);
  const [analyticsSubTab, setAnalyticsSubTab] = useState<'intel_heatmap' | 'system_benchmark'>(
    'intel_heatmap'
  );
  const [destSubTabRequest, setDestSubTabRequest] = useState<{
    tab: DestinationSubTabTarget;
    seq: number;
  } | null>(null);
  const [tripGoSubTabRequest, setTripGoSubTabRequest] = useState<{
    tab: 'pending_approvals' | 'monitoring_cards' | 'organizers_verification' | 'transactions_recap' | 'packing_templates';
    seq: number;
  } | null>(null);
  const [challengeViewRequest, setChallengeViewRequest] = useState<{
    view: 'challenges' | 'claims';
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
  const [offlineBannerDismissed, setOfflineBannerDismissed] = useState<boolean>(false);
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
      runViewTransition(() => {
        setActiveMenu(target.menu);
        if (target.menu === 'destinations' && target.destSubTab) {
          setDestSubTabRequest({ tab: target.destSubTab, seq: Date.now() });
        }
        if (target.menu === 'trip_go' && target.tripGoSubTab) {
          setTripGoSubTabRequest({ tab: target.tripGoSubTab, seq: Date.now() });
        }
        if (target.menu === 'challenges' && target.challengeView) {
          setChallengeViewRequest({ view: target.challengeView, seq: Date.now() });
        }
      });
      window.scrollTo({ top: 0, behavior: 'auto' });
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

  // Global Ctrl+K / Cmd+K & '/' Quick Search Palette di Portal Admin
  useEffect(() => {
    if (!session || publicView !== null) return;
    const handleGlobalKey = (event: KeyboardEvent) => {
      if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'k') {
        event.preventDefault();
        setCommandQuery('');
        setCommandOpen((prev) => !prev);
        return;
      }
      if (event.key === '/' && !event.ctrlKey && !event.metaKey && !event.altKey) {
        const target = event.target as HTMLElement | null;
        const tag = target?.tagName?.toUpperCase();
        if (
          tag === 'INPUT' ||
          tag === 'TEXTAREA' ||
          tag === 'SELECT' ||
          target?.isContentEditable ||
          document.querySelector('dialog[open]')
        ) {
          return;
        }
        event.preventDefault();
        setCommandQuery('');
        setCommandOpen(true);
      }
    };
    window.addEventListener('keydown', handleGlobalKey);
    return () => window.removeEventListener('keydown', handleGlobalKey);
  }, [session, publicView]);

  useEffect(() => {
    const dialog = commandDialogRef.current;
    if (!dialog) return;
    if (commandOpen && !dialog.open) {
      dialog.showModal();
      window.setTimeout(() => commandInputRef.current?.focus(), 0);
    } else if (!commandOpen && dialog.open) {
      dialog.close();
    }
  }, [commandOpen]);

  const commandMenuItems = useMemo(() => {
    const all: Array<{ key: AdminMenuKey; label: string; hint: string }> = [
      { key: 'destinations', label: 'Destinasi', hint: 'Direktori, kategori, fasilitas & usulan' },
      { key: 'cms_360', label: 'Panorama 360°', hint: 'Studio foto panorama & sudut awal kamera' },
      { key: 'challenges', label: 'Challenge', hint: 'Tantangan, 5 Level, 3 Tier Kontributor & Paspor' },
      { key: 'command_center', label: 'Komando SOS', hint: 'Sinyal darurat, BMKG & berita bencana' },
      { key: 'trip_go', label: 'Trip Go', hint: 'Open trip, verifikasi KYC & Escrow' },
      { key: 'dispar_analytics', label: 'Analitik', hint: 'Laporan eksekutif & heatmap kunjungan' },
    ];
    if (!session) return [];
    const q = commandQuery.trim().toLowerCase();
    return all
      .filter((item) => canAccessAdminMenu(session.user.role, item.key))
      .filter(
        (item) =>
          !q ||
          item.label.toLowerCase().includes(q) ||
          item.hint.toLowerCase().includes(q)
      );
  }, [session, commandQuery]);

  const commandDestinations = useMemo(() => {
    const q = commandQuery.trim().toLowerCase();
    const list = q
      ? destinations.filter(
          (d) =>
            d.name.toLowerCase().includes(q) ||
            (d.city_regency || '').toLowerCase().includes(q) ||
            (d.category || '').toLowerCase().includes(q)
        )
      : destinations;
    return list.slice(0, 6);
  }, [destinations, commandQuery]);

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
    if (res.errorMessage) {
      showToast(res.errorMessage, 'error');
      return;
    }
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
              livePendingSubmissionIds={pendingInbox.pendingSubmissions.map((d) => d.id)}
              livePendingClosureIds={pendingInbox.pendingClosureReports.map((r) => r.id)}
              canDelete={session.user.role === 'admin_dispar'}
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
            <ChallengePage
              destinations={destinations}
              showToast={showToast}
              subViewRequest={challengeViewRequest}
              onInboxChanged={() => void loadPendingInbox(false)}
            />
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
              subTabRequest={tripGoSubTabRequest}
              canPurgeChats={session.user.role === 'admin_dispar'}
              onTripsChanged={() => {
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
    <div className="min-h-screen bg-[linear-gradient(135deg,#E7F0E9_0%,#F6F3EC_42%,#F2ECE0_100%)] text-[#1B1F1A] flex flex-col lg:flex-row font-sans">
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
          if (menu !== activeMenu) {
            runViewTransition(() => {
              setActiveMenu(menu);
              if (menu === 'dispar_analytics') {
                setAnalyticsSubTab('intel_heatmap');
              }
              setActiveEmergencyCount(computeLiveEmergencyBadge());
            });
            window.scrollTo({ top: 0, behavior: 'auto' });
          } else {
            if (menu === 'dispar_analytics') {
              setAnalyticsSubTab('intel_heatmap');
            }
            setActiveEmergencyCount(computeLiveEmergencyBadge());
          }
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

      <main id="main-content" className="flex-1 min-w-0 overflow-x-clip relative flex flex-col pb-20 lg:pb-0">
        <header className="no-print sticky top-0 z-20 h-14 bg-[#F6F3EC]/85 backdrop-blur-xl border-b border-[#234B24]/10 shadow-[0_4px_20px_rgba(35,75,36,0.04)] px-4 sm:px-6 lg:px-8 flex items-center justify-between gap-3 shrink-0 transition-colors">
          <div
            aria-hidden="true"
            className="wisgo-scroll-progress pointer-events-none absolute inset-x-0 bottom-0 h-[2.5px] bg-gradient-to-r from-[#234B24] via-[#1E9E5A] to-[#B5892B] opacity-80"
          />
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
              <div className="wisgo-logo-emblem w-7 h-7 rounded-lg bg-[#F6F3EC] border border-[#234B24]/20 p-1 flex items-center justify-center shrink-0 shadow-xs">
                <img
                  src="/assets/synced/logo_icon.png"
                  alt="WISGO"
                  width={20}
                  height={20}
                  onError={(e) => {
                    (e.target as HTMLImageElement).src = '/logo_icon.png';
                  }}
                  className="w-full h-full object-contain"
                />
              </div>
              <span className="font-extrabold text-sm tracking-tight text-[#234B24]">
                WISGO
              </span>
            </div>
            <div className="hidden lg:flex items-center gap-2 text-xs min-w-0">
              <span className="font-semibold text-[#5A655A]">Portal Admin WISGO</span>
              <span className="text-[#234B24]/30" aria-hidden="true">/</span>
              <span className="px-2.5 py-0.5 rounded-full bg-[#234B24]/[0.07] font-extrabold text-[#234B24] truncate">
                {activeLabelMap[effectiveMenu]}
              </span>
            </div>
          </div>

          <button
            type="button"
            onClick={() => {
              setCommandQuery('');
              setCommandOpen(true);
            }}
            aria-label="Buka pencarian cepat portal admin (Ctrl+K)"
            className="group wisgo-press hidden md:flex items-center justify-between gap-3 w-full max-w-[310px] h-9 px-3 rounded-xl bg-white/85 hover:bg-white border border-[#234B24]/15 hover:border-[#234B24]/30 text-xs text-[#5A655A] hover:text-[#1B1F1A] shadow-xs hover:shadow-sm"
          >
            <span className="inline-flex items-center gap-2 truncate">
              <Search className="w-3.5 h-3.5 text-[#234B24] shrink-0 transition-transform duration-200 group-hover:scale-110" aria-hidden="true" />
              <span className="truncate">Cari menu atau destinasi…</span>
            </span>
            <kbd className="px-1.5 py-0.5 rounded-md bg-[#F6F3EC] border border-[#CFD8BE] text-[10px] font-bold font-mono text-[#234B24] shrink-0">
              Ctrl K
            </kbd>
          </button>

          <div className="flex items-center gap-2.5 shrink-0">
            <ThemeToggleButton variant="header" />
            <AdminNotificationBell
              inbox={pendingInbox}
              loading={loadingInbox}
              canAccessChallenges={canAccessAdminMenu(session.user.role, 'challenges')}
              onRefresh={() => void loadPendingInbox(false)}
              onNavigate={handleNotificationNavigate}
            />
            <span className="hidden sm:inline-flex items-center gap-2 px-3 py-1 rounded-full bg-white/90 border border-[#234B24]/15 text-[11px] font-bold text-[#234B24] shadow-xs">
              <span
                aria-hidden="true"
                className={`wisgo-radar-dot w-2 h-2 rounded-full ${
                  backendOnline ? 'bg-[#1E9E5A] text-[#1E9E5A]' : 'bg-[#F59E0B] text-[#F59E0B]'
                }`}
              />
              <span>{backendOnline ? 'Server Terhubung' : 'Mode Offline'}</span>
            </span>
            <span className="lg:hidden px-2.5 py-1 rounded-full bg-[#234B24] text-[#F6F3EC] font-bold text-[11px]">
              {activeLabelMap[effectiveMenu]}
            </span>
          </div>
        </header>

        {/* Native <dialog> Global Command Palette (Ctrl+K) */}
        <dialog
          ref={commandDialogRef}
          aria-label="Pencarian Cepat Portal Admin WISGO"
          onClose={() => setCommandOpen(false)}
          onClick={(e) => {
            if (e.target === e.currentTarget) setCommandOpen(false);
          }}
          className="m-auto p-0 bg-transparent w-[calc(100%-2rem)] max-w-lg overflow-visible"
        >
          <div className="bg-white rounded-2xl border border-[#234B24]/15 shadow-[0_24px_64px_rgba(19,43,20,0.24)] overflow-hidden text-left">
            <div className="px-4 py-3 border-b border-[#E4E9DA] flex items-center gap-2.5 bg-[#FAF8F3]">
              <Search className="w-4 h-4 text-[#234B24] shrink-0" aria-hidden="true" />
              <input
                ref={commandInputRef}
                type="search"
                autoComplete="off"
                value={commandQuery}
                onChange={(e) => setCommandQuery(e.target.value)}
                placeholder="Ketik nama menu atau destinasi…"
                className="flex-1 bg-transparent text-sm font-medium text-[#1B1F1A] placeholder:text-[#767676] focus-visible:outline-none"
              />
              <button
                type="button"
                onClick={() => setCommandOpen(false)}
                aria-label="Tutup pencarian cepat"
                className="p-1.5 rounded-lg text-[#5A655A] hover:text-[#1B1F1A] hover:bg-[#E4E9DA]/60 transition-[background-color,color,transform] duration-200 hover:rotate-90"
              >
                <X className="w-4 h-4" aria-hidden="true" />
              </button>
            </div>

            <div className="max-h-[380px] overflow-y-auto overscroll-contain p-2.5 space-y-3">
              {commandMenuItems.length > 0 && (
                <div className="space-y-1">
                  <p className="px-2.5 text-[10px] font-bold uppercase tracking-wider text-[#5A655A]">
                    Navigasi Menu
                  </p>
                  {commandMenuItems.map((item) => (
                    <button
                      key={item.key}
                      type="button"
                      onClick={() => {
                        setCommandOpen(false);
                        runViewTransition(() => setActiveMenu(item.key));
                        window.scrollTo({ top: 0, behavior: 'auto' });
                      }}
                      className="group wisgo-press w-full px-3 py-2 rounded-xl hover:bg-[#F6F3EC] text-left flex items-center justify-between gap-2"
                    >
                      <div className="min-w-0">
                        <div className="text-xs font-bold text-[#1B1F1A]">{item.label}</div>
                        <div className="text-[11px] text-[#5A655A] truncate">{item.hint}</div>
                      </div>
                      <ArrowRight className="w-3.5 h-3.5 text-[#234B24] shrink-0 transition-transform duration-150 group-hover:translate-x-1" aria-hidden="true" />
                    </button>
                  ))}
                </div>
              )}

              {commandDestinations.length > 0 && (
                <div className="space-y-1">
                  <p className="px-2.5 text-[10px] font-bold uppercase tracking-wider text-[#5A655A]">
                    Destinasi ({destinations.length})
                  </p>
                  {commandDestinations.map((dest) => (
                    <div
                      key={dest.id}
                      className="px-3 py-2 rounded-xl hover:bg-[#F6F3EC] flex items-center justify-between gap-2 transition-colors"
                    >
                      <div className="min-w-0 flex items-center gap-2.5">
                        <MapPin className="w-3.5 h-3.5 text-[#F26B4B] shrink-0" aria-hidden="true" />
                        <div className="min-w-0">
                          <div className="text-xs font-bold text-[#1B1F1A] truncate">
                            {dest.name}
                          </div>
                          <div className="text-[10.5px] text-[#5A655A] truncate">
                            {dest.city_regency} · {dest.category}
                          </div>
                        </div>
                      </div>
                      <div className="flex items-center gap-1 shrink-0">
                        <button
                          type="button"
                          onClick={() => {
                            setCommandOpen(false);
                            runViewTransition(() => {
                              setActiveMenu('destinations');
                              setDestSubTabRequest({ tab: 'directory', seq: Date.now() });
                            });
                          }}
                          className="wisgo-press px-2 py-1 rounded-lg bg-white border border-[#CFD8BE] hover:bg-[#234B24] hover:text-white text-[10.5px] font-bold text-[#234B24] inline-flex items-center gap-1"
                        >
                          <Compass className="w-3 h-3" aria-hidden="true" />
                          <span>Direktori</span>
                        </button>
                        {canAccessAdminMenu(session.user.role, 'cms_360') && (
                          <button
                            type="button"
                            onClick={() => {
                              setCommandOpen(false);
                              runViewTransition(() => {
                                setStudioNavTarget({ destId: dest.id, tab: 'panorama' });
                                setActiveMenu('cms_360');
                              });
                            }}
                            className="wisgo-press px-2 py-1 rounded-lg bg-[#234B24] hover:bg-[#1B3B1C] text-white text-[10.5px] font-bold inline-flex items-center gap-1"
                          >
                            <Camera className="w-3 h-3" aria-hidden="true" />
                            <span>360°</span>
                          </button>
                        )}
                      </div>
                    </div>
                  ))}
                </div>
              )}

              {commandMenuItems.length === 0 && commandDestinations.length === 0 && (
                <p className="py-6 text-center text-xs text-[#5A655A]">
                  Tidak ada hasil untuk &ldquo;{commandQuery}&rdquo;.
                </p>
              )}
            </div>

            <div className="px-4 py-2 border-t border-[#E4E9DA] bg-[#FAF8F3] text-[10.5px] text-[#5A655A] flex items-center justify-between">
              <span>Tekan Esc untuk menutup</span>
              <span className="font-semibold text-[#234B24]">Navigasi Cepat WISGO</span>
            </div>
          </div>
        </dialog>

        {/* Kontainer Toast Konsisten Bertema WISGO */}
        <div
          role="region"
          aria-label="Pemberitahuan WISGO"
          aria-live="polite"
          className="no-print fixed bottom-20 lg:bottom-6 right-4 sm:right-6 z-50 max-w-md pointer-events-none"
        >
          {toastMessage && (
            <div
              key={`${toastType}-${toastMessage}`}
              onMouseEnter={() => setToastPaused(true)}
              onMouseLeave={() => setToastPaused(false)}
              onFocusCapture={() => setToastPaused(true)}
              onBlurCapture={() => setToastPaused(false)}
              className={`wisgo-toast-enter pointer-events-auto px-4 py-3 rounded-2xl shadow-[0_14px_34px_rgba(35,75,36,0.18)] border flex items-center gap-3 ${toastStyles[toastType].bg}`}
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

        <div key={effectiveMenu} className="wisgo-view-stage wisgo-page-enter flex-1">
          {!backendOnline && !loading && !offlineBannerDismissed && (
            <div
              role="status"
              aria-live="polite"
              className="no-print mx-4 mt-3 sm:mx-6 lg:mx-8 px-4 py-2.5 rounded-2xl bg-amber-50 border border-amber-300/70 text-amber-900 flex flex-wrap items-center justify-between gap-2 text-xs shadow-xs"
            >
              <div className="flex items-center gap-2 min-w-0">
                <WifiOff className="w-4 h-4 text-amber-700 shrink-0" aria-hidden="true" />
                <span className="font-semibold leading-snug">
                  Mode Offline Aktif — Backend Go belum terjangkau, perubahan disimpan sementara di sesi lokal.
                </span>
              </div>
              <div className="flex items-center gap-1.5 shrink-0">
                <button
                  type="button"
                  onClick={() => void loadSystemData(true)}
                  className="wisgo-press px-2.5 py-1 rounded-lg bg-amber-900/10 hover:bg-amber-900/20 text-amber-950 font-bold text-[11px] inline-flex items-center gap-1"
                >
                  <RefreshCw className="w-3 h-3" aria-hidden="true" />
                  <span>Hubungkan Ulang</span>
                </button>
                <button
                  type="button"
                  aria-label="Tutup banner mode offline"
                  onClick={() => setOfflineBannerDismissed(true)}
                  className="p-1 rounded-lg hover:bg-amber-900/10 text-amber-900"
                >
                  <X className="w-3.5 h-3.5" aria-hidden="true" />
                </button>
              </div>
            </div>
          )}
          <ErrorBoundary
            key={effectiveMenu}
            fallbackTitle={`Modul ${activeLabelMap[effectiveMenu]} mengalami kendala`}
            onReset={() => void loadSystemData(false)}
          >
            <Suspense fallback={<PageLoadingFallback />}>{renderMainContent()}</Suspense>
          </ErrorBoundary>
        </div>

        {/* Bottom Navigation Bar Mobile (< lg) untuk Akses Cepat Menu Admin */}
        <nav
          aria-label="Navigasi Cepat Mobile Admin WISGO"
          className="no-print lg:hidden fixed bottom-0 inset-x-0 z-30 bg-[#F6F3EC]/92 backdrop-blur-xl border-t border-[#234B24]/15 shadow-[0_-8px_24px_rgba(27,31,26,0.08)] px-1.5 py-1.5 flex items-center justify-around gap-1"
        >
          {(
            [
              {
                key: 'destinations' as AdminMenuKey,
                label: 'Destinasi',
                icon: <Compass className="w-4 h-4" aria-hidden="true" />,
                badge:
                  pendingInbox.pendingSubmissions.length +
                  pendingInbox.pendingClosureReports.length,
              },
              {
                key: 'cms_360' as AdminMenuKey,
                label: '360°',
                icon: <Camera className="w-4 h-4" aria-hidden="true" />,
                badge: 0,
              },
              {
                key: 'trip_go' as AdminMenuKey,
                label: 'Trip Go',
                icon: <Users className="w-4 h-4" aria-hidden="true" />,
                badge: pendingInbox.pendingTrips.length,
              },
              {
                key: 'command_center' as AdminMenuKey,
                label: 'SOS',
                icon: <Radio className="w-4 h-4" aria-hidden="true" />,
                badge: activeEmergencyCount,
              },
              {
                key: 'challenges' as AdminMenuKey,
                label: 'Challenge',
                icon: <Trophy className="w-4 h-4" aria-hidden="true" />,
                badge: pendingInbox.pendingClaims.length,
              },
              {
                key: 'dispar_analytics' as AdminMenuKey,
                label: 'Analitik',
                icon: <BarChart3 className="w-4 h-4" aria-hidden="true" />,
                badge: 0,
              },
            ] as const
          )
            .filter((item) => canAccessAdminMenu(session.user.role, item.key))
            .slice(0, 4)
            .map((item) => {
              const isActive = effectiveMenu === item.key;
              return (
                <button
                  key={item.key}
                  type="button"
                  aria-current={isActive ? 'page' : undefined}
                  onClick={() => {
                    if (item.key !== activeMenu) {
                      runViewTransition(() => setActiveMenu(item.key));
                      window.scrollTo({ top: 0, behavior: 'auto' });
                    }
                  }}
                  className={`relative flex-1 min-w-0 py-1.5 px-1 rounded-xl flex flex-col items-center justify-center gap-0.5 text-[10px] font-bold transition-colors ${
                    isActive
                      ? 'bg-[#234B24] text-white shadow-xs'
                      : 'text-[#4A5248] hover:text-[#234B24]'
                  }`}
                >
                  {item.icon}
                  <span className="truncate max-w-full">{item.label}</span>
                  {item.badge > 0 && (
                    <span
                      aria-hidden="true"
                      className="absolute top-1 right-2 w-2 h-2 rounded-full bg-[#F26B4B] ring-2 ring-[#F6F3EC]"
                    />
                  )}
                </button>
              );
            })}
          <button
            type="button"
            onClick={() => setMobileSidebarOpen(true)}
            aria-label="Buka semua menu admin"
            className="flex-1 min-w-0 py-1.5 px-1 rounded-xl flex flex-col items-center justify-center gap-0.5 text-[10px] font-bold text-[#234B24] hover:bg-[#234B24]/10 transition-colors"
          >
            <Menu className="w-4 h-4" aria-hidden="true" />
            <span>Menu</span>
          </button>
        </nav>
      </main>
    </div>
  );
};

export default App;
