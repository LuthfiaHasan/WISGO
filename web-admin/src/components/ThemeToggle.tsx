import React from 'react';
import { Monitor, Moon, Sun } from 'lucide-react';
import { ColorSchemePreference, useWisgoTheme } from '../utils/theme';

interface ThemeToggleButtonProps {
  variant?: 'header' | 'ghost' | 'glass';
  showLabel?: boolean;
  className?: string;
}

/**
 * Tombol ringkas 2-state untuk bar header (Admin, Beranda Publik, Login).
 * Membalik tampilan saat ini dan otomatis kembali ke mode Sistem jika cocok dengan OS.
 */
export const ThemeToggleButton: React.FC<ThemeToggleButtonProps> = ({
  variant = 'header',
  showLabel = false,
  className = '',
}) => {
  const { isDark, toggle } = useWisgoTheme();
  const nextActionLabel = isDark ? 'Aktifkan tema terang' : 'Aktifkan tema gelap';

  const variantClasses =
    variant === 'glass'
      ? 'bg-black/30 hover:bg-black/45 border-white/15 text-white'
      : variant === 'ghost'
        ? 'bg-transparent hover:bg-[#234B24]/10 border-transparent text-[#234B24]'
        : 'bg-white/90 hover:bg-white border-[#234B24]/12 text-[#234B24]';

  return (
    <button
      type="button"
      onClick={toggle}
      aria-label={nextActionLabel}
      aria-pressed={isDark}
      title={nextActionLabel}
      className={`group wisgo-press inline-flex items-center justify-center gap-1.5 h-9 px-2.5 rounded-xl border text-[11px] font-bold shrink-0 ${variantClasses} ${className}`}
    >
      {isDark ? (
        <Sun className="w-3.5 h-3.5 text-[#FDE68A] transition-transform duration-300 group-hover:rotate-45" aria-hidden="true" />
      ) : (
        <Moon className="w-3.5 h-3.5 transition-transform duration-300 group-hover:-rotate-12" aria-hidden="true" />
      )}
      {showLabel && <span>{isDark ? 'Terang' : 'Gelap'}</span>}
    </button>
  );
};

/**
 * Pemilih 3-state (Sistem / Terang / Gelap) untuk permukaan pengaturan seperti menu akun Sidebar.
 */
export const ThemePreferenceSegmented: React.FC = () => {
  const { preference, systemScheme, setPreference } = useWisgoTheme();

  const options: Array<{
    key: ColorSchemePreference;
    label: string;
    title: string;
    icon: React.ReactNode;
  }> = [
    {
      key: 'system',
      label: 'Sistem',
      title: `Ikuti sistem (saat ini ${systemScheme === 'dark' ? 'gelap' : 'terang'})`,
      icon: <Monitor className="w-3 h-3" aria-hidden="true" />,
    },
    {
      key: 'light',
      label: 'Terang',
      title: 'Tema Terang',
      icon: <Sun className="w-3 h-3" aria-hidden="true" />,
    },
    {
      key: 'dark',
      label: 'Gelap',
      title: 'Tema Gelap',
      icon: <Moon className="w-3 h-3" aria-hidden="true" />,
    },
  ];

  return (
    <div className="px-2 py-1.5 space-y-1.5">
      <div className="flex items-center justify-between text-[10px] font-bold uppercase tracking-wider text-white/55 px-0.5">
        <span>Tema Tampilan</span>
        <span className="normal-case font-medium text-white/45">
          {preference === 'system'
            ? `Sistem (${systemScheme === 'dark' ? 'Gelap' : 'Terang'})`
            : preference === 'dark'
              ? 'Gelap'
              : 'Terang'}
        </span>
      </div>
      <div
        role="group"
        aria-label="Pilih tema tampilan"
        className="grid grid-cols-3 gap-1 p-1 rounded-xl bg-black/25 border border-white/10"
      >
        {options.map((opt) => {
          const active = preference === opt.key;
          return (
            <button
              key={opt.key}
              type="button"
              onClick={() => setPreference(opt.key)}
              aria-pressed={active}
              title={opt.title}
              className={`wisgo-press py-1.5 px-1 rounded-lg text-[10.5px] font-bold inline-flex items-center justify-center gap-1 ${
                active
                  ? 'bg-[#A7F3D0] text-[#142618] shadow-xs'
                  : 'text-white/70 hover:text-white hover:bg-white/10'
              }`}
            >
              {opt.icon}
              <span>{opt.label}</span>
            </button>
          );
        })}
      </div>
    </div>
  );
};

