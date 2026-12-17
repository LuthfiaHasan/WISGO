import { useEffect, useMemo, useState } from 'react';

const STORAGE_KEY = 'wisgo_admin_tab_seen_ids_v1';
const CHANGE_EVENT = 'wisgo:tab-seen-changed';
const MAX_IDS_PER_TAB = 300;

type SeenTabMap = Record<string, string[]>;

function readSeenMap(): SeenTabMap {
  if (typeof window === 'undefined') return {};
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return {};
    const parsed = JSON.parse(raw);
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return {};
    return parsed as SeenTabMap;
  } catch {
    return {};
  }
}

function writeSeenMap(next: SeenTabMap): void {
  if (typeof window === 'undefined') return;
  try {
    window.localStorage.setItem(STORAGE_KEY, JSON.stringify(next));
    window.dispatchEvent(new CustomEvent(CHANGE_EVENT));
  } catch {
    // Abaikan kuota/pembatasan storage
  }
}

/**
 * Tandai daftar ID item pada sebuah tab sebagai sudah dibaca/dilihat admin.
 */
export function markTabItemsSeen(tabKey: string, itemIds: string[]): void {
  const cleanIds = itemIds.filter((id) => typeof id === 'string' && id.trim().length > 0);
  if (cleanIds.length === 0) return;

  const currentMap = readSeenMap();
  const existing = Array.isArray(currentMap[tabKey]) ? currentMap[tabKey] : [];
  const existingSet = new Set(existing);

  let changed = false;
  for (const id of cleanIds) {
    if (!existingSet.has(id)) {
      existing.push(id);
      existingSet.add(id);
      changed = true;
    }
  }

  if (!changed) return;

  const trimmed =
    existing.length > MAX_IDS_PER_TAB
      ? existing.slice(existing.length - MAX_IDS_PER_TAB)
      : existing;

  writeSeenMap({
    ...currentMap,
    [tabKey]: trimmed,
  });
}

/**
 * Hook menghitung jumlah notifikasi/item terbaru yang BELUM dibaca pada suatu sub-tab.
 * - Saat tab sedang aktif (`isTabActive === true`), seluruh ID yang tampil langsung ditandai dibaca
 *   sehingga angka lencana menghilang (0).
 * - Saat item baru masuk (ID baru belum pernah dilihat), angka otomatis muncul sampai tab dibuka.
 */
export function useTabUnreadCount(
  tabKey: string,
  itemIds: string[],
  isTabActive: boolean
): number {
  const [version, setVersion] = useState(0);

  // Stabilkan dependensi array ID
  const idsSignature = useMemo(
    () =>
      itemIds
        .filter((id) => typeof id === 'string' && id.trim().length > 0)
        .join('\u0001'),
    [itemIds]
  );

  useEffect(() => {
    if (typeof window === 'undefined') return;
    const bump = () => setVersion((v) => v + 1);
    const onStorage = (e: StorageEvent) => {
      if (e.key === STORAGE_KEY) bump();
    };
    window.addEventListener(CHANGE_EVENT, bump);
    window.addEventListener('storage', onStorage);
    return () => {
      window.removeEventListener(CHANGE_EVENT, bump);
      window.removeEventListener('storage', onStorage);
    };
  }, []);

  useEffect(() => {
    if (!isTabActive || !idsSignature) return;
    markTabItemsSeen(tabKey, idsSignature.split('\u0001'));
  }, [tabKey, idsSignature, isTabActive]);

  return useMemo(() => {
    void version;
    if (isTabActive || !idsSignature) return 0;
    const currentIds = idsSignature.split('\u0001');
    const seenList = readSeenMap()[tabKey];
    if (!Array.isArray(seenList) || seenList.length === 0) {
      return currentIds.length;
    }
    const seenSet = new Set(seenList);
    let unread = 0;
    for (const id of currentIds) {
      if (!seenSet.has(id)) unread += 1;
    }
    return unread;
  }, [tabKey, idsSignature, isTabActive, version]);
}
