import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Search,
  MapPin,
  Car,
  Mountain,
  Receipt,
  Sparkles,
  Plus,
  RefreshCw,
  Edit3,
  Trash2,
  Eye,
  QrCode,
  ArrowUpDown,
  ArrowUp,
  ArrowDown,
  Clock,
  Navigation,
  AlertTriangle,
  X,
  Volume2,
  Calendar,
  TrendingUp,
  Compass,
  Inbox,
  MessageSquare,
  CloudSun,
  Building2,
  UserCheck,
  Link2,
  ExternalLink,
  LocateFixed,
  FolderKanban,
  Award,
  Bell,
  ShieldAlert,
} from 'lucide-react';
import {
  Category,
  CrowdLevel,
  Destination,
  DestinationOperationalStatus,
  DestinationTip,
} from '../types/contract';
import {
  DEFAULT_NOTIFY_RADIUS_KM,
  SaveDestinationOptions,
  deleteSubmissionDestinationAdmin,
  fetchDiscoveryRadiusSetting,
  resolveGoogleMapsUrl,
  updateSubmissionDestinationAdmin,
} from '../services/api';
import { DiscoveryRadiusControl } from '../components/DiscoveryRadiusControl';
import {
  SUMBAR_REGENCIES,
  getCategorySvgPath,
  getRecommendedPointsForDifficulty,
  inferDifficultyFromTrekking,
  toDestinationSlug,
} from '../data/mockDestinations';
import {
  CategoriesRepo,
  DestinationReportsRepo,
  NotifikasiRepo,
} from '../services/dbRepository';
import { TabCountBadge } from '../components/ui/StatusBadge';
import { CategoryManagerModal } from '../components/CategoryManagerModal';
import { DestinationReportsSubTab } from '../components/DestinationReportsSubTab';
import { DestinationIconPicker } from '../components/DestinationIconPicker';
import {
  getDefaultIconKeyForCategory,
  resolveDestinationIconItem,
} from '../data/destinationIcons';
import { ImageDropzone } from '../components/ImageDropzone';
import { MinangDictionarySubTab } from '../components/MinangDictionarySubTab';
import { CultureCalendarSubTab } from '../components/CultureCalendarSubTab';
import { GaodeRankingSubTab } from '../components/GaodeRankingSubTab';
import { UgcSubmissionsSubTab } from '../components/UgcSubmissionsSubTab';
import { TouristReviewsSubTab } from '../components/TouristReviewsSubTab';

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
  onOpenTariffManager: (destId: string) => void;
  onOpenSmartQRModal: (dest: Destination) => void;
  showToast?: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

type SortColumn = 'name' | 'city_regency' | 'distance' | 'price';
type SortDirection = 'ascending' | 'descending';
type EditorTabKey = 'A' | 'B' | 'C';

const PADANG_CENTER_LAT = -0.9471;
const PADANG_CENTER_LNG = 100.4172;

// Rumus identik dengan backend/internal/modules/destination/repository.go (faktor jalan berliku Sumbar 1.32x, kecepatan rata-rata 38 km/jam)
function estimateFromPadang(lat: number, lng: number): { distance_km: number; travel_time_min: number } {
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
    return { distance_km: 0, travel_time_min: 10 };
  }
  const earthRadiusKm = 6371.0;
  const dLat = ((lat - PADANG_CENTER_LAT) * Math.PI) / 180.0;
  const dLng = ((lng - PADANG_CENTER_LNG) * Math.PI) / 180.0;
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos((PADANG_CENTER_LAT * Math.PI) / 180.0) *
      Math.cos((lat * Math.PI) / 180.0) *
      Math.sin(dLng / 2) *
      Math.sin(dLng / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  const distance_km = Math.round(earthRadiusKm * c * 1.32 * 10) / 10;
  const travel_time_min = Math.max(10, Math.round((distance_km / 38.0) * 60));
  return { distance_km, travel_time_min };
}

const collator = new Intl.Collator('id', {
  numeric: true,
  sensitivity: 'base',
});

export type DestinationsSubTab =
  | 'directory'
  | 'minang_dictionary'
  | 'culture_calendar'
  | 'gaode_ranking'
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
  onOpenTariffManager,
  onOpenSmartQRModal,
  showToast = () => { },
}) => {
  const [activeSubTab, setActiveSubTab] = useState<DestinationsSubTab>('directory');
  const [searchQuery, setSearchQuery] = useState('');
  const [selectedRegency, setSelectedRegency] = useState<string>('Semua Kab/Kota');
  const [selectedCategory, setSelectedCategory] = useState<string>('Semua Kategori');
  const [selectedCrowd, setSelectedCrowd] = useState<string>('Semua');

  const [sortCol, setSortCol] = useState<SortColumn>('name');
  const [sortDir, setSortDir] = useState<SortDirection>('ascending');
  const [sortAnnouncement, setSortAnnouncement] = useState<string>('');

  const [editingDest, setEditingDest] = useState<Destination | null>(null);
  const [isNewDest, setIsNewDest] = useState<boolean>(false);
  const [notifyNearby, setNotifyNearby] = useState<boolean>(true);
  const [notifyRadiusKm, setNotifyRadiusKm] = useState<number>(
    DEFAULT_NOTIFY_RADIUS_KM
  );
  const [editorTab, setEditorTab] = useState<EditorTabKey>('A');
  const [editorError, setEditorError] = useState<string>('');
  const [isSaving, setIsSaving] = useState<boolean>(false);
  const [mapsPasteInput, setMapsPasteInput] = useState<string>('');
  const [mapsPasteStatus, setMapsPasteStatus] = useState<{
    type: 'success' | 'warning' | 'error';
    text: string;
  } | null>(null);
  const [resolvingMapsUrl, setResolvingMapsUrl] = useState<boolean>(false);
  const [locatingGps, setLocatingGps] = useState<boolean>(false);
  const [viewingDest, setViewingDest] = useState<Destination | null>(null);
  const [deletingDest, setDeletingDest] = useState<Destination | null>(null);
  const [editingOrigin, setEditingOrigin] = useState<'directory' | 'submission'>('directory');
  const [deletingOrigin, setDeletingOrigin] = useState<'directory' | 'submission'>('directory');
  const [isDeleting, setIsDeleting] = useState<boolean>(false);
  const [submissionsRefreshTick, setSubmissionsRefreshTick] = useState<number>(0);
  const [destCategories, setDestCategories] = useState<Category[]>(() =>
    CategoriesRepo.getByModule('destination')
  );
  const [showCategoryModal, setShowCategoryModal] = useState<boolean>(false);
  const [sendNewPopupNotif, setSendNewPopupNotif] = useState<boolean>(true);
  const [notifScope, setNotifScope] = useState<'province' | 'radius'>('province');
  const [notifRadiusKm, setNotifRadiusKm] = useState<number>(50);
  const [highlightDays, setHighlightDays] = useState<number>(14);
  const pendingClosureCount = useMemo(
    () => DestinationReportsRepo.getAll().filter((r) => r.status === 'pending').length,
    [destinations, activeSubTab]
  );

  const resolveCategoryIcon = (categoryId?: string, categoryName?: string): string => {
    const matched = destCategories.find(
      (c) =>
        (categoryId && c.id === categoryId) ||
        (categoryName && c.name.toLowerCase() === categoryName.trim().toLowerCase())
    );
    return matched?.icon_url || getCategorySvgPath(categoryName);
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
  const detailDialogRef = useRef<HTMLDialogElement>(null);
  const deleteDialogRef = useRef<HTMLDialogElement>(null);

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
    const dialog = editorDialogRef.current;
    if (!dialog) return;
    if (editingDest && !dialog.open) dialog.showModal();
    else if (!editingDest && dialog.open) dialog.close();
  }, [editingDest]);

  useEffect(() => {
    const dialog = detailDialogRef.current;
    if (!dialog) return;
    if (viewingDest && !dialog.open) dialog.showModal();
    else if (!viewingDest && dialog.open) dialog.close();
  }, [viewingDest]);

  useEffect(() => {
    const dialog = deleteDialogRef.current;
    if (!dialog) return;
    if (deletingDest && !dialog.open) dialog.showModal();
    else if (!deletingDest && dialog.open) dialog.close();
  }, [deletingDest]);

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
        item.name.toLowerCase().includes(q) ||
        (item.category || '').toLowerCase().includes(q) ||
        item.city_regency.toLowerCase().includes(q) ||
        item.description.toLowerCase().includes(q) ||
        item.tariffs?.some(
          (t) =>
            t.item_name.toLowerCase().includes(q) ||
            t.regulation_ref.toLowerCase().includes(q)
        );

      const matchesRegency =
        selectedRegency === 'Semua Kab/Kota' || item.city_regency === selectedRegency;

      const matchesCategory =
        selectedCategory === 'Semua Kategori' || item.category === selectedCategory;

      const matchesCrowd =
        selectedCrowd === 'Semua' || item.crowd_level === selectedCrowd;

      return matchesSearch && matchesRegency && matchesCategory && matchesCrowd;
    });

    const factor = sortDir === 'ascending' ? 1 : -1;
    return [...filtered].sort((a, b) => {
      if (sortCol === 'name') return factor * collator.compare(a.name, b.name);
      if (sortCol === 'city_regency') return factor * collator.compare(a.city_regency, b.city_regency);
      if (sortCol === 'distance') return factor * ((a.distance_km ?? 0) - (b.distance_km ?? 0));
      if (sortCol === 'price') {
        const priceA = a.tariffs?.[0]?.price ?? a.estimated_cost ?? 0;
        const priceB = b.tariffs?.[0]?.price ?? b.estimated_cost ?? 0;
        return factor * (priceA - priceB);
      }
      return 0;
    });
  }, [destinations, searchQuery, selectedRegency, selectedCategory, selectedCrowd, sortCol, sortDir]);

  const stats = useMemo(() => {
    const total = destinations.length;
    const weatherSafe = destinations.filter(
      (d) => (d.weather_status || d.weather?.weather_status || 'Aman') === 'Aman'
    ).length;
    const weatherAlert = total - weatherSafe;
    const uniqueRegencies = new Set(destinations.map((d) => d.city_regency)).size;
    const totalTariffItems = destinations.reduce(
      (acc, d) => acc + (d.tariffs?.length || 0),
      0
    );
    return { total, weatherSafe, weatherAlert, uniqueRegencies, totalTariffItems };
  }, [destinations]);

  const formatRupiah = (amount: number) => {
    if (amount === 0) return 'Gratis (Rp 0)';
    return new Intl.NumberFormat('id-ID', {
      style: 'currency',
      currency: 'IDR',
      maximumFractionDigits: 0,
    }).format(amount);
  };

  const formatDuration = (minutes?: number) => {
    if (!minutes) return '± 45 menit';
    const hrs = Math.floor(minutes / 60);
    const mins = minutes % 60;
    if (hrs === 0) return `${mins} menit`;
    if (mins === 0) return `${hrs} jam`;
    return `${hrs}j ${mins}m`;
  };

  const renderCrowdBadge = (level: CrowdLevel | string) => {
    if (level === 'Sepi') {
      return (
        <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-bold bg-[#1E9E5A] text-white">
          <span className="w-1.5 h-1.5 rounded-full bg-white" />
          Sepi
        </span>
      );
    }
    if (level === 'Ramai') {
      return (
        <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-bold bg-[#F26B4B] text-white">
          <span className="w-1.5 h-1.5 rounded-full bg-white" />
          Ramai
        </span>
      );
    }
    return (
      <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-bold bg-[#E4E9DA] text-[#1B1F1A] border border-[#234B24]/25">
        <span className="w-1.5 h-1.5 rounded-full bg-[#234B24]" />
        Sedang
      </span>
    );
  };

  const renderWeatherBadge = (dest: Destination) => {
    const status = dest.weather_status || dest.weather?.weather_status || 'Aman';
    const temp = dest.weather?.temperature_c ?? 26;
    const cond = dest.weather?.condition || 'Cerah Berawan';
    const isWarn = status !== 'Aman';
    return (
      <span
        className={`inline-flex items-center gap-1 text-[10px] font-bold px-2 py-0.5 rounded-full ${isWarn
            ? 'bg-amber-100 text-amber-800 border border-amber-300'
            : 'bg-sky-50 text-sky-800 border border-sky-200'
          }`}
      >
        <CloudSun className="w-3 h-3 shrink-0" aria-hidden="true" />
        <span>
          {temp}°C · {cond}
        </span>
      </span>
    );
  };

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
    const est = estimateFromPadang(lat, lng);
    setEditingDest((prev) =>
      prev
        ? {
            ...prev,
            latitude: lat,
            longitude: lng,
            distance_km: est.distance_km,
            travel_time_min: est.travel_time_min,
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

    const baseMsg = `${opts.prefix}: ${lat}, ${lng} (±${est.distance_km} km / ${est.travel_time_min} mnt dari Padang)`;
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
    setMapsPasteInput('');
    setMapsPasteStatus(null);
    const defaultLat = -0.3056;
    const defaultLng = 100.3692;
    const defaultEst = estimateFromPadang(defaultLat, defaultLng);
    const firstCat = destCategories[0];
    const defaultIcon = resolveDestinationIconItem(
      getDefaultIconKeyForCategory(firstCat?.name || 'Alam & Geopark')
    );
    setEditingDest({
      id: newId,
      slug: '',
      name: '',
      category_id: firstCat?.id || 'cat-alam-geopark',
      category: firstCat?.name || 'Alam & Geopark',
      icon_key: defaultIcon.key,
      icon_asset: defaultIcon.mobileAssetPath,
      city_regency: 'Kota Bukittinggi',
      description: '',
      latitude: defaultLat,
      longitude: defaultLng,
      elevation_m: 930,
      cover_image:
        'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=900&q=80',
      crowd_level: 'Sepi',
      distance_km: defaultEst.distance_km,
      travel_time_min: defaultEst.travel_time_min,
      estimated_cost: 15000,
      ticket_price_summary: 'Rp 15.000 / orang',
      is_hidden_gem: false,
      qr_placard_code: `WISGO-${newId.toUpperCase()}`,
      opening_hours: '08:00 - 18:00 WIB',
      province: 'Sumatera Barat',
      province_code: '13',
      operational_status: 'active',
      is_new_highlight: true,
      offline_radius_m: 1000,
      difficulty: 'Easy',
      checkin_points: 50,
      weather_status: 'Aman',
      created_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
      medan_indicator: {
        id: `med-${newId}`,
        destination_id: newId,
        vehicle_access: 'Mobil OK',
        trekking_level: 'Mudah (Datar)',
        facilities: 'Toilet, Musala & Parkir Lengkap',
        guide_need: 'Mandiri',
        terrain_note: 'Akses jalan beraspal baik, ramah keluarga, mobil pribadi, dan bus pariwisata.',
        readiness_notes: 'Akses jalan beraspal baik, ramah keluarga, mobil pribadi, dan bus pariwisata.',
      },
      tariffs: [
        {
          id: `trf-${newId}-1`,
          destination_id: newId,
          category_id: 'cat-trf-tiket',
          item_name: 'Tiket Masuk Kawasan Dewasa',
          category: 'Tiket Masuk',
          price: 15000,
          fair_price_min: 15000,
          fair_price_max: 15000,
          unit: 'per orang',
          regulation_ref: 'Perda Kab/Kota Tahun 2024',
        },
      ],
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
    setMapsPasteInput('');
    setMapsPasteStatus(null);
    const matchedCat =
      destCategories.find(
        (c) =>
          c.id === dest.category_id ||
          c.name.toLowerCase() === (dest.category || '').toLowerCase()
      ) || destCategories[0];
    const resolvedDiff =
      dest.difficulty ||
      inferDifficultyFromTrekking(dest.medan_indicator?.trekking_level, dest.is_hidden_gem);
    const resolvedIcon = resolveDestinationIconItem(
      dest.icon_key,
      matchedCat?.name || dest.category,
      dest.name
    );
    const rules = dest.tips && dest.tips.length > 0 ? dest.tips : dest.aturan_destinasi || [];
    setEditingDest({
      ...dest,
      category: matchedCat?.name || dest.category,
      category_id: matchedCat?.id || dest.category_id,
      icon_key: resolvedIcon.key,
      icon_asset: resolvedIcon.mobileAssetPath,
      difficulty: resolvedDiff,
      checkin_points: dest.checkin_points ?? getRecommendedPointsForDifficulty(resolvedDiff),
      slug: dest.slug || toDestinationSlug(dest.name),
      distance_km: dest.distance_km ?? 30,
      travel_time_min: dest.travel_time_min ?? 60,
      estimated_cost: dest.estimated_cost ?? dest.tariffs?.[0]?.price ?? 15000,
      ticket_price_summary:
        dest.ticket_price_summary ||
        (dest.tariffs?.[0]
          ? `${formatRupiah(dest.tariffs[0].price)} / ${dest.tariffs[0].unit.replace('per ', '')}`
          : formatRupiah(dest.estimated_cost ?? 0)),
      medan_indicator: {
        id: dest.medan_indicator?.id || `med-${dest.id}`,
        destination_id: dest.id,
        vehicle_access: dest.medan_indicator?.vehicle_access || 'Mobil OK',
        trekking_level: dest.medan_indicator?.trekking_level || 'Mudah (Datar)',
        facilities: dest.medan_indicator?.facilities || 'Toilet, Musala & Parkir Lengkap',
        guide_need: dest.medan_indicator?.guide_need || 'Mandiri',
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

  const isStepAComplete = (dest: Destination | null): boolean => {
    if (!dest) return false;
    return (
      dest.name.trim().length > 0 &&
      dest.description.trim().length > 0 &&
      Number.isFinite(dest.latitude) &&
      Number.isFinite(dest.longitude)
    );
  };

  const isStepBComplete = (dest: Destination | null): boolean => {
    if (!dest) return false;
    return Boolean(
      dest.medan_indicator?.vehicle_access &&
        dest.medan_indicator?.trekking_level &&
        dest.medan_indicator?.facilities &&
        dest.medan_indicator?.guide_need
    );
  };

  const isStepCComplete = (dest: Destination | null): boolean => {
    if (!dest) return false;
    return (dest.tips || []).some((t) => t.content.trim().length > 0);
  };

  const handleGoToEditorTab = (targetTab: EditorTabKey) => {
    if (!editingDest) return;
    if (isNewDest && targetTab !== 'A' && !isStepAComplete(editingDest)) {
      setEditorTab('A');
      showToast?.(
        'Lengkapi Nama Destinasi dan Deskripsi di Bagian A terlebih dahulu sebelum lanjut.',
        'warning'
      );
      return;
    }
    if (isNewDest && targetTab === 'C' && !isStepBComplete(editingDest)) {
      setEditorTab('B');
      showToast?.(
        'Lengkapi seluruh 4 Indikator Medan di Bagian B terlebih dahulu sebelum ke Bagian C.',
        'warning'
      );
      return;
    }
    setEditorTab(targetTab);
  };

  const handleSaveEditorForm = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingDest || isSaving) return;
    if (!isStepAComplete(editingDest)) {
      setEditorTab('A');
      setEditorError('Lengkapi Nama Destinasi dan Deskripsi di Bagian A terlebih dahulu.');
      showToast?.('Lengkapi Nama Destinasi dan Deskripsi di Bagian A terlebih dahulu.', 'warning');
      return;
    }
    if (isNewDest && editorTab !== 'C') {
      const nextTab: EditorTabKey = editorTab === 'A' ? 'B' : 'C';
      handleGoToEditorTab(nextTab);
      return;
    }
    if (isNewDest && !isStepBComplete(editingDest)) {
      setEditorTab('B');
      setEditorError('Lengkapi seluruh 4 Indikator Medan di Bagian B sebelum menyimpan.');
      showToast?.('Lengkapi seluruh 4 Indikator Medan di Bagian B sebelum menyimpan.', 'warning');
      return;
    }
    if (isNewDest && !isStepCComplete(editingDest)) {
      setEditorTab('C');
      setEditorError('Isi minimal 1 panduan etika/aturan di Bagian C sebelum menyimpan.');
      showToast?.('Isi minimal 1 panduan etika/aturan di Bagian C sebelum menyimpan.', 'warning');
      return;
    }
    if (!Number.isFinite(editingDest.latitude) || !Number.isFinite(editingDest.longitude)) {
      setEditorTab('A');
      setEditorError('Koordinat GPS (Latitude & Longitude) wajib diisi dengan angka valid.');
      return;
    }
    const coverImage = (editingDest.cover_image || '').trim();
    if (!coverImage) {
      setEditorTab('C');
      setEditorError('Foto sampul destinasi wajib diisi atau diunggah sebelum menyimpan.');
      return;
    }
    setEditorError('');

    const matchedCat =
      destCategories.find(
        (c) =>
          c.id === editingDest.category_id ||
          c.name.toLowerCase() === (editingDest.category || '').toLowerCase()
      ) || destCategories[0];
    const resolvedDiff =
      editingDest.difficulty ||
      inferDifficultyFromTrekking(
        editingDest.medan_indicator?.trekking_level,
        editingDest.is_hidden_gem
      );
    const highlightUntilIso = editingDest.is_new_highlight
      ? new Date(Date.now() + highlightDays * 24 * 60 * 60 * 1000).toISOString()
      : undefined;

    const finalDest: Destination = {
      ...editingDest,
      cover_image: coverImage,
      category: matchedCat?.name || editingDest.category,
      category_id: matchedCat?.id || editingDest.category_id,
      province: editingDest.province || 'Sumatera Barat',
      province_code: editingDest.province_code || '13',
      operational_status: editingDest.operational_status || 'active',
      is_new_highlight: Boolean(editingDest.is_new_highlight),
      new_until: highlightUntilIso,
      offline_radius_m: editingDest.offline_radius_m || 1000,
      difficulty: resolvedDiff,
      checkin_points:
        editingDest.checkin_points && editingDest.checkin_points > 0
          ? Math.round(editingDest.checkin_points)
          : getRecommendedPointsForDifficulty(resolvedDiff),
      slug: editingDest.slug || toDestinationSlug(editingDest.name),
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

  return (
    <div className="space-y-6 no-print">
      <header className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-xl lg:text-2xl font-extrabold text-[#1B1F1A] tracking-tight">
            Manajemen Destinasi Wisata &amp; Kesiapan Medan
          </h1>
          <p className="text-xs text-[#4A5248] mt-0.5">
            5 Master Kategori, 4 Indikator Medan, Pantauan Cuaca Open-Meteo, Kamus Minang, Kalender Budaya, dan Gaode Ranking.
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2.5 shrink-0">
          <button
            type="button"
            onClick={onRefresh}
            disabled={loading}
            className="min-h-[40px] px-3.5 py-2 rounded-xl bg-white border border-[#234B24]/15 hover:bg-[#F6F3EC] text-[#1B1F1A] font-bold text-xs flex items-center gap-2 transition duration-200 shadow-sm"
          >
            <RefreshCw
              className={`w-3.5 h-3.5 text-[#234B24] ${loading ? 'animate-spin' : ''}`}
              aria-hidden="true"
            />
            <span>Sinkronisasi Data</span>
          </button>

          {activeSubTab === 'directory' && (
            <>
              <button
                type="button"
                onClick={() => setShowCategoryModal(true)}
                className="min-h-[40px] px-3.5 py-2 rounded-xl bg-white border border-[#234B24]/20 hover:bg-[#F6F3EC] text-[#234B24] font-bold text-xs flex items-center gap-2 shadow-sm transition duration-200"
              >
                <FolderKanban className="w-3.5 h-3.5 text-[#234B24]" aria-hidden="true" />
                <span>Kelola Kategori ({destCategories.length})</span>
              </button>
              <button
                type="button"
                onClick={handleOpenNewModal}
                className="min-h-[40px] px-4 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] font-bold text-xs flex items-center gap-2 shadow-sm transition duration-200"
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
        className="flex overflow-x-auto no-scrollbar whitespace-nowrap shrink-0 gap-2 p-1.5 bg-white rounded-xl border border-[#234B24]/10 shadow-sm"
      >
        {(
          [
            { key: 'directory', label: 'Direktori Destinasi', icon: <img src="/assets/icons/ikon-kategori/cat_wisata.png" alt="" className="w-4 h-4 object-contain shrink-0" />, count: destinations.length, highlight: 'none' as const },
            { key: 'minang_dictionary', label: 'Kamus Audio Minang', icon: <img src="/assets/icons/ikon-kategori/cat_kamus.png" alt="" className="w-4 h-4 object-contain shrink-0" /> },
            { key: 'culture_calendar', label: 'Kalender Budaya', icon: <img src="/assets/icons/ikon-kategori/cat_event.png" alt="" className="w-4 h-4 object-contain shrink-0" /> },
            { key: 'gaode_ranking', label: 'Gaode Ranking', icon: <TrendingUp className="w-3.5 h-3.5" /> },
            {
              key: 'ugc_submissions',
              label: 'Usulan Destinasi',
              icon: <img src="/assets/icons/ikon-kategori/cat_usul.png" alt="" className="w-4 h-4 object-contain shrink-0" />,
            },
            { key: 'reviews_moderation', label: 'Ulasan & Kondisi Lapangan', icon: <MessageSquare className="w-3.5 h-3.5" /> },
            {
              key: 'closure_reports',
              label: 'Laporan Penutupan',
              icon: <img src="/assets/icons/ikon-kategori/cat_darurat.png" alt="" className="w-4 h-4 object-contain shrink-0" />,
              count: pendingClosureCount,
              highlight: pendingClosureCount > 0 ? ('danger' as const) : ('none' as const),
            },
          ] as const
        ).map((tab) => (
          <button
            key={tab.key}
            type="button"
            onClick={() => setActiveSubTab(tab.key)}
            className={`h-9 px-3.5 rounded-lg text-xs font-bold transition flex items-center gap-2 shrink-0 ${activeSubTab === tab.key
                ? 'bg-[#234B24] text-white shadow-sm'
                : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
              }`}
          >
            {tab.icon}
            <span>{tab.label}</span>
            {'count' in tab && (
              <TabCountBadge
                count={tab.count}
                active={activeSubTab === tab.key}
                highlight={'highlight' in tab ? tab.highlight : 'none'}
              />
            )}
          </button>
        ))}
      </nav>

      {activeSubTab === 'directory' && (
        <>
          <section
            aria-label="Ringkasan Statistik Destinasi Sumatera Barat"
            className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-4"
          >
            <div className="bg-white p-4 sm:p-5 rounded-2xl border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.05)] flex flex-col justify-between">
              <div className="text-xs font-bold uppercase tracking-wider text-[#4A5248]">
                Destinasi Terdaftar
              </div>
              <div className="mt-2 flex items-baseline justify-between">
                <span className="text-2xl sm:text-3xl font-extrabold text-[#234B24]">
                  {stats.total}
                </span>
                <span className="text-[11px] font-bold px-2.5 py-0.5 rounded-full bg-[#1E9E5A]/15 text-[#1E9E5A]">
                  5 Master Kategori
                </span>
              </div>
              <p className="mt-1 text-xs text-[#4A5248]">
                Mencakup {stats.uniqueRegencies} Kabupaten/Kota Sumatera Barat
              </p>
            </div>

            <div className="bg-white p-4 sm:p-5 rounded-2xl border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.05)] flex flex-col justify-between">
              <div className="text-xs font-bold uppercase tracking-wider text-[#4A5248]">
                Pantauan Cuaca Live
              </div>
              <div className="mt-2 flex items-baseline justify-between">
                <span className="text-2xl sm:text-3xl font-extrabold text-[#0284C7]">
                  {stats.weatherSafe} Aman
                </span>
                <span className="text-[11px] font-bold px-2.5 py-0.5 rounded-full bg-sky-100 text-sky-800">
                  Open-Meteo Live
                </span>
              </div>
              <p className="mt-1 text-xs text-[#4A5248]">
                {stats.weatherAlert > 0
                  ? `${stats.weatherAlert} lokasi berstatus Waspada Hujan / Siaga`
                  : 'Seluruh kawasan wisata terpantau cerah berawan'}
              </p>
            </div>

            <div className="bg-white p-4 sm:p-5 rounded-2xl border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.05)] flex flex-col justify-between">
              <div className="text-xs font-bold uppercase tracking-wider text-[#4A5248]">
                Komponen Tarif Resmi Perda
              </div>
              <div className="mt-2 flex items-baseline justify-between">
                <span className="text-2xl sm:text-3xl font-extrabold text-[#1B1F1A]">
                  {stats.totalTariffItems}
                </span>
                <span className="text-[11px] font-bold px-2.5 py-0.5 rounded-full bg-[#F26B4B]/15 text-[#D95637]">
                  Fair-Price Barometer
                </span>
              </div>
              <p className="mt-1 text-xs text-[#4A5248]">
                Tercetak pada Plang Smart QR di tiap gerbang kawasan
              </p>
            </div>

            <div className="bg-white p-4 sm:p-5 rounded-2xl border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.05)] flex flex-col justify-between">
              <div className="text-xs font-bold uppercase tracking-wider text-[#234B24]">
                Pemetaan Kesiapan Medan
              </div>
              <div className="mt-2 flex items-baseline justify-between">
                <span className="text-2xl sm:text-3xl font-extrabold text-[#234B24]">
                  4 Indikator
                </span>
                <span className="text-[11px] font-bold px-2.5 py-0.5 rounded-full bg-[#234B24] text-[#F6F3EC]">
                  Standar Lapangan
                </span>
              </div>
              <p className="mt-1 text-xs text-[#4A5248]">
                Kendaraan, Trekking, Fasilitas &amp; Pemandu Lokal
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
                  Cari Destinasi, Kategori, atau Regulasi Perda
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
                    value={searchQuery}
                    onChange={(e) => setSearchQuery(e.target.value)}
                    placeholder="Ketik nama destinasi, kabupaten, atau nomor Perda..."
                    className="w-full min-h-[48px] pl-10 pr-4 py-2.5 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] text-sm text-[#1B1F1A] font-medium"
                  />
                </div>
              </div>

              <div className="w-full sm:w-52 shrink-0 flex flex-col items-start gap-1.5">
                <label htmlFor="filter-regency" className="text-xs font-bold text-[#1B1F1A]">
                  Wilayah Kab/Kota
                </label>
                <select
                  id="filter-regency"
                  value={selectedRegency}
                  onChange={(e) => setSelectedRegency(e.target.value)}
                  className="w-full min-h-[48px] px-3.5 py-2.5 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
                >
                  {SUMBAR_REGENCIES.map((reg) => (
                    <option key={reg} value={reg}>
                      {reg}
                    </option>
                  ))}
                </select>
              </div>

              <div className="w-full sm:w-48 shrink-0 flex flex-col items-start gap-1.5">
                <label htmlFor="filter-category" className="text-xs font-bold text-[#1B1F1A]">
                  5 Master Kategori
                </label>
                <select
                  id="filter-category"
                  value={selectedCategory}
                  onChange={(e) => setSelectedCategory(e.target.value)}
                  className="w-full min-h-[48px] px-3.5 py-2.5 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
                >
                  <option value="Semua Kategori">Semua Kategori</option>
                  {destCategories.map((cat) => (
                    <option key={cat.id} value={cat.name}>
                      {cat.name}
                    </option>
                  ))}
                </select>
              </div>

              <div className="shrink-0 flex flex-col items-start gap-1.5">
                <span className="text-xs font-bold text-[#1B1F1A]">Keramaian</span>
                <div className="flex items-center gap-1 bg-[#F6F3EC] p-1 rounded-2xl border border-[#CFD8BE] min-h-[48px]">
                  {(['Semua', 'Sepi', 'Sedang', 'Ramai'] as const).map((lvl) => (
                    <button
                      key={lvl}
                      type="button"
                      onClick={() => setSelectedCrowd(lvl)}
                      className={`shrink-0 whitespace-nowrap py-2 px-3 rounded-xl text-xs font-bold transition min-h-[40px] ${selectedCrowd === lvl
                          ? 'bg-[#234B24] text-[#F6F3EC] shadow-sm'
                          : 'text-[#1B1F1A] hover:bg-[#E4E9DA]/60'
                        }`}
                    >
                      {lvl}
                    </button>
                  ))}
                </div>
              </div>
            </form>

            <div
              role="status"
              aria-live="polite"
              className="mt-3.5 pt-3.5 border-t border-[#234B24]/10 flex flex-wrap items-center justify-between gap-3 text-xs text-[#4A5248]"
            >
              <div className="flex flex-wrap items-center gap-3">
                <span>
                  Menampilkan{' '}
                  <strong className="text-[#1B1F1A]">{filteredAndSortedDestinations.length}</strong>{' '}
                  dari <strong>{destinations.length}</strong> destinasi terdaftar
                </span>

                {(searchQuery ||
                  selectedRegency !== 'Semua Kab/Kota' ||
                  selectedCategory !== 'Semua Kategori' ||
                  selectedCrowd !== 'Semua') && (
                    <button
                      type="button"
                      onClick={() => {
                        setSearchQuery('');
                        setSelectedRegency('Semua Kab/Kota');
                        setSelectedCategory('Semua Kategori');
                        setSelectedCrowd('Semua');
                      }}
                      className="text-xs font-bold text-[#F26B4B] hover:underline"
                    >
                      Atur Ulang Semua Filter
                    </button>
                  )}
              </div>

              <DiscoveryRadiusControl
                compact
                label="Radius Push & Beranda:"
                radiusKm={notifyRadiusKm}
                onChange={setNotifyRadiusKm}
                showToast={showToast}
              />
            </div>
          </search>

          <div role="status" aria-live="polite" className="visually-hidden">
            {sortAnnouncement}
          </div>

          <div
            tabIndex={0}
            role="region"
            aria-labelledby="destinations-table-caption"
            className="table-wrapper bg-white rounded-2xl border border-[#234B24]/8 shadow-[0_4px_24px_rgba(35,75,36,0.04)] overflow-hidden"
          >
            <table className="wisgo-table text-left text-sm">
              <caption
                id="destinations-table-caption"
                className="p-4 lg:px-6 text-left font-bold text-xs uppercase tracking-wider text-[#234B24] bg-[#F6F3EC]/70 border-b border-[#234B24]/8"
              >
                Direktori Resmi Destinasi Wisata Sumatera Barat — Sinkron 5 Master Kategori &amp; 4 Indikator Medan
              </caption>
              <thead className="bg-[#F6F3EC]/90 text-[#234B24] text-[11px] font-extrabold uppercase tracking-wider border-b border-[#234B24]/10">
                <tr>
                  <th scope="col" aria-sort={sortCol === 'name' ? sortDir : undefined}>
                    <button
                      type="button"
                      onClick={() => handleSortClick('name', 'Nama Destinasi')}
                    >
                      <span>Destinasi Wisata &amp; Cuaca</span>
                      {renderSortIcon('name')}
                    </button>
                  </th>
                  <th scope="col" aria-sort={sortCol === 'city_regency' ? sortDir : undefined}>
                    <button
                      type="button"
                      onClick={() => handleSortClick('city_regency', 'Wilayah Kabupaten/Kota')}
                    >
                      <span>Wilayah &amp; Kategori</span>
                      {renderSortIcon('city_regency')}
                    </button>
                  </th>
                  <th scope="col" aria-sort={sortCol === 'distance' ? sortDir : undefined}>
                    <button
                      type="button"
                      onClick={() => handleSortClick('distance', '4 Statistik Keputusan')}
                    >
                      <span>4 Statistik Keputusan</span>
                      {renderSortIcon('distance')}
                    </button>
                  </th>
                  <th scope="col" className="py-3.5 px-4 font-bold">
                    4 Indikator Kesiapan Medan
                  </th>
                  <th scope="col" aria-sort={sortCol === 'price' ? sortDir : undefined}>
                    <button
                      type="button"
                      onClick={() => handleSortClick('price', 'Standar Tarif Resmi Perda')}
                    >
                      <span>Standar Tarif Perda</span>
                      {renderSortIcon('price')}
                    </button>
                  </th>
                  <th scope="col" className="py-3.5 px-4 font-bold">
                    Tips Menjaga Tempat
                  </th>
                  <th scope="col" className="py-3.5 px-5 font-bold text-right">
                    Tindakan Pengelolaan
                  </th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#E4E9DA]">
                {filteredAndSortedDestinations.map((dest) => {
                  const medan = dest.medan_indicator;
                  const primaryTariff = dest.tariffs?.[0];
                  const primaryTip = dest.tips?.[0] || dest.aturan_destinasi?.[0];

                  return (
                    <tr key={dest.id} className="hover:bg-[#FAF8F3] transition-colors align-top">
                      <th
                        scope="row"
                        className="py-5 px-5 font-bold text-[#1B1F1A] min-w-[260px] border-r border-[#234B24]/10/60"
                      >
                        <div className="flex items-start gap-3.5">
                          <img
                            src={dest.cover_image}
                            alt=""
                            loading="lazy"
                            className="w-16 h-16 rounded-2xl object-cover shrink-0 bg-[#E4E9DA] shadow-sm"
                          />
                          <div className="min-w-0 space-y-1">
                            <div className="flex flex-wrap items-center gap-1.5">
                              <span className="text-[10px] font-extrabold uppercase px-2 py-0.5 rounded bg-[#E4E9DA] text-[#234B24]">
                                {dest.id.toUpperCase()}
                              </span>
                              {dest.is_hidden_gem && (
                                <span className="text-[10px] font-bold px-2 py-0.5 rounded bg-purple-100 text-purple-800">
                                  Hidden Gem
                                </span>
                              )}
                            </div>
                            <div className="text-sm font-extrabold text-[#1B1F1A] leading-snug">
                              {dest.name}
                            </div>
                            <div className="flex flex-wrap items-center gap-1.5">
                              {renderWeatherBadge(dest)}
                            </div>
                            {dest.contributors && dest.contributors.length > 0 ? (
                              <div className="text-[10px] font-bold text-[#234B24] bg-[#E4E9DA]/80 border border-[#CFD8BE] rounded-lg px-2 py-0.5 inline-block">
                                Diusulkan oleh: {dest.contributors.map((c) => c.name).join(', ')}
                              </div>
                            ) : (dest.contributor_name || dest.submitted_by_user_id) ? (
                              <div className="text-[10px] font-bold text-[#234B24] bg-[#E4E9DA]/80 border border-[#CFD8BE] rounded-lg px-2 py-0.5 inline-block">
                                Diusulkan oleh: {dest.contributor_name || dest.submitted_by_user_id}
                              </div>
                            ) : null}
                          </div>
                        </div>
                      </th>

                      <td className="py-5 px-4 min-w-[185px]">
                        <div className="inline-flex items-center gap-1.5 text-xs font-extrabold text-[#234B24]">
                          <MapPin className="w-3.5 h-3.5 shrink-0 text-[#F26B4B]" aria-hidden="true" />
                          <span>{dest.city_regency}</span>
                        </div>
                        <div className="mt-1.5 flex items-center gap-1.5">
                          <img
                            src={
                              dest.icon_key
                                ? resolveDestinationIconItem(dest.icon_key, dest.category, dest.name).webPath
                                : resolveCategoryIcon(dest.category_id, dest.category)
                            }
                            alt={dest.category}
                            className="w-6 h-6 shrink-0 object-contain"
                          />
                          <span className="inline-block text-xs font-semibold px-2.5 py-0.5 rounded-full bg-[#F6F3EC] border border-[#CFD8BE] text-[#1B1F1A]">
                            {dest.category}
                          </span>
                        </div>
                        <div className="mt-1.5 flex flex-wrap items-center gap-1.5">
                          {renderPointsBadge(dest)}
                          {dest.is_new_highlight && (
                            <span className="px-2 py-0.5 rounded-full text-[10px] font-black bg-[#F26B4B]/15 text-[#D95637] border border-[#F26B4B]/30">
                              Lokasi Baru
                            </span>
                          )}
                          {dest.operational_status === 'temporarily_closed' && (
                            <span className="px-2 py-0.5 rounded-full text-[10px] font-black bg-amber-100 text-amber-900 border border-amber-300">
                              Tutup Sementara
                            </span>
                          )}
                          {dest.operational_status === 'permanently_closed' && (
                            <span className="px-2 py-0.5 rounded-full text-[10px] font-black bg-slate-200 text-slate-800 border border-slate-300">
                              Diarsipkan
                            </span>
                          )}
                        </div>
                        {dest.submitted_by_name && (
                          <div className="mt-1 text-[10px] font-semibold text-[#5A655A]">
                            Pengusul: <strong className="text-[#234B24]">{dest.submitted_by_name}</strong>
                          </div>
                        )}
                      </td>

                      <td className="py-5 px-4 min-w-[205px]" data-value={dest.distance_km ?? 0}>
                        <div className="mb-2 flex items-center gap-1.5">
                          <img
                            src="/assets/icons/ikon-detail/det_keramaian.png"
                            alt=""
                            className="w-4 h-4 object-contain shrink-0"
                          />
                          {renderCrowdBadge(dest.crowd_level)}
                        </div>
                        <div className="space-y-1.5 text-xs text-[#4A5248]">
                          <div className="flex items-center gap-1.5">
                            <img
                              src="/assets/icons/ikon-detail/det_jarak.png"
                              alt=""
                              className="w-4 h-4 object-contain shrink-0"
                            />
                            <span>
                              Jarak: <strong className="text-[#1B1F1A]">{dest.distance_km} km</strong>
                            </span>
                          </div>
                          <div className="flex items-center gap-1.5">
                            <img
                              src="/assets/icons/ikon-detail/det_waktu.png"
                              alt=""
                              className="w-4 h-4 object-contain shrink-0"
                            />
                            <span>
                              Tempuh:{' '}
                              <strong className="text-[#1B1F1A]">
                                {formatDuration(dest.travel_time_min)}
                              </strong>
                            </span>
                          </div>
                          <div className="flex items-center gap-1.5 text-[11px] font-bold text-[#234B24]">
                            <img
                              src="/assets/icons/ikon-detail/det_tiket.png"
                              alt=""
                              className="w-4 h-4 object-contain shrink-0"
                            />
                            <span>
                              Tiket: {dest.ticket_price_summary || formatRupiah(dest.estimated_cost)}
                            </span>
                          </div>
                        </div>
                      </td>

                      <td className="py-5 px-4 min-w-[250px]">
                        {medan ? (
                          <div className="flex flex-wrap gap-1.5 text-[11px]">
                            <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-[#F6F3EC] border border-[#CFD8BE] font-semibold text-[#1B1F1A]">
                              <img
                                src="/assets/icons/ikon-detail/det_kendaraan.png"
                                alt=""
                                className="w-4 h-4 object-contain shrink-0"
                              />
                              {medan.vehicle_access}
                            </span>
                            <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-[#F6F3EC] border border-[#CFD8BE] font-semibold text-[#1B1F1A]">
                              <img
                                src="/assets/icons/ikon-fasilitas/fac_trekking.png"
                                alt=""
                                className="w-4 h-4 object-contain shrink-0"
                              />
                              {medan.trekking_level}
                            </span>
                            <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-[#F6F3EC] text-[#4A5248] font-medium">
                              <img
                                src="/assets/icons/ikon-fasilitas/fac_gazebo.png"
                                alt=""
                                className="w-4 h-4 object-contain shrink-0"
                              />
                              {medan.facilities}
                            </span>
                            <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-[#E4E9DA] text-[#234B24] font-bold">
                              <img
                                src="/assets/icons/ikon-fasilitas/fac_pemandu.png"
                                alt=""
                                className="w-4 h-4 object-contain shrink-0"
                              />
                              {medan.guide_need}
                            </span>
                          </div>
                        ) : (
                          <span className="text-xs text-[#4A5248]">Belum ditetapkan</span>
                        )}
                      </td>

                      <td
                        className="py-5 px-4 min-w-[215px]"
                        data-value={primaryTariff?.price ?? dest.estimated_cost ?? 0}
                      >
                        {primaryTariff ? (
                          <div>
                            <div className="flex items-center gap-1 text-xs font-extrabold text-[#234B24]">
                              <Receipt className="w-3.5 h-3.5 text-[#E85D1A]" aria-hidden="true" />
                              <span>{formatRupiah(primaryTariff.price)}</span>
                              <span className="font-normal text-[#4A5248]">
                                / {primaryTariff.unit.replace('per ', '')}
                              </span>
                            </div>
                            <div className="text-xs font-semibold text-[#1B1F1A] mt-0.5">
                              {primaryTariff.item_name}
                            </div>
                            <div className="text-[11px] text-[#4A5248] mt-0.5">
                              {primaryTariff.regulation_ref}
                            </div>
                            {(dest.tariffs?.length || 0) > 1 && (
                              <span className="inline-block mt-1 text-[10px] font-bold px-2 py-0.5 rounded-full bg-[#E4E9DA] text-[#234B24]">
                                +{(dest.tariffs?.length || 1) - 1} komponen tarif lainnya
                              </span>
                            )}
                          </div>
                        ) : (
                          <div className="text-xs font-bold text-[#234B24]">
                            {dest.ticket_price_summary || formatRupiah(dest.estimated_cost)}
                          </div>
                        )}
                      </td>

                      <td className="py-5 px-4 min-w-[230px]">
                        {primaryTip ? (
                          <div className="p-3 rounded-2xl bg-[#E4E9DA]/60 border border-[#CFD8BE] text-xs text-[#1B1F1A]">
                            <div className="flex items-center gap-1 font-bold text-[#234B24] mb-1">
                              <Sparkles className="w-3.5 h-3.5 shrink-0" aria-hidden="true" />
                              <span>{primaryTip.title || 'Tips Menjaga Tempat Ini'}</span>
                            </div>
                            <p className="text-[11px] leading-relaxed line-clamp-3">
                              {primaryTip.content}
                            </p>
                          </div>
                        ) : (
                          <span className="text-xs text-[#4A5248]">-</span>
                        )}
                      </td>

                      <td className="py-4 px-4 text-right whitespace-nowrap">
                        <div className="inline-flex items-center gap-1.5 justify-end">
                          <button
                            type="button"
                            onClick={() => setViewingDest(dest)}
                            className="min-h-[36px] px-3 py-1.5 rounded-xl bg-stone-50 hover:bg-[#234B24]/8 text-[#234B24] border border-[#234B24]/12 font-bold text-xs inline-flex items-center gap-1.5 transition"
                          >
                            <Eye className="w-3.5 h-3.5" aria-hidden="true" />
                            <span>Detail</span>
                          </button>

                          <button
                            type="button"
                            onClick={() => handleOpenEditModal(dest)}
                            className="min-h-[36px] px-3.5 py-1.5 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white font-bold text-xs inline-flex items-center gap-1.5 transition shadow-sm"
                          >
                            <Edit3 className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
                            <span>Edit</span>
                          </button>

                          <button
                            type="button"
                            onClick={() => onOpenTariffManager(dest.id)}
                            title="Kelola Standar Tarif & Smart QR"
                            className="min-h-[36px] px-3 py-1.5 rounded-xl bg-[#234B24]/5 hover:bg-[#234B24]/10 text-[#234B24] border border-[#234B24]/10 font-bold text-xs inline-flex items-center gap-1.5 transition"
                          >
                            <Receipt className="w-3.5 h-3.5 text-[#E85D1A]" aria-hidden="true" />
                            <span>Tarif &amp; QR</span>
                          </button>

                          <button
                            type="button"
                            onClick={() => onOpenSmartQRModal(dest)}
                            title="Pratinjau & Cetak Plang Smart QR"
                            className="min-h-[36px] p-2 rounded-xl bg-white hover:bg-[#1E9E5A]/10 text-[#1E9E5A] border border-[#1E9E5A]/25 transition"
                          >
                            <QrCode className="w-3.5 h-3.5" aria-hidden="true" />
                          </button>

                          <button
                            type="button"
                            aria-label={`Hapus destinasi ${dest.name}`}
                            onClick={() => {
                              setDeletingOrigin('directory');
                              setDeletingDest(dest);
                            }}
                            title="Hapus Destinasi"
                            className="min-h-[36px] p-2 rounded-xl bg-[#F26B4B]/10 hover:bg-[#F26B4B] hover:text-white text-[#D95637] border border-[#F26B4B]/20 transition"
                          >
                            <Trash2 className="w-3.5 h-3.5" aria-hidden="true" />
                          </button>
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </>
      )}

      {activeSubTab === 'minang_dictionary' && (
        <MinangDictionarySubTab showToast={showToast} />
      )}

      {activeSubTab === 'culture_calendar' && (
        <CultureCalendarSubTab showToast={showToast} />
      )}

      {activeSubTab === 'closure_reports' && (
        <DestinationReportsSubTab
          destinations={destinations}
          onRefreshDestinations={onRefresh}
          showToast={showToast}
        />
      )}

      {activeSubTab === 'gaode_ranking' && (
        <GaodeRankingSubTab showToast={showToast} />
      )}

      {activeSubTab === 'ugc_submissions' && (
        <UgcSubmissionsSubTab
          onRefreshDestinations={onRefresh}
          onEditSubmission={(dest) => handleOpenEditModal(dest, 'submission')}
          onViewSubmission={(dest) => setViewingDest(dest)}
          onDeleteSubmission={(dest) => {
            setDeletingOrigin('submission');
            setDeletingDest(dest);
          }}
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
                    { key: 'A', step: '1', title: 'Profil & 4 Statistik' },
                    { key: 'B', step: '2', title: '4 Indikator Medan' },
                    { key: 'C', step: '3', title: 'Edukasi Adat & Media' },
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
                          ? 'bg-[#234B24] !text-white font-semibold shadow-sm'
                          : 'bg-white !text-[#234B24] hover:bg-[#234B24]/5 border border-[#234B24]/15'
                        }`}
                    >
                      <span
                        className={`w-5 h-5 rounded-full text-[11px] font-extrabold flex items-center justify-center shrink-0 ${selected
                            ? 'bg-white !text-[#234B24]'
                            : 'bg-[#234B24]/10 !text-[#234B24]'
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

            <div className="flex-1 min-h-0 overflow-y-auto p-6 space-y-5">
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
                        placeholder="Contoh: Lembah Harau & Sarasah Bunta"
                        value={editingDest.name}
                        onChange={(e) =>
                          setEditingDest({
                            ...editingDest,
                            name: e.target.value,
                            slug: toDestinationSlug(e.target.value),
                          })
                        }
                        className="min-h-[48px] px-4 py-2.5 rounded-2xl bg-white border border-[#767676] text-sm font-bold"
                      />
                    </div>

                    <div className="flex flex-col gap-1.5">
                      <label htmlFor="dest-regency" className="text-xs font-bold text-[#1B1F1A]">
                        Wilayah Kabupaten / Kota (19 Kab/Kota) *
                      </label>
                      <select
                        id="dest-regency"
                        value={editingDest.city_regency}
                        onChange={(e) =>
                          setEditingDest({ ...editingDest, city_regency: e.target.value })
                        }
                        className="min-h-[48px] px-4 py-2.5 rounded-2xl bg-white border border-[#767676] text-sm font-semibold"
                      >
                        {SUMBAR_REGENCIES.filter((r) => r !== 'Semua Kab/Kota').map((reg) => (
                          <option key={reg} value={reg}>
                            {reg}
                          </option>
                        ))}
                      </select>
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
                            alt={editingDest.category}
                            className="w-full h-full object-contain"
                          />
                        </div>
                        <select
                          id="dest-category"
                          value={
                            destCategories.find(
                              (c) =>
                                c.id === editingDest.category_id ||
                                c.name.toLowerCase() === (editingDest.category || '').toLowerCase()
                            )?.id ||
                            destCategories[0]?.id ||
                            ''
                          }
                          onChange={(e) => {
                            const picked = destCategories.find((c) => c.id === e.target.value);
                            if (!picked) return;
                            const smartIcon = resolveDestinationIconItem(
                              getDefaultIconKeyForCategory(picked.name, editingDest.name)
                            );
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
                            });
                          }}
                          className="flex-1 min-w-0 min-h-[48px] px-3.5 py-2.5 rounded-2xl bg-white border border-[#767676] text-sm font-semibold"
                        >
                          {destCategories.map((cat) => (
                            <option key={cat.id} value={cat.id}>
                              {cat.name}
                            </option>
                          ))}
                        </select>
                      </div>
                    </div>

                    <div className="flex flex-col gap-1.5">
                      <label htmlFor="dest-lat" className="text-xs font-bold text-[#1B1F1A]">
                        Latitude GPS *
                      </label>
                      <input
                        id="dest-lat"
                        type="number"
                        step="any"
                        required
                        value={editingDest.latitude}
                        onChange={(e) => {
                          if (e.target.value.trim() === '') return;
                          const lat = Number(e.target.value);
                          if (!Number.isFinite(lat)) return;
                          const est = estimateFromPadang(lat, editingDest.longitude);
                          setEditingDest({
                            ...editingDest,
                            latitude: lat,
                            distance_km: est.distance_km,
                            travel_time_min: est.travel_time_min,
                          });
                        }}
                        className="min-h-[48px] px-4 py-2.5 rounded-2xl bg-white border border-[#767676] text-sm font-mono"
                      />
                    </div>

                    <div className="flex flex-col gap-1.5">
                      <label htmlFor="dest-lng" className="text-xs font-bold text-[#1B1F1A]">
                        Longitude GPS *
                      </label>
                      <input
                        id="dest-lng"
                        type="number"
                        step="any"
                        required
                        value={editingDest.longitude}
                        onChange={(e) => {
                          if (e.target.value.trim() === '') return;
                          const lng = Number(e.target.value);
                          if (!Number.isFinite(lng)) return;
                          const est = estimateFromPadang(editingDest.latitude, lng);
                          setEditingDest({
                            ...editingDest,
                            longitude: lng,
                            distance_km: est.distance_km,
                            travel_time_min: est.travel_time_min,
                          });
                        }}
                        className="min-h-[48px] px-4 py-2.5 rounded-2xl bg-white border border-[#767676] text-sm font-mono"
                      />
                    </div>

                    {/* Icon Picker 3D Frontend (37 Ikon) */}
                    <DestinationIconPicker
                      value={editingDest.icon_key}
                      categoryName={editingDest.category}
                      destinationName={editingDest.name}
                      onChange={(iconItem) =>
                        setEditingDest({
                          ...editingDest,
                          icon_key: iconItem.key,
                          icon_asset: iconItem.mobileAssetPath,
                        })
                      }
                    />

                    {/* Input Manual Poin Check-In Destinasi + Panduan Kecil */}
                    <div className="sm:col-span-3 p-4 rounded-2xl bg-white border border-[#CFD8BE] space-y-3">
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
                              value={editingDest.checkin_points ?? 50}
                              onChange={(e) =>
                                setEditingDest({
                                  ...editingDest,
                                  checkin_points: Math.max(10, Number(e.target.value) || 0),
                                })
                              }
                              className="flex-1 min-h-[44px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#234B24]/20 text-sm font-mono font-extrabold text-[#234B24]"
                            />
                            <span className="text-xs font-bold text-[#5A655A] shrink-0">poin</span>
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
                      4 Statistik Keputusan Wisatawan (Sinkron Aplikasi Mobile)
                    </legend>
                    <div className="mt-2 grid grid-cols-1 sm:grid-cols-4 gap-4">
                      <div className="flex flex-col gap-1">
                        <label htmlFor="stat-distance" className="text-xs font-bold text-[#1B1F1A]">
                          1. Estimasi Jarak (km)
                          <span className="block text-[10px] font-medium text-[#5A6657]">Auto GPS · patokan Padang</span>
                        </label>
                        <input
                          id="stat-distance"
                          type="number"
                          step="0.1"
                          min={0}
                          value={editingDest.distance_km}
                          onChange={(e) =>
                            setEditingDest({ ...editingDest, distance_km: Number(e.target.value) })
                          }
                          className="min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#767676] text-sm font-bold"
                        />
                      </div>

                      <div className="flex flex-col gap-1">
                        <label htmlFor="stat-duration" className="text-xs font-bold text-[#1B1F1A]">
                          2. Waktu Tempuh (menit)
                          <span className="block text-[10px] font-medium text-[#5A6657]">Auto GPS · bisa diubah</span>
                        </label>
                        <input
                          id="stat-duration"
                          type="number"
                          min={5}
                          value={editingDest.travel_time_min}
                          onChange={(e) =>
                            setEditingDest({
                              ...editingDest,
                              travel_time_min: Number(e.target.value),
                            })
                          }
                          className="min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#767676] text-sm font-bold"
                        />
                      </div>

                      <div className="flex flex-col gap-1">
                        <label htmlFor="stat-crowd" className="text-xs font-bold text-[#1B1F1A]">
                          3. Status Keramaian
                        </label>
                        <select
                          id="stat-crowd"
                          value={editingDest.crowd_level}
                          onChange={(e) =>
                            setEditingDest({
                              ...editingDest,
                              crowd_level: e.target.value as CrowdLevel,
                            })
                          }
                          className="min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#767676] text-sm font-bold"
                        >
                          <option value="Sepi">Sepi (Hijau)</option>
                          <option value="Sedang">Sedang (Sage)</option>
                          <option value="Ramai">Ramai (Koral)</option>
                        </select>
                      </div>

                      <div className="flex flex-col gap-1">
                        <label htmlFor="stat-cost" className="text-xs font-bold text-[#1B1F1A]">
                          4. Estimasi Biaya (IDR)
                        </label>
                        <input
                          id="stat-cost"
                          type="number"
                          min={0}
                          step={500}
                          value={editingDest.estimated_cost}
                          onChange={(e) => {
                            const val = Number(e.target.value);
                            setEditingDest({
                              ...editingDest,
                              estimated_cost: val,
                              ticket_price_summary:
                                val === 0
                                  ? 'Gratis'
                                  : `Rp ${val.toLocaleString('id-ID')} / orang`,
                            });
                          }}
                          className="min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#767676] text-sm font-bold text-[#234B24]"
                        />
                      </div>
                    </div>
                  </fieldset>

                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                    <div className="flex flex-col gap-1.5">
                      <label htmlFor="dest-weather-status" className="text-xs font-bold text-[#1B1F1A]">
                        Status Cuaca Destinasi (Sinkron Open-Meteo / Override)
                      </label>
                      <select
                        id="dest-weather-status"
                        value={editingDest.weather_status || 'Aman'}
                        onChange={(e) =>
                          setEditingDest({ ...editingDest, weather_status: e.target.value })
                        }
                        className="min-h-[46px] px-3.5 py-2 rounded-xl bg-white border border-[#767676] text-sm font-bold"
                      >
                        <option value="Aman">Aman (Cerah / Berawan Normal)</option>
                        <option value="Waspada Hujan">Waspada Hujan / Jalur Licin</option>
                        <option value="Siaga Cuaca Ekstrem">Siaga Cuaca Ekstrem</option>
                      </select>
                    </div>

                    <div className="flex flex-col gap-1.5">
                      <label htmlFor="dest-hours" className="text-xs font-bold text-[#1B1F1A]">
                        Jam Operasional Kawasan
                      </label>
                      <input
                        id="dest-hours"
                        type="text"
                        value={editingDest.opening_hours || '08:00 - 17:00 WIB'}
                        onChange={(e) =>
                          setEditingDest({ ...editingDest, opening_hours: e.target.value })
                        }
                        className="min-h-[46px] px-3.5 py-2 rounded-xl bg-white border border-[#767676] text-sm font-medium"
                      />
                    </div>
                  </div>

                  <div className="flex flex-col gap-1.5">
                    <label htmlFor="dest-desc" className="text-xs font-bold text-[#1B1F1A]">
                      Deskripsi Ringkas Kawasan Wisata
                    </label>
                    <textarea
                      id="dest-desc"
                      rows={3}
                      value={editingDest.description}
                      onChange={(e) =>
                        setEditingDest({ ...editingDest, description: e.target.value })
                      }
                      placeholder="Tuliskan daya tarik utama, sejarah nagari, dan keunikan alam..."
                      className="p-3.5 rounded-2xl bg-white border border-[#767676] text-sm"
                    />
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
                    <div className="bg-white p-5 rounded-2xl border border-[#CFD8BE] space-y-2">
                      <label
                        htmlFor="medan-vehicle"
                        className="text-xs font-extrabold uppercase text-[#234B24] flex items-center gap-2"
                      >
                        <img
                          src="/assets/icons/ikon-detail/det_kendaraan.png"
                          alt=""
                          className="w-5 h-5 object-contain shrink-0"
                        />
                        1. Akses Kendaraan
                      </label>
                      <select
                        id="medan-vehicle"
                        value={editingDest.medan_indicator?.vehicle_access || 'Mobil OK'}
                        onChange={(e) =>
                          setEditingDest({
                            ...editingDest,
                            medan_indicator: {
                              ...editingDest.medan_indicator!,
                              vehicle_access: e.target.value,
                            },
                          })
                        }
                        className="w-full min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#767676] text-sm font-bold"
                      >
                        <option value="Mobil OK">Mobil OK (Roda Empat &amp; Bus Pariwisata)</option>
                        <option value="Hanya Motor">Hanya Motor (Jalur Sempit / Tanjakan)</option>
                        <option value="Jalan Kaki">Jalan Kaki (Trek Khusus)</option>
                      </select>
                    </div>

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
                        2. Tingkat Kesulitan Trekking
                      </label>
                      <select
                        id="medan-trekking"
                        value={editingDest.medan_indicator?.trekking_level || 'Mudah (Datar)'}
                        onChange={(e) =>
                          setEditingDest({
                            ...editingDest,
                            medan_indicator: {
                              ...editingDest.medan_indicator!,
                              trekking_level: e.target.value,
                            },
                          })
                        }
                        className="w-full min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#767676] text-sm font-bold"
                      >
                        <option value="Mudah (Datar)">Mudah (Datar — Ramah Keluarga &amp; Lansia)</option>
                        <option value="Sedang">Sedang (Jalur Tanah / Tanjakan Berundak)</option>
                        <option value="Ekstrem (Curam)">Ekstrem (Curam — Wajib Fisik Prima)</option>
                      </select>
                    </div>

                    <div className="bg-white p-5 rounded-2xl border border-[#CFD8BE] space-y-2">
                      <label
                        htmlFor="medan-facilities"
                        className="text-xs font-extrabold uppercase text-[#234B24] flex items-center gap-2"
                      >
                        <img
                          src="/assets/icons/ikon-fasilitas/fac_gazebo.png"
                          alt=""
                          className="w-5 h-5 object-contain shrink-0"
                        />
                        3. Ketersediaan Fasilitas Resmi
                      </label>
                      <select
                        id="medan-facilities"
                        value={
                          editingDest.medan_indicator?.facilities ||
                          'Toilet, Musala & Parkir Lengkap'
                        }
                        onChange={(e) =>
                          setEditingDest({
                            ...editingDest,
                            medan_indicator: {
                              ...editingDest.medan_indicator!,
                              facilities: e.target.value,
                            },
                          })
                        }
                        className="w-full min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#767676] text-sm font-bold"
                      >
                        <option value="Toilet, Musala & Parkir Lengkap">
                          Toilet, Musala &amp; Parkir Lengkap
                        </option>
                        <option value="Terbatas">Terbatas (Toilet Dasar / Warung Warga)</option>
                        <option value="Belum Ada">Belum Ada (Kawasan Alam Murni)</option>
                      </select>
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
                        4. Kebutuhan Pemandu Lokal / Pokdarwis
                      </label>
                      <select
                        id="medan-guide"
                        value={editingDest.medan_indicator?.guide_need || 'Mandiri'}
                        onChange={(e) =>
                          setEditingDest({
                            ...editingDest,
                            medan_indicator: {
                              ...editingDest.medan_indicator!,
                              guide_need: e.target.value,
                            },
                          })
                        }
                        className="w-full min-h-[46px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#767676] text-sm font-bold"
                      >
                        <option value="Mandiri">Mandiri (Jalur Terbuka &amp; Rambu Jelas)</option>
                        <option value="Disarankan">Disarankan Pemandu Lokal</option>
                        <option value="Wajib Pemandu Lokal">
                          Wajib Pemandu Lokal (Kawasan Hutan / Sensitif)
                        </option>
                      </select>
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
                          value={editingDest.province || 'Sumatera Barat'}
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
                          <option value="active">Aktif (Tayang di Mobile)</option>
                          <option value="temporarily_closed">Tutup Sementara (Bencana/Pemulihan)</option>
                          <option value="permanently_closed">Tutup Permanen / Arsipkan</option>
                        </select>
                      </div>

                      <div className="space-y-1">
                        <label className="block font-bold text-[#1B1F1A]">Radius Peta Offline (5–50 km)</label>
                        <input
                          type="number"
                          min={5}
                          max={50}
                          step={5}
                          value={
                            editingDest.offline_radius_km ??
                            Math.min(50, Math.max(5, Math.round((editingDest.offline_radius_m ?? 10000) / 1000)))
                          }
                          onChange={(e) => {
                            const km = Math.min(50, Math.max(5, Number(e.target.value) || 10));
                            setEditingDest({
                              ...editingDest,
                              offline_radius_km: km,
                              offline_radius_m: km * 1000,
                            });
                          }}
                          className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-mono font-bold"
                        />
                      </div>
                    </div>

                    {/* Detail Tambahan Tab Panduan Mobile (Migrasi 000008) */}
                    <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 text-xs pt-1">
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
                        <label className="block font-bold text-[#1B1F1A]">Estimasi Durasi Tempuh</label>
                        <input
                          type="text"
                          placeholder="cth: 25 mnt dari Payakumbuh"
                          value={editingDest.duration_text || ''}
                          onChange={(e) =>
                            setEditingDest({ ...editingDest, duration_text: e.target.value })
                          }
                          className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-semibold"
                        />
                      </div>
                      <div className="space-y-1">
                        <label className="block font-bold text-[#1B1F1A]">Referensi Perda Retribusi</label>
                        <input
                          type="text"
                          placeholder="cth: Perda Kab. Lima Puluh Kota"
                          value={editingDest.perda_ref || ''}
                          onChange={(e) =>
                            setEditingDest({ ...editingDest, perda_ref: e.target.value })
                          }
                          className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-semibold"
                        />
                      </div>
                    </div>

                    <div className="p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] space-y-2.5 text-xs">
                      <label className="inline-flex items-center gap-2 font-bold text-[#234B24] cursor-pointer">
                        <input
                          type="checkbox"
                          checked={Boolean(editingDest.is_new_highlight)}
                          onChange={(e) =>
                            setEditingDest({ ...editingDest, is_new_highlight: e.target.checked })
                          }
                          className="w-4 h-4 accent-[#234B24]"
                        />
                        <span>Tampilkan di Highlight &ldquo;Lokasi Baru&rdquo; Beranda Mobile</span>
                      </label>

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
                                  <option value={100}>100 km (Maks Mobile)</option>
                                </select>
                              )}
                              <select
                                value={highlightDays}
                                onChange={(e) => setHighlightDays(Number(e.target.value))}
                                className="h-8 px-2.5 rounded-lg bg-white border border-[#CFD8BE] text-xs font-bold"
                              >
                                <option value={7}>Highlight 7 hari</option>
                                <option value={14}>Highlight 14 hari</option>
                                <option value={30}>Highlight 30 hari</option>
                              </select>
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

                  <div className="p-4 rounded-2xl bg-white border border-[#234B24]/10 space-y-4">
                    <h3 className="text-sm font-extrabold text-[#1B1F1A]">
                      Foto Sampul &amp; Pratinjau Tampilan Wisatawan
                    </h3>
                    <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
                      <div className="space-y-3">
                        <ImageDropzone
                          label="Foto Sampul Utama Destinasi"
                          required
                          value={editingDest.cover_image}
                          onChange={(dataUrl) => {
                            setEditorError('');
                            setEditingDest({ ...editingDest, cover_image: dataUrl });
                          }}
                          onClear={() => setEditingDest({ ...editingDest, cover_image: '' })}
                          helperText="Unggah foto lanskap (JPG, PNG, WebP)."
                        />
                        <div className="p-3.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs text-[#4A5248]">
                          Slug Smart QR:{' '}
                          <strong className="text-[#234B24] font-mono">
                            /qr/{editingDest.slug || toDestinationSlug(editingDest.name || 'destinasi')}
                          </strong>
                        </div>
                      </div>

                      <div className="bg-[#F6F3EC] rounded-3xl border border-[#CFD8BE] overflow-hidden shadow-sm">
                        <div className="relative h-40 bg-[#234B24]/10">
                          {editingDest.cover_image ? (
                            <img
                              src={editingDest.cover_image}
                              alt={editingDest.name}
                              className="w-full h-full object-cover"
                            />
                          ) : (
                            <div className="w-full h-full flex items-center justify-center text-xs text-[#4A5248]">
                              Belum ada foto
                            </div>
                          )}
                          <div className="absolute top-3 left-3 flex gap-1.5">
                            <span className="px-2.5 py-0.5 rounded-full text-[10px] font-bold bg-[#1E9E5A] text-white">
                              {editingDest.city_regency}
                            </span>
                            <span className="px-2.5 py-0.5 rounded-full text-[10px] font-bold bg-[#234B24] text-white">
                              {editingDest.category}
                            </span>
                          </div>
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
                              {editingDest.ticket_price_summary || formatRupiah(editingDest.estimated_cost)}
                            </span>
                            <span className="text-[#4A5248]">
                              {editingDest.distance_km} km • ± {formatDuration(editingDest.travel_time_min)}
                            </span>
                          </div>
                        </div>
                      </div>
                    </div>
                  </div>

                  {/* Check Point Lokasi untuk Gamifikasi */}
                  <details className="group bg-white p-4 rounded-2xl border border-[#234B24]/10">
                    <summary className="flex items-center justify-between cursor-pointer list-none select-none">
                      <span className="text-xs font-extrabold uppercase tracking-wider text-[#234B24]">
                        Pengaturan Lanjutan: Check Point GPS Tantangan (Opsional)
                      </span>
                      <span className="text-xs text-[#4A5248] group-open:rotate-180 transition-transform">
                        ▼
                      </span>
                    </summary>

                    <div className="mt-4 pt-4 border-t border-[#CFD8BE]/60 space-y-3">
                      <div className="flex items-center justify-between">
                        <p className="text-[11px] text-[#4A5248]">
                          Spot check-in GPS radius &lt;500m untuk pengumpulan XP &amp; Paspor Digital.
                        </p>
                        <button
                          type="button"
                          onClick={() => {
                            const currentCps = editingDest.checkpoints || [];
                            setEditingDest({
                              ...editingDest,
                              checkpoints: [
                                ...currentCps,
                                {
                                  id: `cp-${Date.now()}`,
                                  destination_id: editingDest.id,
                                  name: `Check Point #${currentCps.length + 1}`,
                                  latitude: editingDest.latitude,
                                  longitude: editingDest.longitude,
                                  is_mandatory_challenge: true,
                                },
                              ],
                            });
                          }}
                          className="px-3 py-1.5 rounded-xl bg-[#234B24] text-white text-xs font-bold flex items-center gap-1"
                        >
                          <Plus className="w-3 h-3" />
                          Tambah Check Point
                        </button>
                      </div>

                      {(editingDest.checkpoints || []).map((cp, idx) => (
                        <div
                          key={cp.id || idx}
                          className="p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] flex flex-col sm:flex-row sm:items-center gap-2"
                        >
                          <input
                            type="text"
                            value={cp.name}
                            onChange={(e) => {
                              const next = [...(editingDest.checkpoints || [])];
                              next[idx] = { ...cp, name: e.target.value };
                              setEditingDest({ ...editingDest, checkpoints: next });
                            }}
                            className="flex-1 px-2.5 py-1.5 rounded-lg bg-white border border-[#CFD8BE] text-xs font-bold"
                          />
                          <button
                            type="button"
                            onClick={() => {
                              const next = (editingDest.checkpoints || []).filter((_, i) => i !== idx);
                              setEditingDest({ ...editingDest, checkpoints: next });
                            }}
                            className="text-red-600 p-1.5 rounded-lg hover:bg-red-50"
                          >
                            <Trash2 className="w-4 h-4" />
                          </button>
                        </div>
                      ))}
                    </div>
                  </details>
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

      {/* =====================================================================
          MODAL DETAIL DESTINASI (4 Indikator Medan + Cuaca Live Open-Meteo)
         ===================================================================== */}
      <dialog
        ref={detailDialogRef}
        aria-labelledby="detail-modal-title"
        onClose={() => setViewingDest(null)}
        className="w-full max-w-3xl rounded-[28px] p-0 bg-transparent backdrop:bg-black/60"
      >
        {viewingDest && (
          <div className="bg-[#F6F3EC] text-[#1B1F1A] rounded-[28px] border border-[#CFD8BE] shadow-2xl overflow-hidden max-h-[90vh] overflow-y-auto">
            <div className="relative h-52 bg-[#234B24]">
              <img
                src={viewingDest.cover_image}
                alt=""
                className="w-full h-full object-cover opacity-80"
              />
              <div className="absolute inset-0 bg-gradient-to-t from-black/80 via-black/30 to-transparent p-6 flex flex-col justify-end text-white">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="px-2.5 py-0.5 rounded-full bg-[#1E9E5A] text-[11px] font-bold">
                    {viewingDest.city_regency}
                  </span>
                  <span className="px-2.5 py-0.5 rounded-full bg-white/20 text-[11px] font-bold">
                    {viewingDest.category}
                  </span>
                </div>
                <div className="flex items-center gap-2.5 mt-1">
                  <div className="w-9 h-9 rounded-xl bg-white/95 p-1 flex items-center justify-center shrink-0 shadow-sm">
                    <img
                      src={resolveDestinationIconItem(viewingDest.icon_key, viewingDest.category, viewingDest.name).webPath}
                      alt={viewingDest.category}
                      className="w-full h-full object-contain"
                    />
                  </div>
                  <h2 id="detail-modal-title" className="text-2xl font-extrabold">
                    {viewingDest.name}
                  </h2>
                </div>
              </div>
              <button
                type="button"
                aria-label="Tutup rincian destinasi"
                onClick={() => setViewingDest(null)}
                className="absolute top-4 right-4 w-10 h-10 rounded-full bg-black/50 hover:bg-[#F26B4B] text-white flex items-center justify-center transition"
              >
                <X className="w-5 h-5" aria-hidden="true" />
              </button>
            </div>

            <div className="p-6 lg:p-8 space-y-5">
              <p className="text-sm text-[#1B1F1A] leading-relaxed">{viewingDest.description}</p>

              {/* Kredit Kontributor Komunitas ("Diusulkan oleh") */}
              {((viewingDest.contributors && viewingDest.contributors.length > 0) ||
                viewingDest.contributor_name ||
                viewingDest.submitted_by_user_id) && (
                <div className="p-4 rounded-2xl bg-[#E4E9DA]/70 border border-[#234B24]/20 space-y-2.5">
                  <div className="text-xs font-extrabold text-[#234B24] flex items-center gap-1.5">
                    <Sparkles className="w-4 h-4 text-[#F26B4B]" />
                    <span>Kontributor Komunitas (Diusulkan Oleh)</span>
                  </div>
                  <div className="flex flex-wrap gap-2">
                    {viewingDest.contributors && viewingDest.contributors.length > 0 ? (
                      viewingDest.contributors.map((c) => (
                        <span
                          key={`${c.submission_id}-${c.name}`}
                          className="px-3 py-1 rounded-full bg-white border border-[#234B24]/20 text-xs font-bold text-[#1B1F1A]"
                        >
                          {c.name}{' '}
                          <span className="text-[#234B24] font-extrabold">({c.role})</span>
                        </span>
                      ))
                    ) : (
                      <span className="px-3 py-1 rounded-full bg-white border border-[#234B24]/20 text-xs font-bold text-[#1B1F1A]">
                        {viewingDest.contributor_name || viewingDest.submitted_by_user_id}{' '}
                        <span className="text-[#234B24] font-extrabold">(Pengusul Utama)</span>
                      </span>
                    )}
                  </div>
                  {viewingDest.gallery_images && viewingDest.gallery_images.length > 0 && (
                    <div className="pt-1">
                      <span className="text-[10px] font-bold uppercase tracking-wider text-[#4A5248] block mb-1.5">
                        Galeri Tambahan dari Kontributor ({viewingDest.gallery_images.length} Foto)
                      </span>
                      <div className="flex gap-2 overflow-x-auto">
                        {viewingDest.gallery_images.map((imgUrl, idx) => (
                          <img
                            key={idx}
                            src={imgUrl}
                            alt={`Galeri kontributor ${idx + 1}`}
                            className="w-24 h-16 rounded-xl object-cover border border-[#CFD8BE] shrink-0"
                          />
                        ))}
                      </div>
                    </div>
                  )}
                </div>
              )}

              {/* Cuaca Open-Meteo Live */}
              {viewingDest.weather && (
                <div className="p-4 rounded-2xl bg-sky-50 border border-sky-200 flex flex-wrap items-center justify-between gap-3">
                  <div className="flex items-center gap-3">
                    <CloudSun className="w-7 h-7 text-sky-700" />
                    <div>
                      <div className="text-xs font-extrabold text-sky-900">
                        Cuaca Terkini ({viewingDest.weather.source}) · {viewingDest.weather.temperature_c}°C
                      </div>
                      <div className="text-[11px] text-sky-800">
                        {viewingDest.weather.condition} · Kelembapan {viewingDest.weather.humidity_percent}% · Angin {viewingDest.weather.wind_speed_kmh} km/jam · Peluang Hujan {viewingDest.weather.rain_probability}%
                      </div>
                    </div>
                  </div>
                  <span className="px-2.5 py-1 rounded-full text-[11px] font-bold bg-white border border-sky-200 text-sky-900">
                    Status: {viewingDest.weather_status || viewingDest.weather.weather_status}
                  </span>
                </div>
              )}

              {/* 4 Statistik Keputusan */}
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
                <div className="bg-white p-3.5 rounded-2xl border border-[#CFD8BE]">
                  <div className="text-[11px] font-bold text-[#4A5248] flex items-center gap-1.5">
                    <img src="/assets/icons/ikon-detail/det_jarak.png" alt="" className="w-4 h-4 object-contain" />
                    <span>Estimasi Jarak</span>
                  </div>
                  <div className="text-base font-extrabold text-[#1B1F1A] mt-1">
                    {viewingDest.distance_km} km
                  </div>
                </div>
                <div className="bg-white p-3.5 rounded-2xl border border-[#CFD8BE]">
                  <div className="text-[11px] font-bold text-[#4A5248] flex items-center gap-1.5">
                    <img src="/assets/icons/ikon-detail/det_waktu.png" alt="" className="w-4 h-4 object-contain" />
                    <span>Waktu Tempuh</span>
                  </div>
                  <div className="text-base font-extrabold text-[#1B1F1A] mt-1">
                    {formatDuration(viewingDest.travel_time_min)}
                  </div>
                </div>
                <div className="bg-white p-3.5 rounded-2xl border border-[#CFD8BE]">
                  <div className="text-[11px] font-bold text-[#4A5248] flex items-center gap-1.5">
                    <img src="/assets/icons/ikon-detail/det_keramaian.png" alt="" className="w-4 h-4 object-contain" />
                    <span>Keramaian</span>
                  </div>
                  <div className="mt-1.5">{renderCrowdBadge(viewingDest.crowd_level)}</div>
                </div>
                <div className="bg-white p-3.5 rounded-2xl border border-[#CFD8BE]">
                  <div className="text-[11px] font-bold text-[#4A5248] flex items-center gap-1.5">
                    <img src="/assets/icons/ikon-detail/det_tiket.png" alt="" className="w-4 h-4 object-contain" />
                    <span>Tiket Utama</span>
                  </div>
                  <div className="text-sm font-extrabold text-[#234B24] mt-1">
                    {viewingDest.tariffs?.[0]
                      ? formatRupiah(viewingDest.tariffs[0].price)
                      : formatRupiah(viewingDest.estimated_cost)}
                  </div>
                </div>
              </div>

              {/* 4 Indikator Medan */}
              {viewingDest.medan_indicator && (
                <div className="bg-white p-5 rounded-3xl border border-[#CFD8BE] space-y-3">
                  <h3 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24]">
                    4 Indikator Kesiapan Medan Lapangan
                  </h3>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 text-xs">
                    <div className="p-3 rounded-xl bg-[#F6F3EC] flex items-center justify-between gap-2">
                      <span className="text-[#4A5248] inline-flex items-center gap-1.5">
                        <img src="/assets/icons/ikon-detail/det_kendaraan.png" alt="" className="w-4 h-4 object-contain" />
                        Akses Kendaraan:
                      </span>
                      <strong className="text-[#1B1F1A]">
                        {viewingDest.medan_indicator.vehicle_access}
                      </strong>
                    </div>
                    <div className="p-3 rounded-xl bg-[#F6F3EC] flex items-center justify-between gap-2">
                      <span className="text-[#4A5248] inline-flex items-center gap-1.5">
                        <img src="/assets/icons/ikon-fasilitas/fac_trekking.png" alt="" className="w-4 h-4 object-contain" />
                        Tingkat Trekking:
                      </span>
                      <strong className="text-[#1B1F1A]">
                        {viewingDest.medan_indicator.trekking_level}
                      </strong>
                    </div>
                    <div className="p-3 rounded-xl bg-[#F6F3EC] flex items-center justify-between gap-2">
                      <span className="text-[#4A5248] inline-flex items-center gap-1.5">
                        <img src="/assets/icons/ikon-fasilitas/fac_gazebo.png" alt="" className="w-4 h-4 object-contain" />
                        Fasilitas Resmi:
                      </span>
                      <strong className="text-[#1B1F1A]">
                        {viewingDest.medan_indicator.facilities}
                      </strong>
                    </div>
                    <div className="p-3 rounded-xl bg-[#F6F3EC] flex items-center justify-between gap-2">
                      <span className="text-[#4A5248] inline-flex items-center gap-1.5">
                        <img src="/assets/icons/ikon-fasilitas/fac_pemandu.png" alt="" className="w-4 h-4 object-contain" />
                        Kebutuhan Pemandu:
                      </span>
                      <strong className="text-[#234B24]">
                        {viewingDest.medan_indicator.guide_need}
                      </strong>
                    </div>
                  </div>
                  {(viewingDest.medan_indicator.terrain_note ||
                    viewingDest.medan_indicator.readiness_notes) && (
                      <p className="text-xs text-[#4A5248] pt-1">
                        <strong>Catatan Lapangan:</strong>{' '}
                        {viewingDest.medan_indicator.terrain_note ||
                          viewingDest.medan_indicator.readiness_notes}
                      </p>
                    )}
                </div>
              )}

              <div className="flex flex-wrap items-center justify-end gap-3 pt-2">
                <button
                  type="button"
                  onClick={() => {
                    const target = viewingDest;
                    setViewingDest(null);
                    onOpenSmartQRModal(target);
                  }}
                  className="min-h-[46px] px-5 rounded-pill bg-white border border-[#234B24] text-[#234B24] font-bold text-xs inline-flex items-center gap-2"
                >
                  <QrCode className="w-4 h-4" aria-hidden="true" />
                  <span>Pratinjau &amp; Cetak Plang Smart QR</span>
                </button>
                <button
                  type="button"
                  onClick={() => {
                    const target = viewingDest;
                    setViewingDest(null);
                    handleOpenEditModal(target);
                  }}
                  className="h-[48px] px-6 rounded-pill bg-[#234B24] text-[#F6F3EC] font-bold text-xs inline-flex items-center gap-2"
                >
                  <Edit3 className="w-4 h-4" aria-hidden="true" />
                  <span>Edit Data Destinasi</span>
                </button>
              </div>
            </div>
          </div>
        )}
      </dialog>

      {/* DIALOG HAPUS */}
      <dialog
        ref={deleteDialogRef}
        aria-labelledby="delete-dest-title"
        onClose={() => {
          if (!isDeleting) setDeletingDest(null);
        }}
        className="w-full max-w-md rounded-[28px] p-0 bg-transparent backdrop:bg-black/60"
      >
        {deletingDest && (() => {
          const isRejectedSub =
            deletingOrigin === 'submission' &&
            (deletingDest.verification_status || '').toLowerCase() === 'rejected';
          const isApprovedSub = deletingOrigin === 'submission' && !isRejectedSub;

          const dialogTitle = isRejectedSub
            ? 'Hapus Riwayat Usulan Ditolak?'
            : isApprovedSub
            ? 'Hapus Usulan yang Sudah Disetujui?'
            : 'Hapus Destinasi dari Direktori?';

          return (
            <div className="bg-[#F6F3EC] text-[#1B1F1A] p-6 lg:p-7 rounded-[28px] border border-[#CFD8BE] shadow-2xl">
              <h3 id="delete-dest-title" className="text-lg font-extrabold text-[#1B1F1A]">
                {dialogTitle}
              </h3>
              <p className="mt-2 text-xs text-[#4A5248] leading-relaxed">
                {isRejectedSub ? (
                  <>
                    Apakah Anda yakin ingin menghapus permanen riwayat usulan{' '}
                    <strong className="text-[#1B1F1A]">{deletingDest.name}</strong> (
                    {deletingDest.city_regency}) dari database? Data ini juga akan hilang dari daftar riwayat usulan pengaju di aplikasi mobile.
                  </>
                ) : isApprovedSub ? (
                  <>
                    Apakah Anda yakin ingin menghapus permanen{' '}
                    <strong className="text-[#1B1F1A]">{deletingDest.name}</strong> (
                    {deletingDest.city_regency})? Karena usulan ini sudah disetujui, penghapusan permanen akan sekaligus menghapus destinasi ini dari{' '}
                    <strong>Direktori Destinasi</strong>, aplikasi mobile wisatawan, dan riwayat pengusul.
                  </>
                ) : (
                  <>
                    Apakah Anda yakin ingin menghapus destinasi{' '}
                    <strong className="text-[#1B1F1A]">{deletingDest.name}</strong> (
                    {deletingDest.city_regency}) beserta seluruh indikator medan, denah 2D, dan tarif resminya?
                  </>
                )}
              </p>
              <div className="mt-6 flex items-center justify-end gap-3">
                <button
                  type="button"
                  autoFocus
                  disabled={isDeleting}
                  onClick={() => setDeletingDest(null)}
                  className="min-h-[44px] px-5 rounded-pill bg-white border border-[#767676] text-xs font-bold text-[#1B1F1A] disabled:opacity-60"
                >
                  Batal
                </button>
                <button
                  type="button"
                  disabled={isDeleting}
                  onClick={async () => {
                    const target = deletingDest;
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
                          showToast(
                            `Usulan "${target.name}" berhasil dihapus permanen.`,
                            'info'
                          );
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
                  className="min-h-[44px] px-5 rounded-pill bg-[#F26B4B] hover:bg-[#D95637] disabled:opacity-60 text-white text-xs font-bold shadow-sm transition"
                >
                  {isDeleting ? 'Menghapus...' : 'Ya, Hapus Permanen'}
                </button>
              </div>
            </div>
          );
        })()}
      </dialog>

      <CategoryManagerModal
        isOpen={showCategoryModal}
        onClose={() => setShowCategoryModal(false)}
        destinations={destinations}
        onCategoriesUpdated={(reassignedOrRenamed) => {
          setDestCategories(CategoriesRepo.getByModule('destination'));
          if (reassignedOrRenamed) {
            onRefresh();
          }
        }}
        showToast={showToast}
      />
    </div>
  );
};
