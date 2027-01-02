import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  AlertTriangle,
  Compass,
  Search,
  MapPin,
  Sparkles,
  Plus,
  RefreshCw,
  Edit3,
  Trash2,
  Eye,
  ArrowUpDown,
  ArrowUp,
  ArrowDown,
  X,
  MessageSquare,
  Link2,
  ExternalLink,
  LocateFixed,
  FolderKanban,
  Award,
  Bell,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  Layers,
  Radar,
  Image as ImageIcon,
} from 'lucide-react';
import {
  Category,
  Destination,
  DestinationOperationalStatus,
  DestinationTip,
  DestinationTrail,
} from '../types/contract';
import {
  DEFAULT_NOTIFY_RADIUS_KM,
  SaveDestinationOptions,
  deleteSubmissionDestinationAdmin,
  fetchAdminCategoriesWithBridge,
  fetchDiscoveryRadiusSetting,
  resolveGoogleMapsUrl,
  updateSubmissionDestinationAdmin,
} from '../services/api';
import { DiscoveryRadiusControl } from '../components/DiscoveryRadiusControl';
import {
  CANONICAL_TREKKING_LEVELS,
  CELLULAR_SIGNAL_OPTIONS,
  DEFAULT_CHECKIN_RADIUS_M,
  OFFLINE_MAP_RADIUS_PRESETS,
  SUMBAR_REGENCIES,
  getCategorySvgPath,
  getRecommendedPointsForDifficulty,
  inferDefaultRequiresTrekking,
  inferDifficultyFromTrekking,
  normalizeCanonicalTrekkingLevel,
  normalizeCellularSignal,
  normalizeGuideNeed,
  parseFacilitiesListFromText,
  resolveSafeCategoryIconUrl,
  summarizeFacilitiesList,
  toDestinationSlug,
} from '../data/mockDestinations';
import {
  CategoriesRepo,
  DestinationReportsRepo,
  DestinationTrailsRepo,
  NewTourRepo,
  NotifikasiRepo,
} from '../services/dbRepository';
import { TabCountBadge } from '../components/ui/StatusBadge';
import { SearchableSelect } from '../components/ui/SearchableSelect';
import { useTabUnreadCount } from '../utils/tabUnread';
import { CategoryManagerModal } from '../components/CategoryManagerModal';
import { DestinationReportsSubTab } from '../components/DestinationReportsSubTab';
import { DestinationTrailsSubTab } from '../components/DestinationTrailsSubTab';
import {
  getDefaultIconKeyForCategory,
  resolveDestinationIconItem,
} from '../data/destinationIcons';
import { MultiImageGalleryUploader } from '../components/MultiImageGalleryUploader';
import { MinangDictionarySubTab } from '../components/MinangDictionarySubTab';
import { UgcSubmissionsSubTab } from '../components/UgcSubmissionsSubTab';
import { TouristReviewsSubTab } from '../components/TouristReviewsSubTab';
import { DestinationSubTabTarget } from '../components/AdminNotificationBell';
import { DestinationDetailModal } from '../components/destinations/DestinationDetailModal';
import { DestinationDeleteDialog } from '../components/destinations/DestinationDeleteDialog';

interface DestinationsPageProps {
  destinations: Destination[];
  backendOnline: boolean;
  loading: boolean;
  onRefresh: () => void;
  onSaveDestination: (
    dest: Destination,
    toastMessage: string,
    opts?: SaveDestinationOptions
  ) => Promise<void> | void;
  onDeleteDestination: (
    dest: Destination,
    toastMessage: string
  ) => Promise<void> | void;
  showToast?: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
  subTabRequest?: { tab: DestinationSubTabTarget; seq: number } | null;
  livePendingSubmissionsCount?: number;
  livePendingClosureCount?: number;
  livePendingSubmissionIds?: string[];
  livePendingClosureIds?: string[];
  canDelete?: boolean;
  onInboxChanged?: () => void;
}

type SortColumn = 'name' | 'city_regency' | 'checkin_radius' | 'checkin_points' | 'updated_at';
type SortDirection = 'ascending' | 'descending';
type EditorTabKey = 'A' | 'B' | 'C';

// 6 Opsi Multi-Pilih Akses Kendaraan (Sinkron 1:1 dengan Mobile usul_destinasi_sheet.dart commit 1dc58b0)
const MOBILE_VEHICLE_ACCESS_OPTIONS = [
  'Motor',
  'Mobil Pribadi',
  'Minibus / HiAce',
  'Bus Pariwisata',
  'Jalan Kaki',
  'Perahu / Boat',
] as const;

function parseVehicleAccessTokens(raw?: string): string[] {
  const trimmed = (raw || '').trim();
  if (!trimmed) return [];
  const lower = trimmed.toLowerCase();
  if (lower === 'mobil ok') return ['Motor', 'Mobil Pribadi', 'Minibus / HiAce'];
  if (lower === 'hanya motor') return ['Motor'];
  return trimmed
    .split(',')
    .map((part) => part.trim())
    .filter(Boolean);
}

const collator = new Intl.Collator('id', {
  numeric: true,
  sensitivity: 'base',
});

export type DestinationsSubTab =
  | 'directory'
  | 'trails'
  | 'minang_dictionary'
  | 'ugc_submissions'
  | 'reviews_moderation'
  | 'closure_reports';

export const DestinationsPage: React.FC<DestinationsPageProps> = ({
  destinations,
  backendOnline,
  loading,
  onRefresh,
  onSaveDestination,
  onDeleteDestination,
  showToast = () => { },
  subTabRequest,
  livePendingSubmissionsCount,
  livePendingClosureCount,
  livePendingSubmissionIds,
  livePendingClosureIds,
  canDelete = true,
  onInboxChanged,
}) => {
  const [activeSubTab, setActiveSubTab] = useState<DestinationsSubTab>('directory');
  const [searchQuery, setSearchQuery] = useState('');
  const [selectedRegency, setSelectedRegency] = useState<string>('Semua Kab/Kota');
  const [selectedCategory, setSelectedCategory] = useState<string>('Semua Kategori');

  const [sortCol, setSortCol] = useState<SortColumn>('name');
  const [sortDir, setSortDir] = useState<SortDirection>('ascending');
  const [sortAnnouncement, setSortAnnouncement] = useState<string>('');
  const [currentPage, setCurrentPage] = useState<number>(1);
  const [pageSize, setPageSize] = useState<number>(10);

  const [editingDest, setEditingDest] = useState<Destination | null>(null);
  const [latDraft, setLatDraft] = useState<string>('');
  const [lngDraft, setLngDraft] = useState<string>('');
  const [pointsDraft, setPointsDraft] = useState<string>('50');
  const [radiusDraft, setRadiusDraft] = useState<string>(String(DEFAULT_CHECKIN_RADIUS_M));
  const [isNewDest, setIsNewDest] = useState<boolean>(false);

  useEffect(() => {
    if (!editingDest) return;
    setLatDraft((prev) =>
      prev.trim() !== '' && Number(prev) === editingDest.latitude
        ? prev
        : String(editingDest.latitude)
    );
    setLngDraft((prev) =>
      prev.trim() !== '' && Number(prev) === editingDest.longitude
        ? prev
        : String(editingDest.longitude)
    );
  }, [editingDest?.id, editingDest?.latitude, editingDest?.longitude]);

  useEffect(() => {
    if (!editingDest) return;
    const pts = editingDest.checkin_points ?? 50;
    const rad = editingDest.checkin_radius_m ?? DEFAULT_CHECKIN_RADIUS_M;
    setPointsDraft((prev) => (prev.trim() !== '' && Number(prev) === pts ? prev : String(pts)));
    setRadiusDraft((prev) => (prev.trim() !== '' && Number(prev) === rad ? prev : String(rad)));
  }, [editingDest?.id, editingDest?.checkin_points, editingDest?.checkin_radius_m]);
  const [notifyNearby, setNotifyNearby] = useState<boolean>(true);
  const [notifyRadiusKm, setNotifyRadiusKm] = useState<number>(
    DEFAULT_NOTIFY_RADIUS_KM
  );
  const [showRadiusPopover, setShowRadiusPopover] = useState<boolean>(false);
  const radiusPopoverRef = useRef<HTMLDivElement>(null);
  const radiusTriggerRef = useRef<HTMLButtonElement>(null);
  const [editorTab, setEditorTab] = useState<EditorTabKey>('A');
  const [editorError, setEditorError] = useState<string>('');
  const [fieldErrors, setFieldErrors] = useState<Record<string, string>>({});
  const clearFieldError = (key: string) => {
    setFieldErrors((prev) => {
      if (!prev[key]) return prev;
      const next = { ...prev };
      delete next[key];
      return next;
    });
  };
  const focusEditorField = (tab: EditorTabKey, elementId: string) => {
    setEditorTab(tab);
    window.requestAnimationFrame(() => {
      window.setTimeout(() => {
        const el = document.getElementById(elementId);
        if (el) {
          el.scrollIntoView({ behavior: 'smooth', block: 'center' });
          if (typeof (el as HTMLElement).focus === 'function') {
            (el as HTMLElement).focus({ preventScroll: true });
          }
        }
      }, 60);
    });
  };
  const [isSaving, setIsSaving] = useState<boolean>(false);
  const [mapsPasteInput, setMapsPasteInput] = useState<string>('');
  const [mapsPasteStatus, setMapsPasteStatus] = useState<{
    type: 'success' | 'warning' | 'error';
    text: string;
  } | null>(null);
  const [resolvingMapsUrl, setResolvingMapsUrl] = useState<boolean>(false);
  const [locatingGps, setLocatingGps] = useState<boolean>(false);
  const [viewingDest, setViewingDest] = useState<Destination | null>(null);
  const [viewingOrigin, setViewingOrigin] = useState<'directory' | 'submission'>('directory');
  const [deletingDest, setDeletingDest] = useState<Destination | null>(null);
  const [editingOrigin, setEditingOrigin] = useState<'directory' | 'submission'>('directory');
  const [deletingOrigin, setDeletingOrigin] = useState<'directory' | 'submission'>('directory');
  const [isDeleting, setIsDeleting] = useState<boolean>(false);
  const [submissionsRefreshTick, setSubmissionsRefreshTick] = useState<number>(0);
  const [destCategories, setDestCategories] = useState<Category[]>(() =>
    CategoriesRepo.getByModule('destination')
  );
  const [masterFacilities, setMasterFacilities] = useState<Category[]>(() =>
    CategoriesRepo.getByModule('facility')
  );
  const [showCategoryModal, setShowCategoryModal] = useState<boolean>(false);
  const [categoryModalTab, setCategoryModalTab] = useState<'destination' | 'facility'>('destination');
  const [trailsList, setTrailsList] = useState<DestinationTrail[]>(() =>
    DestinationTrailsRepo.getAll()
  );
  const [sendNewPopupNotif, setSendNewPopupNotif] = useState<boolean>(true);
  const [notifScope, setNotifScope] = useState<'province' | 'radius'>('province');
  const [notifRadiusKm, setNotifRadiusKm] = useState<number>(50);
  const NEW_HIGHLIGHT_DAYS = 14;
  const isDestinationNewActive = (dest: Destination): boolean => {
    if (!dest.is_new_highlight) return false;
    if (!dest.new_until) return true;
    const expiry = new Date(dest.new_until).getTime();
    return Number.isFinite(expiry) ? expiry > Date.now() : true;
  };
  const getRemainingNewDays = (dest: Destination): number | null => {
    if (!dest.is_new_highlight || !dest.new_until) return null;
    const diffMs = new Date(dest.new_until).getTime() - Date.now();
    if (!Number.isFinite(diffMs) || diffMs <= 0) return 0;
    return Math.ceil(diffMs / (24 * 60 * 60 * 1000));
  };
  const localPendingClosureIds = useMemo(
    () =>
      DestinationReportsRepo.getAll()
        .filter((r) => r.status === 'pending' || r.status === 'PENDING_REVIEW')
        .map((r) => r.id),
    [destinations, activeSubTab]
  );
  const effectivePendingClosureIds = useMemo(
    () =>
      Array.isArray(livePendingClosureIds)
        ? livePendingClosureIds
        : localPendingClosureIds,
    [livePendingClosureIds, localPendingClosureIds]
  );
  const effectivePendingSubmissionIds = useMemo(() => {
    if (Array.isArray(livePendingSubmissionIds)) return livePendingSubmissionIds;
    if (typeof livePendingSubmissionsCount === 'number' && livePendingSubmissionsCount > 0) {
      return Array.from({ length: livePendingSubmissionsCount }, (_, i) => `pending-sub-${i}`);
    }
    return [];
  }, [livePendingSubmissionIds, livePendingSubmissionsCount]);

  // Lencana angka sub-tab hanya muncul untuk notifikasi terbaru yang belum dibaca
  const unreadSubmissionsCount = useTabUnreadCount(
    'dest:ugc_submissions',
    effectivePendingSubmissionIds,
    activeSubTab === 'ugc_submissions'
  );
  const unreadClosureCount = useTabUnreadCount(
    'dest:closure_reports',
    effectivePendingClosureIds,
    activeSubTab === 'closure_reports'
  );
  const pendingClosureCount =
    typeof livePendingClosureCount === 'number'
      ? livePendingClosureCount
      : localPendingClosureIds.length;
  const pendingSubmissionsCount =
    typeof livePendingSubmissionsCount === 'number' ? livePendingSubmissionsCount : 0;

  useEffect(() => {
    if (!subTabRequest) return;
    setActiveSubTab(subTabRequest.tab);
  }, [subTabRequest]);

  const resolveCategoryIcon = (categoryId?: string, categoryName?: string): string => {
    const matched = destCategories.find(
      (c) =>
        (categoryId && c.id === categoryId) ||
        (categoryName && c.name.toLowerCase() === categoryName.trim().toLowerCase())
    );
    return resolveSafeCategoryIconUrl(matched?.icon_url, categoryName || matched?.name);
  };

  const activeDestCategories = useMemo(
    () => destCategories.filter((c) => c.is_active !== false),
    [destCategories]
  );

  const resolveCategoryRecord = (categoryId?: string, categoryName?: string): Category | undefined => {
    return destCategories.find(
      (c) =>
        (categoryId && c.id === categoryId) ||
        (categoryName && c.name.toLowerCase() === categoryName.trim().toLowerCase())
    );
  };

  const resolveCategoryRequiresTrekking = (categoryId?: string, categoryName?: string): boolean => {
    const matched = resolveCategoryRecord(categoryId, categoryName);
    if (matched && typeof matched.requires_trekking === 'boolean') {
      return matched.requires_trekking;
    }
    return inferDefaultRequiresTrekking(categoryName || matched?.name || matched?.slug);
  };

  const renderPointsBadge = (dest: Destination) => {
    const pts = dest.checkin_points ?? 50;
    return (
      <span className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-bold bg-[#234B24]/10 text-[#234B24] border border-[#234B24]/20">
        <Award className="w-3 h-3 shrink-0" aria-hidden="true" />
        <span>{pts} Poin</span>
      </span>
    );
  };

  const editorDialogRef = useRef<HTMLDialogElement>(null);

  useEffect(() => {
    let active = true;
    void fetchAdminCategoriesWithBridge(true).then((res) => {
      if (active && res.categories.length > 0) {
        setDestCategories(res.categories);
      }
    });
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    if (activeSubTab !== 'directory') return;
    let active = true;
    void fetchDiscoveryRadiusSetting().then((res) => {
      if (active) setNotifyRadiusKm(res.radiusKm);
    });
    return () => {
      active = false;
    };
  }, [activeSubTab]);

  useEffect(() => {
    if (!showRadiusPopover) return;
    const handlePointerDown = (event: MouseEvent) => {
      if (
        radiusPopoverRef.current &&
        !radiusPopoverRef.current.contains(event.target as Node)
      ) {
        setShowRadiusPopover(false);
      }
    };
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        event.stopPropagation();
        setShowRadiusPopover(false);
        radiusTriggerRef.current?.focus();
      }
    };
    document.addEventListener('mousedown', handlePointerDown);
    document.addEventListener('keydown', handleKeyDown);
    return () => {
      document.removeEventListener('mousedown', handlePointerDown);
      document.removeEventListener('keydown', handleKeyDown);
    };
  }, [showRadiusPopover]);

  useEffect(() => {
    const dialog = editorDialogRef.current;
    if (!dialog) return;
    if (editingDest && !dialog.open) dialog.showModal();
    else if (!editingDest && dialog.open) dialog.close();
  }, [editingDest]);

  const handleSortClick = (col: SortColumn, label: string) => {
    let nextDir: SortDirection = 'ascending';
    if (sortCol === col) {
      nextDir = sortDir === 'ascending' ? 'descending' : 'ascending';
    }
    setSortCol(col);
    setSortDir(nextDir);
    setSortAnnouncement(
      `Tabel diurutkan berdasarkan ${label} secara ${nextDir === 'ascending' ? 'menaik' : 'menurun'
      }.`
    );
  };

  const filteredAndSortedDestinations = useMemo(() => {
    const filtered = destinations.filter((item) => {
      const q = searchQuery.trim().toLowerCase();
      const matchesSearch =
        !q ||
        item.id.toLowerCase().includes(q) ||
        item.name.toLowerCase().includes(q) ||
        (item.category || '').toLowerCase().includes(q) ||
        item.city_regency.toLowerCase().includes(q) ||
        item.description.toLowerCase().includes(q) ||
        (item.medan_indicator?.facilities_list || []).some((f) =>
          f.toLowerCase().includes(q)
        );

      const matchesRegency =
        selectedRegency === 'Semua Kab/Kota' || item.city_regency === selectedRegency;

      const matchesCategory =
        selectedCategory === 'Semua Kategori' || item.category === selectedCategory;

      return matchesSearch && matchesRegency && matchesCategory;
    });

    const factor = sortDir === 'ascending' ? 1 : -1;
    return [...filtered].sort((a, b) => {
      if (sortCol === 'name') return factor * collator.compare(a.name, b.name);
      if (sortCol === 'city_regency') return factor * collator.compare(a.city_regency, b.city_regency);
      if (sortCol === 'checkin_radius') {
        return factor * ((a.checkin_radius_m ?? DEFAULT_CHECKIN_RADIUS_M) - (b.checkin_radius_m ?? DEFAULT_CHECKIN_RADIUS_M));
      }
      if (sortCol === 'checkin_points') {
        return factor * ((a.checkin_points ?? 50) - (b.checkin_points ?? 50));
      }
      if (sortCol === 'updated_at') {
        const timeA = Date.parse(a.updated_at || a.created_at || '') || 0;
        const timeB = Date.parse(b.updated_at || b.created_at || '') || 0;
        return factor * (timeA - timeB);
      }
      return 0;
    });
  }, [destinations, searchQuery, selectedRegency, selectedCategory, sortCol, sortDir]);

  const effectivePageSize = pageSize <= 0 ? Math.max(filteredAndSortedDestinations.length, 1) : pageSize;
  const totalPages = Math.max(1, Math.ceil(filteredAndSortedDestinations.length / effectivePageSize));
  const safeCurrentPage = Math.min(currentPage, totalPages);

  useEffect(() => {
    setCurrentPage(1);
  }, [searchQuery, selectedRegency, selectedCategory, sortCol, sortDir, pageSize]);

  const paginatedDestinations = useMemo(() => {
    if (pageSize <= 0) return filteredAndSortedDestinations;
    const startIdx = (safeCurrentPage - 1) * pageSize;
    return filteredAndSortedDestinations.slice(startIdx, startIdx + pageSize);
  }, [filteredAndSortedDestinations, pageSize, safeCurrentPage]);

  const pageRangeStart =
    filteredAndSortedDestinations.length === 0
      ? 0
      : pageSize <= 0
        ? 1
        : (safeCurrentPage - 1) * pageSize + 1;
  const pageRangeEnd =
    filteredAndSortedDestinations.length === 0
      ? 0
      : pageSize <= 0
        ? filteredAndSortedDestinations.length
        : Math.min(safeCurrentPage * pageSize, filteredAndSortedDestinations.length);

  const sortSelectValue = `${sortCol}:${sortDir}`;
  const handleSortPresetChange = (value: string) => {
    const [nextCol, nextDir] = value.split(':') as [SortColumn, SortDirection];
    if (!nextCol || !nextDir) return;
    setSortCol(nextCol);
    setSortDir(nextDir);
    setSortAnnouncement(`Urutan tabel diubah ke ${value}.`);
  };

  const stats = useMemo(() => {
    const total = destinations.length;
    const uniqueRegencies = new Set(destinations.map((d) => d.city_regency)).size;
    const multiPhotoCount = destinations.filter(
      (d) => (d.gallery_images?.length || 0) > 0
    ).length;
    const guideRequiredTrails = trailsList.filter((t) => t.guide_required).length;
    return {
      total,
      uniqueRegencies,
      multiPhotoCount,
      trailsCount: trailsList.length,
      guideRequiredTrails,
    };
  }, [destinations, trailsList]);

  const renderSortIcon = (col: SortColumn) => {
    if (sortCol !== col) {
      return <ArrowUpDown className="w-3.5 h-3.5 opacity-60 shrink-0" aria-hidden="true" />;
    }
    return sortDir === 'ascending' ? (
      <ArrowUp className="w-3.5 h-3.5 text-[#F26B4B] shrink-0" aria-hidden="true" />
    ) : (
      <ArrowDown className="w-3.5 h-3.5 text-[#F26B4B] shrink-0" aria-hidden="true" />
    );
  };

  const isValidCoord = (lat: number, lng: number): boolean =>
    Number.isFinite(lat) &&
    Number.isFinite(lng) &&
    lat >= -90 &&
    lat <= 90 &&
    lng >= -180 &&
    lng <= 180 &&
    !(lat === 0 && lng === 0);

  const isOutsideSumbarBounds = (lat: number, lng: number): boolean =>
    lat < -3.6 || lat > 1.2 || lng < 98.3 || lng > 102.0;

  const parseCoordinatesFromText = (
    raw: string
  ): { lat: number; lng: number; source: 'pin' | 'direct' | 'viewport' } | null => {
    const trimmed = raw.trim();
    if (!trimmed) return null;

    let text = trimmed;
    try {
      text = decodeURIComponent(trimmed);
    } catch {
      text = trimmed;
    }

    // 1. Format pin Google Maps !3d<lat>!4d<lng> — ambil match TERAKHIR (pin tujuan terbaru)
    const bangMatches = Array.from(text.matchAll(/!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)/g));
    for (let i = bangMatches.length - 1; i >= 0; i -= 1) {
      const lat = Number(bangMatches[i][1]);
      const lng = Number(bangMatches[i][2]);
      if (isValidCoord(lat, lng)) return { lat, lng, source: 'pin' };
    }

    // 2. Format terbalik !2d<lng>!3d<lat> (embed/place Google Maps)
    const revMatches = Array.from(text.matchAll(/!2d(-?\d+(?:\.\d+)?)!3d(-?\d+(?:\.\d+)?)/g));
    for (let i = revMatches.length - 1; i >= 0; i -= 1) {
      const lng = Number(revMatches[i][1]);
      const lat = Number(revMatches[i][2]);
      if (isValidCoord(lat, lng)) return { lat, lng, source: 'pin' };
    }

    // 3. Query params ?q=lat,lng / ?ll=lat,lng / ?query=lat,lng / ?destination=lat,lng
    const queryMatch = text.match(
      /[?&](?:q|ll|query|destination)=(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)/
    );
    if (queryMatch) {
      const lat = Number(queryMatch[1]);
      const lng = Number(queryMatch[2]);
      if (isValidCoord(lat, lng)) return { lat, lng, source: 'pin' };
    }

    // 4. Koordinat langsung: "-0.3056, 100.3692" atau "-0.3056 100.3692"
    const directMatch = text.match(/^(-?\d+(?:\.\d+)?)[,\s]+(-?\d+(?:\.\d+)?)$/);
    if (directMatch) {
      const lat = Number(directMatch[1]);
      const lng = Number(directMatch[2]);
      if (isValidCoord(lat, lng)) return { lat, lng, source: 'direct' };
    }

    // 5. Format DMS Google Maps: 0°18'20.2"S 100°22'09.1"E
    const dmsMatch = text.match(
      /(\d+)[°]\s*(\d+)['′]\s*(\d+(?:\.\d+)?)["″]?\s*([NS])[,\s]+(\d+)[°]\s*(\d+)['′]\s*(\d+(?:\.\d+)?)["″]?\s*([EW])/i
    );
    if (dmsMatch) {
      const latAbs = Number(dmsMatch[1]) + Number(dmsMatch[2]) / 60 + Number(dmsMatch[3]) / 3600;
      const lngAbs = Number(dmsMatch[5]) + Number(dmsMatch[6]) / 60 + Number(dmsMatch[7]) / 3600;
      const lat = dmsMatch[4].toUpperCase() === 'S' ? -latAbs : latAbs;
      const lng = dmsMatch[8].toUpperCase() === 'W' ? -lngAbs : lngAbs;
      if (isValidCoord(lat, lng)) return { lat, lng, source: 'direct' };
    }

    // 6. Fallback kamera peta /@<lat>,<lng>
    const atMatch = text.match(/@(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)/);
    if (atMatch) {
      const lat = Number(atMatch[1]);
      const lng = Number(atMatch[2]);
      if (isValidCoord(lat, lng)) return { lat, lng, source: 'viewport' };
    }

    return null;
  };

  const applyExtractedCoordinates = (
    rawLat: number,
    rawLng: number,
    opts: { prefix: string; isPlaceViewportFallback?: boolean }
  ) => {
    const lat = Number(rawLat.toFixed(6));
    const lng = Number(rawLng.toFixed(6));
    setEditingDest((prev) =>
      prev
        ? {
            ...prev,
            latitude: lat,
            longitude: lng,
          }
        : prev
    );

    const warnings: string[] = [];
    if (opts.isPlaceViewportFallback) {
      warnings.push(
        'URL tidak memuat pin presisi (!3d!4d) sehingga diambil dari posisi kamera peta (@lat,lng) — pastikan pin di peta sudah tepat atau klik kanan lokasi di Google Maps untuk menyalin koordinat.'
      );
    }
    if (isOutsideSumbarBounds(lat, lng)) {
      warnings.push(
        'Titik koordinat terdeteksi di luar batas wilayah Sumatera Barat — periksa kembali link dan pilihan Kab/Kota.'
      );
    }

    const baseMsg = `${opts.prefix}: ${lat}, ${lng}`;
    if (warnings.length > 0) {
      setMapsPasteStatus({ type: 'warning', text: `${baseMsg}. Perhatian: ${warnings.join(' ')}` });
    } else {
      setMapsPasteStatus({ type: 'success', text: baseMsg });
    }
  };

  const handleApplyMapsPaste = async (rawOverride?: string) => {
    if (!editingDest) return;
    const raw = (rawOverride ?? mapsPasteInput).trim();
    if (!raw) {
      setMapsPasteStatus({
        type: 'error',
        text: 'Tempel tautan Google Maps (termasuk maps.app.goo.gl) atau koordinat seperti -0.3056, 100.3692.',
      });
      return;
    }
    let sourceText = raw;
    let parsed = parseCoordinatesFromText(sourceText);

    // Dukung shortlink Google Maps (maps.app.goo.gl / goo.gl/maps) melalui resolver backend
    const isShortlink = /^https?:\/\/(?:maps\.app\.goo\.gl|goo\.gl\/maps)\//i.test(raw);
    if (!parsed && isShortlink) {
      setResolvingMapsUrl(true);
      setMapsPasteStatus(null);
      try {
        const resolved = await resolveGoogleMapsUrl(raw);
        if (resolved) {
          sourceText = resolved;
          parsed = parseCoordinatesFromText(resolved);
        }
      } finally {
        setResolvingMapsUrl(false);
      }
    }

    if (!parsed) {
      setMapsPasteStatus({
        type: 'error',
        text: isShortlink
          ? 'Gagal mengurai tautan singkat Google Maps. Pastikan server backend aktif atau salin koordinat langsung dari Google Maps.'
          : 'Format tidak dikenali. Tempel URL Google Maps (yang memuat !3d!4d, @lat,lng, atau maps.app.goo.gl) atau koordinat seperti -0.3056, 100.3692.',
      });
      return;
    }

    applyExtractedCoordinates(parsed.lat, parsed.lng, {
      prefix: 'Koordinat berhasil diekstrak',
      isPlaceViewportFallback:
        parsed.source === 'viewport' && /\/maps\/place\//i.test(sourceText),
    });
  };

  const handleUseCurrentGps = () => {
    if (!editingDest) return;
    if (!navigator.geolocation) {
      setMapsPasteStatus({
        type: 'error',
        text: 'Browser tidak mendukung Geolocation GPS.',
      });
      return;
    }
    setLocatingGps(true);
    setMapsPasteStatus(null);
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        applyExtractedCoordinates(pos.coords.latitude, pos.coords.longitude, {
          prefix: 'Koordinat GPS perangkat diambil',
        });
        setLocatingGps(false);
      },
      (geoErr) => {
        const reason =
          geoErr.code === geoErr.PERMISSION_DENIED
            ? 'Izin lokasi browser ditolak.'
            : geoErr.code === geoErr.TIMEOUT
            ? 'Waktu tunggu pencarian GPS habis.'
            : 'Lokasi perangkat tidak tersedia.';
        setMapsPasteStatus({
          type: 'error',
          text: `Gagal mengambil lokasi perangkat (${reason})`,
        });
        setLocatingGps(false);
      },
      { enableHighAccuracy: true, timeout: 6000 }
    );
  };

  const handleOpenNewModal = () => {
    const maxNum = destinations.reduce((max, d) => {
      const m = /^dest-(\d+)$/i.exec(d.id);
      return m ? Math.max(max, Number(m[1])) : max;
    }, 0);
    const newId = `dest-${String(maxNum + 1).padStart(3, '0')}`;
    setIsNewDest(true);
    setEditingOrigin('directory');
    setNotifyNearby(true);
    setEditorTab('A');
    setEditorError('');
    setFieldErrors({});
    setMapsPasteInput('');
    setMapsPasteStatus(null);
    const defaultLat = -0.3056;
    const defaultLng = 100.3692;
    setFieldErrors({});
    const defaultIcon = resolveDestinationIconItem(
      getDefaultIconKeyForCategory('Gunung & Alam')
    );
    setEditingDest({
      id: newId,
      slug: '',
      name: '',
      category_id: '',
      category: '',
      icon_key: defaultIcon.key,
      icon_asset: defaultIcon.mobileAssetPath,
      city_regency: '',
      description: '',
      latitude: defaultLat,
      longitude: defaultLng,
      elevation_m: 930,
      cover_image:
        'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=900&q=80',
      gallery_images: [],
      checkin_enabled: false,
      checkin_radius_m: DEFAULT_CHECKIN_RADIUS_M,
      is_hidden_gem: false,
      opening_hours: '08:00 - 18:00 WIB',
      province: 'Sumatera Barat',
      province_code: '13',
      operational_status: 'active',
      is_new_highlight: true,
      offline_radius_km: 15,
      offline_radius_m: 15000,
      difficulty: 'Easy',
      checkin_points: 50,
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
      medan_indicator: {
        id: `med-${newId}`,
        destination_id: newId,
        vehicle_access: '',
        trekking_level: '',
        cellular_signal: '',
        facilities_list: [],
        facilities: '',
        guide_need: '',
        terrain_note: '',
        readiness_notes: '',
      },
      tips: [
        {
          id: `tip-${newId}-1`,
          destination_id: newId,
          category_id: 'cat-rule-lingkungan',
          title: 'Tips Menjaga Tempat Ini',
          content:
            'Patuhi etika adat basandi syarak, syarak basandi Kitabullah dan bawa kembali sampah pribadi.',
          is_important: true,
        },
      ],
    });
  };

  const handleOpenEditModal = (
    dest: Destination,
    origin: 'directory' | 'submission' = 'directory'
  ) => {
    setIsNewDest(false);
    setEditingOrigin(origin);
    setEditorTab('A');
    setEditorError('');
    setFieldErrors({});
    setMapsPasteInput('');
    setMapsPasteStatus(null);
    const exactCat = destCategories.find(
      (c) =>
        (dest.category_id && c.id === dest.category_id) ||
        (dest.category && c.name.toLowerCase() === dest.category.trim().toLowerCase())
    );
    const resolvedCategoryName =
      exactCat?.name || dest.category || activeDestCategories[0]?.name || 'Gunung & Alam';
    const resolvedCategoryId =
      exactCat?.id || dest.category_id || activeDestCategories[0]?.id || 'cat-alam-geopark';
    const catRequiresTrekking = resolveCategoryRequiresTrekking(
      resolvedCategoryId,
      resolvedCategoryName
    );
    const initialTrekkingLevel = catRequiresTrekking
      ? normalizeCanonicalTrekkingLevel(dest.medan_indicator?.trekking_level)
      : '';
    const resolvedDiff =
      dest.difficulty ||
      inferDifficultyFromTrekking(initialTrekkingLevel, dest.is_hidden_gem);
    const resolvedIcon = resolveDestinationIconItem(
      dest.icon_key,
      resolvedCategoryName,
      dest.name
    );
    const rules = dest.tips && dest.tips.length > 0 ? dest.tips : dest.aturan_destinasi || [];
    const existingFacilitiesList =
      Array.isArray(dest.medan_indicator?.facilities_list) &&
      dest.medan_indicator.facilities_list.length > 0
        ? dest.medan_indicator.facilities_list
        : parseFacilitiesListFromText(
            dest.medan_indicator?.facilities,
            masterFacilities.map((f) => f.name)
          );
    const resolvedCellularSignal =
      normalizeCellularSignal(dest.medan_indicator?.cellular_signal) || '4G Kuat';
    const resolvedGuideNeed = normalizeGuideNeed(dest.medan_indicator?.guide_need);
    setEditingDest({
      ...dest,
      category: resolvedCategoryName,
      category_id: resolvedCategoryId,
      icon_key: resolvedIcon.key,
      icon_asset: resolvedIcon.mobileAssetPath,
      difficulty: resolvedDiff,
      checkin_points: dest.checkin_points ?? getRecommendedPointsForDifficulty(resolvedDiff),
      checkin_radius_m: dest.checkin_radius_m ?? DEFAULT_CHECKIN_RADIUS_M,
      gallery_images: dest.gallery_images || [],
      slug: dest.slug || toDestinationSlug(dest.name),
      distance_km: dest.distance_km ?? 30,
      medan_indicator: {
        id: dest.medan_indicator?.id || `med-${dest.id}`,
        destination_id: dest.id,
        vehicle_access: dest.medan_indicator?.vehicle_access || 'Mobil OK',
        trekking_level: initialTrekkingLevel,
        cellular_signal: resolvedCellularSignal,
        facilities_list: existingFacilitiesList,
        facilities:
          existingFacilitiesList.length > 0
            ? summarizeFacilitiesList(existingFacilitiesList)
            : dest.medan_indicator?.facilities || 'Belum Ada',
        guide_need: resolvedGuideNeed,
        terrain_note:
          dest.medan_indicator?.terrain_note ||
          dest.medan_indicator?.readiness_notes ||
          'Kondisi jalur terpantau aman dan siap dikunjungi wisatawan.',
        readiness_notes:
          dest.medan_indicator?.readiness_notes ||
          dest.medan_indicator?.terrain_note ||
          'Kondisi jalur terpantau aman dan siap dikunjungi wisatawan.',
      },
      tips:
        rules.length > 0
          ? rules
          : [
            {
              id: `tip-${dest.id}-1`,
              destination_id: dest.id,
              category_id: 'cat-rule-lingkungan',
              title: 'Tips Menjaga Tempat Ini',
              content: 'Jaga kebersihan lingkungan wisata dan hormati adat istiadat Nagari.',
              is_important: true,
            },
          ],
    });
  };

  const collectStepAErrors = (dest: Destination | null): Record<string, string> => {
    const errs: Record<string, string> = {};
    if (!dest) return errs;
    if (!dest.name.trim()) errs.name = 'Nama destinasi wajib diisi.';
    if (!dest.city_regency.trim()) errs.city_regency = 'Wilayah Kabupaten / Kota wajib dipilih.';
    if (!dest.category_id?.trim() && !dest.category?.trim()) {
      errs.category = 'Kategori destinasi wajib dipilih.';
    }
    if (!Number.isFinite(dest.latitude)) errs.latitude = 'Latitude GPS wajib berupa angka valid.';
    if (!Number.isFinite(dest.longitude)) errs.longitude = 'Longitude GPS wajib berupa angka valid.';
    if (!dest.description.trim()) errs.description = 'Deskripsi destinasi wajib diisi.';
    return errs;
  };

  const collectStepBErrors = (dest: Destination | null): Record<string, string> => {
    const errs: Record<string, string> = {};
    if (!dest) return errs;
    if (!dest.medan_indicator?.vehicle_access?.trim()) {
      errs.vehicle_access = 'Akses kendaraan wajib dipilih atau diisi.';
    }
    const requiresTrekking = resolveCategoryRequiresTrekking(dest.category_id, dest.category);
    const normalizedTrekking = normalizeCanonicalTrekkingLevel(
      dest.medan_indicator?.trekking_level
    );
    if (
      requiresTrekking &&
      !(CANONICAL_TREKKING_LEVELS as readonly string[]).includes(normalizedTrekking)
    ) {
      errs.trekking_level = `Tingkat kesulitan trekking wajib dipilih untuk kategori "${dest.category}".`;
    }
    if (!dest.medan_indicator?.guide_need?.trim()) {
      errs.guide_need = 'Kebutuhan pemandu lokal wajib dipilih.';
    }
    if (!dest.medan_indicator?.cellular_signal?.trim()) {
      errs.cellular_signal = 'Kondisi sinyal seluler wajib dipilih.';
    }
    return errs;
  };

  const isStepAComplete = (dest: Destination | null): boolean =>
    Object.keys(collectStepAErrors(dest)).length === 0;

  const isStepBComplete = (dest: Destination | null): boolean =>
    Object.keys(collectStepBErrors(dest)).length === 0;

  const isStepCComplete = (dest: Destination | null): boolean => {
    if (!dest) return false;
    return (dest.tips || []).some((t) => t.content.trim().length > 0);
  };

  const stepAFieldToElementId: Record<string, string> = {
    name: 'dest-name',
    city_regency: 'dest-regency',
    category: 'dest-category',
    latitude: 'dest-lat',
    longitude: 'dest-lng',
    description: 'dest-desc',
  };

  const stepBFieldToElementId: Record<string, string> = {
    vehicle_access: 'medan-vehicle',
    trekking_level: 'medan-trekking',
    guide_need: 'medan-guide',
    cellular_signal: 'medan-signal',
  };

  const handleGoToEditorTab = (targetTab: EditorTabKey) => {
    if (!editingDest) return;
    if (isNewDest && targetTab !== 'A') {
      const errsA = collectStepAErrors(editingDest);
      const firstKey = Object.keys(errsA)[0];
      if (firstKey) {
        setFieldErrors(errsA);
        setEditorError(errsA[firstKey]);
        focusEditorField('A', stepAFieldToElementId[firstKey] || 'dest-name');
        showToast?.(errsA[firstKey], 'warning');
        return;
      }
    }
    if (isNewDest && targetTab === 'C') {
      const errsB = collectStepBErrors(editingDest);
      const firstKey = Object.keys(errsB)[0];
      if (firstKey) {
        setFieldErrors(errsB);
        setEditorError(errsB[firstKey]);
        focusEditorField('B', stepBFieldToElementId[firstKey] || 'medan-vehicle');
        showToast?.(errsB[firstKey], 'warning');
        return;
      }
    }
    setEditorTab(targetTab);
  };

  const handleSaveEditorForm = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingDest || isSaving) return;
    const errsA = collectStepAErrors(editingDest);
    const firstKeyA = Object.keys(errsA)[0];
    if (firstKeyA) {
      setFieldErrors(errsA);
      setEditorError(errsA[firstKeyA]);
      focusEditorField('A', stepAFieldToElementId[firstKeyA] || 'dest-name');
      showToast?.(errsA[firstKeyA], 'warning');
      return;
    }
    if (isNewDest && editorTab !== 'C') {
      const nextTab: EditorTabKey = editorTab === 'A' ? 'B' : 'C';
      handleGoToEditorTab(nextTab);
      return;
    }
    const errsB = collectStepBErrors(editingDest);
    const firstKeyB = Object.keys(errsB)[0];
    if (firstKeyB) {
      setFieldErrors(errsB);
      setEditorError(errsB[firstKeyB]);
      focusEditorField('B', stepBFieldToElementId[firstKeyB] || 'medan-vehicle');
      showToast?.(errsB[firstKeyB], 'warning');
      return;
    }
    if (isNewDest && !isStepCComplete(editingDest)) {
      setEditorTab('C');
      setEditorError('Isi minimal 1 panduan etika/aturan di Bagian C sebelum menyimpan.');
      showToast?.('Isi minimal 1 panduan etika/aturan di Bagian C sebelum menyimpan.', 'warning');
      return;
    }
    const coverImage = (editingDest.cover_image || '').trim();
    if (!coverImage) {
      setEditorTab('C');
      setEditorError('Foto sampul destinasi wajib diisi atau diunggah sebelum menyimpan.');
      return;
    }
    setEditorError('');
    setFieldErrors({});

    const exactCat = destCategories.find(
      (c) =>
        (editingDest.category_id && c.id === editingDest.category_id) ||
        (editingDest.category && c.name.toLowerCase() === editingDest.category.trim().toLowerCase())
    );
    const finalCategoryName =
      exactCat?.name || editingDest.category || activeDestCategories[0]?.name || 'Gunung & Alam';
    const finalCategoryId =
      exactCat?.id || editingDest.category_id || activeDestCategories[0]?.id || 'cat-alam-geopark';
    const requiresTrekking = resolveCategoryRequiresTrekking(
      finalCategoryId,
      finalCategoryName
    );
    const normalizedTrekking = requiresTrekking
      ? normalizeCanonicalTrekkingLevel(editingDest.medan_indicator?.trekking_level)
      : '';
    if (
      requiresTrekking &&
      !(CANONICAL_TREKKING_LEVELS as readonly string[]).includes(normalizedTrekking)
    ) {
      setEditorTab('B');
      const msg = `Tingkat Kesulitan Trekking wajib dipilih (Datar / Mudah, Sedang, atau Curam / Ekstrem) untuk kategori "${finalCategoryName}".`;
      setEditorError(msg);
      showToast?.(msg, 'warning');
      return;
    }
    const resolvedDiff =
      editingDest.difficulty ||
      inferDifficultyFromTrekking(normalizedTrekking, editingDest.is_hidden_gem);
    const highlightUntilIso = editingDest.is_new_highlight
      ? editingDest.new_until && !isNewDest && new Date(editingDest.new_until).getTime() > Date.now()
        ? editingDest.new_until
        : new Date(Date.now() + NEW_HIGHLIGHT_DAYS * 24 * 60 * 60 * 1000).toISOString()
      : undefined;

    const finalFacilitiesList = Array.from(
      new Set((editingDest.medan_indicator?.facilities_list || []).filter(Boolean))
    );
    const resolvedRadiusM = Math.min(
      2000,
      Math.max(50, Math.round(editingDest.checkin_radius_m || DEFAULT_CHECKIN_RADIUS_M))
    );
    const cleanGallery = Array.from(
      new Set(
        (editingDest.gallery_images || []).filter(
          (u) => Boolean(u && u.trim()) && u !== editingDest.cover_image
        )
      )
    );

    const finalDest: Destination = {
      ...editingDest,
      cover_image: coverImage,
      category: finalCategoryName,
      category_id: finalCategoryId,
      province: editingDest.province || 'Sumatera Barat',
      province_code: editingDest.province_code || '13',
      operational_status: editingDest.operational_status || 'active',
      is_new_highlight: Boolean(editingDest.is_new_highlight),
      new_until: highlightUntilIso,
      checkin_enabled: Boolean(editingDest.checkin_enabled),
      checkin_radius_m: resolvedRadiusM,
      gallery_images: cleanGallery,
      offline_radius_km: editingDest.offline_radius_km || 15,
      offline_radius_m:
        editingDest.offline_radius_m || (editingDest.offline_radius_km || 15) * 1000,
      difficulty: resolvedDiff,
      checkin_points:
        editingDest.checkin_points && editingDest.checkin_points > 0
          ? Math.round(editingDest.checkin_points)
          : getRecommendedPointsForDifficulty(resolvedDiff),
      slug: editingDest.slug || toDestinationSlug(editingDest.name),
      medan_indicator: editingDest.medan_indicator
        ? {
            ...editingDest.medan_indicator,
            trekking_level: requiresTrekking ? normalizedTrekking : '',
            cellular_signal:
              normalizeCellularSignal(editingDest.medan_indicator.cellular_signal) || '4G Kuat',
            guide_need: normalizeGuideNeed(editingDest.medan_indicator.guide_need),
            facilities_list: finalFacilitiesList,
            facilities: summarizeFacilitiesList(finalFacilitiesList),
          }
        : undefined,
      aturan_destinasi: editingDest.tips,
      updated_at: new Date().toISOString(),
    };

    setIsSaving(true);
    try {
      const statusLower = (finalDest.verification_status || '').trim().toLowerCase();
      const isNonPublishedSubmission =
        !isNewDest &&
        editingOrigin === 'submission' &&
        (statusLower === 'pending' || statusLower === 'rejected');

      if (isNonPublishedSubmission) {
        const res = await updateSubmissionDestinationAdmin(finalDest);
        if (res.ok && res.syncedRemote) {
          setEditingDest(null);
          setSubmissionsRefreshTick((t) => t + 1);
          showToast(
            `Perubahan usulan "${finalDest.name}" berhasil disimpan di server backend.`,
            'success'
          );
        } else {
          setEditorError(res.message);
          showToast(`Gagal menyimpan perubahan usulan: ${res.message}`, 'error');
        }
      } else {
        await onSaveDestination(
          finalDest,
          isNewDest
            ? `Destinasi baru "${finalDest.name}" (${finalDest.city_regency}) berhasil ditambahkan dan disinkronkan.`
            : `Perubahan destinasi "${finalDest.name}", 4 Indikator Medan, dan Tips Menjaga Tempat berhasil disimpan.`,
          isNewDest
            ? { isNew: true, notifyNearby, notifyRadiusKm }
            : { isNew: false }
        );
        if (isNewDest && sendNewPopupNotif) {
          NotifikasiRepo.broadcastNewDestination(finalDest, {
            scope: notifScope,
            province: finalDest.province || 'Sumatera Barat',
            radiusKm: notifRadiusKm,
          });
          showToast(
            `Pop-Up Lokasi Baru dipicu (${
              notifScope === 'radius'
                ? `Radius ${notifRadiusKm} km`
                : `Provinsi ${finalDest.province || 'Sumatera Barat'}`
            }).`,
            'info'
          );
        }
        setEditingDest(null);
        setSubmissionsRefreshTick((t) => t + 1);
      }
    } finally {
      setIsSaving(false);
    }
  };

  const handleAddTipRow = () => {
    if (!editingDest) return;
    const currentTips = editingDest.tips || [];
    const newTip: DestinationTip = {
      id: `tip-${editingDest.id}-${Date.now()}`,
      destination_id: editingDest.id,
      category_id: 'cat-rule-lingkungan',
      title: 'Tips Menjaga Tempat Ini',
      content: '',
      is_important: false,
    };
    setEditingDest({ ...editingDest, tips: [...currentTips, newTip] });
  };

  const handleUpdateTipRow = (tipId: string, patch: Partial<DestinationTip>) => {
    if (!editingDest) return;
    const updated = (editingDest.tips || []).map((t) =>
      t.id === tipId ? { ...t, ...patch } : t
    );
    setEditingDest({ ...editingDest, tips: updated });
  };

  const handleRemoveTipRow = (tipId: string) => {
    if (!editingDest) return;
    const updated = (editingDest.tips || []).filter((t) => t.id !== tipId);
    setEditingDest({ ...editingDest, tips: updated });
  };

  const handleToggleFacility = (facilityName: string) => {
    if (!editingDest || !editingDest.medan_indicator) return;
    const current = editingDest.medan_indicator.facilities_list || [];
    const exists = current.some((f) => f.toLowerCase() === facilityName.toLowerCase());
    const nextList = exists
      ? current.filter((f) => f.toLowerCase() !== facilityName.toLowerCase())
      : [...current, facilityName];
    setEditingDest({
      ...editingDest,
      medan_indicator: {
        ...editingDest.medan_indicator,
        facilities_list: nextList,
        facilities: summarizeFacilitiesList(nextList),
      },
    });
  };

  return (
    <div className="space-y-6 no-print">
      <header className="flex flex-col 2xl:flex-row 2xl:items-end 2xl:justify-between gap-3.5">
        <div className="min-w-0 space-y-1">
          <h1 className="text-xl lg:text-2xl font-extrabold text-[#1B1F1A] tracking-tight leading-tight">
            Manajemen Destinasi &amp; Kesiapan Medan
          </h1>
          <p className="text-xs text-[#4A5248] leading-relaxed">
            Kelola direktori destinasi, kategori &amp; fasilitas, jalur trekking offline, kamus audio, usulan, dan laporan lapangan.
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2 shrink-0">
          <button
            type="button"
            onClick={onRefresh}
            disabled={loading}
            className="wisgo-press h-9 px-3 rounded-xl bg-white border border-[#234B24]/15 hover:border-[#234B24]/30 hover:bg-[#F6F3EC] text-[#1B1F1A] font-bold text-xs flex items-center gap-1.5 shadow-sm"
          >
            <RefreshCw
              className={`w-3.5 h-3.5 text-[#234B24] ${loading ? 'animate-spin' : ''}`}
              aria-hidden="true"
            />
            <span>Sinkronisasi</span>
          </button>

          {activeSubTab === 'directory' && (
            <>
              <button
                type="button"
                onClick={() => {
                  setCategoryModalTab('destination');
                  setShowCategoryModal(true);
                }}
                className="wisgo-press h-9 px-3 rounded-xl bg-white border border-[#234B24]/20 hover:border-[#234B24]/35 hover:bg-[#F6F3EC] text-[#234B24] font-bold text-xs flex items-center gap-1.5 shadow-sm"
              >
                <FolderKanban className="w-3.5 h-3.5 text-[#234B24]" aria-hidden="true" />
                <span>Master Kategori ({activeDestCategories.length})</span>
              </button>
              <button
                type="button"
                onClick={() => {
                  setCategoryModalTab('facility');
                  setShowCategoryModal(true);
                }}
                className="wisgo-press h-9 px-3 rounded-xl bg-white border border-[#234B24]/20 hover:border-[#234B24]/35 hover:bg-[#F6F3EC] text-[#234B24] font-bold text-xs flex items-center gap-1.5 shadow-sm"
              >
                <Layers className="w-3.5 h-3.5 text-[#234B24]" aria-hidden="true" />
                <span>Master Fasilitas ({masterFacilities.length})</span>
              </button>
              <div ref={radiusPopoverRef} className="relative">
                <button
                  ref={radiusTriggerRef}
                  type="button"
                  aria-expanded={showRadiusPopover}
                  aria-haspopup="dialog"
                  onClick={() => setShowRadiusPopover((prev) => !prev)}
                  className={`wisgo-press h-9 px-3 rounded-xl border font-bold text-xs flex items-center gap-1.5 shadow-sm ${
                    showRadiusPopover
                      ? 'bg-[#234B24] border-[#234B24] text-white'
                      : 'bg-white border-[#234B24]/20 hover:border-[#234B24]/35 hover:bg-[#F6F3EC] text-[#234B24]'
                  }`}
                >
                  <Bell
                    className={`w-3.5 h-3.5 ${
                      showRadiusPopover ? 'text-[#F26B4B]' : 'text-[#F26B4B]'
                    }`}
                    aria-hidden="true"
                  />
                  <span className="tabular-nums">Radius Push ({notifyRadiusKm} km)</span>
                  <ChevronDown
                    className={`w-3.5 h-3.5 transition-transform duration-150 ${
                      showRadiusPopover ? 'rotate-180' : ''
                    }`}
                    aria-hidden="true"
                  />
                </button>

                {showRadiusPopover && (
                  <div
                    role="dialog"
                    aria-label="Pengaturan Radius Push dan Beranda Global"
                    className="wisgo-popover-enter absolute right-0 top-full mt-2 z-30 w-[360px] max-w-[92vw] rounded-2xl bg-white border border-[#234B24]/15 shadow-xl p-4 space-y-2.5"
                  >
                    <div className="flex items-start justify-between gap-2">
                      <div>
                        <p className="text-xs font-extrabold text-[#1B1F1A]">
                          Pengaturan Radius Global
                        </p>
                        <p className="text-[11px] text-[#4A5248] leading-snug mt-0.5">
                          Berlaku untuk notifikasi push destinasi baru &amp; jangkauan beranda wisatawan (bukan filter tabel).
                        </p>
                      </div>
                      <button
                        type="button"
                        aria-label="Tutup pengaturan radius"
                        onClick={() => {
                          setShowRadiusPopover(false);
                          radiusTriggerRef.current?.focus();
                        }}
                        className="p-1 rounded-lg text-[#4A5248] hover:text-[#1B1F1A] hover:bg-[#F6F3EC] transition-colors shrink-0"
                      >
                        <X className="w-3.5 h-3.5" aria-hidden="true" />
                      </button>
                    </div>
                    <DiscoveryRadiusControl
                      label="Radius Push & Beranda:"
                      radiusKm={notifyRadiusKm}
                      onChange={setNotifyRadiusKm}
                      showToast={showToast}
                    />
                  </div>
                )}
              </div>
              <button
                type="button"
                onClick={handleOpenNewModal}
                className="wisgo-btn-shine wisgo-press h-9 px-3.5 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] font-bold text-xs flex items-center gap-1.5 shadow-[0_6px_16px_rgba(35,75,36,0.2)]"
              >
                <Plus className="w-4 h-4 text-[#F26B4B]" aria-hidden="true" />
                <span>Tambah Destinasi</span>
              </button>
            </>
          )}
        </div>
      </header>

      <nav
        aria-label="Sub-tab Destinasi"
        className="wisgo-subtab-bar flex flex-wrap items-center gap-1.5 p-1.5 rounded-2xl"
      >
        {(
          [
            { key: 'directory', label: 'Direktori', icon: <img src="/assets/icons/ikon-kategori/cat_wisata.png" alt="" className="w-4 h-4 object-contain shrink-0" /> },
            { key: 'trails', label: 'Jalur Trekking', icon: <Compass className="w-3.5 h-3.5" /> },
            { key: 'minang_dictionary', label: 'Kamus Audio', icon: <img src="/assets/icons/ikon-kategori/cat_kamus.png" alt="" className="w-4 h-4 object-contain shrink-0" /> },
            {
              key: 'ugc_submissions',
              label: 'Usulan Destinasi',
              icon: <img src="/assets/icons/ikon-kategori/cat_usul.png" alt="" className="w-4 h-4 object-contain shrink-0" />,
              unreadCount: unreadSubmissionsCount,
              highlight: 'danger' as const,
            },
            { key: 'reviews_moderation', label: 'Ulasan', icon: <MessageSquare className="w-3.5 h-3.5" /> },
            {
              key: 'closure_reports',
              label: 'Laporan Penutupan',
              icon: <img src="/assets/icons/ikon-kategori/cat_darurat.png" alt="" className="w-4 h-4 object-contain shrink-0" />,
              unreadCount: unreadClosureCount,
              highlight: 'danger' as const,
            },
          ] as const
        ).map((tab) => (
          <button
            key={tab.key}
            type="button"
            onClick={() => setActiveSubTab(tab.key)}
            className={`wisgo-press h-9 px-3 rounded-xl text-xs font-bold flex items-center gap-1.5 shrink-0 ${activeSubTab === tab.key
                ? 'bg-[#234B24] text-white shadow-[0_4px_12px_rgba(35,75,36,0.2)]'
                : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/[0.06]'
              }`}
          >
            {tab.icon}
            <span>{tab.label}</span>
            {'unreadCount' in tab && tab.unreadCount > 0 && (
              <TabCountBadge
                count={tab.unreadCount}
                active={activeSubTab === tab.key}
                highlight={tab.highlight}
              />
            )}
          </button>
        ))}
      </nav>

      {activeSubTab === 'directory' && (
        <>
          <section
            aria-label="Ringkasan Statistik Destinasi"
            className="wisgo-stagger-grid grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3.5"
          >
            <div className="wisgo-kpi-card bg-white p-4 rounded-2xl border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.05)] flex flex-col justify-between gap-2">
              <div className="flex items-center justify-between gap-2">
                <span className="text-[11px] font-bold uppercase tracking-wider text-[#4A5248]">
                  Destinasi Aktif
                </span>
                <span className="tabular-nums text-[10.5px] font-bold px-2 py-0.5 rounded-full bg-[#1E9E5A]/15 text-[#1E9E5A] shrink-0">
                  {activeDestCategories.length} Kategori
                </span>
              </div>
              <div className="tabular-nums text-2xl font-extrabold text-[#234B24] leading-none">
                {stats.total}
              </div>
              <p className="text-[11.5px] text-[#4A5248] leading-snug">
                Tersebar di {stats.uniqueRegencies} Kabupaten/Kota
              </p>
            </div>

            <div className="wisgo-kpi-card bg-white p-4 rounded-2xl border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.05)] flex flex-col justify-between gap-2">
              <div className="flex items-center justify-between gap-2">
                <span className="text-[11px] font-bold uppercase tracking-wider text-[#4A5248]">
                  Jalur Trekking
                </span>
                <button
                  type="button"
                  onClick={() => setActiveSubTab('trails')}
                  className="wisgo-press text-[10.5px] font-bold px-2 py-0.5 rounded-full bg-[#E4E9DA] text-[#234B24] hover:bg-[#CFD8BE] shrink-0"
                >
                  Kelola Rute
                </button>
              </div>
              <div className="tabular-nums text-2xl font-extrabold text-[#234B24] leading-none">
                {stats.trailsCount} Jalur
              </div>
              <p className="text-[11.5px] text-[#4A5248] leading-snug">
                {stats.guideRequiredTrails > 0
                  ? `${stats.guideRequiredTrails} wajib pemandu · navigasi offline`
                  : 'Rute jalan kaki terkurasi offline'}
              </p>
            </div>

            <div className="wisgo-kpi-card bg-white p-4 rounded-2xl border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.05)] flex flex-col justify-between gap-2">
              <div className="flex items-center justify-between gap-2">
                <span className="text-[11px] font-bold uppercase tracking-wider text-[#4A5248]">
                  Fasilitas &amp; Galeri
                </span>
                <span className="tabular-nums text-[10.5px] font-bold px-2 py-0.5 rounded-full bg-[#E4E9DA] text-[#234B24] shrink-0">
                  {stats.multiPhotoCount} Multi-Foto
                </span>
              </div>
              <div className="tabular-nums text-2xl font-extrabold text-[#1B1F1A] leading-none">
                {masterFacilities.length}
              </div>
              <p className="text-[11.5px] text-[#4A5248] leading-snug">
                Master fasilitas &amp; galeri foto destinasi
              </p>
            </div>

            <div className="wisgo-kpi-card bg-white p-4 rounded-2xl border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.05)] flex flex-col justify-between gap-2">
              <div className="flex items-center justify-between gap-2">
                <span className="text-[11px] font-bold uppercase tracking-wider text-[#234B24]">
                  Check-In GPS
                </span>
                <span className="text-[10.5px] font-bold px-2 py-0.5 rounded-full bg-[#234B24] text-[#F6F3EC] shrink-0">
                  4 Indikator
                </span>
              </div>
              <div className="tabular-nums text-2xl font-extrabold text-[#234B24] leading-none">
                ≤ 200 m
              </div>
              <p className="text-[11.5px] text-[#4A5248] leading-snug">
                Radius validasi kunjungan &amp; Challenge
              </p>
            </div>
          </section>

          <search
            aria-label="Pencarian dan Penyaringan Direktori Destinasi"
            className="bg-white p-5 lg:p-6 rounded-2xl border border-[#234B24]/10 shadow-sm"
          >
            <form
              method="get"
              action="/destinations"
              onSubmit={(e) => e.preventDefault()}
              className="flex flex-col lg:flex-row lg:items-end gap-3.5"
            >
              <div className="flex-1 min-w-[220px] flex flex-col items-start gap-1.5">
                <label
                  htmlFor="search-destination"
                  className="text-xs font-bold text-[#1B1F1A]"
                >
                  Cari Destinasi, Kategori, atau Fasilitas
                </label>
                <div className="relative w-full">
                  <Search
                    className="w-4 h-4 text-[#4A5248] absolute left-3.5 top-1/2 -translate-y-1/2 pointer-events-none"
                    aria-hidden="true"
                  />
                  <input
                    id="search-destination"
                    name="q"
                    type="search"
                    autoComplete="off"
                    value={searchQuery}
                    onChange={(e) => setSearchQuery(e.target.value)}
                    placeholder="Ketik nama destinasi, kabupaten, kategori, atau fasilitas…"
                    className="w-full min-h-[44px] pl-10 pr-4 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-sm text-[#1B1F1A] font-medium"
                  />
                </div>
              </div>

              <div className="w-full sm:w-56 shrink-0 flex flex-col items-start gap-1.5">
                <label htmlFor="filter-regency" className="text-xs font-bold text-[#1B1F1A]">
                  Wilayah Kab/Kota
                </label>
                <SearchableSelect
                  id="filter-regency"
                  ariaLabel="Filter Wilayah Kabupaten atau Kota"
                  value={selectedRegency}
                  onChange={(val) => setSelectedRegency(val)}
                  searchPlaceholder="Cari kab/kota Sumbar…"
                  emptyText="Wilayah tidak ditemukan."
                  className="w-full"
                  buttonClassName="min-h-[44px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] hover:border-[#234B24]/40 text-xs font-bold text-[#1B1F1A]"
                  options={SUMBAR_REGENCIES.map((reg) => ({
                    value: reg,
                    label: reg,
                  }))}
                />
              </div>

              <div className="w-full sm:w-52 shrink-0 flex flex-col items-start gap-1.5">
                <label htmlFor="filter-category" className="text-xs font-bold text-[#1B1F1A]">
                  Master Kategori
                </label>
                <select
                  id="filter-category"
                  value={selectedCategory}
                  onChange={(e) => setSelectedCategory(e.target.value)}
                  className="w-full min-h-[44px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
                >
                  <option value="Semua Kategori">Semua Kategori</option>
                  {activeDestCategories.map((cat) => (
                    <option key={cat.id} value={cat.name}>
                      {cat.name}
                    </option>
                  ))}
                </select>
              </div>
            </form>

            <div
              role="status"
              aria-live="polite"
              className="mt-3.5 pt-3.5 border-t border-[#234B24]/10 flex flex-wrap items-center justify-between gap-3 text-xs text-[#4A5248]"
            >
              <div className="flex flex-wrap items-center gap-3">
                <span className="tabular-nums">
                  Menampilkan{' '}
                  <strong className="text-[#1B1F1A]">{filteredAndSortedDestinations.length}</strong>{' '}
                  dari <strong>{destinations.length}</strong> destinasi terdaftar
                </span>

                {(searchQuery ||
                  selectedRegency !== 'Semua Kab/Kota' ||
                  selectedCategory !== 'Semua Kategori') && (
                    <button
                      type="button"
                      onClick={() => {
                        setSearchQuery('');
                        setSelectedRegency('Semua Kab/Kota');
                        setSelectedCategory('Semua Kategori');
                      }}
                      className="text-xs font-bold text-[#F26B4B] hover:underline"
                    >
                      Atur Ulang Semua Filter
                    </button>
                  )}
              </div>
            </div>
          </search>

          <div role="status" aria-live="polite" className="visually-hidden">
            {sortAnnouncement}
          </div>

          <div className="bg-white rounded-2xl border border-[#234B24]/10 shadow-[0_4px_24px_rgba(35,75,36,0.04)] overflow-hidden">
            <div className="px-4 py-3 lg:px-5 bg-[#FAF8F3] border-b border-[#234B24]/10 flex flex-wrap items-center justify-between gap-3">
              <div className="flex items-center gap-2 min-w-0">
                <h2 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24] truncate">
                  Direktori Destinasi
                </h2>
                <span className="tabular-nums text-[11px] font-bold px-2 py-0.5 rounded-full bg-[#E4E9DA] text-[#234B24] shrink-0">
                  {filteredAndSortedDestinations.length}
                </span>
              </div>

              <div className="flex flex-wrap items-center gap-2.5 w-full sm:w-auto">
                <div className="relative flex-1 sm:flex-initial sm:w-60">
                  <Search
                    className="w-3.5 h-3.5 text-[#5A655A] absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none"
                    aria-hidden="true"
                  />
                  <input
                    type="search"
                    aria-label="Cari cepat destinasi di tabel"
                    autoComplete="off"
                    value={searchQuery}
                    onChange={(e) => setSearchQuery(e.target.value)}
                    placeholder="Cari destinasi / kode…"
                    className="w-full min-h-[34px] pl-8 pr-7 py-1 rounded-xl bg-white border border-[#CFD8BE] focus:border-[#234B24] text-xs font-medium text-[#1B1F1A] placeholder:text-[#767676]"
                  />
                  {searchQuery && (
                    <button
                      type="button"
                      onClick={() => setSearchQuery('')}
                      aria-label="Hapus pencarian tabel destinasi"
                      className="absolute right-2 top-1/2 -translate-y-1/2 p-0.5 rounded-md text-[#767676] hover:text-[#1B1F1A]"
                    >
                      <X className="w-3.5 h-3.5" aria-hidden="true" />
                    </button>
                  )}
                </div>

                <label
                  htmlFor="sort-destinations"
                  className="text-[11px] font-bold text-[#4A5248] whitespace-nowrap"
                >
                  Urutkan:
                </label>
                <select
                  id="sort-destinations"
                  value={sortSelectValue}
                  onChange={(e) => handleSortPresetChange(e.target.value)}
                  className="min-h-[34px] px-2.5 py-1 rounded-xl bg-white border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
                >
                  <option value="name:ascending">Nama (A–Z)</option>
                  <option value="name:descending">Nama (Z–A)</option>
                  <option value="updated_at:descending">Terbaru Diperbarui</option>
                  <option value="city_regency:ascending">Wilayah (A–Z)</option>
                  <option value="city_regency:descending">Wilayah (Z–A)</option>
                  <option value="checkin_points:descending">Poin Tertinggi</option>
                  <option value="checkin_radius:ascending">Radius Check-In (Terkecil)</option>
                  <option value="checkin_radius:descending">Radius Check-In (Terbesar)</option>
                </select>
              </div>
            </div>

            <div
              tabIndex={0}
              role="region"
              aria-labelledby="destinations-table-caption"
              className="table-wrapper"
            >
              <table className="wisgo-table text-left text-sm">
                <caption
                  id="destinations-table-caption"
                  className="visually-hidden"
                >
                  Direktori Resmi Destinasi Wisata Sumatera Barat
                </caption>
                <thead className="bg-[#F6F3EC] text-[#234B24] text-[11px] font-extrabold uppercase tracking-wider border-b border-[#234B24]/10">
                  <tr>
                    <th scope="col" aria-sort={sortCol === 'name' ? sortDir : undefined}>
                      <button
                        type="button"
                        aria-description="Sortable"
                        onClick={() => handleSortClick('name', 'Nama Destinasi')}
                      >
                        <span>Destinasi Wisata</span>
                        {renderSortIcon('name')}
                      </button>
                    </th>
                    <th scope="col" aria-sort={sortCol === 'city_regency' ? sortDir : undefined}>
                      <button
                        type="button"
                        aria-description="Sortable"
                        onClick={() => handleSortClick('city_regency', 'Wilayah Kabupaten/Kota')}
                      >
                        <span>Wilayah &amp; Kategori</span>
                        {renderSortIcon('city_regency')}
                      </button>
                    </th>
                    <th scope="col" aria-sort={sortCol === 'checkin_radius' ? sortDir : undefined}>
                      <button
                        type="button"
                        aria-description="Sortable"
                        onClick={() => handleSortClick('checkin_radius', 'Radius Check-In GPS')}
                      >
                        <span>Check-In &amp; Peta</span>
                        {renderSortIcon('checkin_radius')}
                      </button>
                    </th>
                    <th scope="col" className="py-3 px-4 font-extrabold">
                      Kesiapan Medan
                    </th>
                    <th scope="col" className="sticky-actions-col py-3 px-4 font-extrabold text-right">
                      Tindakan
                    </th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E4E9DA]">
                  {filteredAndSortedDestinations.length === 0 ? (
                    <tr>
                      <td colSpan={5} className="py-12 px-6 text-center">
                        <p className="text-sm font-bold text-[#1B1F1A]">
                          Tidak ada destinasi yang sesuai filter.
                        </p>
                        <p className="text-xs text-[#4A5248] mt-1">
                          Coba ubah kata kunci pencarian atau atur ulang filter wilayah &amp; kategori.
                        </p>
                      </td>
                    </tr>
                  ) : (
                    paginatedDestinations.map((dest) => {
                      const medan = dest.medan_indicator;
                      const tipsList = dest.tips?.length
                        ? dest.tips
                        : dest.aturan_destinasi || [];
                      const tipsCount = tipsList.length;
                      const primaryTip = tipsList[0];
                      const extraPhotosCount = dest.gallery_images?.length || 0;
                      const showSeparateHiddenGemBadge =
                        Boolean(dest.is_hidden_gem) &&
                        (dest.category || '').trim().toLowerCase() !== 'hidden gem';

                      return (
                        <tr key={dest.id} className="group hover:bg-[#FAF8F3] transition-colors align-middle">
                          <th
                            scope="row"
                            className="py-3.5 px-4 font-bold text-[#1B1F1A] min-w-[240px] max-w-[300px] border-r border-[#234B24]/10"
                          >
                            <div className="flex items-start gap-3">
                              <div className="relative w-12 h-12 shrink-0 mt-0.5 rounded-xl overflow-hidden bg-[#E4E9DA] shadow-xs">
                                <img
                                  src={dest.cover_image}
                                  alt=""
                                  width={48}
                                  height={48}
                                  loading="lazy"
                                  className="w-12 h-12 object-cover transition-transform duration-300 ease-out group-hover:scale-105"
                                />
                                {extraPhotosCount > 0 && (
                                  <span className="tabular-nums absolute bottom-0.5 right-0.5 px-1 py-0.5 rounded bg-[#1B1F1A]/85 text-white text-[9px] font-bold inline-flex items-center gap-0.5 leading-none">
                                    <ImageIcon className="w-2.5 h-2.5" aria-hidden="true" />+{extraPhotosCount}
                                  </span>
                                )}
                              </div>
                              <div className="min-w-0 flex-1 space-y-1">
                                <div className="text-[13.5px] font-extrabold text-[#1B1F1A] leading-snug line-clamp-2">
                                  {dest.name}
                                </div>
                                <div className="flex flex-wrap items-center gap-1.5">
                                  <span
                                    translate="no"
                                    className="tabular-nums font-mono text-[10.5px] font-semibold text-[#5A655A]"
                                  >
                                    {dest.id.toUpperCase()}
                                  </span>
                                  {showSeparateHiddenGemBadge && (
                                    <span className="text-[10px] font-bold px-1.5 py-0.5 rounded bg-purple-100 text-purple-800 leading-none">
                                      Hidden Gem
                                    </span>
                                  )}
                                  {isDestinationNewActive(dest) && (() => {
                                    const remDays = getRemainingNewDays(dest);
                                    return (
                                      <span
                                        title={
                                          dest.new_until
                                            ? `Highlight Lokasi Baru otomatis berakhir pada ${new Date(dest.new_until).toLocaleDateString('id-ID')}`
                                            : 'Highlight Lokasi Baru (14 hari)'
                                        }
                                        className="tabular-nums px-1.5 py-0.5 rounded text-[10px] font-extrabold bg-[#F26B4B]/15 text-[#D95637] leading-none"
                                      >
                                        Baru{remDays ? ` · ${remDays}h` : ''}
                                      </span>
                                    );
                                  })()}
                                  {dest.operational_status === 'temporarily_closed' && (
                                    <span className="px-1.5 py-0.5 rounded text-[10px] font-extrabold bg-amber-100 text-amber-900 leading-none">
                                      Tutup Sementara
                                    </span>
                                  )}
                                  {dest.operational_status === 'permanently_closed' && (
                                    <span className="px-1.5 py-0.5 rounded text-[10px] font-extrabold bg-slate-200 text-slate-800 leading-none">
                                      Diarsipkan
                                    </span>
                                  )}
                                </div>
                                {dest.contributors && dest.contributors.length > 0 ? (
                                  <div className="text-[10.5px] font-medium text-[#4A5248] truncate">
                                    Usulan: {dest.contributors.map((c) => c.name).join(', ')}
                                  </div>
                                ) : (dest.contributor_name || dest.submitted_by_user_id) ? (
                                  <div className="text-[10.5px] font-medium text-[#4A5248] truncate">
                                    Usulan: {dest.contributor_name || dest.submitted_by_user_id}
                                  </div>
                                ) : null}
                              </div>
                            </div>
                          </th>

                          <td className="py-3.5 px-4 min-w-[175px]">
                            <div className="inline-flex items-center gap-1.5 text-xs font-extrabold text-[#234B24]">
                              <MapPin className="w-3.5 h-3.5 shrink-0 text-[#F26B4B]" aria-hidden="true" />
                              <span className="truncate">{dest.city_regency}</span>
                            </div>
                            <div className="mt-1 flex items-center gap-1.5">
                              <img
                                src={resolveCategoryIcon(dest.category_id, dest.category)}
                                alt=""
                                width={18}
                                height={18}
                                className="w-[18px] h-[18px] shrink-0 object-contain"
                              />
                              <span className="text-xs font-semibold text-[#1B1F1A] truncate">
                                {dest.category}
                              </span>
                            </div>
                            <div className="mt-1.5 flex flex-wrap items-center gap-1.5 tabular-nums">
                              {renderPointsBadge(dest)}
                            </div>
                            {dest.submitted_by_name && (
                              <div className="mt-1 text-[10px] font-medium text-[#5A655A] truncate">
                                Pengusul: <strong className="text-[#234B24]">{dest.submitted_by_name}</strong>
                              </div>
                            )}
                          </td>

                          <td
                            className="py-3.5 px-4 min-w-[165px]"
                            data-value={dest.checkin_radius_m ?? DEFAULT_CHECKIN_RADIUS_M}
                          >
                            <div className="space-y-1 text-xs text-[#4A5248] tabular-nums">
                              <div className="flex items-center gap-1.5">
                                <Radar className="w-3.5 h-3.5 text-[#234B24] shrink-0" aria-hidden="true" />
                                <span>
                                  <strong className="text-[#234B24]">
                                    {dest.checkin_radius_m || DEFAULT_CHECKIN_RADIUS_M} m
                                  </strong>
                                  <span className="text-[#5A655A]">
                                    {' '}· Offline {dest.offline_radius_km || 15} km
                                  </span>
                                </span>
                              </div>
                              {dest.opening_hours && (
                                <div className="text-[11px] text-[#5A655A] truncate">
                                  Jam: <strong className="text-[#1B1F1A]">{dest.opening_hours}</strong>
                                </div>
                              )}
                              <a
                                href={`https://www.google.com/maps/search/?api=1&query=${dest.latitude},${dest.longitude}`}
                                target="_blank"
                                rel="noreferrer"
                                className="inline-flex items-center gap-1 text-[11px] font-bold text-[#234B24] hover:underline"
                              >
                                <ExternalLink className="w-3 h-3" aria-hidden="true" />
                                <span>Buka Peta</span>
                              </a>
                            </div>
                          </td>

                          <td className="py-3.5 px-4 min-w-[210px] max-w-[260px]">
                            {medan ? (
                              <div className="space-y-1.5 text-[11px]">
                                <div className="flex flex-wrap items-center gap-x-2.5 gap-y-1 text-[#1B1F1A] font-semibold">
                                  <span className="inline-flex items-center gap-1">
                                    <img
                                      src="/assets/icons/ikon-detail/det_kendaraan.png"
                                      alt=""
                                      width={14}
                                      height={14}
                                      className="w-3.5 h-3.5 object-contain shrink-0"
                                    />
                                    <span>{medan.vehicle_access}</span>
                                  </span>
                                  {medan.trekking_level && medan.trekking_level.trim() && (
                                    <span className="inline-flex items-center gap-1">
                                      <img
                                        src="/assets/icons/ikon-fasilitas/fac_trekking.png"
                                        alt=""
                                        width={14}
                                        height={14}
                                        className="w-3.5 h-3.5 object-contain shrink-0"
                                      />
                                      <span>{medan.trekking_level}</span>
                                    </span>
                                  )}
                                  {medan.cellular_signal && medan.cellular_signal.trim() && (
                                    <span className="inline-flex items-center gap-1 text-[#4A5248]">
                                      <img
                                        src="/assets/icons/ikon-detail/det_sinyal.png"
                                        alt=""
                                        width={14}
                                        height={14}
                                        className="w-3.5 h-3.5 object-contain shrink-0"
                                      />
                                      <span>{medan.cellular_signal}</span>
                                    </span>
                                  )}
                                </div>
                                <div className="flex flex-wrap items-center gap-1.5 tabular-nums">
                                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-[#F6F3EC] text-[#4A5248] font-medium">
                                    <img
                                      src="/assets/icons/ikon-fasilitas/fac_gazebo.png"
                                      alt=""
                                      width={13}
                                      height={13}
                                      className="w-3.5 h-3.5 object-contain shrink-0"
                                    />
                                    {medan.facilities_list && medan.facilities_list.length > 0
                                      ? `${medan.facilities_list.length} Fasilitas`
                                      : medan.facilities}
                                  </span>
                                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-[#E4E9DA] text-[#234B24] font-bold">
                                    <img
                                      src="/assets/icons/ikon-fasilitas/fac_pemandu.png"
                                      alt=""
                                      width={13}
                                      height={13}
                                      className="w-3.5 h-3.5 object-contain shrink-0"
                                    />
                                    {medan.guide_need}
                                  </span>
                                  {tipsCount > 0 && (
                                    <span
                                      title={primaryTip?.content || 'Lihat detail untuk membaca tips lengkap'}
                                      className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-[#FAF8F3] border border-[#CFD8BE] text-[#234B24] font-semibold"
                                    >
                                      <Sparkles className="w-3 h-3 shrink-0" aria-hidden="true" />
                                      <span>{tipsCount} Tips</span>
                                    </span>
                                  )}
                                </div>
                              </div>
                            ) : (
                              <span className="text-xs text-[#4A5248]">Belum ditetapkan</span>
                            )}
                          </td>

                          <td className="sticky-actions-col py-3.5 px-4 text-right whitespace-nowrap">
                            <div className="inline-flex items-center gap-1.5 justify-end">
                              <button
                                type="button"
                                onClick={() => {
                                  setViewingOrigin('directory');
                                  setViewingDest(dest);
                                }}
                                className="wisgo-press min-h-[34px] px-2.5 py-1.5 rounded-xl bg-stone-50 hover:bg-[#234B24]/10 text-[#234B24] border border-[#234B24]/15 font-bold text-xs inline-flex items-center gap-1"
                              >
                                <Eye className="w-3.5 h-3.5" aria-hidden="true" />
                                <span>Detail</span>
                              </button>

                              <button
                                type="button"
                                onClick={() => handleOpenEditModal(dest)}
                                className="wisgo-press min-h-[34px] px-3 py-1.5 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white font-bold text-xs inline-flex items-center gap-1 shadow-xs"
                              >
                                <Edit3 className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
                                <span>Edit</span>
                              </button>

                              {canDelete && (
                                <button
                                  type="button"
                                  aria-label={`Hapus destinasi ${dest.name}`}
                                  onClick={() => {
                                    setDeletingOrigin('directory');
                                    setDeletingDest(dest);
                                  }}
                                  title="Hapus Destinasi"
                                  className="wisgo-press min-h-[34px] p-2 rounded-xl bg-[#F26B4B]/10 hover:bg-[#F26B4B] hover:text-white text-[#D95637] border border-[#F26B4B]/20"
                                >
                                  <Trash2 className="w-3.5 h-3.5" aria-hidden="true" />
                                </button>
                              )}
                            </div>
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>

            {filteredAndSortedDestinations.length > 0 && (
              <div className="px-4 py-3 lg:px-5 bg-[#FAF8F3] border-t border-[#234B24]/10 flex flex-wrap items-center justify-between gap-3 text-xs text-[#4A5248]">
                <span className="tabular-nums">
                  Menampilkan{' '}
                  <strong className="text-[#1B1F1A]">
                    {pageRangeStart}–{pageRangeEnd}
                  </strong>{' '}
                  dari <strong className="text-[#1B1F1A]">{filteredAndSortedDestinations.length}</strong>{' '}
                  destinasi
                </span>

                <div className="flex flex-wrap items-center gap-3">
                  <div className="flex items-center gap-1.5">
                    <label
                      htmlFor="destinations-page-size"
                      className="text-[11px] font-semibold text-[#4A5248]"
                    >
                      Baris:
                    </label>
                    <select
                      id="destinations-page-size"
                      value={pageSize}
                      onChange={(e) => setPageSize(Number(e.target.value))}
                      className="min-h-[32px] px-2 py-1 rounded-lg bg-white border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A] tabular-nums"
                    >
                      <option value={10}>10</option>
                      <option value={25}>25</option>
                      <option value={50}>50</option>
                      <option value={0}>Semua</option>
                    </select>
                  </div>

                  {pageSize > 0 && totalPages > 1 && (
                    <div className="inline-flex items-center gap-1.5">
                      <button
                        type="button"
                        disabled={safeCurrentPage <= 1}
                        onClick={() => setCurrentPage((p) => Math.max(1, p - 1))}
                        aria-label="Halaman sebelumnya"
                        className="min-h-[32px] px-2.5 py-1 rounded-lg bg-white border border-[#CFD8BE] text-[#1B1F1A] font-bold hover:bg-[#F6F3EC] disabled:opacity-40 disabled:cursor-not-allowed inline-flex items-center gap-1 transition-colors"
                      >
                        <ChevronLeft className="w-3.5 h-3.5" aria-hidden="true" />
                        <span className="hidden sm:inline">Sebelumnya</span>
                      </button>
                      <span className="tabular-nums px-2 font-bold text-[#1B1F1A]">
                        {safeCurrentPage} / {totalPages}
                      </span>
                      <button
                        type="button"
                        disabled={safeCurrentPage >= totalPages}
                        onClick={() => setCurrentPage((p) => Math.min(totalPages, p + 1))}
                        aria-label="Halaman berikutnya"
                        className="min-h-[32px] px-2.5 py-1 rounded-lg bg-white border border-[#CFD8BE] text-[#1B1F1A] font-bold hover:bg-[#F6F3EC] disabled:opacity-40 disabled:cursor-not-allowed inline-flex items-center gap-1 transition-colors"
                      >
                        <span className="hidden sm:inline">Berikutnya</span>
                        <ChevronRight className="w-3.5 h-3.5" aria-hidden="true" />
                      </button>
                    </div>
                  )}
                </div>
              </div>
            )}
          </div>
        </>
      )}

      {activeSubTab === 'trails' && (
        <DestinationTrailsSubTab
          destinations={destinations}
          showToast={showToast}
          onTrailsChanged={(next) => setTrailsList(next)}
        />
      )}

      {activeSubTab === 'minang_dictionary' && (
        <MinangDictionarySubTab showToast={showToast} />
      )}

      {activeSubTab === 'closure_reports' && (
        <DestinationReportsSubTab
          destinations={destinations}
          onRefreshDestinations={() => {
            onRefresh();
            onInboxChanged?.();
          }}
          onInboxChanged={onInboxChanged}
          showToast={showToast}
        />
      )}

      {activeSubTab === 'ugc_submissions' && (
        <UgcSubmissionsSubTab
          onRefreshDestinations={() => {
            onRefresh();
            onInboxChanged?.();
          }}
          onInboxChanged={onInboxChanged}
          onEditSubmission={(dest) => handleOpenEditModal(dest, 'submission')}
          onViewSubmission={(dest) => {
            setViewingOrigin('submission');
            setViewingDest(dest);
          }}
          onDeleteSubmission={(dest) => {
            setDeletingOrigin('submission');
            setDeletingDest(dest);
          }}
          canDelete={canDelete}
          refreshKey={submissionsRefreshTick}
          showToast={showToast}
        />
      )}

      {activeSubTab === 'reviews_moderation' && (
        <TouristReviewsSubTab destinations={destinations} showToast={showToast} />
      )}

      {/* =====================================================================
          MODAL EDITOR DESTINASI 3 BAGIAN (Bagian B = 4 Indikator Medan)
         ===================================================================== */}
      <dialog
        ref={editorDialogRef}
        aria-labelledby="editor-modal-title"
        onClose={() => setEditingDest(null)}
        className="w-full max-w-4xl rounded-[28px] p-0 bg-transparent backdrop:bg-black/60"
      >
        {editingDest && (
          <form
            noValidate
            onSubmit={handleSaveEditorForm}
            className="bg-[#F6F3EC] text-[#1B1F1A] rounded-[28px] border border-[#CFD8BE] shadow-2xl overflow-hidden max-h-[90vh] flex flex-col"
          >
            <div className="shrink-0 bg-[#234B24] text-[#F6F3EC] px-6 py-5 flex items-center justify-between">
              <div>
                <span className="text-[11px] font-extrabold uppercase tracking-wider text-[#A7F3D0]">
                  Formulir Manajemen Destinasi &amp; 4 Indikator Medan ({editingDest.id.toUpperCase()})
                </span>
                <h2
                  id="editor-modal-title"
                  className="text-xl lg:text-2xl font-extrabold text-[#F6F3EC] mt-0.5"
                >
                  {isNewDest
                    ? 'Tambah Destinasi Wisata Baru'
                    : `Perbarui Destinasi: ${editingDest.name}`}
                </h2>
              </div>
              <button
                type="button"
                aria-label="Tutup editor destinasi"
                onClick={() => setEditingDest(null)}
                className="w-11 h-11 rounded-full bg-white/10 hover:bg-[#F26B4B] text-white flex items-center justify-center transition"
              >
                <X className="w-5 h-5" aria-hidden="true" />
              </button>
            </div>

            <div
              role="tablist"
              aria-label="Tahapan Pengisian Data Destinasi"
              className="shrink-0 bg-[#F6F3EC] border-b border-[#234B24]/15 px-6 py-3"
            >
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
                {(
                  [
                    { key: 'A', step: '1', title: 'Profil & Lokasi GPS' },
                    { key: 'B', step: '2', title: 'Medan & Fasilitas' },
                    { key: 'C', step: '3', title: 'Edukasi & Multi-Foto' },
                  ] as const
                ).map((tab) => {
                  const selected = editorTab === tab.key;
                  return (
                    <button
                      key={tab.key}
                      id={`editor-tab-${tab.key}`}
                      type="button"
                      role="tab"
                      aria-selected={selected}
                      onClick={() => handleGoToEditorTab(tab.key)}
                      className={`min-h-[44px] px-3 py-2 rounded-xl text-xs font-semibold transition flex items-center justify-center gap-2 ${selected
                          ? 'bg-[#234B24] text-white font-semibold shadow-sm'
                          : 'bg-white text-[#234B24] hover:bg-[#234B24]/5 border border-[#234B24]/15'
                        }`}
                    >
                      <span
                        className={`w-5 h-5 rounded-full text-[11px] font-extrabold flex items-center justify-center shrink-0 ${selected
                            ? 'bg-white text-[#234B24]'
                            : 'bg-[#234B24]/10 text-[#234B24]'
                          }`}
                      >
                        {tab.step}
                      </span>
                      <span className="truncate">
                        Bagian {tab.key}: {tab.title}
                      </span>
                    </button>
                  );
                })}
              </div>
            </div>

            <div className="flex-1 min-h-0 overflow-y-auto overscroll-contain p-6 space-y-5">
              {editorError && (
                <div
                  role="alert"
                  className="p-3.5 rounded-2xl bg-[#F26B4B]/15 border border-[#F26B4B]/40 text-xs font-bold text-[#9A2E17]"
                >
                  {editorError}
                </div>
              )}
              {/* PANEL A */}
              <div role="tabpanel" aria-labelledby="editor-tab-A" hidden={editorTab !== 'A'}>
                <div className="space-y-5">
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                    <div className="flex flex-col gap-1.5">
                      <label htmlFor="dest-name" className="text-xs font-bold text-[#1B1F1A]">
                        Nama Destinasi Wisata *
                      </label>
                      <input
                        id="dest-name"
                        type="text"
                        required
                        placeholder="Contoh: Lembah Harau & Sarasah Bunta…"
                        value={editingDest.name}
                        onChange={(e) => {
                          clearFieldError('name');
                          setEditingDest({
                            ...editingDest,
                            name: e.target.value,
                            slug: toDestinationSlug(e.target.value),
                          });
                        }}
                        className={`min-h-[48px] px-4 py-2.5 rounded-2xl bg-white border text-sm font-bold ${
                          fieldErrors.name ? 'border-[#D95637]' : 'border-[#767676]'
                        }`}
                      />
                      {fieldErrors.name && (
                        <p className="text-[11px] font-semibold text-[#D95637]">
                          {fieldErrors.name}
                        </p>
                      )}
                    </div>

                    <div className="flex flex-col gap-1.5">
                      <label htmlFor="dest-regency" className="text-xs font-bold text-[#1B1F1A]">
                        Wilayah Kabupaten / Kota (19 Kab/Kota) *
                      </label>
                      <SearchableSelect
                        id="dest-regency"
                        ariaLabel="Pilih wilayah kabupaten atau kota destinasi"
                        value={editingDest.city_regency}
                        onChange={(val) => {
                          clearFieldError('city_regency');
                          setEditingDest({ ...editingDest, city_regency: val });
                        }}
                        placeholder="Pilih kabupaten / kota…"
                        searchPlaceholder="Cari kabupaten/kota…"
                        emptyText="Kabupaten/kota tidak ditemukan."
                        className="w-full"
                        buttonClassName={`min-h-[48px] px-4 py-2.5 rounded-2xl bg-white border hover:border-[#234B24] text-sm font-semibold ${
                          fieldErrors.city_regency
                            ? 'border-[#D95637] text-[#7F1D1D]'
                            : editingDest.city_regency
                              ? 'border-[#767676] text-[#1B1F1A]'
                              : 'border-[#767676] text-[#767676]'
                        }`}
                        options={SUMBAR_REGENCIES.filter((r) => r !== 'Semua Kab/Kota').map((reg) => ({
                          value: reg,
                          label: reg,
                        }))}
                      />
                      {fieldErrors.city_regency && (
                        <p className="text-[11px] font-semibold text-[#D95637]">
                          {fieldErrors.city_regency}
                        </p>
                      )}
                    </div>
                  </div>

                  <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
                    <div className="flex flex-col gap-1.5">
                      <label htmlFor="dest-category" className="text-xs font-bold text-[#1B1F1A]">
                        Kategori Destinasi *
                      </label>
                      <div className="flex items-center gap-2">
                        <div className="w-11 h-12 rounded-2xl bg-[#F6F3EC] border border-[#234B24]/20 p-2 flex items-center justify-center shrink-0">
                          <img
                            src={resolveCategoryIcon(editingDest.category_id, editingDest.category)}
                            alt={editingDest.category || 'Kategori'}
                            onError={(e) => {
                              const fallback = getCategorySvgPath(editingDest.category);
                              if (e.currentTarget.src !== window.location.origin + fallback) {
                                e.currentTarget.src = fallback;
                              }
                            }}
                            className="w-full h-full object-contain"
                          />
                        </div>
                        {(() => {
                          const matchedOption = destCategories.find(
                            (c) =>
                              (editingDest.category_id && c.id === editingDest.category_id) ||
                              (editingDest.category &&
                                c.name.toLowerCase() === editingDest.category.toLowerCase())
                          );
                          const customOptionValue = !matchedOption && editingDest.category
                            ? editingDest.category_id || `custom:${editingDest.category}`
                            : null;
                          const selectVal = matchedOption?.id || customOptionValue || '';
                          return (
                            <select
                              id="dest-category"
                              value={selectVal}
                              onChange={(e) => {
                                const picked = destCategories.find((c) => c.id === e.target.value);
                                if (!picked) return;
                                clearFieldError('category');
                                const smartIcon = resolveDestinationIconItem(
                                  getDefaultIconKeyForCategory(picked.name, editingDest.name)
                                );
                                const pickedRequiresTrekking = resolveCategoryRequiresTrekking(
                                  picked.id,
                                  picked.name
                                );
                                const prevTrekking = normalizeCanonicalTrekkingLevel(
                                  editingDest.medan_indicator?.trekking_level
                                );
                                const nextTrekking = pickedRequiresTrekking
                                  ? (CANONICAL_TREKKING_LEVELS as readonly string[]).includes(prevTrekking)
                                    ? prevTrekking
                                    : ''
                                  : '';
                                if (!pickedRequiresTrekking) clearFieldError('trekking_level');
                                setEditingDest({
                                  ...editingDest,
                                  category: picked.name,
                                  category_id: picked.id,
                                  icon_key: isNewDest ? smartIcon.key : editingDest.icon_key || smartIcon.key,
                                  icon_asset: isNewDest
                                    ? smartIcon.mobileAssetPath
                                    : editingDest.icon_asset || smartIcon.mobileAssetPath,
                                  is_hidden_gem:
                                    picked.name === 'Hidden Gem' ? true : editingDest.is_hidden_gem,
                                  medan_indicator: editingDest.medan_indicator
                                    ? {
                                        ...editingDest.medan_indicator,
                                        trekking_level: nextTrekking,
                                      }
                                    : editingDest.medan_indicator,
                                });
                              }}
                              className={`flex-1 min-w-0 min-h-[48px] px-3.5 py-2.5 rounded-2xl bg-white border text-sm font-semibold ${
                                fieldErrors.category
                                  ? 'border-[#D95637] text-[#7F1D1D]'
                                  : selectVal
                                    ? 'border-[#767676] text-[#1B1F1A]'
                                    : 'border-[#767676] text-[#767676]'
                              }`}
                            >
                              <option value="" disabled>
                                Pilih kategori destinasi…
                              </option>
                              {customOptionValue && (
                                <option value={customOptionValue}>
                                  {editingDest.category} (Kategori Usulan)
                                </option>
                              )}
                              {destCategories
                                .filter(
                                  (cat) =>
                                    cat.is_active !== false ||
                                    cat.id === editingDest.category_id ||
                                    cat.name.toLowerCase() === (editingDest.category || '').toLowerCase()
                                )
                                .map((cat) => (
                                  <option key={cat.id} value={cat.id}>
                                    {cat.name}
                                    {cat.requires_trekking ? ' (Wajib Trekking)' : ''}
                                    {cat.is_active === false ? ' [Non-Aktif]' : ''}
                                  </option>
                                ))}
                            </select>
                          );
                        })()}
                      </div>
                      {fieldErrors.category ? (
                        <p className="text-[11px] font-semibold text-[#D95637]">
                          {fieldErrors.category}
                        </p>
                      ) : (
                        <p className="text-[11px] font-medium text-[#4A5248]">
                          {!editingDest.category && !editingDest.category_id
                            ? 'Pilih kategori destinasi untuk menentukan indikator jalur di Bagian B.'
                            : resolveCategoryRequiresTrekking(
                                  editingDest.category_id,
                                  editingDest.category
                                )
                              ? 'Kategori ini wajib mengisi Tingkat Kesulitan Trekking di Bagian B.'
                              : 'Kategori Non-Trekking — field Tingkat Kesulitan Trekking otomatis disembunyikan.'}
                        </p>
                      )}
                    </div>

                    <div className="flex flex-col gap-1.5">
                      <label htmlFor="dest-lat" className="text-xs font-bold text-[#1B1F1A]">
                        Latitude GPS *
                      </label>
                      <input
                        id="dest-lat"
                        type="text"
                        inputMode="decimal"
                        required
                        value={latDraft}
                        onChange={(e) => {
                          const raw = e.target.value.replace(',', '.');
                          if (!/^-?\d*\.?\d*$/.test(raw)) return;
                          setLatDraft(raw);
                          if (raw !== '' && raw !== '-' && raw !== '.' && raw !== '-.') {
                            const lat = Number(raw);
                            if (Number.isFinite(lat)) {
                              setEditingDest({
                                ...editingDest,
                                latitude: lat,
                              });
                            }
                          }
                        }}
                        onBlur={() => {
                          const lat = Number(latDraft);
                          if (latDraft.trim() === '' || !Number.isFinite(lat)) {
                            setLatDraft(String(editingDest.latitude));
                          } else {
                            setEditingDest({ ...editingDest, latitude: lat });
                          }
                        }}
                        placeholder="-0.9471"
                        className="min-h-[48px] px-4 py-2.5 rounded-2xl bg-white border border-[#767676] text-sm font-mono"
                      />
                    </div>

                    <div className="flex flex-col gap-1.5">
                      <label htmlFor="dest-lng" className="text-xs font-bold text-[#1B1F1A]">
                        Longitude GPS *
                      </label>
                      <input
                        id="dest-lng"
                        type="text"
                        inputMode="decimal"
                        required
                        value={lngDraft}
                        onChange={(e) => {
                          const raw = e.target.value.replace(',', '.');
                          if (!/^-?\d*\.?\d*$/.test(raw)) return;
                          setLngDraft(raw);
                          if (raw !== '' && raw !== '-' && raw !== '.' && raw !== '-.') {
                            const lng = Number(raw);
                            if (Number.isFinite(lng)) {
                              setEditingDest({
                                ...editingDest,
                                longitude: lng,
                              });
                            }
                          }
                        }}
                        onBlur={() => {
                          const lng = Number(lngDraft);
                          if (lngDraft.trim() === '' || !Number.isFinite(lng)) {
                            setLngDraft(String(editingDest.longitude));
                          } else {
                            setEditingDest({ ...editingDest, longitude: lng });
                          }
                        }}
                        placeholder="100.4172"
                        className="min-h-[48px] px-4 py-2.5 rounded-2xl bg-white border border-[#767676] text-sm font-mono"
                      />
                    </div>

                    {/* Toggle Aktifkan Check-In GPS + Input Manual Poin Check-In Destinasi */}
                    <div className="sm:col-span-3 p-4 rounded-2xl bg-white border border-[#CFD8BE] space-y-3">
                      <label className="flex items-start gap-3 p-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 cursor-pointer">
                        <input
                          type="checkbox"
                          checked={Boolean(editingDest.checkin_enabled)}
                          onChange={(e) =>
                            setEditingDest({
                              ...editingDest,
                              checkin_enabled: e.target.checked,
                            })
                          }
                          className="mt-0.5 h-4 w-4 rounded border-[#234B24] accent-[#234B24]"
                        />
                        <div className="text-xs leading-relaxed">
                          <div className="font-extrabold text-[#1B1F1A]">
                            Aktifkan Check-In GPS &amp; Hadiah XP untuk Destinasi Ini
                          </div>
                          <div className="text-[11px] text-[#4A5248]">
                            Jika dicentang, wisatawan dapat melakukan check-in GPS dalam radius yang ditentukan (50–2000 m) dan memperoleh XP sesuai bobot di bawah ini.
                          </div>
                        </div>
                      </label>
                      <div className="flex flex-col sm:flex-row sm:items-end justify-between gap-3">
                        <div className="flex flex-col gap-1.5 sm:w-64">
                          <label htmlFor="dest-checkin-points" className="text-xs font-bold text-[#1B1F1A]">
                            Poin Check-In Destinasi (Input Manual) *
                          </label>
                          <div className="flex items-center gap-2">
                            <input
                              id="dest-checkin-points"
                              type="number"
                              min={10}
                              max={2000}
                              step={10}
                              required
                              value={pointsDraft}
                              onChange={(e) => {
                                const raw = e.target.value;
                                setPointsDraft(raw);
                                if (raw.trim() !== '') {
                                  const parsed = Number(raw);
                                  if (Number.isFinite(parsed) && parsed >= 0) {
                                    setEditingDest({
                                      ...editingDest,
                                      checkin_points: parsed,
                                    });
                                  }
                                }
                              }}
                              onBlur={() => {
                                const clamped = Math.min(2000, Math.max(10, Number(pointsDraft) || 50));
                                setPointsDraft(String(clamped));
                                setEditingDest({ ...editingDest, checkin_points: clamped });
                              }}
                              className="flex-1 min-h-[44px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#234B24]/20 text-sm font-mono font-extrabold text-[#234B24]"
                            />
                            <span className="text-xs font-bold text-[#5A655A] shrink-0">poin</span>
                          </div>
                          <div className="flex flex-wrap items-center gap-1 pt-0.5">
                            {[50, 100, 150, 250, 300].map((pts) => (
                              <button
                                key={pts}
                                type="button"
                                onClick={() =>
                                  setEditingDest({
                                    ...editingDest,
                                    checkin_points: pts,
                                  })
                                }
                                className={`px-2 py-0.5 rounded-lg text-[10px] font-bold border transition ${
                                  (editingDest.checkin_points ?? 50) === pts
                                    ? 'bg-[#234B24] text-white border-[#234B24]'
                                    : 'bg-[#F6F3EC] text-[#234B24] border-[#CFD8BE] hover:border-[#234B24]/40'
                                }`}
                              >
                                +{pts}
                              </button>
                            ))}
                          </div>
                        </div>

                        <div className="flex-1 px-3.5 py-2.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/10 text-[11px] text-[#4A5248] space-y-1">
                          <div className="font-extrabold text-[#234B24]">Panduan Patokan Poin (Referensi Admin):</div>
                          <ul className="space-y-0.5 list-disc list-inside">
                            <li>
                              <strong>50–100 poin:</strong> Akses mudah, dekat jalan utama / ramah keluarga.
                            </li>
                            <li>
                              <strong>150–250 poin:</strong> Perlu tenaga ekstra, tracking ringan, atau jarak tempuh menengah.
                            </li>
                            <li>
                              <strong>300–500 poin:</strong> Jalur menantang, pendakian, atau akses terpencil.
                            </li>
                          </ul>
                        </div>
                      </div>
                    </div>

                    {/* Helper Paste Link Google Maps / GPS + Pratinjau Pin Peta */}
                    <div className="sm:col-span-3 p-4 rounded-2xl bg-white border border-[#CFD8BE] space-y-3">
                      <div className="flex flex-wrap items-center justify-between gap-2">
                        <span className="text-xs font-extrabold text-[#234B24] inline-flex items-center gap-1.5">
                          <Link2 className="w-3.5 h-3.5" aria-hidden="true" />
                          Ambil Koordinat Otomatis dari Link Google Maps / GPS
                        </span>
                        <div className="flex items-center gap-2">
                          <button
                            type="button"
                            onClick={handleUseCurrentGps}
                            disabled={locatingGps}
                            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-xs font-bold bg-[#E4E9DA] text-[#234B24] hover:bg-[#d7e0c8] disabled:opacity-60 transition"
                          >
                            <LocateFixed className="w-3.5 h-3.5" aria-hidden="true" />
                            {locatingGps ? 'Mencari GPS...' : 'Lokasi Saya'}
                          </button>
                          <a
                            href={`https://www.google.com/maps/search/?api=1&query=${editingDest.latitude},${editingDest.longitude}`}
                            target="_blank"
                            rel="noreferrer"
                            className="inline-flex items-center gap-1 px-3 py-1.5 rounded-xl text-xs font-bold bg-[#F6F3EC] text-[#1B1F1A] border border-[#CFD8BE] hover:bg-[#ece6d9] transition"
                          >
                            <ExternalLink className="w-3.5 h-3.5" aria-hidden="true" />
                            Cek di Google Maps
                          </a>
                        </div>
                      </div>

                      <div className="flex flex-col sm:flex-row gap-2">
                        <input
                          type="text"
                          value={mapsPasteInput}
                          onChange={(e) => {
                            setMapsPasteInput(e.target.value);
                            if (mapsPasteStatus) setMapsPasteStatus(null);
                          }}
                          onPaste={(e) => {
                            const pasted = e.clipboardData.getData('text').trim();
                            if (
                              parseCoordinatesFromText(pasted) ||
                              /^https?:\/\/(?:maps\.app\.goo\.gl|goo\.gl\/maps)\//i.test(pasted)
                            ) {
                              e.preventDefault();
                              setMapsPasteInput(pasted);
                              void handleApplyMapsPaste(pasted);
                            }
                          }}
                          placeholder="Tempel link Google Maps (maps.app.goo.gl / !3d!4d / @lat,lng) atau -0.3056, 100.3692"
                          className="flex-1 min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono"
                        />
                        <button
                          type="button"
                          disabled={resolvingMapsUrl}
                          onClick={() => void handleApplyMapsPaste()}
                          className="min-h-[42px] px-4 py-2 rounded-xl bg-[#234B24] text-white text-xs font-bold hover:bg-[#1b3a1c] disabled:opacity-60 transition shrink-0"
                        >
                          {resolvingMapsUrl ? 'Mengurai...' : 'Ekstrak Koordinat'}
                        </button>
                      </div>

                      {mapsPasteStatus && (
                        <p
                          className={`text-xs font-semibold ${
                            mapsPasteStatus.type === 'success'
                              ? 'text-[#1E9E5A]'
                              : mapsPasteStatus.type === 'warning'
                              ? 'text-amber-700'
                              : 'text-red-600'
                          }`}
                        >
                          {mapsPasteStatus.text}
                        </p>
                      )}

                      {Number.isFinite(editingDest.latitude) && Number.isFinite(editingDest.longitude) && (
                        <div className="rounded-xl overflow-hidden border border-[#CFD8BE] bg-[#F6F3EC]">
                          <iframe
                            title="Pratinjau Lokasi Destinasi"
                            src={`https://www.openstreetmap.org/export/embed.html?bbox=${
                              editingDest.longitude - 0.015
                            }%2C${editingDest.latitude - 0.01}%2C${
                              editingDest.longitude + 0.015
                            }%2C${editingDest.latitude + 0.01}&layer=mapnik&marker=${
                              editingDest.latitude
                            }%2C${editingDest.longitude}`}
                            className="w-full h-40 border-0"
                            loading="lazy"
                          />
                        </div>
                      )}
                    </div>
                  </div>

                  <fieldset className="p-5 rounded-3xl bg-white border border-[#CFD8BE]">
                    <legend className="text-xs font-extrabold uppercase tracking-wider text-[#234B24] px-2">
                      Pengaturan Check-In GPS &amp; Operasional Kawasan
                    </legend>
                    <div className="mt-2 grid grid-cols-1 sm:grid-cols-2 gap-4">
                      <div className="flex flex-col gap-1">
                        <label htmlFor="stat-checkin-radius" className="text-xs font-bold text-[#1B1F1A]">
                          Radius Check-In GPS (m) *
                          <span className="block text-[10px] font-medium text-[#5A6657]">50–2000 m · Challenge lokasi terdekat</span>
                        </label>
                        <input
                          id="stat-checkin-radius"
                          type="number"
                          min={50}
                          max={2000}
                          step={25}
                          required
                          value={radiusDraft}
                          onChange={(e) => {
                            const raw = e.target.value;
                            setRadiusDraft(raw);
                            if (raw.trim() !== '') {
                              const parsed = Number(raw);
                              if (Number.isFinite(parsed) && parsed > 0) {
                                setEditingDest({
                                  ...editingDest,
                                  checkin_radius_m: parsed,
                                });
                              }
                            }
                          }}
                          onBlur={() => {
                            const clamped = Math.min(
                              2000,
                              Math.max(50, Number(radiusDraft) || DEFAULT_CHECKIN_RADIUS_M)
                            );
                            setRadiusDraft(String(clamped));
                            setEditingDest({ ...editingDest, checkin_radius_m: clamped });
                          }}
                          className="min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#767676] text-sm font-bold text-[#234B24]"
                        />
                      </div>

                      <div className="flex flex-col gap-1">
                        <label htmlFor="dest-hours" className="text-xs font-bold text-[#1B1F1A]">
                          Jam Operasional
                          <span className="block text-[10px] font-medium text-[#5A6657]">WIB · tampil di detail destinasi</span>
                        </label>
                        <input
                          id="dest-hours"
                          type="text"
                          placeholder="08:00 - 17:00 WIB"
                          value={editingDest.opening_hours ?? ''}
                          onChange={(e) =>
                            setEditingDest({ ...editingDest, opening_hours: e.target.value })
                          }
                          className="min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#767676] text-sm font-medium"
                        />
                      </div>
                    </div>
                  </fieldset>

                  <div className="flex flex-col gap-1.5">
                    <label htmlFor="dest-desc" className="text-xs font-bold text-[#1B1F1A]">
                      Deskripsi Ringkas Kawasan Wisata *
                    </label>
                    <textarea
                      id="dest-desc"
                      rows={3}
                      value={editingDest.description}
                      onChange={(e) => {
                        clearFieldError('description');
                        setEditingDest({ ...editingDest, description: e.target.value });
                      }}
                      placeholder="Tuliskan daya tarik utama, sejarah nagari, dan keunikan alam…"
                      className={`p-3.5 rounded-2xl bg-white border text-sm ${
                        fieldErrors.description ? 'border-[#D95637]' : 'border-[#767676]'
                      }`}
                    />
                    {fieldErrors.description && (
                      <p className="text-[11px] font-semibold text-[#D95637]">
                        {fieldErrors.description}
                      </p>
                    )}
                  </div>

                  <div className="p-4 rounded-2xl bg-white border border-[#234B24]/20 space-y-3">
                    {isNewDest ? (
                      <>
                        <label
                          htmlFor="dest-notify-nearby"
                          className="flex items-start gap-2.5 cursor-pointer"
                        >
                          <input
                            id="dest-notify-nearby"
                            type="checkbox"
                            checked={notifyNearby}
                            onChange={(e) => setNotifyNearby(e.target.checked)}
                            className="mt-0.5 w-4 h-4 accent-[#234B24]"
                          />
                          <div className="flex-1">
                            <span className="text-xs font-extrabold text-[#234B24] inline-flex items-center gap-1.5">
                              <Bell className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
                              <span>Kirim Push Notifikasi ke Wisatawan Sekitar</span>
                            </span>
                            <p className="text-[11px] text-[#4A5248] mt-0.5 leading-relaxed">
                              Kirim pengumuman otomatis ke pengguna WISGO yang berada dalam radius tertentu dari koordinat destinasi baru ini.
                            </p>
                          </div>
                        </label>

                        {notifyNearby && (
                          <DiscoveryRadiusControl
                            label="Radius Notifikasi & Beranda:"
                            radiusKm={notifyRadiusKm}
                            onChange={setNotifyRadiusKm}
                            showToast={showToast}
                          />
                        )}

                        {notifyNearby && !backendOnline && (
                          <p className="text-[11px] font-semibold text-amber-800 bg-amber-50 border border-amber-200 rounded-xl px-3 py-2">
                            Server backend sedang luring — destinasi akan tersimpan lokal, namun push notifikasi TIDAK akan dikirim hingga server aktif.
                          </p>
                        )}
                      </>
                    ) : (
                      <>
                        <div className="space-y-0.5">
                          <span className="text-xs font-extrabold text-[#234B24] inline-flex items-center gap-1.5">
                            <Bell className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
                            <span>Jarak Notifikasi &amp; Penemuan Beranda (Global)</span>
                          </span>
                          <p className="text-[11px] text-[#4A5248] leading-relaxed">
                            Mengatur batas radius (km) untuk Popup Beranda, Showcase, dan Lonceng Notifikasi. Push FCM hanya dikirim 1× saat destinasi baru terbit.
                          </p>
                        </div>

                        <DiscoveryRadiusControl
                          label="Radius Notifikasi & Beranda:"
                          radiusKm={notifyRadiusKm}
                          onChange={setNotifyRadiusKm}
                          showToast={showToast}
                        />
                      </>
                    )}
                  </div>
                </div>
              </div>

              {/* PANEL B: 4 INDIKATOR KESIAPAN MEDAN */}
              <div role="tabpanel" aria-labelledby="editor-tab-B" hidden={editorTab !== 'B'}>
                <div className="space-y-5">
                  <div className="p-4 rounded-2xl bg-[#E4E9DA] border border-[#CFD8BE] text-xs text-[#1B1F1A]">
                    <strong>4 Indikator Kesiapan Medan (Standar Aplikasi WISGO):</strong> Meliputi Akses Kendaraan, Tingkat Trekking, Ketersediaan Fasilitas Resmi, dan Kebutuhan Pemandu Lokal. Kondisi cuaca ditarik langsung dari integrasi Open-Meteo Live.
                  </div>

                  <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                    <div className="bg-white p-5 rounded-2xl border border-[#CFD8BE] space-y-2.5">
                      <label
                        htmlFor="medan-vehicle"
                        className="text-xs font-extrabold uppercase text-[#234B24] flex items-center gap-2"
                      >
                        <img
                          src="/assets/icons/ikon-detail/det_kendaraan.png"
                          alt=""
                          className="w-5 h-5 object-contain shrink-0"
                        />
                        1. Akses Kendaraan (Multi-Pilih)
                      </label>
                      {(() => {
                        const currentRaw = editingDest.medan_indicator?.vehicle_access || '';
                        const selectedTokens = parseVehicleAccessTokens(currentRaw);
                        const toggleOption = (opt: string) => {
                          clearFieldError('vehicle_access');
                          const hasOpt = selectedTokens.some(
                            (t) => t.toLowerCase() === opt.toLowerCase()
                          );
                          const nextTokens = hasOpt
                            ? selectedTokens.filter((t) => t.toLowerCase() !== opt.toLowerCase())
                            : [...selectedTokens, opt];
                          setEditingDest({
                            ...editingDest,
                            medan_indicator: {
                              ...editingDest.medan_indicator!,
                              vehicle_access: nextTokens.join(', '),
                            },
                          });
                        };
                        return (
                          <>
                            <div className="flex flex-wrap gap-1.5" role="group" aria-label="Pilih akses kendaraan">
                              {MOBILE_VEHICLE_ACCESS_OPTIONS.map((opt) => {
                                const isActive = selectedTokens.some(
                                  (t) => t.toLowerCase() === opt.toLowerCase()
                                );
                                return (
                                  <button
                                    key={opt}
                                    type="button"
                                    aria-pressed={isActive}
                                    onClick={() => toggleOption(opt)}
                                    className={`px-2.5 py-1.5 rounded-xl text-[11px] font-bold border transition ${
                                      isActive
                                        ? 'bg-[#234B24] text-white border-[#234B24] shadow-xs'
                                        : 'bg-[#F6F3EC] text-[#4A5248] border-[#CFD8BE] hover:border-[#234B24]/40'
                                    }`}
                                  >
                                    {isActive ? '✓ ' : '+ '}
                                    {opt}
                                  </button>
                                );
                              })}
                            </div>
                            <input
                              id="medan-vehicle"
                              type="text"
                              value={currentRaw}
                              onChange={(e) => {
                                clearFieldError('vehicle_access');
                                setEditingDest({
                                  ...editingDest,
                                  medan_indicator: {
                                    ...editingDest.medan_indicator!,
                                    vehicle_access: e.target.value,
                                  },
                                });
                              }}
                              placeholder="Pilih jenis kendaraan yang bisa masuk atau ketik akses…"
                              className={`w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border text-xs font-bold text-[#1B1F1A] ${
                                fieldErrors.vehicle_access
                                  ? 'border-[#D95637]'
                                  : 'border-[#CFD8BE]'
                              }`}
                            />
                            {fieldErrors.vehicle_access && (
                              <p className="text-[11px] font-semibold text-[#D95637]">
                                {fieldErrors.vehicle_access}
                              </p>
                            )}
                          </>
                        );
                      })()}
                    </div>

                    {(() => {
                      const catRequiresTrekking = resolveCategoryRequiresTrekking(
                        editingDest.category_id,
                        editingDest.category
                      );
                      if (!catRequiresTrekking) {
                        return (
                          <div className="bg-[#F6F3EC]/80 p-5 rounded-2xl border border-dashed border-[#CFD8BE] flex flex-col justify-center space-y-1.5">
                            <div className="text-xs font-extrabold uppercase text-[#4A5248] flex items-center gap-2">
                              <img
                                src="/assets/icons/ikon-fasilitas/fac_trekking.png"
                                alt=""
                                className="w-5 h-5 object-contain shrink-0 opacity-60"
                              />
                              <span>2. Tingkat Kesulitan Trekking (Tidak Berlaku)</span>
                            </div>
                            <p className="text-xs text-[#4A5248] leading-relaxed">
                              Kategori <strong className="text-[#1B1F1A]">{editingDest.category}</strong>{' '}
                              ditandai sebagai <strong>Non-Trekking</strong> di Master Kategori, sehingga field
                              ini disembunyikan dan otomatis dikosongkan saat disimpan.
                            </p>
                          </div>
                        );
                      }
                      const currentTrekking = normalizeCanonicalTrekkingLevel(
                        editingDest.medan_indicator?.trekking_level
                      );
                      return (
                        <div className="bg-white p-5 rounded-2xl border border-[#CFD8BE] space-y-2">
                          <label
                            htmlFor="medan-trekking"
                            className="text-xs font-extrabold uppercase text-[#234B24] flex items-center gap-2"
                          >
                            <img
                              src="/assets/icons/ikon-fasilitas/fac_trekking.png"
                              alt=""
                              className="w-5 h-5 object-contain shrink-0"
                            />
                            <span>2. Tingkat Kesulitan Trekking *</span>
                          </label>
                          <select
                            id="medan-trekking"
                            required
                            value={currentTrekking}
                            onChange={(e) => {
                              clearFieldError('trekking_level');
                              setEditingDest({
                                ...editingDest,
                                medan_indicator: {
                                  ...editingDest.medan_indicator!,
                                  trekking_level: e.target.value,
                                },
                              });
                            }}
                            className={`w-full min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border text-sm font-bold ${
                              fieldErrors.trekking_level
                                ? 'border-[#D95637] text-[#7F1D1D]'
                                : !currentTrekking
                                  ? 'border-[#767676] text-[#767676]'
                                  : 'border-[#767676] text-[#1B1F1A]'
                            }`}
                          >
                            <option value="" disabled>
                              Pilih tingkat kesulitan jalur…
                            </option>
                            <option value="Datar / Mudah">Datar / Mudah (Ramah Keluarga &amp; Lansia)</option>
                            <option value="Sedang">Sedang (Jalur Tanah / Tanjakan Berundak)</option>
                            <option value="Curam / Ekstrem">Curam / Ekstrem (Wajib Fisik Prima)</option>
                          </select>
                          {fieldErrors.trekking_level && (
                            <p className="text-[11px] font-semibold text-[#D95637]">
                              {fieldErrors.trekking_level}
                            </p>
                          )}
                        </div>
                      );
                    })()}

                    <div className="bg-white p-5 rounded-2xl border border-[#CFD8BE] space-y-2 md:col-span-2">
                      <div className="flex flex-wrap items-center justify-between gap-2">
                        <span className="text-xs font-extrabold uppercase text-[#234B24] flex items-center gap-2">
                          <img
                            src="/assets/icons/ikon-fasilitas/fac_gazebo.png"
                            alt=""
                            className="w-5 h-5 object-contain shrink-0"
                          />
                          3. Ketersediaan Fasilitas (Multi-Pilih)
                        </span>
                        <div className="flex items-center gap-2">
                          <span className="px-2.5 py-0.5 rounded-full bg-[#E4E9DA] text-[#234B24] text-[11px] font-bold">
                            {(editingDest.medan_indicator?.facilities_list || []).length} dipilih
                          </span>
                          <button
                            type="button"
                            onClick={() => {
                              setCategoryModalTab('facility');
                              setShowCategoryModal(true);
                            }}
                            className="px-2.5 py-1 rounded-lg bg-[#F6F3EC] hover:bg-[#E4E9DA] border border-[#CFD8BE] text-[#234B24] text-[11px] font-bold inline-flex items-center gap-1 transition"
                          >
                            <Layers className="w-3 h-3" aria-hidden="true" />
                            <span>Kelola Master Fasilitas</span>
                          </button>
                        </div>
                      </div>
                      <div className="flex flex-wrap gap-2 pt-1">
                        {masterFacilities.map((fac) => {
                          const selected = (
                            editingDest.medan_indicator?.facilities_list || []
                          ).some((f) => f.toLowerCase() === fac.name.toLowerCase());
                          return (
                            <button
                              key={fac.id}
                              type="button"
                              onClick={() => handleToggleFacility(fac.name)}
                              className={`px-3 py-1.5 rounded-xl text-xs font-bold border transition inline-flex items-center gap-1.5 ${
                                selected
                                  ? 'bg-[#234B24] text-white border-[#234B24] shadow-sm'
                                  : 'bg-[#F6F3EC] text-[#1B1F1A] border-[#CFD8BE] hover:border-[#234B24]/50'
                              }`}
                            >
                              {fac.icon_url && (
                                <img
                                  src={fac.icon_url}
                                  alt=""
                                  className="w-4 h-4 object-contain shrink-0"
                                />
                              )}
                              <span>{fac.name}</span>
                            </button>
                          );
                        })}
                      </div>
                      <p className="text-[11px] text-[#5A655A]">
                        Ringkasan otomatis:{' '}
                        <strong className="text-[#234B24]">
                          {editingDest.medan_indicator?.facilities || 'Belum Ada'}
                        </strong>
                      </p>
                    </div>

                    <div className="bg-white p-5 rounded-2xl border border-[#CFD8BE] space-y-2">
                      <label
                        htmlFor="medan-guide"
                        className="text-xs font-extrabold uppercase text-[#234B24] flex items-center gap-2"
                      >
                        <img
                          src="/assets/icons/ikon-fasilitas/fac_pemandu.png"
                          alt=""
                          className="w-5 h-5 object-contain shrink-0"
                        />
                        4. Kebutuhan Pemandu Lokal / Pokdarwis *
                      </label>
                      {(() => {
                        const rawGuide = (editingDest.medan_indicator?.guide_need || '').trim();
                        const guideVal = rawGuide ? normalizeGuideNeed(rawGuide) : '';
                        return (
                          <>
                            <select
                              id="medan-guide"
                              value={guideVal}
                              onChange={(e) => {
                                clearFieldError('guide_need');
                                setEditingDest({
                                  ...editingDest,
                                  medan_indicator: {
                                    ...editingDest.medan_indicator!,
                                    guide_need: e.target.value,
                                  },
                                });
                              }}
                              className={`w-full min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border text-sm font-bold ${
                                fieldErrors.guide_need
                                  ? 'border-[#D95637] text-[#7F1D1D]'
                                  : guideVal
                                    ? 'border-[#767676] text-[#1B1F1A]'
                                    : 'border-[#767676] text-[#767676]'
                              }`}
                            >
                              <option value="" disabled>
                                Pilih kebutuhan pemandu lokal…
                              </option>
                              <option value="Mandiri">Mandiri (Jalur Terbuka &amp; Rambu Jelas)</option>
                              <option value="Disarankan">Disarankan Pemandu Lokal</option>
                              <option value="Wajib Pemandu Lokal">
                                Wajib Pemandu Lokal (Kawasan Hutan / Sensitif)
                              </option>
                            </select>
                            {fieldErrors.guide_need && (
                              <p className="text-[11px] font-semibold text-[#D95637]">
                                {fieldErrors.guide_need}
                              </p>
                            )}
                          </>
                        );
                      })()}
                    </div>

                    <div className="bg-white p-5 rounded-2xl border border-[#CFD8BE] space-y-2">
                      <label
                        htmlFor="medan-signal"
                        className="text-xs font-extrabold uppercase text-[#234B24] flex items-center gap-2"
                      >
                        <img
                          src="/assets/icons/ikon-detail/det_sinyal.png"
                          alt=""
                          className="w-5 h-5 object-contain shrink-0"
                        />
                        5. Kondisi Sinyal Seluler *
                      </label>
                      {(() => {
                        const rawSig = (editingDest.medan_indicator?.cellular_signal || '').trim();
                        const sigVal = rawSig ? normalizeCellularSignal(rawSig) : '';
                        return (
                          <>
                            <select
                              id="medan-signal"
                              value={sigVal}
                              onChange={(e) => {
                                clearFieldError('cellular_signal');
                                setEditingDest({
                                  ...editingDest,
                                  medan_indicator: {
                                    ...editingDest.medan_indicator!,
                                    cellular_signal: e.target.value,
                                  },
                                });
                              }}
                              className={`w-full min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border text-sm font-bold ${
                                fieldErrors.cellular_signal
                                  ? 'border-[#D95637] text-[#7F1D1D]'
                                  : sigVal
                                    ? 'border-[#767676] text-[#1B1F1A]'
                                    : 'border-[#767676] text-[#767676]'
                              }`}
                            >
                              <option value="" disabled>
                                Pilih kondisi sinyal seluler di lokasi…
                              </option>
                              {CELLULAR_SIGNAL_OPTIONS.map((sig) => (
                                <option key={sig} value={sig}>
                                  {sig}
                                </option>
                              ))}
                            </select>
                            {fieldErrors.cellular_signal && (
                              <p className="text-[11px] font-semibold text-[#D95637]">
                                {fieldErrors.cellular_signal}
                              </p>
                            )}
                          </>
                        );
                      })()}
                    </div>
                  </div>

                  <div className="flex flex-col gap-1.5">
                    <label htmlFor="medan-notes" className="text-xs font-bold text-[#1B1F1A]">
                      Catatan Medan &amp; Kesiapan Fisik Lapangan (terrain_note)
                    </label>
                    <textarea
                      id="medan-notes"
                      rows={2}
                      placeholder="Contoh: Gunakan sepatu trekking anti-selip saat musim hujan..."
                      value={
                        editingDest.medan_indicator?.terrain_note ||
                        editingDest.medan_indicator?.readiness_notes ||
                        ''
                      }
                      onChange={(e) =>
                        setEditingDest({
                          ...editingDest,
                          medan_indicator: {
                            ...editingDest.medan_indicator!,
                            terrain_note: e.target.value,
                            readiness_notes: e.target.value,
                          },
                        })
                      }
                      className="p-3.5 rounded-2xl bg-white border border-[#767676] text-sm"
                    />
                  </div>
                </div>
              </div>

              {/* PANEL C */}
              <div role="tabpanel" aria-labelledby="editor-tab-C" hidden={editorTab !== 'C'}>
                <div className="space-y-6">
                  {/* Publikasi, Pop-Up Lokasi Baru (Provinsi/Radius), Status Operasional & Peta Offline */}
                  <div className="p-4 rounded-2xl bg-white border border-[#234B24]/15 space-y-4">
                    <div className="flex items-center gap-2">
                      <Bell className="w-4 h-4 text-[#234B24]" />
                      <h3 className="text-sm font-extrabold text-[#1B1F1A]">
                        Publikasi, Pop-Up Lokasi Baru &amp; Radius Peta Offline
                      </h3>
                    </div>

                    <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 text-xs">
                      <div className="space-y-1">
                        <label className="block font-bold text-[#1B1F1A]">Provinsi (Target Notif)</label>
                        <input
                          type="text"
                          placeholder="Sumatera Barat"
                          value={editingDest.province ?? ''}
                          onChange={(e) =>
                            setEditingDest({ ...editingDest, province: e.target.value })
                          }
                          className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-semibold"
                        />
                      </div>

                      <div className="space-y-1">
                        <label className="block font-bold text-[#1B1F1A]">Status Operasional</label>
                        <select
                          value={editingDest.operational_status || 'active'}
                          onChange={(e) =>
                            setEditingDest({
                              ...editingDest,
                              operational_status: e.target.value as DestinationOperationalStatus,
                            })
                          }
                          className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-bold"
                        >
                          <option value="active">Aktif (Tayang di Aplikasi)</option>
                          <option value="temporarily_closed">Tutup Sementara (Bencana/Pemulihan)</option>
                          <option value="permanently_closed">Tutup Permanen / Arsipkan</option>
                        </select>
                      </div>

                      <div className="space-y-1">
                        <label className="block font-bold text-[#1B1F1A]">
                          Radius Peta Offline Standar (5–100 km)
                        </label>
                        <select
                          value={(() => {
                            const rawKm =
                              editingDest.offline_radius_km ??
                              Math.round((editingDest.offline_radius_m ?? 15000) / 1000);
                            const exact = OFFLINE_MAP_RADIUS_PRESETS.find((p) => p.km === rawKm);
                            return exact ? exact.km : 15;
                          })()}
                          onChange={(e) => {
                            const km = Number(e.target.value) || 15;
                            setEditingDest({
                              ...editingDest,
                              offline_radius_km: km,
                              offline_radius_m: km * 1000,
                            });
                          }}
                          className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-bold"
                        >
                          {OFFLINE_MAP_RADIUS_PRESETS.map((preset) => (
                            <option key={preset.km} value={preset.km}>
                              {preset.label} — {preset.scope}
                            </option>
                          ))}
                        </select>
                      </div>
                    </div>

                    {/* Sub-Wilayah / Kecamatan */}
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 text-xs pt-1">
                      <div className="space-y-1">
                        <label className="block font-bold text-[#1B1F1A]">Sub-Wilayah / Kecamatan</label>
                        <input
                          type="text"
                          placeholder="cth: Kec. Harau, Dekat Payakumbuh"
                          value={editingDest.sub_region || ''}
                          onChange={(e) =>
                            setEditingDest({ ...editingDest, sub_region: e.target.value })
                          }
                          className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-semibold"
                        />
                      </div>
                      <div className="space-y-1">
                        <label className="block font-bold text-[#1B1F1A]">Elevasi Lokasi (mdpl)</label>
                        <input
                          type="number"
                          min={0}
                          max={4000}
                          placeholder="cth: 930"
                          value={editingDest.elevation_m ?? 0}
                          onChange={(e) =>
                            setEditingDest({
                              ...editingDest,
                              elevation_m: Math.max(0, Number(e.target.value) || 0),
                            })
                          }
                          className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-semibold"
                        />
                      </div>
                    </div>

                    <div className="p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] space-y-2.5 text-xs">
                      <div className="flex flex-wrap items-center justify-between gap-2">
                        <label className="inline-flex items-center gap-2 font-bold text-[#234B24] cursor-pointer">
                          <input
                            type="checkbox"
                            checked={Boolean(editingDest.is_new_highlight)}
                            onChange={(e) =>
                              setEditingDest({
                                ...editingDest,
                                is_new_highlight: e.target.checked,
                                new_until: e.target.checked
                                  ? editingDest.new_until &&
                                    new Date(editingDest.new_until).getTime() > Date.now()
                                    ? editingDest.new_until
                                    : new Date(
                                        Date.now() + NEW_HIGHLIGHT_DAYS * 24 * 60 * 60 * 1000
                                      ).toISOString()
                                  : undefined,
                              })
                            }
                            className="w-4 h-4 accent-[#234B24]"
                          />
                          <span>Tampilkan di Highlight &ldquo;Lokasi Baru&rdquo; Beranda</span>
                        </label>
                        {editingDest.is_new_highlight && (
                          <span className="px-2.5 py-0.5 rounded-full bg-[#F26B4B]/15 text-[#D95637] border border-[#F26B4B]/30 text-[11px] font-extrabold">
                            Otomatis aktif 14 hari
                            {editingDest.new_until &&
                            new Date(editingDest.new_until).getTime() > Date.now()
                              ? ` · s/d ${new Date(editingDest.new_until).toLocaleDateString('id-ID', {
                                  day: 'numeric',
                                  month: 'short',
                                  year: 'numeric',
                                })}`
                              : ''}
                          </span>
                        )}
                      </div>

                      {isNewDest && (
                        <div className="pt-2 border-t border-[#CFD8BE] flex flex-wrap items-center gap-3">
                          <label className="inline-flex items-center gap-2 font-bold text-[#1B1F1A] cursor-pointer">
                            <input
                              type="checkbox"
                              checked={sendNewPopupNotif}
                              onChange={(e) => setSendNewPopupNotif(e.target.checked)}
                              className="w-4 h-4 accent-[#234B24]"
                            />
                            <span>Kirim Pop-Up Notifikasi Lokasi Baru</span>
                          </label>

                          {sendNewPopupNotif && (
                            <>
                              <select
                                value={notifScope}
                                onChange={(e) => setNotifScope(e.target.value as 'province' | 'radius')}
                                className="h-8 px-2.5 rounded-lg bg-white border border-[#CFD8BE] text-xs font-bold"
                              >
                                <option value="province">Target: Provinsi ({editingDest.province || 'Sumatera Barat'})</option>
                                <option value="radius">Target: Radius GPS Terdekat</option>
                              </select>
                              {notifScope === 'radius' && (
                                <select
                                  value={notifRadiusKm}
                                  onChange={(e) => setNotifRadiusKm(Number(e.target.value))}
                                  className="h-8 px-2.5 rounded-lg bg-white border border-[#CFD8BE] text-xs font-bold"
                                >
                                  <option value={5}>5 km</option>
                                  <option value={10}>10 km</option>
                                  <option value={25}>25 km</option>
                                  <option value={50}>50 km</option>
                                  <option value={75}>75 km</option>
                                  <option value={100}>100 km (Maksimal)</option>
                                </select>
                              )}
                            </>
                          )}
                        </div>
                      )}
                    </div>
                  </div>

                  <div className="p-4 rounded-2xl bg-white border border-[#234B24]/10 space-y-4">
                    <div className="flex flex-wrap items-center justify-between gap-3">
                      <div>
                        <h3 className="text-sm font-extrabold text-[#1B1F1A]">
                          Daftar &ldquo;Tips Menjaga Tempat Ini&rdquo; (Etika Adat &amp; Kelestarian)
                        </h3>
                        <p className="text-xs text-[#4A5248]">
                          Tersinkronisasi dua arah dengan kartu aturan &amp; etika wisatawan.
                        </p>
                      </div>
                      <button
                        type="button"
                        onClick={handleAddTipRow}
                        className="min-h-[40px] px-4 py-2 rounded-pill bg-[#234B24] text-[#F6F3EC] text-xs font-bold inline-flex items-center gap-1.5 hover:bg-[#1B3A1C] transition"
                      >
                        <Plus className="w-3.5 h-3.5" aria-hidden="true" />
                        <span>Tambah Butir Panduan</span>
                      </button>
                    </div>

                    <div className="space-y-3">
                      {(editingDest.tips || []).map((tip, idx) => (
                        <div
                          key={tip.id}
                          className="bg-[#F6F3EC] p-4 rounded-2xl border border-[#CFD8BE] space-y-3"
                        >
                          <div className="flex items-center justify-between gap-2">
                            <span className="text-xs font-extrabold text-[#234B24]">
                              Panduan #{idx + 1}
                            </span>
                            <div className="flex items-center gap-3">
                              <label
                                htmlFor={`tip-important-${tip.id}`}
                                className="inline-flex items-center gap-1.5 text-xs font-bold text-[#D95637] cursor-pointer"
                              >
                                <input
                                  id={`tip-important-${tip.id}`}
                                  type="checkbox"
                                  checked={Boolean(tip.is_important)}
                                  onChange={(e) =>
                                    handleUpdateTipRow(tip.id, { is_important: e.target.checked })
                                  }
                                  className="w-4 h-4 accent-[#F26B4B]"
                                />
                                <AlertTriangle className="w-3.5 h-3.5" aria-hidden="true" />
                                <span>Peringatan Penting</span>
                              </label>

                              {(editingDest.tips?.length || 0) > 1 && (
                                <button
                                  type="button"
                                  onClick={() => handleRemoveTipRow(tip.id)}
                                  className="text-xs font-bold text-[#D95637] hover:underline"
                                >
                                  Hapus
                                </button>
                              )}
                            </div>
                          </div>

                          <textarea
                            rows={2}
                            required
                            aria-label={`Isi panduan ke-${idx + 1}`}
                            placeholder="Tuliskan pesan etika adat Minangkabau, keselamatan, atau pelestarian alam..."
                            value={tip.content}
                            onChange={(e) =>
                              handleUpdateTipRow(tip.id, { content: e.target.value })
                            }
                            className="w-full p-3 rounded-xl bg-white border border-[#767676] text-sm"
                          />
                        </div>
                      ))}
                    </div>
                  </div>

                  <div className="p-4 rounded-2xl bg-white border border-[#234B24]/10 space-y-5">
                    <MultiImageGalleryUploader
                      label="Galeri Multi-Foto Destinasi & Thumbnail Utama"
                      helperText="Unggah beberapa foto sekaligus lalu pilih 1 foto sebagai Thumbnail Utama untuk katalog dan detail destinasi."
                      coverImage={editingDest.cover_image}
                      galleryImages={editingDest.gallery_images || []}
                      onChange={(nextCover, nextGallery) => {
                        setEditorError('');
                        setEditingDest({
                          ...editingDest,
                          cover_image: nextCover,
                          gallery_images: nextGallery,
                        });
                      }}
                    />

                    {/* Pratinjau Kartu Wisatawan Mobile */}
                    <div className="bg-[#F6F3EC] rounded-3xl border border-[#CFD8BE] overflow-hidden shadow-sm max-w-md">
                      <div className="relative h-40 bg-[#234B24]/10">
                        {editingDest.cover_image ? (
                          <img
                            src={editingDest.cover_image}
                            alt={editingDest.name}
                            className="w-full h-full object-cover"
                          />
                        ) : (
                          <div className="w-full h-full flex items-center justify-center text-xs text-[#4A5248]">
                            Belum ada foto thumbnail
                          </div>
                        )}
                        <div className="absolute top-3 left-3 flex flex-wrap gap-1.5">
                          <span className="px-2.5 py-0.5 rounded-full text-[10px] font-bold bg-[#1E9E5A] text-white">
                            {editingDest.city_regency}
                          </span>
                          <span className="px-2.5 py-0.5 rounded-full text-[10px] font-bold bg-[#234B24] text-white">
                            {editingDest.category}
                          </span>
                        </div>
                        <span className="absolute bottom-3 right-3 px-2 py-0.5 rounded-full text-[10px] font-bold bg-black/65 text-white">
                          {(editingDest.cover_image ? 1 : 0) + (editingDest.gallery_images?.length || 0)} Foto
                        </span>
                      </div>
                      <div className="p-4 space-y-2">
                        <h4 className="font-extrabold text-[#1B1F1A] text-base">
                          {editingDest.name || 'Nama Destinasi Wisata'}
                        </h4>
                        <p className="text-xs text-[#4A5248] line-clamp-2">
                          {editingDest.description || 'Deskripsi singkat kawasan wisata.'}
                        </p>
                        <div className="pt-2 border-t border-[#CFD8BE]/50 flex items-center justify-between text-xs">
                          <span className="font-bold text-[#234B24]">
                            Radius GPS ≤ {editingDest.checkin_radius_m || DEFAULT_CHECKIN_RADIUS_M} m
                          </span>
                          <span className="text-[#4A5248]">
                            +{editingDest.checkin_points || 50} Poin Check-In
                          </span>
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              </div>
            </div>

            <div className="shrink-0 border-t border-[#234B24]/15 bg-white px-6 py-4 flex flex-wrap items-center justify-between gap-3">
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  disabled={editorTab === 'A'}
                  onClick={() => {
                    const tabs: EditorTabKey[] = ['A', 'B', 'C'];
                    const currIdx = tabs.indexOf(editorTab);
                    if (currIdx > 0) setEditorTab(tabs[currIdx - 1]);
                  }}
                  className="min-h-[44px] px-4 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A] disabled:opacity-40"
                >
                  ← Sebelumnya
                </button>
                <button
                  type="button"
                  disabled={editorTab === 'C'}
                  onClick={() => {
                    const tabs: EditorTabKey[] = ['A', 'B', 'C'];
                    const currIdx = tabs.indexOf(editorTab);
                    if (currIdx < tabs.length - 1) handleGoToEditorTab(tabs[currIdx + 1]);
                  }}
                  className={`min-h-[44px] px-4 rounded-xl text-xs font-bold disabled:opacity-40 transition ${
                    isNewDest && editorTab !== 'C'
                      ? 'bg-[#234B24] text-white hover:bg-[#1B3B1C] shadow-sm'
                      : 'bg-[#234B24]/10 border border-[#234B24]/20 text-[#234B24]'
                  }`}
                >
                  Selanjutnya →
                </button>
              </div>

              <div className="flex items-center gap-3">
                <button
                  type="button"
                  onClick={() => setEditingDest(null)}
                  className="min-h-[44px] px-5 rounded-pill bg-[#F6F3EC] border border-[#767676] text-xs font-bold text-[#1B1F1A]"
                >
                  Batal
                </button>
                {(() => {
                  const newDestReady =
                    !isNewDest ||
                    (editorTab === 'C' &&
                      isStepAComplete(editingDest) &&
                      isStepBComplete(editingDest) &&
                      isStepCComplete(editingDest));
                  return (
                    <button
                      type="submit"
                      disabled={isSaving || !newDestReady}
                      title={
                        newDestReady
                          ? undefined
                          : 'Lengkapi seluruh isian dari Bagian A sampai Bagian C (Tahap 3) terlebih dahulu'
                      }
                      className={`min-h-[46px] px-7 rounded-pill text-sm font-bold shadow-md transition ${
                        !isSaving && newDestReady
                          ? 'bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC]'
                          : 'bg-[#CFD8BE] text-[#4A5248] cursor-not-allowed opacity-75 shadow-none'
                      }`}
                    >
                      {isSaving
                        ? 'Menyimpan...'
                        : isNewDest
                        ? editorTab === 'C'
                          ? 'Simpan Destinasi Baru'
                          : `Selesaikan Tahap 3 (${editorTab === 'A' ? '1/3' : '2/3'})`
                        : 'Simpan Seluruh Perubahan'}
                    </button>
                  );
                })()}
              </div>
            </div>
          </form>
        )}
      </dialog>

      <DestinationDetailModal
        destination={viewingDest}
        origin={viewingOrigin}
        masterFacilities={masterFacilities}
        resolveCategoryIcon={resolveCategoryIcon}
        onClose={() => setViewingDest(null)}
        onEdit={(target, origin) => handleOpenEditModal(target, origin)}
      />

      <DestinationDeleteDialog
        destination={deletingDest}
        origin={deletingOrigin}
        isDeleting={isDeleting}
        onClose={() => setDeletingDest(null)}
        onConfirmDelete={async (target, isRejectedSub) => {
          if (deletingOrigin === 'submission') {
            setIsDeleting(true);
            try {
              const res = await deleteSubmissionDestinationAdmin(target.id);
              if (res.ok && res.syncedRemote) {
                setDeletingDest(null);
                setSubmissionsRefreshTick((t) => t + 1);
                if (!isRejectedSub) {
                  onRefresh();
                }
                showToast(`Usulan "${target.name}" berhasil dihapus permanen.`, 'info');
              } else {
                showToast(
                  `Gagal menghapus usulan "${target.name}": ${res.message}`,
                  'error'
                );
              }
            } finally {
              setIsDeleting(false);
            }
            return;
          }

          setDeletingDest(null);
          await onDeleteDestination(
            target,
            `Destinasi "${target.name}" berhasil dihapus dari direktori.`
          );
          setSubmissionsRefreshTick((t) => t + 1);
        }}
      />

      <CategoryManagerModal
        key={categoryModalTab}
        isOpen={showCategoryModal}
        initialTab={categoryModalTab}
        onClose={() => setShowCategoryModal(false)}
        destinations={destinations}
        onCategoriesUpdated={(reassignedOrRenamed) => {
          setDestCategories(CategoriesRepo.getByModule('destination'));
          setMasterFacilities(CategoriesRepo.getByModule('facility'));
          if (reassignedOrRenamed) {
            onRefresh();
          }
        }}
        showToast={showToast}
        canDeleteCategories={canDelete}
      />
    </div>
  );
};
