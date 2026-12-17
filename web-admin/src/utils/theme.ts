import { useCallback, useEffect, useState } from 'react';

export type ColorSchemePreference = 'system' | 'light' | 'dark';
export type ResolvedColorScheme = 'light' | 'dark';

const STORAGE_KEY = 'color-scheme';
const THEME_CHANGE_EVENT = 'wisgo:color-scheme-change';

export function getSystemColorScheme(): ResolvedColorScheme {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') {
    return 'light';
  }
  return window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
}

export function getStoredColorScheme(): ColorSchemePreference {
  if (typeof window === 'undefined') return 'system';
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (raw === 'light' || raw === 'dark') return raw;
  } catch {
    // Ignore storage access errors (private mode / blocked storage)
  }
  return 'system';
}

export function resolveColorScheme(pref: ColorSchemePreference): ResolvedColorScheme {
  return pref === 'system' ? getSystemColorScheme() : pref;
}

export function applyColorSchemeToDocument(pref: ColorSchemePreference): ResolvedColorScheme {
  const resolved = resolveColorScheme(pref);
  if (typeof document !== 'undefined') {
    const metaContent = pref === 'system' ? 'light dark' : pref;
    const colorSchemeMeta = document.querySelector('meta[name="color-scheme"]');
    if (colorSchemeMeta) {
      colorSchemeMeta.setAttribute('content', metaContent);
    }
    document.documentElement.dataset.resolvedTheme = resolved;
    const themeColorMeta = document.querySelector('meta[name="theme-color"]');
    if (themeColorMeta) {
      themeColorMeta.setAttribute('content', resolved === 'dark' ? '#121916' : '#F6F3EC');
    }
  }
  return resolved;
}

export function setColorSchemePreference(pref: ColorSchemePreference): ResolvedColorScheme {
  if (typeof window !== 'undefined') {
    try {
      if (pref === 'system') {
        window.localStorage.removeItem(STORAGE_KEY);
      } else {
        window.localStorage.setItem(STORAGE_KEY, pref);
      }
    } catch {
      // Still apply to page even if persistence fails
    }
  }
  const resolved = applyColorSchemeToDocument(pref);
  if (typeof window !== 'undefined') {
    window.dispatchEvent(
      new CustomEvent(THEME_CHANGE_EVENT, { detail: { preference: pref, resolved } })
    );
  }
  return resolved;
}

/**
 * Toggle 2-state sesuai panduan Modern Web Guidance:
 * Membalik tema yang sedang terlihat; jika hasilnya sama dengan preferensi OS saat ini,
 * hapus override agar kembali mengikuti sistem secara otomatis.
 */
export function toggleTwoStateColorScheme(): {
  preference: ColorSchemePreference;
  resolved: ResolvedColorScheme;
} {
  const currentPref = getStoredColorScheme();
  const currentResolved = resolveColorScheme(currentPref);
  const target: ResolvedColorScheme = currentResolved === 'dark' ? 'light' : 'dark';
  const systemScheme = getSystemColorScheme();
  const nextPref: ColorSchemePreference = target === systemScheme ? 'system' : target;
  const resolved = setColorSchemePreference(nextPref);
  return { preference: nextPref, resolved };
}

export function useWisgoTheme() {
  const [preference, setPreferenceState] = useState<ColorSchemePreference>(() =>
    getStoredColorScheme()
  );
  const [systemScheme, setSystemScheme] = useState<ResolvedColorScheme>(() =>
    getSystemColorScheme()
  );

  const resolved: ResolvedColorScheme = preference === 'system' ? systemScheme : preference;

  useEffect(() => {
    applyColorSchemeToDocument(preference);
  }, [preference, systemScheme]);

  useEffect(() => {
    if (typeof window === 'undefined') return;

    const mediaQuery =
      typeof window.matchMedia === 'function'
        ? window.matchMedia('(prefers-color-scheme: dark)')
        : null;

    const handleMediaChange = (event: MediaQueryListEvent) => {
      const nextSys: ResolvedColorScheme = event.matches ? 'dark' : 'light';
      setSystemScheme(nextSys);
      // Penting: JANGAN hapus override tersimpan jika OS berubah menyamainya
      applyColorSchemeToDocument(getStoredColorScheme());
    };

    const handleStorage = (event: StorageEvent) => {
      if (event.key !== STORAGE_KEY && event.key !== null) return;
      const nextPref = getStoredColorScheme();
      setPreferenceState(nextPref);
      applyColorSchemeToDocument(nextPref);
    };

    const handleCustomEvent = () => {
      setPreferenceState(getStoredColorScheme());
    };

    mediaQuery?.addEventListener('change', handleMediaChange);
    window.addEventListener('storage', handleStorage);
    window.addEventListener(THEME_CHANGE_EVENT, handleCustomEvent);

    return () => {
      mediaQuery?.removeEventListener('change', handleMediaChange);
      window.removeEventListener('storage', handleStorage);
      window.removeEventListener(THEME_CHANGE_EVENT, handleCustomEvent);
    };
  }, []);

  const setPreference = useCallback((next: ColorSchemePreference) => {
    setPreferenceState(next);
    setColorSchemePreference(next);
  }, []);

  const toggle = useCallback(() => {
    const res = toggleTwoStateColorScheme();
    setPreferenceState(res.preference);
  }, []);

  return {
    preference,
    resolved,
    systemScheme,
    isDark: resolved === 'dark',
    setPreference,
    toggle,
  };
}
