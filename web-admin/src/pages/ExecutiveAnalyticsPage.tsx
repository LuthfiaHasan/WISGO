import React, { useState, useEffect, useMemo } from 'react';
import {
  MapPin,
  Download,
  Printer,
  ShieldCheck,
  AlertTriangle,
  Clock,
  Calendar,
  Flame,
  Activity,
  FileText,
  Search,
  Users,
  Compass,
  FileSpreadsheet,
  Globe2,
  RotateCcw,
  CreditCard,
} from 'lucide-react';
import {
  Challenge,
  Destination,
  DestinationClosureReport,
  DisparVisitorOriginsData,
  RegencyHeatmapData,
  StempVisit,
  OpenTrip,
  OpenTripTransaction,
  ApiTelemetryLog,
  SosSignal,
  HazardAlert,
  UserChallengeReward,
  UserProfileExperience,
} from '../types/contract';
import {
  type DisparAnalyticsSummaryData,
  EMPTY_DISPAR_VISITOR_ORIGINS,
  fetchAdminOpenTripPaymentsWithBridge,
  fetchAdminOpenTripsWithBridge,
  fetchAdminProfiles,
  fetchChallengeClaims,
  fetchChallenges,
  fetchClosureReportsWithBridge,
  fetchDisparAnalyticsSummaryWithBridge,
  fetchDisparVisitorOriginsWithBridge,
  fetchHazardAlerts,
  fetchSosTickets,
} from '../services/api';
import {
  ApiTelemetryLogsRepo,
  StempVisitsRepo,
  OpenTripsRepo,
  CategoriesRepo,
  DestinationReportsRepo,
  SosSignalsRepo,
  HazardAlertsRepo,
  OpenTripTransactionsRepo,
  UserChallengeRewardsRepo,
} from '../services/dbRepository';
import { SUMBAR_REGENCIES } from '../data/mockDestinations';
import { SearchableSelect } from '../components/ui/SearchableSelect';
import { SystemHealthBenchmarkSubTab } from '../components/SystemHealthBenchmarkSubTab';
import { VisitorOriginsAnalyticsPanel } from '../components/VisitorOriginsAnalyticsPanel';
import { AnalyticsTripEscrowTab } from '../components/analytics/AnalyticsTripEscrowTab';
import { AnalyticsIncidentRecapTab } from '../components/analytics/AnalyticsIncidentRecapTab';
import { AnalyticsExportReportTab } from '../components/analytics/AnalyticsExportReportTab';
import { TablePagination, usePagination } from '../components/ui/TablePagination';
import {
  DEFAULT_SELECTED_CHAPTERS,
  ExecutiveLetterheadConfig,
  ExecutivePrintDocument,
  SelectedReportChapters,
  loadSavedLetterhead,
  saveLetterheadConfig,
} from '../components/analytics/ExecutivePrintDocument';

export type AnalyticsSubTab =
  | 'heatmap_prediction'
  | 'visitor_origins'
  | 'trip_escrow'
  | 'incident_recap'
  | 'export_report'
  | 'intel_heatmap'
  | 'system_benchmark';

export type PeriodPreset =
  | 'all'
  | 'today'
  | '7d'
  | '30d'
  | 'this_month'
  | 'this_year'
  | 'custom';

export type TouristSegment = 'all' | 'personal' | 'group';

const SUMBAR_19_REGIONS = SUMBAR_REGENCIES.filter((r) => r !== 'Semua Kab/Kota');

export function isDateInRange(
  dateStr: string | null | undefined,
  preset: PeriodPreset,
  customStart?: string,
  customEnd?: string,
  now: Date = new Date()
): boolean {
  if (preset === 'all') return true;
  if (!dateStr) return false;

  const d = new Date(dateStr);
  if (isNaN(d.getTime())) return true;

  const nowMs = now.getTime();
  const dayMs = 24 * 60 * 60 * 1000;

  if (preset === 'today') {
    return (
      d.getFullYear() === now.getFullYear() &&
      d.getMonth() === now.getMonth() &&
      d.getDate() === now.getDate()
    );
  }
  if (preset === '7d') return Math.abs(d.getTime() - nowMs) <= 7 * dayMs;
  if (preset === '30d') return Math.abs(d.getTime() - nowMs) <= 30 * dayMs;
  if (preset === 'this_month') {
    return d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth();
  }
  if (preset === 'this_year') return d.getFullYear() === now.getFullYear();
  if (preset === 'custom') {
    let ok = true;
    if (customStart) {
      const s = new Date(customStart);
      s.setHours(0, 0, 0, 0);
      if (!isNaN(s.getTime())) ok = ok && d >= s;
    }
    if (customEnd) {
      const e = new Date(customEnd);
      e.setHours(23, 59, 59, 999);
      if (!isNaN(e.getTime())) ok = ok && d <= e;
    }
    return ok;
  }
  return true;
}

interface PredictionDay {
  date: string;
  dayName: string;
  groupsCount: number;
  personalTouristsEst: number;
  groupTouristsEst: number;
  touristsEst: number;
  status: 'Normal' | 'Peningkatan' | 'Padat' | 'Puncak (Peak)';
  topDestinations: string[];
}

interface IncidentCategoryItem {
  name: string;
  count: number;
  percentage: number;
  color: string;
  badgeBg: string;
  badgeText: string;
}

interface UnifiedIncidentActionRow {
  id: string;
  time: string;
  destination: string;
  incidentType: string;
  officer: string;
  actionTaken: string;
  status: string;
}

interface ExecutiveAnalyticsPageProps {
  destinations: Destination[];
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
  initialSubTab?: AnalyticsSubTab;
}

const DAY_NAMES_ID = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];
const DAY_WEIGHTS = [1.45, 0.72, 0.68, 0.78, 0.95, 1.25, 1.58]; // Sun..Sat seasonal demand multipliers

export const ExecutiveAnalyticsPage: React.FC<ExecutiveAnalyticsPageProps> = ({
  destinations,
  showToast,
  initialSubTab = 'heatmap_prediction',
}) => {
  const normalizedInitialTab =
    initialSubTab === 'intel_heatmap'
      ? 'heatmap_prediction'
      : initialSubTab || 'heatmap_prediction';

  const [activeTab, setActiveTab] = useState<AnalyticsSubTab>(normalizedInitialTab);
  const [heatmapData, setHeatmapData] = useState<RegencyHeatmapData[]>([]);
  const [liveDisparSummary, setLiveDisparSummary] = useState<DisparAnalyticsSummaryData | null>(
    null
  );
  const [summarySyncedRemote, setSummarySyncedRemote] = useState<boolean>(false);
  const [liveOpenTrips, setLiveOpenTrips] = useState<OpenTrip[]>(() => OpenTripsRepo.getAll());
  const [liveTransactions, setLiveTransactions] = useState<OpenTripTransaction[]>(() =>
    OpenTripTransactionsRepo.getAll()
  );
  const [liveClosureReports, setLiveClosureReports] = useState<DestinationClosureReport[]>(() =>
    DestinationReportsRepo.getAll()
  );
  const [liveHazards, setLiveHazards] = useState<HazardAlert[]>(() => HazardAlertsRepo.getAll());
  const [liveSosSignals, setLiveSosSignals] = useState<SosSignal[]>(() =>
    SosSignalsRepo.getAll()
  );
  const [liveVisitorOrigins, setLiveVisitorOrigins] = useState<DisparVisitorOriginsData>(
    EMPTY_DISPAR_VISITOR_ORIGINS
  );
  const [liveChallenges, setLiveChallenges] = useState<Challenge[]>([]);
  const [liveClaims, setLiveClaims] = useState<UserChallengeReward[]>([]);
  const [liveUserProfiles, setLiveUserProfiles] = useState<UserProfileExperience[]>([]);
  const [loadingAnalytics, setLoadingAnalytics] = useState<boolean>(true);
  const [selectedReportChapters, setSelectedReportChapters] =
    useState<SelectedReportChapters>(DEFAULT_SELECTED_CHAPTERS);
  const [reportLetterhead, setReportLetterhead] = useState<ExecutiveLetterheadConfig>(() =>
    loadSavedLetterhead()
  );
  const [statusFilter, setStatusFilter] = useState<string>('all');
  const [searchRegency, setSearchRegency] = useState<string>('');
  const [reportPeriod, setReportPeriod] = useState<'month' | 'quarter' | 'year'>('month');

  // Reactive Filter State
  const [periodPreset, setPeriodPreset] = useState<PeriodPreset>('all');
  const [customStartDate, setCustomStartDate] = useState<string>('');
  const [customEndDate, setCustomEndDate] = useState<string>('');
  const [selectedRegion, setSelectedRegion] = useState<string>('all');
  const [selectedCategory, setSelectedCategory] = useState<string>('all');
  const [selectedSegment, setSelectedSegment] = useState<TouristSegment>('all');
  const [onlyValidGps, setOnlyValidGps] = useState<boolean>(true);
  const [selectedDayIndex, setSelectedDayIndex] = useState<number>(5);

  const todayFormatted = useMemo(
    () =>
      new Date().toLocaleDateString('id-ID', {
        day: 'numeric',
        month: 'long',
        year: 'numeric',
      }),
    []
  );

  // 5 Canonical Destination Categories from CategoriesRepo
  const destinationCategories = useMemo(
    () => CategoriesRepo.getByModule('destination'),
    []
  );

  const selectedCategoryObj = useMemo(() => {
    if (selectedCategory === 'all') return null;
    return (
      destinationCategories.find(
        (c) => c.id === selectedCategory || c.name === selectedCategory
      ) || null
    );
  }, [selectedCategory, destinationCategories]);

  const isFilterActive = useMemo(
    () =>
      periodPreset !== 'all' ||
      customStartDate !== '' ||
      customEndDate !== '' ||
      selectedRegion !== 'all' ||
      selectedCategory !== 'all' ||
      selectedSegment !== 'all' ||
      !onlyValidGps,
    [
      periodPreset,
      customStartDate,
      customEndDate,
      selectedRegion,
      selectedCategory,
      selectedSegment,
      onlyValidGps,
    ]
  );

  const handleResetFilter = () => {
    setPeriodPreset('all');
    setCustomStartDate('');
    setCustomEndDate('');
    setSelectedRegion('all');
    setSelectedCategory('all');
    setSelectedSegment('all');
    setOnlyValidGps(true);
    setStatusFilter('all');
    setSearchRegency('');
    showToast('Seluruh filter laporan telah di-reset ke kondisi default.', 'info');
  };

  useEffect(() => {
    if (initialSubTab) {
      setActiveTab(initialSubTab === 'intel_heatmap' ? 'heatmap_prediction' : initialSubTab);
    }
  }, [initialSubTab]);

  useEffect(() => {
    const loadAnalytics = async () => {
      try {
        const [
          summaryRes,
          tripsRes,
          paymentsRes,
          closuresRes,
          hazardsRes,
          sosRes,
          originsRes,
          challengesRes,
          claimsRes,
          profilesRes,
        ] = await Promise.all([
          fetchDisparAnalyticsSummaryWithBridge(),
          fetchAdminOpenTripsWithBridge(),
          fetchAdminOpenTripPaymentsWithBridge(),
          fetchClosureReportsWithBridge(),
          fetchHazardAlerts(),
          fetchSosTickets(),
          fetchDisparVisitorOriginsWithBridge().catch(() => ({
            data: EMPTY_DISPAR_VISITOR_ORIGINS,
            syncedRemote: false,
          })),
          fetchChallenges().catch(() => [] as Challenge[]),
          fetchChallengeClaims().catch(() => [] as UserChallengeReward[]),
          fetchAdminProfiles().catch(() => [] as UserProfileExperience[]),
        ]);
        setHeatmapData(summaryRes.heatmap);
        setLiveDisparSummary(summaryRes.summary);
        setSummarySyncedRemote(summaryRes.syncedRemote);
        setLiveOpenTrips(tripsRes.trips);
        setLiveTransactions(paymentsRes.payments);
        setLiveClosureReports(closuresRes.reports);
        setLiveHazards(hazardsRes.hazards);
        setLiveSosSignals(sosRes.signals);
        setLiveVisitorOrigins(originsRes.data);
        setLiveChallenges(challengesRes);
        setLiveClaims(claimsRes);
        setLiveUserProfiles(profilesRes);
      } catch {
        showToast('Gagal memuat data sebaran wilayah.', 'error');
      } finally {
        setLoadingAnalytics(false);
      }
    };
    void loadAnalytics();
  }, [showToast]);

  // Matching destinations per region & 5 master categories
  const matchingDestinations = useMemo(() => {
    return destinations.filter((d) => {
      const matchRegion =
        selectedRegion === 'all' ||
        d.city_regency.toLowerCase() === selectedRegion.toLowerCase();
      const matchCat =
        selectedCategory === 'all' ||
        d.category_id === selectedCategory ||
        d.category === selectedCategory ||
        Boolean(selectedCategoryObj && d.category === selectedCategoryObj.name);
      return matchRegion && matchCat;
    });
  }, [destinations, selectedRegion, selectedCategory, selectedCategoryObj]);

  const matchingDestIdSet = useMemo(
    () => new Set(matchingDestinations.map((d) => d.id)),
    [matchingDestinations]
  );

  const filteredRegencies = useMemo(() => {
    return heatmapData.filter((item) => {
      const matchRegion =
        selectedRegion === 'all' || item.name.toLowerCase() === selectedRegion.toLowerCase();
      let matchCat = true;
      if (selectedCategory !== 'all') {
        matchCat = matchingDestinations.some(
          (d) => d.city_regency.toLowerCase() === item.name.toLowerCase()
        );
      }
      const matchSearch = item.name.toLowerCase().includes(searchRegency.toLowerCase());
      const matchStatus =
        statusFilter === 'all'
          ? true
          : statusFilter === 'high'
            ? item.crowd_status === 'Ramai' || item.crowd_status === 'Overload'
            : item.crowd_status === statusFilter;
      return matchRegion && matchCat && matchSearch && matchStatus;
    });
  }, [
    heatmapData,
    selectedRegion,
    selectedCategory,
    matchingDestinations,
    searchRegency,
    statusFilter,
  ]);

  const regenciesPagination = usePagination(filteredRegencies, 9);

  // Live Trip Go Transactions (sinkron backend + fallback cache lokal saat offline)
  const tripGoTransactions = liveTransactions;
  const tripGoTotalRevenue = useMemo(
    () =>
      liveTransactions
        .filter((tx) => tx.status === 'BERHASIL')
        .reduce((sum, tx) => sum + (Number(tx.amount_idr) || 0), 0),
    [liveTransactions]
  );
  const tripGoSuccessCount = useMemo(
    () => tripGoTransactions.filter((tx) => tx.status === 'BERHASIL').length,
    [tripGoTransactions]
  );

  // Live Macro Metrics
  const {
    totalVisitorsDisplay,
    personalVisitsCount,
    groupVisitsCount,
    activeTripGoCount,
    scheduledTripGoPax,
    activeDestCount,
    multiPhotoDestCount,
    apiSlaLatency,
    apiCacheHitRate,
    validPassportStamps,
    issuedCertCount,
    filteredOpenTrips,
  } = useMemo(() => {
    const allStemps: StempVisit[] = StempVisitsRepo.getAll();
    const filteredStemps = allStemps.filter((s) => {
      if (onlyValidGps && !s.is_gps_valid) return false;
      if (
        (selectedRegion !== 'all' || selectedCategory !== 'all') &&
        !matchingDestIdSet.has(s.destination_id)
      ) {
        return false;
      }
      if (!isDateInRange(s.checked_in_at, periodPreset, customStartDate, customEndDate)) {
        return false;
      }
      return true;
    });

    const allTrips: OpenTrip[] = liveOpenTrips;
    const filteredTrips = allTrips.filter((t) => {
      if (!isDateInRange(t.departure_date, periodPreset, customStartDate, customEndDate)) {
        return false;
      }
      if (
        (selectedRegion !== 'all' || selectedCategory !== 'all') &&
        !matchingDestIdSet.has(t.destination_id)
      ) {
        return false;
      }
      return true;
    });

    const baseWeekly = filteredRegencies.reduce((acc, r) => acc + (r.visitor_count_week || 0), 0);
    let personal = Math.round(baseWeekly * 0.66) + filteredStemps.length;
    let group =
      Math.round(baseWeekly * 0.34) +
      filteredTrips.reduce((sum, t) => sum + (t.quota_filled || 0), 0);

    if (selectedSegment === 'personal') group = 0;
    if (selectedSegment === 'group') personal = 0;

    const totalVisitors = personal + group;

    const tripCount = selectedSegment === 'personal' ? 0 : filteredTrips.length;
    const tripPax =
      selectedSegment === 'personal'
        ? 0
        : filteredTrips.reduce(
          (sum, t) => sum + (t.quota_filled || 0) + (t.available_seats || 0),
          0
        );

    const activeDests = matchingDestinations.filter(
      (d) => (d.operational_status || 'active') === 'active'
    ).length;
    const multiPhotos = matchingDestinations.filter(
      (d) => (d.gallery_images?.length || 0) > 0
    ).length;

    const allTelemetry: ApiTelemetryLog[] = ApiTelemetryLogsRepo.getAll();
    const filteredTelemetry = allTelemetry.filter((t) =>
      isDateInRange(t.recorded_at, periodPreset, customStartDate, customEndDate)
    );
    const activeTelemetry = filteredTelemetry.length > 0 ? filteredTelemetry : allTelemetry;

    const avgLatency =
      activeTelemetry.length > 0
        ? Math.round(
          activeTelemetry.reduce((acc, t) => acc + Number(t.latency_ms), 0) /
          activeTelemetry.length
        )
        : 24;

    const cacheHit =
      activeTelemetry.length > 0
        ? Math.round(
          (activeTelemetry.filter((t) => t.cache_hit).length / activeTelemetry.length) * 100
        )
        : 95;

    const liveCerts = liveClaims.filter((c) => c.status === 'HADIAH_TERKIRIM').length;
    const certs =
      liveClaims.length > 0
        ? liveCerts
        : UserChallengeRewardsRepo.getAll().filter((c) => c.status === 'HADIAH_TERKIRIM').length;

    return {
      totalVisitorsDisplay: totalVisitors,
      personalVisitsCount: personal,
      groupVisitsCount: group,
      activeTripGoCount: tripCount,
      scheduledTripGoPax: tripPax,
      activeDestCount: activeDests,
      multiPhotoDestCount: multiPhotos,
      apiSlaLatency: avgLatency,
      apiCacheHitRate: cacheHit,
      validPassportStamps:
        liveDisparSummary && !isFilterActive && liveDisparSummary.total_qr_scans > 0
          ? liveDisparSummary.total_qr_scans
          : filteredStemps.length,
      issuedCertCount: certs,
      filteredOpenTrips: filteredTrips,
    };
  }, [
    filteredRegencies,
    liveDisparSummary,
    isFilterActive,
    liveOpenTrips,
    liveClaims,
    matchingDestinations,
    matchingDestIdSet,
    selectedRegion,
    selectedCategory,
    selectedSegment,
    onlyValidGps,
    periodPreset,
    customStartDate,
    customEndDate,
  ]);

  // Dynamic 7-Day Prediction from Live Filtered Heatmap & Trips
  const reactivePredictionDays: PredictionDay[] = useMemo(() => {
    const baseDaily = Math.max(250, Math.round((totalVisitorsDisplay || 12000) / 7));
    const topDestNames = matchingDestinations.slice(0, 3).map((d) => d.name);
    const fallbackTop = topDestNames.length > 0 ? topDestNames : ['Lembah Harau', 'Jam Gadang'];
    const baseTripGroups = Math.max(1, activeTripGoCount);

    return Array.from({ length: 7 }).map((_, offset) => {
      const dt = new Date();
      dt.setDate(dt.getDate() + offset + 1);
      const dow = dt.getDay();
      const mult = DAY_WEIGHTS[dow] || 1;
      const dayEst = Math.round(baseDaily * mult);
      const personal = selectedSegment === 'group' ? 0 : Math.round(dayEst * 0.65);
      const group = selectedSegment === 'personal' ? 0 : Math.round(dayEst * 0.35);
      const total = personal + group;
      const groupsCount =
        selectedSegment === 'personal' ? 0 : Math.max(1, Math.round(baseTripGroups * mult * 2));

      const status: PredictionDay['status'] =
        mult >= 1.4
          ? 'Puncak (Peak)'
          : mult >= 1.2
            ? 'Padat'
            : mult >= 0.9
              ? 'Peningkatan'
              : 'Normal';

      return {
        date: dt.toLocaleDateString('id-ID', { day: '2-digit', month: 'short', year: 'numeric' }),
        dayName: DAY_NAMES_ID[dow],
        groupsCount,
        personalTouristsEst: personal,
        groupTouristsEst: group,
        touristsEst: total,
        status,
        topDestinations: fallbackTop,
      };
    });
  }, [totalVisitorsDisplay, matchingDestinations, activeTripGoCount, selectedSegment]);

  const activePredDay =
    reactivePredictionDays[selectedDayIndex] || reactivePredictionDays[0];

  // Live Incident Composition, Resolution Rate, & Action Log from Closure Reports + Hazard + SOS Repos
  const {
    reactiveIncidentCategories,
    totalIncidentsCount,
    resolvedIncidentsCount,
    resolutionRatePct,
    liveIncidentActionLog,
    filteredClosureReportsForPrint,
    filteredSosSignalsForPrint,
  } = useMemo(() => {
    const allClosureReports: DestinationClosureReport[] = liveClosureReports;
    const allHazards: HazardAlert[] = liveHazards;
    const allSos: SosSignal[] = liveSosSignals;

    const filteredClosures = allClosureReports.filter((r) => {
      if (
        (selectedRegion !== 'all' || selectedCategory !== 'all') &&
        !matchingDestIdSet.has(r.destination_id)
      ) {
        return false;
      }
      return isDateInRange(r.created_at, periodPreset, customStartDate, customEndDate);
    });

    const filteredHazards = allHazards.filter((h) => {
      if (
        selectedRegion !== 'all' &&
        h.city_regency.toLowerCase() !== selectedRegion.toLowerCase()
      ) {
        return false;
      }
      return h.severity === 'Siaga' || h.severity === 'Awas Tutup Total';
    });

    const filteredSos = allSos.filter((s) => {
      if (
        selectedRegion !== 'all' &&
        (s.city_regency || '').toLowerCase() !== selectedRegion.toLowerCase()
      ) {
        return false;
      }
      return isDateInRange(s.created_at, periodPreset, customStartDate, customEndDate);
    });

    const total = filteredClosures.length + filteredHazards.length + filteredSos.length;
    const resolved =
      filteredClosures.filter(
        (r) => r.status !== 'pending' && r.status !== 'PENDING_REVIEW'
      ).length +
      filteredSos.filter((s) => s.status === 'Evakuasi Selesai').length;
    const rate = total > 0 ? Math.round((resolved / total) * 100) : 100;

    const calcPct = (cnt: number) => (total > 0 ? Number(((cnt / total) * 100).toFixed(1)) : 0);

    const categories: IncidentCategoryItem[] = [
      {
        name: 'Laporan Penutupan / Bencana Lokasi',
        count: filteredClosures.length,
        percentage: calcPct(filteredClosures.length),
        color: '#F26B4B',
        badgeBg: 'bg-[#F26B4B]/15',
        badgeText: 'text-[#D95637]',
      },
      {
        name: 'Jalur Ekstrem Siaga / Awas',
        count: filteredHazards.length,
        percentage: calcPct(filteredHazards.length),
        color: '#F59E0B',
        badgeBg: 'bg-[#F59E0B]/15',
        badgeText: 'text-[#B45309]',
      },
      {
        name: 'Log Sinkronisasi SOS SAR',
        count: filteredSos.length,
        percentage: calcPct(filteredSos.length),
        color: '#EF4444',
        badgeBg: 'bg-[#EF4444]/15',
        badgeText: 'text-[#B91C1C]',
      },
    ];

    const actionRows: UnifiedIncidentActionRow[] = [
      ...filteredClosures.map((r) => ({
        id: r.id,
        time: new Date(r.updated_at || r.created_at).toLocaleString('id-ID', {
          day: '2-digit',
          month: 'short',
          hour: '2-digit',
          minute: '2-digit',
        }),
        destination: `${r.destination_name} (${r.city_regency})`,
        incidentType: `Laporan Tutup: ${r.report_category}`,
        officer: 'Kurator & Admin WISGO',
        actionTaken: r.admin_notes || r.description,
        status:
          r.status === 'pending' || r.status === 'PENDING_REVIEW'
            ? 'Menunggu Review'
            : r.status === 'resolved_temp_closed'
              ? 'Tutup Sementara'
              : r.status === 'resolved_closed'
                ? 'Tutup Permanen'
                : 'Selesai',
      })),
      ...filteredHazards.map((h) => ({
        id: h.id,
        time: new Date(h.updated_at).toLocaleString('id-ID', {
          day: '2-digit',
          month: 'short',
          hour: '2-digit',
          minute: '2-digit',
        }),
        destination: `${h.location} (${h.city_regency})`,
        incidentType: `Jalur Ekstrem: ${h.hazard_type}`,
        officer: h.nearest_rescue_post,
        actionTaken: h.message,
        status: h.severity,
      })),
      ...filteredSos.map((s) => ({
        id: s.id,
        time: new Date(s.created_at).toLocaleString('id-ID', {
          day: '2-digit',
          month: 'short',
          hour: '2-digit',
          minute: '2-digit',
        }),
        destination: s.destination_name || s.nearest_corridor,
        incidentType: `SOS: ${s.emergency_type} (${s.sos_code})`,
        officer: s.sar_unit_assigned || s.nearest_rescue_post,
        actionTaken: s.notes,
        status: s.status,
      })),
    ];

    return {
      reactiveIncidentCategories: categories,
      totalIncidentsCount: total,
      resolvedIncidentsCount: resolved,
      resolutionRatePct: rate,
      liveIncidentActionLog: actionRows,
      filteredClosureReportsForPrint: filteredClosures,
      filteredSosSignalsForPrint: filteredSos,
    };
  }, [
    liveClosureReports,
    liveHazards,
    liveSosSignals,
    matchingDestIdSet,
    selectedRegion,
    selectedCategory,
    periodPreset,
    customStartDate,
    customEndDate,
  ]);

  // CSV Export
  const handleExportCSV = () => {
    const safeRegion =
      selectedRegion === 'all'
        ? 'semua-wilayah'
        : selectedRegion.toLowerCase().replace(/[^a-z0-9]+/g, '-');
    const safePeriod =
      periodPreset === 'custom'
        ? `${customStartDate || 'start'}_sd_${customEndDate || 'end'}`
        : periodPreset;
    const fileName = `laporan-wisgo_${safeRegion}_${safePeriod}_${selectedSegment}_${new Date().toISOString().slice(0, 10)}.csv`;
    const catName = selectedCategoryObj
      ? selectedCategoryObj.name
      : selectedCategory === 'all'
        ? `Semua ${destinationCategories.length} Kategori Master`
        : selectedCategory;

    const metaHeader = [
      `# LAPORAN EKSEKUTIF DINAS PARIWISATA PROVINSI SUMATERA BARAT (WISGO)`,
      `# Tanggal Ekspor: ${new Date().toLocaleString('id-ID')}`,
      `# Filter: Wilayah="${selectedRegion}", Kategori="${catName}", Periode="${periodPreset}", Segmen="${selectedSegment}", GPS_Valid="${onlyValidGps}"`,
      `# Total Kunjungan: ${totalVisitorsDisplay.toLocaleString('id-ID')} (Personal: ${personalVisitsCount.toLocaleString('id-ID')} | Trip Go: ${groupVisitsCount.toLocaleString('id-ID')})`,
      `# Total Escrow Trip Go: Rp ${tripGoTotalRevenue.toLocaleString('id-ID')}`,
    ];

    const headers = [
      'Kode Wilayah',
      'Kabupaten/Kota',
      'Status Kepadatan',
      'Total Kunjungan',
      'Personal',
      'Trip Go / Rombongan',
      'Domestik (%)',
      'Wisman MYR (%)',
      'Destinasi Terpopuler',
    ];

    const escapeCsvCell = (val: string | number) => {
      const text = String(val ?? '');
      if (/[",\n\r]/.test(text)) {
        return `"${text.replace(/"/g, '""')}"`;
      }
      return text;
    };

    const rows = filteredRegencies.map((r) => {
      const personal = selectedSegment === 'group' ? 0 : Math.round(r.visitor_count_week * 0.66);
      const group = selectedSegment === 'personal' ? 0 : Math.round(r.visitor_count_week * 0.34);
      return [
        escapeCsvCell(r.code),
        escapeCsvCell(r.name),
        escapeCsvCell(r.crowd_status),
        personal + group,
        personal,
        group,
        `${r.domestic_pct}%`,
        `${r.foreign_myr_pct}%`,
        escapeCsvCell(r.top_destination),
      ];
    });

    // Gunakan Blob + UTF-8 BOM agar tidak terpotong oleh '#' di data URI dan ramah Microsoft Excel
    const csvBody = [
      ...metaHeader,
      headers.map(escapeCsvCell).join(','),
      ...rows.map((e) => e.join(',')),
    ].join('\r\n');

    const blob = new Blob(['\uFEFF' + csvBody], { type: 'text/csv;charset=utf-8;' });
    const objectUrl = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = objectUrl;
    link.download = fileName;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    window.setTimeout(() => URL.revokeObjectURL(objectUrl), 1000);

    showToast(`Laporan analitik (${fileName}) berhasil diunduh.`, 'success');
  };

  const handleUpdateLetterhead = (next: ExecutiveLetterheadConfig) => {
    setReportLetterhead(next);
    saveLetterheadConfig(next);
  };

  const handlePrintOfficialReport = () => {
    if (loadingAnalytics) {
      showToast('Data analitik masih sedang dimuat dari server. Tunggu sebentar lalu cetak ulang.', 'info');
      return;
    }
    const chosenCount = Object.values(selectedReportChapters).filter(Boolean).length;
    if (chosenCount === 0) {
      showToast('Pilih minimal 1 bab laporan terlebih dahulu sebelum mencetak.', 'warning');
      return;
    }
    window.print();
    showToast(`Membuka dialog cetak PDF resmi WISGO (${chosenCount} bab).`, 'info');
  };

  const reportPeriodLabel =
    reportPeriod === 'month'
      ? 'Bulan Berjalan'
      : reportPeriod === 'quarter'
        ? 'Kuartal Berjalan'
        : 'Tahun Anggaran Berjalan';

  const activeFilterSummary = useMemo(() => {
    const parts: string[] = [];
    parts.push(selectedRegion === 'all' ? 'Seluruh Wilayah' : selectedRegion);
    if (selectedCategory !== 'all') {
      parts.push(`Kategori: ${selectedCategoryObj?.name || selectedCategory}`);
    }
    if (selectedSegment !== 'all') {
      parts.push(selectedSegment === 'personal' ? 'Segmen: Personal' : 'Segmen: Rombongan/Trip Go');
    }
    if (periodPreset === 'custom' && (customStartDate || customEndDate)) {
      parts.push(`Rentang: ${customStartDate || '…'} s/d ${customEndDate || '…'}`);
    } else if (periodPreset !== 'all') {
      parts.push(`Filter Waktu: ${periodPreset}`);
    }
    return parts.join(' · ');
  }, [
    selectedRegion,
    selectedCategory,
    selectedCategoryObj,
    selectedSegment,
    periodPreset,
    customStartDate,
    customEndDate,
  ]);

  return (
    <>
      {/* 0. DOKUMEN CETAK RESMI MULTI-BAB (Print Only) */}
      <ExecutivePrintDocument
        letterhead={reportLetterhead}
        selectedChapters={selectedReportChapters}
        reportPeriodLabel={reportPeriodLabel}
        activeFilterSummary={activeFilterSummary}
        todayFormatted={todayFormatted}
        totalVisitorsDisplay={totalVisitorsDisplay}
        activeDestCount={activeDestCount}
        totalDestCount={matchingDestinations.length}
        activeTripGoCount={activeTripGoCount}
        tripGoTotalRevenue={tripGoTotalRevenue}
        resolutionRatePct={resolutionRatePct}
        validPassportStamps={validPassportStamps}
        regencies={filteredRegencies}
        predictionDays={reactivePredictionDays}
        visitorOrigins={liveVisitorOrigins}
        destinations={matchingDestinations}
        openTrips={filteredOpenTrips}
        transactions={liveTransactions}
        sosSignals={filteredSosSignalsForPrint}
        closureReports={filteredClosureReportsForPrint}
        incidentActionLog={liveIncidentActionLog}
        totalIncidentsCount={totalIncidentsCount}
        resolvedIncidentsCount={resolvedIncidentsCount}
        challenges={liveChallenges}
        claims={liveClaims}
        userProfiles={liveUserProfiles}
      />

      <div className="space-y-5 no-print">
        {/* 1. HEADER UTAMA */}
        <header className="no-print flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
          <div className="min-w-0 space-y-1">
            <div className="flex items-center gap-2.5 flex-wrap">
              <h1 className="text-xl lg:text-2xl font-extrabold tracking-[-0.02em] text-[#1B1F1A] leading-tight">
                Analitik Eksekutif
              </h1>
              <span
                className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-[10px] font-bold border ${summarySyncedRemote
                  ? 'bg-[#E4F7EC] text-[#146C3A] border-[#1E9E5A]/30'
                  : 'bg-[#F6F3EC] text-[#5A655A] border-[#CFD8BE]'
                  }`}
              >
                <span
                  className={`wisgo-radar-dot w-1.5 h-1.5 rounded-full ${summarySyncedRemote ? 'bg-[#1E9E5A] text-[#1E9E5A]' : 'bg-[#B5892B] text-[#B5892B]'
                    }`}
                />
                {summarySyncedRemote ? 'Live PostgreSQL' : 'Cache Lokal'}
              </span>
            </div>
            <p className="text-xs text-[#4A5248] leading-relaxed">
              Data live kunjungan, Escrow Trip Go, status destinasi &amp; tanggap darurat SOS 19 Kab/Kota Sumbar.
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2.5 shrink-0">
            <button
              type="button"
              onClick={handleExportCSV}
              className="wisgo-press min-h-[40px] px-3.5 py-2 rounded-xl bg-white hover:bg-[#F6F3EC] text-[#234B24] text-xs font-bold flex items-center gap-2 border border-[#234B24]/15 hover:border-[#234B24]/30 shadow-xs"
            >
              <Download className="w-3.5 h-3.5 text-[#234B24]" aria-hidden="true" />
              <span>Export CSV</span>
            </button>
            <button
              type="button"
              onClick={handlePrintOfficialReport}
              className="wisgo-btn-shine wisgo-press min-h-[40px] px-4 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] text-xs font-bold flex items-center gap-2 shadow-[0_6px_16px_rgba(35,75,36,0.2)]"
            >
              <Printer className="w-3.5 h-3.5 text-[#A7F3D0]" aria-hidden="true" />
              <span>Cetak PDF</span>
            </button>
          </div>
        </header>

        {/* 1.5. BARIS KONTROL FILTER REAKTIF (+ CUSTOM DATE PICKER) */}
        <section
          aria-label="Panel Filter Laporan Eksekutif"
          className="bg-white rounded-2xl p-3 border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)] no-print grid grid-cols-1 sm:flex sm:flex-wrap items-center gap-2.5"
        >
          <select
            aria-label="Pilih periode laporan"
            value={periodPreset}
            onChange={(e) => setPeriodPreset(e.target.value as PeriodPreset)}
            className="h-9 px-2.5 py-1 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
          >
            <option value="all">Semua Periode</option>
            <option value="today">Hari Ini</option>
            <option value="7d">7 Hari Terakhir</option>
            <option value="30d">30 Hari Terakhir</option>
            <option value="this_month">Bulan Ini</option>
            <option value="this_year">Tahun Ini</option>
            <option value="custom">Pilih Rentang Tanggal</option>
          </select>

          {periodPreset === 'custom' && (
            <div className="flex items-center gap-1.5">
              <input
                type="date"
                aria-label="Tanggal Mulai"
                value={customStartDate}
                onChange={(e) => setCustomStartDate(e.target.value)}
                className="h-9 px-2 rounded-lg bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-mono font-bold text-[#1B1F1A]"
              />
              <span className="text-[11px] font-bold text-[#767676]">s/d</span>
              <input
                type="date"
                aria-label="Tanggal Selesai"
                value={customEndDate}
                onChange={(e) => setCustomEndDate(e.target.value)}
                className="h-9 px-2 rounded-lg bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-mono font-bold text-[#1B1F1A]"
              />
            </div>
          )}

          <SearchableSelect
            ariaLabel="Filter wilayah kabupaten atau kota"
            value={selectedRegion}
            onChange={(val) => setSelectedRegion(val)}
            searchPlaceholder="Cari kab/kota Sumbar…"
            emptyText="Wilayah tidak ditemukan."
            className="w-full sm:w-56"
            buttonClassName="h-9 px-2.5 py-1 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] hover:border-[#234B24]/40 text-xs font-bold text-[#1B1F1A]"
            options={[
              { value: 'all', label: 'Semua Wilayah (19 Kab/Kota)' },
              ...SUMBAR_19_REGIONS.map((region) => ({ value: region, label: region })),
            ]}
          />

          <select
            aria-label="Filter kategori master destinasi"
            value={selectedCategory}
            onChange={(e) => setSelectedCategory(e.target.value)}
            className="h-9 px-2.5 py-1 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
          >
            <option value="all">Semua {destinationCategories.length} Kategori Master</option>
            {destinationCategories.map((cat) => (
              <option key={cat.id} value={cat.id}>
                {cat.name}
              </option>
            ))}
          </select>

          <div className="flex items-center gap-1 bg-[#F6F3EC] p-0.5 rounded-xl border border-[#CFD8BE]">
            {(['all', 'personal', 'group'] as const).map((seg) => (
              <button
                key={seg}
                type="button"
                onClick={() => setSelectedSegment(seg)}
                className={`px-2.5 py-1 text-[11px] font-bold rounded-lg transition-colors ${selectedSegment === seg
                  ? seg === 'group'
                    ? 'bg-[#F26B4B] text-white shadow-xs'
                    : 'bg-[#234B24] text-white shadow-xs'
                  : 'text-[#4A5248] hover:text-[#1B1F1A]'
                  }`}
              >
                {seg === 'all' ? 'Semua' : seg === 'personal' ? 'Personal' : 'Trip Go'}
              </button>
            ))}
          </div>

          <label className="flex items-center gap-1.5 cursor-pointer select-none text-xs font-semibold text-[#1B1F1A] ml-1">
            <input
              type="checkbox"
              checked={onlyValidGps}
              onChange={(e) => setOnlyValidGps(e.target.checked)}
              className="w-3.5 h-3.5 rounded accent-[#234B24] cursor-pointer"
            />
            <span>GPS Terverifikasi</span>
          </label>

          {isFilterActive && (
            <button
              type="button"
              onClick={handleResetFilter}
              className="h-9 px-2.5 rounded-xl bg-[#F26B4B]/15 hover:bg-[#F26B4B]/20 text-[#D95637] text-xs font-bold flex items-center gap-1 transition-colors ml-auto"
            >
              <RotateCcw className="w-3 h-3" aria-hidden="true" />
              <span>Reset</span>
            </button>
          )}
        </section>

        {/* 2. 4 KARTU METRIK MAKRO LIVE */}
        <section className="wisgo-stagger-grid grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-3.5 no-print">
          <div className="group wisgo-kpi-card bg-white rounded-2xl p-4 sm:p-5 border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)] flex flex-col justify-between">
            <div className="flex items-center justify-between">
              <span className="text-xs text-[#4A5248] font-semibold">Total Wisatawan Terlacak</span>
              <Users className="w-4 h-4 text-[#234B24]/70 transition-transform duration-200 group-hover:scale-110" aria-hidden="true" />
            </div>
            <div className="tabular-nums my-2 text-2xl font-extrabold tracking-tight text-[#234B24]">
              {totalVisitorsDisplay.toLocaleString('id-ID')}
            </div>
            <p className="tabular-nums text-xs text-[#5A655A]">
              {personalVisitsCount.toLocaleString('id-ID')} Personal ·{' '}
              {groupVisitsCount.toLocaleString('id-ID')} Trip Go
            </p>
          </div>

          <div className="group wisgo-kpi-card bg-white rounded-2xl p-4 sm:p-5 border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)] flex flex-col justify-between">
            <div className="flex items-center justify-between">
              <span className="text-xs text-[#4A5248] font-semibold">Trip Go &amp; Escrow Aktif</span>
              <Calendar className="w-4 h-4 text-[#F26B4B] transition-transform duration-200 group-hover:scale-110" aria-hidden="true" />
            </div>
            <div className="tabular-nums my-2 text-2xl font-extrabold tracking-tight text-[#F26B4B]">
              {activeTripGoCount} Trip Go
            </div>
            <p className="tabular-nums text-xs text-[#5A655A]">
              {scheduledTripGoPax} Kuota · Rp {tripGoTotalRevenue.toLocaleString('id-ID')} Escrow
            </p>
          </div>

          <div className="group wisgo-kpi-card bg-white rounded-2xl p-4 sm:p-5 border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)] flex flex-col justify-between">
            <div className="flex items-center justify-between">
              <span className="text-xs text-[#4A5248] font-semibold">Destinasi Aktif &amp; GPS</span>
              <MapPin className="w-4 h-4 text-[#234B24]/70 transition-transform duration-200 group-hover:scale-110" aria-hidden="true" />
            </div>
            <div className="tabular-nums my-2 text-2xl font-extrabold tracking-tight text-[#234B24]">
              {activeDestCount} / {matchingDestinations.length}
            </div>
            <p className="tabular-nums text-xs text-[#5A655A]">
              {validPassportStamps} Stempel GPS · {multiPhotoDestCount} Multi-Foto
            </p>
          </div>

          <div className="group wisgo-kpi-card bg-white rounded-2xl p-4 sm:p-5 border border-[#234B24]/10 shadow-[0_2px_12px_rgba(35,75,36,0.04)] flex flex-col justify-between">
            <div className="flex items-center justify-between">
              <span className="text-xs text-[#4A5248] font-semibold">Telemetri SLA &amp; Paspor</span>
              <Activity className="w-4 h-4 text-[#1E9E5A] transition-transform duration-200 group-hover:scale-110" aria-hidden="true" />
            </div>
            <div className="tabular-nums my-2 text-2xl font-extrabold tracking-tight text-[#1E9E5A]">
              {apiSlaLatency} ms
            </div>
            <p className="tabular-nums text-xs text-[#5A655A]">
              Cache hit {apiCacheHitRate}% · {issuedCertCount} E-Sertifikat
            </p>
          </div>
        </section>

        {/* 3. SUB-TAB NAVIGASI */}
        <nav
          aria-label="Tab Analitik Eksekutif"
          className="wisgo-subtab-bar flex overflow-x-auto no-scrollbar whitespace-nowrap shrink-0 gap-1.5 p-1.5 rounded-2xl no-print"
        >
          <button
            type="button"
            onClick={() => setActiveTab('heatmap_prediction')}
            className={`wisgo-press h-9 px-3.5 rounded-xl text-xs font-bold flex items-center gap-2 ${activeTab === 'heatmap_prediction'
              ? 'bg-[#234B24] text-white shadow-[0_4px_12px_rgba(35,75,36,0.2)]'
              : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/[0.06]'
              }`}
          >
            <Compass className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Heatmap &amp; Prediksi</span>
          </button>

          <button
            type="button"
            onClick={() => setActiveTab('visitor_origins')}
            className={`wisgo-press h-9 px-3.5 rounded-xl text-xs font-bold flex items-center gap-2 ${activeTab === 'visitor_origins'
              ? 'bg-[#234B24] text-white shadow-[0_4px_12px_rgba(35,75,36,0.2)]'
              : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/[0.06]'
              }`}
          >
            <Globe2 className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Asal Wisatawan</span>
          </button>

          <button
            type="button"
            onClick={() => setActiveTab('trip_escrow')}
            className={`wisgo-press h-9 px-3.5 rounded-xl text-xs font-bold flex items-center gap-2 ${activeTab === 'trip_escrow'
              ? 'bg-[#234B24] text-white shadow-[0_4px_12px_rgba(35,75,36,0.2)]'
              : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/[0.06]'
              }`}
          >
            <CreditCard className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Trip Go &amp; Escrow</span>
          </button>

          <button
            type="button"
            onClick={() => setActiveTab('incident_recap')}
            className={`wisgo-press h-9 px-3.5 rounded-xl text-xs font-bold flex items-center gap-2 tabular-nums ${activeTab === 'incident_recap'
              ? 'bg-[#234B24] text-white shadow-[0_4px_12px_rgba(35,75,36,0.2)]'
              : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/[0.06]'
              }`}
          >
            <AlertTriangle className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
            <span>Insiden &amp; SOS ({totalIncidentsCount})</span>
          </button>

          <button
            type="button"
            onClick={() => setActiveTab('export_report')}
            className={`wisgo-press h-9 px-3.5 rounded-xl text-xs font-bold flex items-center gap-2 ${activeTab === 'export_report'
              ? 'bg-[#234B24] text-white shadow-[0_4px_12px_rgba(35,75,36,0.2)]'
              : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/[0.06]'
              }`}
          >
            <FileText className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Laporan</span>
          </button>

          <button
            type="button"
            onClick={() => setActiveTab('system_benchmark')}
            className={`wisgo-press h-9 px-3.5 rounded-xl text-xs font-bold flex items-center gap-1.5 ml-auto ${activeTab === 'system_benchmark'
              ? 'bg-[#234B24] text-white shadow-[0_4px_12px_rgba(35,75,36,0.2)]'
              : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/[0.06]'
              }`}
          >
            <Activity className="w-3.5 h-3.5 text-[#1E9E5A]" aria-hidden="true" />
            <span>Benchmark SLA</span>
          </button>
        </nav>

        {/* TAB 1: HEATMAP & PREDIKSI 7 HARI DINAMIS */}
        {activeTab === 'heatmap_prediction' && (
          <div className="wisgo-page-enter space-y-6 no-print">
            <section className="bg-white rounded-2xl p-6 lg:p-7 shadow-[0_2px_12px_rgba(35,75,36,0.04)] border border-[#234B24]/10 space-y-6">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 border-b border-[#234B24]/10 pb-4">
                <div className="flex items-center gap-2">
                  <Flame className="w-4 h-4 text-[#F26B4B]" />
                  <h3 className="text-sm font-bold text-[#1B1F1A]">
                    Prediksi Kunjungan 7 Hari ke Depan (Berbasis Data Live)
                  </h3>
                </div>

                <div className="flex flex-wrap items-center gap-2">
                  <div className="flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-[#234B24]/10 text-[#234B24] text-[11px] font-bold">
                    <span className="w-2 h-2 rounded-full bg-[#234B24]" />
                    <span>Personal</span>
                  </div>
                  <div className="flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-[#F26B4B]/15 text-[#C2410C] text-[11px] font-bold">
                    <span className="w-2 h-2 rounded-full bg-[#F26B4B]" />
                    <span>Trip Go</span>
                  </div>
                  <span className="px-2.5 py-1 rounded-lg bg-[#234B24] text-white text-[11px] font-bold">
                    {activePredDay.dayName}, {activePredDay.date}
                  </span>
                </div>
              </div>

              <div className="w-full overflow-x-auto">
                <div className="min-w-[680px]">
                  {(() => {
                    const maxVal = Math.max(
                      1000,
                      ...reactivePredictionDays.map((p) =>
                        Math.max(p.personalTouristsEst, p.groupTouristsEst)
                      )
                    );
                    const chartPoints = reactivePredictionDays.map((p, idx) => {
                      const cx = 80 + idx * 105;
                      const cyPersonal = 180 - Math.min(148, Math.round((p.personalTouristsEst / maxVal) * 145));
                      const cyGroup = 180 - Math.min(148, Math.round((p.groupTouristsEst / maxVal) * 145));
                      return { cx, cyPersonal, cyGroup, day: p, idx };
                    });
                    const polyPersonal = chartPoints.map((pt) => `${pt.cx},${pt.cyPersonal}`).join(' ');
                    const polyGroup = chartPoints.map((pt) => `${pt.cx},${pt.cyGroup}`).join(' ');
                    const areaPersonal = `80,180 ${polyPersonal} 710,180`;
                    const areaGroup = `80,180 ${polyGroup} 710,180`;

                    return (
                      <svg viewBox="0 0 760 220" className="w-full h-56 select-none">
                        <defs>
                          <linearGradient id="surgeAreaGradient" x1="0" y1="0" x2="0" y2="1">
                            <stop offset="0%" stopColor="#234B24" stopOpacity="0.25" />
                            <stop offset="100%" stopColor="#234B24" stopOpacity="0.0" />
                          </linearGradient>
                          <linearGradient id="coralAreaGradient" x1="0" y1="0" x2="0" y2="1">
                            <stop offset="0%" stopColor="#F26B4B" stopOpacity="0.30" />
                            <stop offset="100%" stopColor="#F26B4B" stopOpacity="0.0" />
                          </linearGradient>
                        </defs>

                        <line x1="50" y1="35" x2="730" y2="35" stroke="#CFD8BE" strokeDasharray="3 3" />
                        <text x="44" y="39" textAnchor="end" className="text-[9.5px] fill-[#767676] font-mono">
                          {maxVal.toLocaleString('id-ID')}
                        </text>
                        <line x1="50" y1="108" x2="730" y2="108" stroke="#CFD8BE" strokeDasharray="3 3" />
                        <text x="44" y="112" textAnchor="end" className="text-[9.5px] fill-[#767676] font-mono">
                          {Math.round(maxVal / 2).toLocaleString('id-ID')}
                        </text>
                        <line x1="50" y1="180" x2="730" y2="180" stroke="#CFD8BE" />
                        <text x="44" y="184" textAnchor="end" className="text-[9.5px] fill-[#767676] font-mono">
                          0
                        </text>

                        <polygon points={areaPersonal} fill="url(#surgeAreaGradient)" />
                        <polyline
                          points={polyPersonal}
                          fill="none"
                          stroke="#234B24"
                          strokeWidth="3"
                          strokeLinecap="round"
                          strokeLinejoin="round"
                        />

                        <polygon points={areaGroup} fill="url(#coralAreaGradient)" />
                        <polyline
                          points={polyGroup}
                          fill="none"
                          stroke="#F26B4B"
                          strokeWidth="3"
                          strokeDasharray="4 2"
                          strokeLinecap="round"
                          strokeLinejoin="round"
                        />

                        {chartPoints.map((pt) => {
                          const isSelected = pt.idx === selectedDayIndex;
                          return (
                            <g
                              key={pt.idx}
                              className="cursor-pointer"
                              onClick={() => setSelectedDayIndex(pt.idx)}
                            >
                              {isSelected && (
                                <circle
                                  cx={pt.cx}
                                  cy={pt.cyPersonal}
                                  r="13"
                                  fill="#F26B4B"
                                  opacity="0.25"
                                />
                              )}
                              <circle
                                cx={pt.cx}
                                cy={pt.cyPersonal}
                                r={isSelected ? '6' : '4.5'}
                                fill="#234B24"
                                stroke="#FFFFFF"
                                strokeWidth="2"
                              />
                              <circle
                                cx={pt.cx}
                                cy={pt.cyGroup}
                                r={isSelected ? '6' : '4.5'}
                                fill="#F26B4B"
                                stroke="#FFFFFF"
                                strokeWidth="2"
                              />
                              <text
                                x={pt.cx}
                                y={pt.cyPersonal - 10}
                                textAnchor="middle"
                                className="text-[9.5px] font-extrabold fill-[#234B24]"
                              >
                                {pt.day.personalTouristsEst.toLocaleString('id-ID')}
                              </text>
                              <text
                                x={pt.cx}
                                y={pt.cyGroup + 14}
                                textAnchor="middle"
                                className="text-[9px] font-extrabold fill-[#C2410C]"
                              >
                                {pt.day.groupTouristsEst.toLocaleString('id-ID')}
                              </text>
                              <text
                                x={pt.cx}
                                y="198"
                                textAnchor="middle"
                                className={`text-[11px] font-bold ${isSelected ? 'fill-[#234B24]' : 'fill-[#4A5248]'
                                  }`}
                              >
                                {pt.day.dayName}
                              </text>
                              <text
                                x={pt.cx}
                                y="212"
                                textAnchor="middle"
                                className="text-[9px] fill-[#767676] font-mono"
                              >
                                {pt.day.date.slice(0, 6)}
                              </text>
                            </g>
                          );
                        })}
                      </svg>
                    );
                  })()}
                </div>
              </div>

              <div className="bg-[#F6F3EC] p-5 rounded-2xl border border-[#CFD8BE] flex flex-col md:flex-row items-start md:items-center justify-between gap-4">
                <div className="flex items-start gap-3">
                  <div className="w-10 h-10 rounded-xl bg-[#F26B4B] text-white flex items-center justify-center shrink-0 mt-0.5">
                    <AlertTriangle className="w-5 h-5" />
                  </div>
                  <div>
                    <h4 className="text-xs font-extrabold uppercase tracking-wide text-[#D95637]">
                      Proyeksi Beban Kawasan: {activePredDay.dayName}, {activePredDay.date} (
                      {activePredDay.status})
                    </h4>
                    <p className="text-xs text-[#1B1F1A] mt-0.5">
                      Estimasi:{' '}
                      <strong>{activePredDay.touristsEst.toLocaleString('id-ID')} Wisatawan</strong> (
                      <span className="text-[#234B24] font-bold">
                        {activePredDay.personalTouristsEst.toLocaleString('id-ID')} Personal
                      </span>{' '}
                      &amp;{' '}
                      <span className="text-[#F26B4B] font-bold">
                        {activePredDay.groupTouristsEst.toLocaleString('id-ID')} Trip Go
                      </span>
                      ) ke kawasan{' '}
                      <span className="font-bold text-[#234B24]">
                        {activePredDay.topDestinations.join(', ')}
                      </span>
                      .
                    </p>
                  </div>
                </div>
              </div>
            </section>

            {/* Grid 19 Kabupaten/Kota */}
            <section className="bg-white rounded-3xl p-6 lg:p-7 shadow-sm border border-[#234B24]/10 space-y-6">
              <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
                <div>
                  <h3 className="text-base lg:text-lg font-extrabold text-[#1B1F1A] flex items-center gap-2">
                    <MapPin className="w-5 h-5 text-[#234B24]" />
                    <span>Sebaran Kepadatan 19 Kabupaten/Kota Sumatera Barat</span>
                  </h3>
                  <p className="text-xs text-[#4A5248] mt-0.5">
                    Terintegrasi dengan kode wilayah unik (PPJ Padang Panjang &amp; PDP Padang Pariaman) serta status kepadatan real-time.
                  </p>
                </div>

                <div className="flex flex-wrap items-center gap-2.5">
                  <div className="relative">
                    <Search className="w-4 h-4 absolute left-3.5 top-1/2 -translate-y-1/2 text-[#767676]" />
                    <input
                      type="search"
                      value={searchRegency}
                      onChange={(e) => setSearchRegency(e.target.value)}
                      placeholder="Cari wilayah..."
                      className="min-h-[42px] pl-9 pr-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A]"
                    />
                  </div>

                  <select
                    value={statusFilter}
                    onChange={(e) => setStatusFilter(e.target.value)}
                    className="min-h-[42px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
                  >
                    <option value="all">Semua Status</option>
                    <option value="Sepi">Sepi</option>
                    <option value="Sedang">Sedang</option>
                    <option value="high">Ramai / Overload</option>
                  </select>
                </div>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
                {filteredRegencies.length === 0 ? (
                  <div className="col-span-full p-8 text-center bg-[#F6F3EC] rounded-2xl border border-dashed border-[#CFD8BE] text-xs text-[#767676]">
                    Tidak ada data wilayah yang cocok dengan filter aktif.
                  </div>
                ) : (
                  (() => {
                    const maxWeeklyCount = Math.max(
                      1,
                      ...filteredRegencies.map((r) => {
                        const p = selectedSegment === 'group' ? 0 : Math.round(r.visitor_count_week * 0.66);
                        const g = selectedSegment === 'personal' ? 0 : Math.round(r.visitor_count_week * 0.34);
                        return p + g;
                      })
                    );

                    return regenciesPagination.paginatedItems.map((reg) => {
                      const isOverload = reg.crowd_status === 'Overload';
                      const isRamai = reg.crowd_status === 'Ramai';
                      const isSedang = reg.crowd_status === 'Sedang';

                      const badgeBg = isOverload
                        ? 'bg-[#FEE2E2] text-[#B91C1C] border-[#FCA5A5]/70'
                        : isRamai
                          ? 'bg-[#F26B4B]/15 text-[#C2410C] border-[#F26B4B]/30'
                          : isSedang
                            ? 'bg-[#B5892B]/15 text-[#8A6518] border-[#B5892B]/30'
                            : 'bg-[#1E9E5A]/15 text-[#146C3A] border-[#1E9E5A]/30';

                      const dotColor = isOverload
                        ? 'bg-[#DC2626]'
                        : isRamai
                          ? 'bg-[#F26B4B]'
                          : isSedang
                            ? 'bg-[#B5892B]'
                            : 'bg-[#1E9E5A]';

                      const topAccent = isOverload
                        ? 'from-[#DC2626] to-[#F26B4B]'
                        : isRamai
                          ? 'from-[#F26B4B] to-[#D95637]'
                          : isSedang
                            ? 'from-[#B5892B] to-[#D4A642]'
                            : 'from-[#234B24] to-[#1E9E5A]';

                      const personal =
                        selectedSegment === 'group' ? 0 : Math.round(reg.visitor_count_week * 0.66);
                      const group =
                        selectedSegment === 'personal' ? 0 : Math.round(reg.visitor_count_week * 0.34);
                      const totalWeekly = personal + group;
                      const densityPct = Math.max(8, Math.min(100, Math.round((totalWeekly / maxWeeklyCount) * 100)));
                      const domesticPct = Math.max(0, Math.min(100, reg.domestic_pct));
                      const foreignPct = Math.max(0, Math.min(100, reg.foreign_myr_pct));

                      return (
                        <article
                          key={reg.id}
                          className="group relative overflow-hidden bg-white rounded-2xl border border-[#234B24]/10 shadow-[0_2px_10px_rgba(35,75,36,0.03)] wisgo-card-interactive flex flex-col justify-between"
                        >
                          <div className={`h-1 w-full bg-gradient-to-r ${topAccent}`} aria-hidden="true" />

                          <div className="p-4 flex flex-col justify-between flex-1 gap-4">
                            {/* Top Row: Code + Status + Name */}
                            <div>
                              <div className="flex items-center justify-between gap-2">
                                <span className="px-2 py-0.5 rounded-md bg-[#F6F3EC] border border-[#CFD8BE]/80 text-[10px] font-mono font-extrabold tracking-wider text-[#234B24]">
                                  {reg.code}
                                </span>
                                <span
                                  className={`inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-[10px] font-bold border ${badgeBg}`}
                                >
                                  <span className={`w-1.5 h-1.5 rounded-full ${dotColor}`} />
                                  {reg.crowd_status}
                                </span>
                              </div>

                              <h4 className="text-[15px] font-extrabold text-[#1B1F1A] mt-2.5 tracking-tight group-hover:text-[#234B24] transition-colors">
                                {reg.name}
                              </h4>

                              {/* Weekly Visitors Metric + Mini Density Bar */}
                              <div className="mt-3 p-3 rounded-xl bg-[#F6F3EC]/75 border border-[#CFD8BE]/60 space-y-2">
                                <div className="flex items-baseline justify-between gap-2">
                                  <span className="text-[11px] font-semibold text-[#4A5248]">
                                    Kunjungan / Minggu
                                  </span>
                                  <strong className="text-lg font-black text-[#234B24] tabular-nums leading-none">
                                    {totalWeekly.toLocaleString('id-ID')}
                                  </strong>
                                </div>
                                <div
                                  className="h-1.5 w-full rounded-full bg-[#E4E9DA] overflow-hidden"
                                  aria-hidden="true"
                                >
                                  <div
                                    className={`h-full rounded-full bg-gradient-to-r ${topAccent} transition-[width] duration-500`}
                                    style={{ width: `${densityPct}%` }}
                                  />
                                </div>
                              </div>

                              {/* Top Destination Chip */}
                              <div
                                className="mt-3 flex items-center gap-2 text-xs text-[#4A5248]"
                                title={`Destinasi Utama: ${reg.top_destination}`}
                              >
                                <span className="w-6 h-6 rounded-lg bg-[#E4E9DA]/80 text-[#234B24] flex items-center justify-center shrink-0">
                                  <MapPin className="w-3.5 h-3.5" />
                                </span>
                                <div className="min-w-0">
                                  <span className="text-[10px] font-semibold text-[#767676] block leading-none">
                                    Destinasi Utama
                                  </span>
                                  <span className="font-bold text-[#1B1F1A] truncate block mt-0.5">
                                    {reg.top_destination}
                                  </span>
                                </div>
                              </div>
                            </div>

                            {/* Domestik vs Wisman Visual Split Bar */}
                            <div className="pt-3 border-t border-[#234B24]/10 space-y-1.5">
                              <div className="flex items-center justify-between text-[11px] tabular-nums">
                                <span className="inline-flex items-center gap-1.5 font-semibold text-[#234B24]">
                                  <span className="w-2 h-2 rounded-full bg-[#234B24]" />
                                  {domesticPct}% Domestik
                                </span>
                                <span className="inline-flex items-center gap-1.5 font-bold text-[#B5892B]">
                                  {foreignPct}% Wisman
                                  <span className="w-2 h-2 rounded-full bg-[#B5892B]" />
                                </span>
                              </div>
                              <div
                                className="h-2 w-full rounded-full bg-[#E4E9DA] overflow-hidden flex"
                                role="img"
                                aria-label={`${domesticPct}% Domestik, ${foreignPct}% Wisatawan Mancanegara`}
                              >
                                <div
                                  className="h-full bg-[#234B24] transition-[width] duration-500"
                                  style={{ width: `${domesticPct}%` }}
                                />
                                <div
                                  className="h-full bg-[#B5892B] transition-[width] duration-500"
                                  style={{ width: `${foreignPct}%` }}
                                />
                              </div>
                            </div>
                          </div>
                        </article>
                      );
                    });
                  })()
                )}
              </div>
              {filteredRegencies.length > 0 && (
                <div className="rounded-2xl border border-[#234B24]/10 overflow-hidden">
                  <TablePagination
                    currentPage={regenciesPagination.currentPage}
                    pageSize={regenciesPagination.pageSize}
                    totalItems={regenciesPagination.totalItems}
                    totalPages={regenciesPagination.totalPages}
                    startIndex={regenciesPagination.startIndex}
                    endIndex={regenciesPagination.endIndex}
                    onPageChange={regenciesPagination.setCurrentPage}
                    onPageSizeChange={regenciesPagination.setPageSize}
                    itemLabel="kabupaten/kota"
                    pageSizeOptions={[9, 18, 25]}
                    className="border-t-0"
                  />
                </div>
              )}
            </section>
          </div>
        )}

        {/* TAB 2: TRIP GO ESCROW (100% LIVE) */}
        {activeTab === 'trip_escrow' && (
          <AnalyticsTripEscrowTab
            tripGoTransactions={tripGoTransactions}
            tripGoTotalRevenue={tripGoTotalRevenue}
            tripGoSuccessCount={tripGoSuccessCount}
            scheduledTripGoPax={scheduledTripGoPax}
          />
        )}

        {/* TAB 3: REKAPITULASI INSIDEN & SOS (100% LIVE) */}
        {activeTab === 'incident_recap' && (
          <AnalyticsIncidentRecapTab
            reactiveIncidentCategories={reactiveIncidentCategories}
            totalIncidentsCount={totalIncidentsCount}
            resolvedIncidentsCount={resolvedIncidentsCount}
            resolutionRatePct={resolutionRatePct}
            liveIncidentActionLog={liveIncidentActionLog}
          />
        )}

        {/* TAB 4: EKSPOR LAPORAN RESMI */}
        {activeTab === 'export_report' && (
          <AnalyticsExportReportTab
            reportPeriod={reportPeriod}
            todayFormatted={todayFormatted}
            selectedChapters={selectedReportChapters}
            letterhead={reportLetterhead}
            counts={{
              regenciesCount: filteredRegencies.length,
              visitorOriginsUsers: liveVisitorOrigins.total_registered_users,
              destinationsCount: matchingDestinations.length,
              tripGoTransactionsCount: liveTransactions.length,
              incidentsCount: totalIncidentsCount,
              challengesCount: liveChallenges.length,
            }}
            onChangeReportPeriod={setReportPeriod}
            onChangeSelectedChapters={setSelectedReportChapters}
            onChangeLetterhead={handleUpdateLetterhead}
            onPrintOfficialReport={handlePrintOfficialReport}
            onExportCSV={handleExportCSV}
          />
        )}

        {/* TAB 1B: DISTRIBUSI ASAL WISATAWAN DISPAR (LIVE GET /analytics/dispar/visitor-origins) */}
        {activeTab === 'visitor_origins' && (
          <VisitorOriginsAnalyticsPanel showToast={showToast} />
        )}

        {/* TAB 5: BENCHMARK SLA SISTEM */}
        {activeTab === 'system_benchmark' && (
          <div className="no-print">
            <SystemHealthBenchmarkSubTab showToast={showToast} />
          </div>
        )}
      </div>
    </>
  );
};
