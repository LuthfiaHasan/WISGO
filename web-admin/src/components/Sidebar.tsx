import React, { useEffect, useId, useRef, useState } from 'react';
import {
  Compass,
  Camera,
  Radio,
  Users,
  BarChart3,
  LogOut,
  MonitorOff,
  Trophy,
  Globe,
  PanelLeftClose,
  PanelLeftOpen,
  X,
  ExternalLink,
  ChevronsUpDown,
} from 'lucide-react';
import { AdminAuthResponse } from '../types/contract';
import { AdminMenuKey, canAccessAdminMenu } from '../utils/rbac';
import { ThemePreferenceSegmented } from './ThemeToggle';

export type { AdminMenuKey };

interface SidebarProps {
  activeMenu: AdminMenuKey;
  onSelectMenu: (menu: AdminMenuKey) => void;
  session: AdminAuthResponse;
  backendOnline: boolean;
  totalDestinations: number;
  totalTrips?: number;
  pendingDestAlerts?: number;
  pendingTripAlerts?: number;
  pendingChallengeAlerts?: number;
  activeEmergencyCount?: number;
  onOpenLandingPage?: () => void;
  onLogout: () => void;
  onLogoutAllDevices?: () => void;
  isMobileOpen?: boolean;
  onCloseMobile?: () => void;
}

interface NavItemConfig {
  key: AdminMenuKey;
  label: string;
  alertCount?: number;
  alertSeverity?: 'emergency' | 'pending';
  icon: React.ReactNode;
}

interface NavGroupConfig {
  id: string;
  title: string;
  items: NavItemConfig[];
}

export const Sidebar: React.FC<SidebarProps> = ({
  activeMenu,
  onSelectMenu,
  session,
  pendingDestAlerts = 0,
  pendingTripAlerts = 0,
  pendingChallengeAlerts = 0,
  activeEmergencyCount = 0,
  onOpenLandingPage,
  onLogout,
  onLogoutAllDevices,
  isMobileOpen = false,
  onCloseMobile,
}) => {
  const [isCollapsed, setIsCollapsed] = useState<boolean>(() => {
    try {
      return localStorage.getItem('wisgo_sidebar_collapsed') === 'true';
    } catch {
      return false;
    }
  });
  const [accountMenuOpen, setAccountMenuOpen] = useState<boolean>(false);
  const accountMenuContainerRef = useRef<HTMLDivElement>(null);
  const accountTriggerRef = useRef<HTMLButtonElement>(null);
  const accountMenuId = useId();

  useEffect(() => {
    if (!accountMenuOpen) return;
    const handlePointerDown = (event: MouseEvent) => {
      if (
        accountMenuContainerRef.current &&
        !accountMenuContainerRef.current.contains(event.target as Node)
      ) {
        setAccountMenuOpen(false);
      }
    };
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        event.stopPropagation();
        setAccountMenuOpen(false);
        accountTriggerRef.current?.focus();
      }
    };
    document.addEventListener('mousedown', handlePointerDown);
    document.addEventListener('keydown', handleKeyDown);
    return () => {
      document.removeEventListener('mousedown', handlePointerDown);
      document.removeEventListener('keydown', handleKeyDown);
    };
  }, [accountMenuOpen]);

  const toggleCollapse = () => {
    setAccountMenuOpen(false);
    setIsCollapsed((prev) => {
      const next = !prev;
      try {
        localStorage.setItem('wisgo_sidebar_collapsed', String(next));
      } catch {
        // ignore
      }
      return next;
    });
  };

  // Struktur grup menu rapi + badge hanya untuk antrean/darurat aktif
  const navGroups: NavGroupConfig[] = [
    {
      id: 'content',
      title: 'Konten & Destinasi',
      items: [
        {
          key: 'destinations',
          label: 'Destinasi',
          alertCount: pendingDestAlerts > 0 ? pendingDestAlerts : undefined,
          alertSeverity: 'pending',
          icon: <Compass className="w-[17px] h-[17px] shrink-0" aria-hidden="true" />,
        },
        {
          key: 'cms_360',
          label: 'Panorama 360°',
          icon: <Camera className="w-[17px] h-[17px] shrink-0" aria-hidden="true" />,
        },
        {
          key: 'challenges',
          label: 'Challenge',
          alertCount: pendingChallengeAlerts > 0 ? pendingChallengeAlerts : undefined,
          alertSeverity: 'pending',
          icon: <Trophy className="w-[17px] h-[17px] shrink-0" aria-hidden="true" />,
        },
      ],
    },
    {
      id: 'operations',
      title: 'Operasional',
      items: [
        {
          key: 'command_center',
          label: 'Komando SOS',
          alertCount: activeEmergencyCount > 0 ? activeEmergencyCount : undefined,
          alertSeverity: 'emergency',
          icon: <Radio className="w-[17px] h-[17px] shrink-0" aria-hidden="true" />,
        },
        {
          key: 'trip_go',
          label: 'Trip Go',
          alertCount: pendingTripAlerts > 0 ? pendingTripAlerts : undefined,
          alertSeverity: 'pending',
          icon: <Users className="w-[17px] h-[17px] shrink-0" aria-hidden="true" />,
        },
      ],
    },
    {
      id: 'reports',
      title: 'Laporan',
      items: [
        {
          key: 'dispar_analytics',
          label: 'Analitik',
          icon: <BarChart3 className="w-[17px] h-[17px] shrink-0" aria-hidden="true" />,
        },
      ],
    },
  ];

  const visibleNavGroups = navGroups
    .map((group) => ({
      ...group,
      items: group.items.filter((item) => canAccessAdminMenu(session.user.role, item.key)),
    }))
    .filter((group) => group.items.length > 0);

  const rawName = session.user.full_name || 'Admin Dispar';
  const nameParts = rawName.split(/\s+[—–-]\s+/);
  const primaryName = nameParts[0] || rawName;
  const roleLabel =
    session.user.role === 'pokdarwis' ? 'Operator Pokdarwis' : 'Admin Pariwisata';
  const initials =
    primaryName
      .split(/\s+/)
      .slice(0, 2)
      .map((w) => w[0]?.toUpperCase() || '')
      .join('') || 'AD';

  const handleItemClick = (key: AdminMenuKey) => {
    onSelectMenu(key);
    onCloseMobile?.();
  };

  const formatAlertBadge = (count: number) => (count > 99 ? '99+' : String(count));

  const renderNavGroups = (collapsed: boolean) => (
    <div className={collapsed ? 'space-y-2.5' : 'space-y-4'}>
      {visibleNavGroups.map((group, groupIndex) => (
        <div key={group.id}>
          {!collapsed ? (
            <p className="px-3.5 pb-1.5 text-[10px] font-bold uppercase tracking-[0.09em] text-white/45">
              {group.title}
            </p>
          ) : groupIndex > 0 ? (
            <hr aria-hidden="true" className="border-white/10 mx-2 mb-2.5" />
          ) : null}

          <ul className="space-y-1">
            {group.items.map((item) => {
              const isActive = activeMenu === item.key;
              const hasAlert = Boolean(item.alertCount && item.alertCount > 0);
              const isEmergency = item.alertSeverity === 'emergency';

              return (
                <li key={item.key} className="relative group">
                  <button
                    type="button"
                    aria-current={isActive ? 'page' : undefined}
                    onClick={() => handleItemClick(item.key)}
                    className={`relative w-full text-left rounded-xl transition-[background-color,color,box-shadow,transform] duration-200 active:scale-[0.98] flex items-center min-h-[40px] text-[12.5px] ${
                      collapsed
                        ? 'justify-center p-2.5'
                        : 'justify-between pl-4 pr-3 py-2 gap-2.5'
                    } ${
                      isActive
                        ? 'bg-white/[0.14] backdrop-blur-md text-white font-bold shadow-[inset_0_1px_0_rgba(255,255,255,0.16),0_6px_16px_rgba(10,24,11,0.22)]'
                        : 'text-white/75 font-medium hover:text-white hover:bg-white/[0.08]'
                    }`}
                  >
                    {/* Bar Penanda Vertikal di Ujung Kiri untuk Item Aktif */}
                    {isActive && (
                      <span
                        aria-hidden="true"
                        className={`wisgo-nav-indicator absolute left-1 top-1/2 -translate-y-1/2 rounded-full bg-[#A7F3D0] shadow-[0_0_10px_rgba(167,243,208,0.75)] ${
                          collapsed ? 'w-[3px] h-5' : 'w-[3.5px] h-5'
                        }`}
                      />
                    )}

                    <div
                      className={`flex items-center min-w-0 ${
                        collapsed ? 'justify-center' : 'gap-2.5 flex-1'
                      }`}
                    >
                      <span
                        className={`shrink-0 transition-[color,transform] duration-200 group-hover:scale-110 ${
                          isActive
                            ? 'text-[#A7F3D0]'
                            : 'text-white/60 group-hover:text-white/95'
                        }`}
                      >
                        {item.icon}
                      </span>
                      {!collapsed && (
                        <span className="truncate whitespace-nowrap tracking-[-0.01em]">
                          {item.label}
                        </span>
                      )}
                    </div>

                    {!collapsed && hasAlert && item.alertCount !== undefined && (
                      <span
                        aria-label={`${item.alertCount} ${isEmergency ? 'darurat aktif' : 'menunggu tinjauan'}`}
                        className={`inline-flex items-center justify-center gap-1 min-w-[20px] h-5 px-1.5 rounded-full text-[10px] font-bold tabular-nums leading-none shrink-0 ${
                          isEmergency
                            ? 'bg-[#F26B4B]/22 text-[#FFD6CA] ring-1 ring-inset ring-[#F26B4B]/45'
                            : 'bg-[#FDE68A]/16 text-[#FDE68A] ring-1 ring-inset ring-[#FDE68A]/30'
                        }`}
                      >
                        {isEmergency && (
                          <span
                            aria-hidden="true"
                            className="w-1.5 h-1.5 rounded-full bg-[#FF8C70] shrink-0"
                          />
                        )}
                        <span>{formatAlertBadge(item.alertCount)}</span>
                      </span>
                    )}

                    {collapsed && hasAlert && (
                      <span
                        aria-hidden="true"
                        className={`absolute top-1.5 right-1.5 w-2 h-2 rounded-full ring-2 ring-[#234B24] ${
                          isEmergency ? 'bg-[#F26B4B]' : 'bg-[#FDE68A]'
                        }`}
                      />
                    )}
                  </button>

                  {collapsed && (
                    <div
                      role="tooltip"
                      className="opacity-0 translate-x-1 group-hover:opacity-100 group-hover:translate-x-0 group-focus-within:opacity-100 group-focus-within:translate-x-0 pointer-events-none absolute left-full top-1/2 -translate-y-1/2 ml-2.5 z-50 px-2.5 py-1.5 rounded-lg bg-[#1B1F1A] text-white text-[11px] font-bold whitespace-nowrap shadow-xl border border-white/10 transition-[opacity,transform] duration-150"
                    >
                      {item.label}
                      {hasAlert && item.alertCount ? ` (${item.alertCount})` : ''}
                    </div>
                  )}
                </li>
              );
            })}
          </ul>
        </div>
      ))}
    </div>
  );

  return (
    <>
      <aside
        aria-label="Navigasi Utama WISGO Admin"
        className={`relative hidden lg:flex flex-col justify-between shrink-0 h-screen sticky top-0 z-30 bg-gradient-to-b from-[#2A5A2C] via-[#234B24] to-[#173318] text-[#F6F3EC] border-r border-black/15 shadow-[4px_0_24px_rgba(19,43,20,0.14)] no-print transition-[width] duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] select-none ${
          isCollapsed ? 'w-[72px]' : 'w-60'
        }`}
      >
        {/* Ambient radial highlight halus agar sidebar tampak modern & berdimensi */}
        <div
          aria-hidden="true"
          className="pointer-events-none absolute inset-0 overflow-hidden"
        >
          <div className="absolute -top-16 -left-16 w-48 h-48 rounded-full bg-[#A7F3D0]/[0.08] blur-2xl" />
          <div className="absolute bottom-12 -right-12 w-36 h-36 rounded-full bg-[#B5892B]/[0.07] blur-2xl" />
        </div>
        <div className="relative z-10 flex flex-col min-h-0 flex-1">
          <div
            className={`border-b border-white/10 shrink-0 flex items-center justify-between transition-[padding] duration-200 ${
              isCollapsed ? 'p-3 flex-col gap-2' : 'px-4 py-3.5'
            }`}
          >
            <div className="group flex items-center gap-2.5 min-w-0">
              <div className="wisgo-logo-emblem w-8 h-8 rounded-xl bg-[#F6F3EC] p-1.5 flex items-center justify-center shrink-0 shadow-sm">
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
              {!isCollapsed && (
                <div className="min-w-0 flex-1">
                  <span className="font-extrabold text-sm tracking-tight text-white block truncate leading-none">
                    WISGO
                  </span>
                  <span className="text-[10px] text-white/60 font-semibold tracking-wider uppercase block mt-0.5">
                    Admin Portal
                  </span>
                </div>
              )}
            </div>

            <button
              type="button"
              onClick={toggleCollapse}
              title={isCollapsed ? 'Buka Sidebar' : 'Lipat Sidebar'}
              className="p-1.5 rounded-lg text-white/65 hover:text-white hover:bg-white/10 transition-colors shrink-0"
              aria-label={isCollapsed ? 'Buka navigasi sidebar' : 'Lipat navigasi sidebar'}
            >
              {isCollapsed ? (
                <PanelLeftOpen className="w-4 h-4" aria-hidden="true" />
              ) : (
                <PanelLeftClose className="w-4 h-4" aria-hidden="true" />
              )}
            </button>
          </div>

          <nav
            aria-label="Menu Utama"
            className={`flex-1 px-3 py-4 space-y-4 ${
              isCollapsed
                ? 'overflow-visible'
                : 'overflow-y-auto overscroll-contain sidebar-scroll'
            }`}
          >
            {renderNavGroups(isCollapsed)}

            {onOpenLandingPage && (
              <div className="pt-3.5 border-t border-white/10">
                <div className="relative group">
                  <button
                    type="button"
                    onClick={onOpenLandingPage}
                    className={`w-full text-left rounded-xl text-white/75 hover:text-white hover:bg-white/[0.07] transition-colors flex items-center min-h-[38px] text-[12.5px] font-medium ${
                      isCollapsed ? 'justify-center p-2' : 'justify-between px-3.5 py-2 gap-2.5'
                    }`}
                  >
                    <span className="flex items-center gap-2.5 min-w-0">
                      <Globe className="w-[17px] h-[17px] shrink-0 text-[#A7F3D0]" aria-hidden="true" />
                      {!isCollapsed && <span className="truncate">Beranda Publik</span>}
                    </span>
                    {!isCollapsed && (
                      <ExternalLink
                        className="w-3.5 h-3.5 shrink-0 text-white/40 group-hover:text-white/75 transition-colors"
                        aria-hidden="true"
                      />
                    )}
                  </button>
                  {isCollapsed && (
                    <div
                      role="tooltip"
                      className="opacity-0 translate-x-1 group-hover:opacity-100 group-hover:translate-x-0 group-focus-within:opacity-100 group-focus-within:translate-x-0 pointer-events-none absolute left-full top-1/2 -translate-y-1/2 ml-2.5 z-50 px-2.5 py-1.5 rounded-lg bg-[#1B1F1A] text-white text-[11px] font-bold whitespace-nowrap shadow-xl border border-white/10 transition-[opacity,transform] duration-150"
                    >
                      Beranda Publik
                    </div>
                  )}
                </div>
              </div>
            )}
          </nav>
        </div>

        <div
          ref={accountMenuContainerRef}
          className="relative z-10 p-3 border-t border-white/10 shrink-0"
        >
          {accountMenuOpen && (
            <div
              id={accountMenuId}
              role="menu"
              aria-label="Opsi Akun Administrator"
              className={`absolute z-50 rounded-2xl bg-[#182B19] border border-white/15 shadow-2xl p-1.5 text-left ${
                isCollapsed
                  ? 'wisgo-popover-enter bottom-3 left-full ml-2.5 w-60'
                  : 'wisgo-popover-up bottom-full left-3 right-3 mb-2'
              }`}
            >
              <div className="px-2.5 py-2 border-b border-white/10 mb-1">
                <p className="text-xs font-bold text-white truncate">{primaryName}</p>
                <p className="text-[10.5px] text-white/60 truncate mt-0.5">
                  {session.user.email || roleLabel}
                </p>
              </div>
              <ThemePreferenceSegmented />
              <hr aria-hidden="true" className="my-1 border-white/10" />
              <button
                type="button"
                role="menuitem"
                onClick={() => {
                  setAccountMenuOpen(false);
                  onLogout();
                }}
                className="w-full px-2.5 py-2 rounded-xl text-left text-xs font-semibold text-white/90 hover:text-white hover:bg-white/10 flex items-center gap-2 transition-colors"
              >
                <LogOut className="w-3.5 h-3.5 shrink-0 text-white/75" aria-hidden="true" />
                <span>Keluar dari Perangkat Ini</span>
              </button>
              {onLogoutAllDevices && (
                <>
                  <hr aria-hidden="true" className="my-1 border-white/10" />
                  <button
                    type="button"
                    role="menuitem"
                    onClick={() => {
                      setAccountMenuOpen(false);
                      onLogoutAllDevices();
                    }}
                    className="w-full px-2.5 py-2 rounded-xl text-left text-xs font-semibold text-[#FCA5A5] hover:text-white hover:bg-[#F26B4B]/25 flex items-center gap-2 transition-colors"
                  >
                    <MonitorOff className="w-3.5 h-3.5 shrink-0" aria-hidden="true" />
                    <span>Keluar Semua Perangkat</span>
                  </button>
                </>
              )}
            </div>
          )}

          <button
            ref={accountTriggerRef}
            type="button"
            aria-haspopup="menu"
            aria-expanded={accountMenuOpen}
            aria-controls={accountMenuOpen ? accountMenuId : undefined}
            aria-label={`Menu akun ${primaryName}`}
            onClick={() => setAccountMenuOpen((prev) => !prev)}
            className={`w-full rounded-xl bg-black/15 hover:bg-black/25 border border-white/[0.08] transition-colors flex items-center ${
              isCollapsed ? 'justify-center p-2' : 'justify-between gap-2.5 p-2.5 text-left'
            }`}
          >
            <div className={`flex items-center min-w-0 ${isCollapsed ? '' : 'gap-2.5 flex-1'}`}>
              <div className="w-8 h-8 rounded-full bg-[#EAB308] text-[#1B1F1A] text-[11px] font-extrabold flex items-center justify-center shrink-0 shadow-xs">
                {initials}
              </div>
              {!isCollapsed && (
                <div className="min-w-0 flex-1">
                  <span
                    title={primaryName}
                    className="text-[11.5px] font-bold text-white block leading-tight truncate"
                  >
                    {primaryName}
                  </span>
                  <span className="text-[10px] text-white/65 block leading-tight truncate mt-0.5">
                    {roleLabel}
                  </span>
                </div>
              )}
            </div>
            {!isCollapsed && (
              <ChevronsUpDown
                className="w-3.5 h-3.5 shrink-0 text-white/55"
                aria-hidden="true"
              />
            )}
          </button>
        </div>
      </aside>

      {isMobileOpen && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label="Menu Navigasi Mobile"
          className="fixed inset-0 z-50 lg:hidden"
        >
          <div
            className="wisgo-modal-backdrop fixed inset-0 bg-black/60 backdrop-blur-sm"
            onClick={onCloseMobile}
            aria-hidden="true"
          />

          <aside className="wisgo-drawer-left fixed inset-y-0 left-0 w-72 max-w-[85vw] bg-gradient-to-b from-[#2A5A2C] via-[#234B24] to-[#173318] text-[#F6F3EC] shadow-2xl flex flex-col justify-between z-10">
            <div className="flex flex-col min-h-0 flex-1">
              <div className="p-4 border-b border-white/10 flex items-center justify-between shrink-0">
                <div className="flex items-center gap-2.5">
                  <div className="w-8 h-8 rounded-xl bg-[#F6F3EC] p-1.5 flex items-center justify-center shrink-0 shadow-sm">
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
                  <div>
                    <span className="font-extrabold text-sm tracking-tight text-white block leading-none">
                      WISGO
                    </span>
                    <span className="text-[10px] text-white/60 font-semibold tracking-wider uppercase block mt-0.5">
                      Admin Portal
                    </span>
                  </div>
                </div>

                <button
                  type="button"
                  onClick={onCloseMobile}
                  className="p-1.5 rounded-lg text-white/70 hover:text-white hover:bg-white/10 transition-colors"
                  aria-label="Tutup menu navigasi"
                >
                  <X className="w-5 h-5" aria-hidden="true" />
                </button>
              </div>

              <nav className="flex-1 overflow-y-auto overscroll-contain px-3 py-4 space-y-4">
                {renderNavGroups(false)}

                {onOpenLandingPage && (
                  <div className="pt-3.5 border-t border-white/10">
                    <button
                      type="button"
                      onClick={() => {
                        onOpenLandingPage();
                        onCloseMobile?.();
                      }}
                      className="w-full text-left px-3.5 py-2.5 rounded-xl text-white/80 hover:text-white hover:bg-white/[0.07] text-[12.5px] font-medium flex items-center justify-between transition-colors"
                    >
                      <span className="flex items-center gap-2.5">
                        <Globe className="w-[17px] h-[17px] text-[#A7F3D0]" aria-hidden="true" />
                        <span>Beranda Publik</span>
                      </span>
                      <ExternalLink className="w-3.5 h-3.5 text-white/45" aria-hidden="true" />
                    </button>
                  </div>
                )}
              </nav>
            </div>

            <div className="p-4 border-t border-white/10 bg-black/15 shrink-0 space-y-2.5">
              <div className="flex items-center justify-between gap-3">
                <div className="min-w-0 flex-1">
                  <span className="text-xs font-bold text-white block truncate leading-none">
                    {session.user.full_name || 'Admin Otoritas'}
                  </span>
                  <span className="text-[10px] text-white/60 block truncate mt-1">
                    {session.user.email}
                  </span>
                </div>
                <button
                  type="button"
                  onClick={() => {
                    onLogout();
                    onCloseMobile?.();
                  }}
                  className="px-3 py-2 rounded-xl bg-white/10 hover:bg-white/20 text-white text-xs font-bold flex items-center gap-1.5 transition-colors"
                  title="Keluar"
                >
                  <LogOut className="w-3.5 h-3.5" aria-hidden="true" />
                  <span>Keluar</span>
                </button>
              </div>
              {onLogoutAllDevices && (
                <button
                  type="button"
                  onClick={() => {
                    onCloseMobile?.();
                    onLogoutAllDevices();
                  }}
                  className="w-full px-3 py-2 rounded-xl bg-[#F26B4B]/20 hover:bg-[#F26B4B]/30 border border-[#F26B4B]/35 text-xs font-semibold text-[#FFD6CA] flex items-center justify-center gap-2 transition-colors"
                >
                  <MonitorOff className="w-3.5 h-3.5" aria-hidden="true" />
                  <span>Keluar Semua Perangkat</span>
                </button>
              )}
            </div>
          </aside>
        </div>
      )}
    </>
  );
};
