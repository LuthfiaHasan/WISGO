import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  AlertCircle,
  Users,
  Search,
  CheckCircle2,
  Clock,
  MapPin,
  ShieldCheck,
  Compass,
  X,
  ExternalLink,
  Plus,
  Trash2,
  ListChecks,
  Luggage,
  CreditCard,
  Receipt,
  UserCheck,
  Edit3,
  Save,
  Lock,
  MessageSquare,
  Pin,
  RefreshCw,
  FileText,
  Eye,
} from 'lucide-react';
import {
  formatDateIndo,
  formatRupiah,
  buildGoogleMapsUrl,
} from '../utils/formatters';
import { toSafeExternalUrl } from '../utils/inputSecurity';
import { StatusBadge, TabCountBadge } from './ui/StatusBadge';
import { ModalShell } from './ui/ModalShell';
import { wisgoConfirm } from './ui/WisgoDialogHost';
import {
  Destination,
  EscrowStatus,
  MasterDestinationCategory,
  OpenTrip,
  OpenTripOrganizer,
  OpenTripStatus,
  OpenTripTransaction,
  PackingTemplate,
  TripChatMessageItem,
  TripReadinessStage,
} from '../types/contract';
import {
  OpenTripsRepo,
  OpenTripOrganizersRepo,
  PackingTemplatesRepo,
} from '../services/dbRepository';
import {
  fetchAdminOpenTripPaymentsWithBridge,
  fetchAdminOpenTripsWithBridge,
  fetchProtectedKycImageBlobUrl,
  fetchTripChatMessagesWithBridge,
  purgeExpiredTripChatsWithBridge,
  verifyAdminOpenTripWithBridge,
} from '../services/api';
import {
  MASTER_DESTINATION_CATEGORIES,
  determineCategoryForDestination,
  getCategorySvgPath,
  normalizeDestinationCategory,
} from '../data/mockDestinations';

interface OpenTripsSubTabProps {
  destinations: Destination[];
  onTripsChanged?: () => void;
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

type TripGoModuleSubTab =
  | 'pending_approvals'
  | 'monitoring_cards'
  | 'organizers_verification'
  | 'transactions_recap'
  | 'packing_templates';

const ProtectedKycPreview: React.FC<{
  url?: string;
  alt: string;
  className?: string;
  onError?: () => void;
}> = ({ url, alt, className = 'w-full max-h-64 object-contain bg-white', onError }) => {
  const [resolvedSrc, setResolvedSrc] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let active = true;
    let objectUrlToRevoke: string | null = null;
    setResolvedSrc(null);
    setFailed(false);
    if (!url || !url.trim()) {
      setLoading(false);
      return;
    }
    setLoading(true);
    fetchProtectedKycImageBlobUrl(url)
      .then((blobOrUrl) => {
        if (!active) {
          if (blobOrUrl && blobOrUrl.startsWith('blob:')) URL.revokeObjectURL(blobOrUrl);
          return;
        }
        if (!blobOrUrl) {
          setFailed(true);
          onError?.();
          return;
        }
        if (blobOrUrl.startsWith('blob:')) objectUrlToRevoke = blobOrUrl;
        setResolvedSrc(blobOrUrl);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
      if (objectUrlToRevoke) URL.revokeObjectURL(objectUrlToRevoke);
    };
  }, [url]);

  if (loading) {
    return (
      <div className="py-6 text-center text-[11px] font-semibold text-[#5A655A]">
        Memuat pratinjau dokumen terenkripsi...
      </div>
    );
  }
  if (failed || !resolvedSrc) {
    return null;
  }
  return (
    <img
      src={resolvedSrc}
      alt={alt}
      onError={() => {
        setFailed(true);
        onError?.();
      }}
      className={className}
    />
  );
};

export const OpenTripsSubTab: React.FC<OpenTripsSubTabProps> = ({
  destinations,
  onTripsChanged,
  showToast,
}) => {
  const [activeModuleTab, setActiveModuleTab] =
    useState<TripGoModuleSubTab>('monitoring_cards');

  const [trips, setTrips] = useState<OpenTrip[]>(() => OpenTripsRepo.getAll());
  const [organizers, setOrganizers] = useState<OpenTripOrganizer[]>(() =>
    OpenTripOrganizersRepo.getAll()
  );
  const [isLoadingTrips, setIsLoadingTrips] = useState(false);
  const [backendSynced, setBackendSynced] = useState(false);
  const [isVerifying, setIsVerifying] = useState(false);
  const [transactions, setTransactions] = useState<OpenTripTransaction[]>([]);
  const [paymentsSynced, setPaymentsSynced] = useState(false);
  const [liveTotalRevenue, setLiveTotalRevenue] = useState<number | null>(null);
  const [txStatusFilter, setTxStatusFilter] = useState<
    'all' | 'ESCROW_LOCKED' | 'RELEASED' | 'PENDING_PAYMENT' | 'REFUNDED'
  >('all');
  const [txSearch, setTxSearch] = useState('');
  const [packingTemplates, setPackingTemplates] = useState<PackingTemplate[]>(() =>
    PackingTemplatesRepo.getAll()
  );

  const loadLiveTrips = useCallback(async (showFeedback = false) => {
    setIsLoadingTrips(true);
    try {
      const [tripsRes, paymentsRes] = await Promise.all([
        fetchAdminOpenTripsWithBridge(),
        fetchAdminOpenTripPaymentsWithBridge(),
      ]);
      setTrips(tripsRes.trips);
      setOrganizers(tripsRes.organizers);
      setBackendSynced(tripsRes.online);
      setTransactions(paymentsRes.payments);
      setPaymentsSynced(paymentsRes.online);
      setLiveTotalRevenue(paymentsRes.online ? paymentsRes.totalRevenue : null);
      setSelectedPlannerTrip((prev) =>
        prev ? tripsRes.trips.find((t) => t.id === prev.id) || prev : null
      );
      if (showFeedback) {
        if (tripsRes.online || paymentsRes.online) {
          showToast(
            `Data Open Trip & Escrow tersinkron dari PostgreSQL (${tripsRes.trips.length} paket · ${paymentsRes.payments.length} transaksi).`,
            'success'
          );
        } else {
          showToast(
            tripsRes.error ||
              paymentsRes.error ||
              'Backend Go tidak terjangkau, menampilkan cache lokal.',
            'warning'
          );
        }
      }
    } finally {
      setIsLoadingTrips(false);
    }
  }, [showToast]);

  useEffect(() => {
    void loadLiveTrips(false);
  }, [loadLiveTrips]);

  // Filters
  const [searchQuery, setSearchQuery] = useState('');
  const [statusFilter, setStatusFilter] = useState<string>('all');
  const [categoryFilter, setCategoryFilter] = useState<string>('all');

  // Detail Trip Planner & Forum Chat Audit Modal (Read-Only, Sinkron BE b8b449c 90d retention)
  const [selectedPlannerTrip, setSelectedPlannerTrip] = useState<OpenTrip | null>(null);
  const [liveChatMessages, setLiveChatMessages] = useState<TripChatMessageItem[]>([]);
  const [chatSyncedBackend, setChatSyncedBackend] = useState(false);
  const [chatLoading, setChatLoading] = useState(false);
  const [purgingChat, setPurgingChat] = useState(false);

  // 3-Step Organizer Wizard Admin Verification Modal (Sinkron origin/dev 5ca362c & 49c6f11)
  const [reviewingTrip, setReviewingTrip] = useState<OpenTrip | null>(null);
  const [rejectionReason, setRejectionReason] = useState('');

  useEffect(() => {
    if (!selectedPlannerTrip) return;
    let active = true;
    setChatLoading(true);
    fetchTripChatMessagesWithBridge(selectedPlannerTrip.id)
      .then((res) => {
        if (!active) return;
        setLiveChatMessages(res.messages);
        setChatSyncedBackend(res.online);
      })
      .finally(() => {
        if (active) setChatLoading(false);
      });
    return () => {
      active = false;
    };
  }, [selectedPlannerTrip]);

  // Modal KYC Penyelenggara (2-Kolom Terstruktur + Pratinjau 3 Slot Berkas Eksplisit)
  const [organizerSearch, setOrganizerSearch] = useState('');
  const [organizerStatusFilter, setOrganizerStatusFilter] = useState<
    'all' | 'Menunggu' | 'Terverifikasi' | 'Ditolak'
  >('all');
  const [selectedOrganizerFor7Points, setSelectedOrganizerFor7Points] =
    useState<OpenTripOrganizer | null>(null);
  const [kycPreviewDoc, setKycPreviewDoc] = useState<'ktp' | 'sk' | 'cert'>('ktp');
  const [kycRejectionNote, setKycRejectionNote] = useState('');
  const [kycImgError, setKycImgError] = useState(false);

  const filteredOrganizers = useMemo(() => {
    const q = organizerSearch.trim().toLowerCase();
    return organizers.filter((org) => {
      const matchesStatus =
        organizerStatusFilter === 'all' || org.status === organizerStatusFilter;
      const matchesQuery =
        !q ||
        org.name.toLowerCase().includes(q) ||
        org.agency_name.toLowerCase().includes(q) ||
        org.phone_number.toLowerCase().includes(q);
      return matchesStatus && matchesQuery;
    });
  }, [organizers, organizerSearch, organizerStatusFilter]);

  const openOrganizerKycModal = (
    org: OpenTripOrganizer,
    initialDoc: 'ktp' | 'sk' | 'cert' = 'ktp'
  ) => {
    setSelectedOrganizerFor7Points(org);
    setKycPreviewDoc(initialDoc);
    setKycImgError(false);
    setKycRejectionNote('');
  };

  // Create / Edit Trip Go Modal
  const [isTripModalOpen, setIsTripModalOpen] = useState(false);
  const [editingTrip, setEditingTrip] = useState<OpenTrip | null>(null);
  const [formTitle, setFormTitle] = useState('');
  const [formDestId, setFormDestId] = useState<string>(destinations[0]?.id || 'dest-001');
  const [formDepartureDate, setFormDepartureDate] = useState('2026-12-06');
  const [formAvailableSeats, setFormAvailableSeats] = useState<number>(10);
  const [formCostPerPerson, setFormCostPerPerson] = useState<number>(285000);
  const [formLeaderName, setFormLeaderName] = useState('');
  const [formContactWa, setFormContactWa] = useState('62812');
  const [formStatus, setFormStatus] = useState<OpenTripStatus>('Terverifikasi');
  const [formDifficultyLevel, setFormDifficultyLevel] = useState<string>('Sedang');
  const [formMeetingName, setFormMeetingName] = useState('');
  const [formMeetingAddress, setFormMeetingAddress] = useState('');
  const [formMeetingLat, setFormMeetingLat] = useState<number>(-0.9471);
  const [formMeetingLng, setFormMeetingLng] = useState<number>(100.3543);
  const [formIncludesText, setFormIncludesText] = useState('');
  const [formExcludesText, setFormExcludesText] = useState('');
  const [formSopText, setFormSopText] = useState('');
  const [formExternalTerms, setFormExternalTerms] = useState('');

  // New Packing Template Item Form
  const [newTemplateCat, setNewTemplateCat] =
    useState<MasterDestinationCategory>('Gunung & Alam');
  const [newTemplateItem, setNewTemplateItem] = useState('');
  const [newTemplateMandatory, setNewTemplateMandatory] = useState(true);
  const [newTemplateNotes, setNewTemplateNotes] = useState('');

  // Auto-locked travel category from selected single destination
  const selectedFormDestination = useMemo(
    () => destinations.find((d) => d.id === formDestId) || destinations[0],
    [destinations, formDestId]
  );

  const lockedTravelCategory: MasterDestinationCategory = useMemo(() => {
    if (!selectedFormDestination) return 'Gunung & Alam';
    return normalizeDestinationCategory(
      selectedFormDestination.category ||
      determineCategoryForDestination(selectedFormDestination.name)
    );
  }, [selectedFormDestination]);

  const handleOpenCreateTrip = () => {
    const defaultDest = destinations[0];
    setEditingTrip(null);
    setFormTitle('');
    setFormDestId(defaultDest?.id || 'dest-001');
    setFormDepartureDate('2026-12-12');
    setFormAvailableSeats(10);
    setFormCostPerPerson(275000);
    setFormLeaderName('Uda Hendra (Pokdarwis)');
    setFormContactWa('6281266118899');
    setFormStatus('Terverifikasi');
    setFormDifficultyLevel('Sedang');
    setFormMeetingName('Lapangan Imam Bonjol Padang');
    setFormMeetingAddress('Jl. Sudirman, Kec. Padang Barat, Kota Padang');
    setFormMeetingLat(defaultDest?.latitude ?? -0.9471);
    setFormMeetingLng(defaultDest?.longitude ?? 100.3543);
    setFormIncludesText(
      'Transportasi PP ber-AC dari titik kumpul\nTiket / retribusi kawasan wisata & asuransi\nPemandu lokal berlisensi & P3K\nMakan siang kuliner nagari'
    );
    setFormExcludesText('Pengeluaran pribadi & oleh-oleh\nWahana tambahan di luar paket');
    setFormExternalTerms(
      'Peserta wajib mengikuti instruksi pemandu di lapangan dan menjaga kebersihan kawasan.'
    );
    setIsTripModalOpen(true);
  };

  const handleOpenEditTrip = (trip: OpenTrip) => {
    setEditingTrip(trip);
    setFormTitle(trip.title);
    setFormDestId(trip.destination_id || destinations[0]?.id || 'dest-001');
    setFormDepartureDate(trip.departure_date || '2026-12-12');
    setFormAvailableSeats(trip.available_seats);
    setFormCostPerPerson(trip.cost_per_person);
    setFormLeaderName(trip.trip_leader_name);
    setFormContactWa(trip.contact_wa);
    setFormStatus(trip.status);
    setFormDifficultyLevel(trip.difficulty_level || (trip.is_hard_track ? 'Menantang / Ekstrem' : 'Sedang'));
    setFormMeetingName(trip.meeting_point_name);
    setFormMeetingAddress(trip.meeting_point_address || '');
    setFormMeetingLat(trip.meeting_point_lat ?? -0.9471);
    setFormMeetingLng(trip.meeting_point_lng ?? 100.3543);
    setFormIncludesText((trip.includes || []).join('\n'));
    setFormExcludesText((trip.excludes || []).join('\n'));
    setFormSopText((trip.sop_rules || []).join('\n'));
    setFormExternalTerms(trip.external_activity_terms || '');
    setIsTripModalOpen(true);
  };

  const handleSaveTripSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!formTitle.trim() || !formLeaderName.trim() || !formMeetingName.trim()) {
      showToast('Judul Trip Go, nama ketua rombongan, dan titik kumpul wajib diisi.', 'warning');
      return;
    }

    const dest = selectedFormDestination;
    const destName = dest?.name || 'Lembah Harau & Sarasah Bunta';
    const lat = Number(formMeetingLat) || dest?.latitude || -0.9471;
    const lng = Number(formMeetingLng) || dest?.longitude || 100.3543;
    const includes = formIncludesText
      .split('\n')
      .map((s) => s.trim())
      .filter(Boolean);
    const excludes = formExcludesText
      .split('\n')
      .map((s) => s.trim())
      .filter(Boolean);
    const sopRules = formSopText
      .split('\n')
      .map((s) => s.trim())
      .filter(Boolean);

    const categoryTemplates = packingTemplates
      .filter((t) => t.category_name === lockedTravelCategory)
      .map((t) => t.item_name);

    const payload: OpenTrip = {
      id: editingTrip ? editingTrip.id : `trip-${Date.now().toString(36)}`,
      user_id: editingTrip?.user_id || 'usr-admin-01',
      title: formTitle.trim(),
      singleDestination: destName,
      destination_id: dest?.id || formDestId,
      destination_name: destName,
      destination_route: destName,
      travel_category: lockedTravelCategory,
      departure_date: formDepartureDate,
      available_seats: Number(formAvailableSeats) || 1,
      quota_filled: editingTrip?.quota_filled ?? 2,
      cost_per_person: Number(formCostPerPerson) || 0,
      contact_wa: formContactWa.replace(/\D/g, '') || '6281266118899',
      trip_leader_name: formLeaderName.trim(),
      status: formStatus,
      meeting_point_name: formMeetingName.trim(),
      meeting_point_address: formMeetingAddress.trim() || dest?.city_regency || 'Sumatera Barat',
      meeting_point_lat: lat,
      meeting_point_lng: lng,
      meeting_point_gmaps_url: `https://maps.google.com/?q=${lat},${lng}`,
      meeting_point_coords: `${lat.toFixed(4)}, ${lng.toFixed(4)}`,
      external_activity_terms: formExternalTerms.trim(),
      includes: includes.length > 0 ? includes : ['Tiket / retribusi kawasan wisata', 'Pemandu lokal berlisensi'],
      excludes: excludes.length > 0 ? excludes : ['Pengeluaran pribadi'],
      sop_rules: sopRules.length > 0 ? sopRules : editingTrip?.sop_rules,
      verification_status:
        editingTrip?.verification_status ||
        (formStatus === 'Menunggu' ? 'pending_admin' : 'approved'),
      difficulty_level: formDifficultyLevel,
      is_hard_track: formDifficultyLevel.toLowerCase().includes('ekstrem') || formDifficultyLevel.toLowerCase().includes('menantang'),
      readiness_stage: editingTrip?.readiness_stage || 'jadwal',
      escrow_status: editingTrip?.escrow_status || 'DITAHAN_DI_ESCROW',
      escrow_amount_idr:
        editingTrip?.escrow_amount_idr ??
        (Number(formCostPerPerson) || 0) * Math.max(2, editingTrip?.quota_filled ?? 2),
      offline_rules: editingTrip?.offline_rules || [
        {
          title: 'Keselamatan & Adat Nagari',
          ruleDescription: 'Patuhi arahan pemandu lokal serta jaga etika dan kebersihan kawasan.',
        },
      ],
      organizer: editingTrip?.organizer || organizers[0],
      trip_planner: editingTrip?.trip_planner || {
        checklist: [
          'Konfirmasi kehadiran H-1 via Grup Chat In-App Trip Go',
          'Briefing keselamatan di titik kumpul',
          'Pemeriksaan barang bawaan wajib sesuai kategori',
        ],
        packing_checklist:
          categoryTemplates.length > 0
            ? categoryTemplates
            : ['Pakaian nyaman', 'Air minum isi ulang', 'Obat pribadi'],
        itinerary: [
          { day: 1, time: '07.00 - 08.00', activity: `Kumpul & briefing di ${formMeetingName.trim()}` },
          { day: 1, time: '08.30 - 12.30', activity: `Eksplorasi utama ${destName}` },
          { day: 1, time: '12.30 - 14.30', activity: 'Makan siang kuliner nagari & dokumentasi' },
        ],
        messages: [
          {
            id: `msg-${Date.now()}`,
            sender_name: formLeaderName.trim(),
            sender_role: 'Host',
            message: `Selamat datang di grup Trip Go "${formTitle.trim()}". Titik kumpul di ${formMeetingName.trim()}.`,
            timestamp: new Date().toISOString(),
            is_pinned_notice: true,
          },
        ],
      },
      created_at: editingTrip?.created_at || new Date().toISOString(),
    };

    const updated = OpenTripsRepo.save(payload);
    setTrips(updated);
    onTripsChanged?.();
    setIsTripModalOpen(false);
    showToast(
      editingTrip
        ? `Trip Go "${payload.title}" berhasil diperbarui.`
        : `Trip Go baru "${payload.title}" (${lockedTravelCategory}) berhasil dibuat.`,
      'success'
    );
  };

  const handleDeleteTrip = async (trip: OpenTrip) => {
    const confirmed = await wisgoConfirm({
      title: 'Hapus Agenda Trip Go',
      message: `Hapus agenda Trip Go "${trip.title}" dari daftar layanan Trip Go WISGO?`,
      confirmLabel: 'Ya, Hapus',
      tone: 'danger',
    });
    if (!confirmed) return;
    const updated = OpenTripsRepo.delete(trip.id);
    setTrips(updated);
    onTripsChanged?.();
    if (selectedPlannerTrip?.id === trip.id) setSelectedPlannerTrip(null);
    showToast(`Agenda Trip Go "${trip.title}" berhasil dihapus.`, 'info');
  };

  const handleUpdateOrganizerStatus = (
    id: string,
    status: 'Menunggu' | 'Terverifikasi' | 'Ditolak',
    notes?: string
  ) => {
    const trimmedNotes = notes?.trim();
    const updated = OpenTripOrganizersRepo.updateStatus(
      id,
      status,
      trimmedNotes ? trimmedNotes : undefined
    );
    setOrganizers(updated);
    showToast(
      status === 'Terverifikasi'
        ? 'Penyelenggara Trip Go berhasil diverifikasi dan disetujui.'
        : 'Status pengajuan penyelenggara Trip Go telah diperbarui.',
      status === 'Terverifikasi' ? 'success' : 'info'
    );
  };

  const handleUpdateTripEscrow = (tripId: string, newStatus: EscrowStatus) => {
    const updated = OpenTripsRepo.updateEscrowStatus(tripId, newStatus);
    setTrips(updated);
    showToast(
      newStatus === 'DICAIRKAN_KE_PENYELENGGARA'
        ? 'Dana Escrow Trip Go berhasil dicairkan ke penyelenggara.'
        : newStatus === 'DILAPORKAN_INSIDEN'
          ? 'Dana Escrow dibekukan sementara karena investigasi laporan insiden.'
          : 'Status dana Escrow dipulihkan ke rekening penampung aman.',
      newStatus === 'DILAPORKAN_INSIDEN' ? 'warning' : 'success'
    );
  };

  const handlePurgeExpiredChats = async () => {
    setPurgingChat(true);
    try {
      const res = await purgeExpiredTripChatsWithBridge();
      if (res.online) {
        showToast(
          `Pembersihan retensi 90 hari selesai (${res.purgedCount} pesan kedaluwarsa dihapus di Backend).`,
          'success'
        );
        if (selectedPlannerTrip) {
          const refreshed = await fetchTripChatMessagesWithBridge(selectedPlannerTrip.id);
          setLiveChatMessages(refreshed.messages);
          setChatSyncedBackend(refreshed.online);
        }
      } else {
        showToast('Backend sedang offline — pembersihan otomatis 90 hari aktif saat Backend live.', 'info');
      }
    } finally {
      setPurgingChat(false);
    }
  };

  const handleAddPackingItem = (e: React.FormEvent) => {
    e.preventDefault();
    if (!newTemplateItem.trim()) {
      showToast('Nama barang bawaan wajib diisi.', 'warning');
      return;
    }
    const item: PackingTemplate = {
      id: `pkt-${Date.now()}`,
      category_name: newTemplateCat,
      item_name: newTemplateItem.trim(),
      is_mandatory: newTemplateMandatory,
      notes: newTemplateNotes.trim() || undefined,
    };
    const updated = PackingTemplatesRepo.save(item);
    setPackingTemplates(updated);
    setNewTemplateItem('');
    setNewTemplateNotes('');
    showToast(`Barang bawaan berhasil ditambahkan ke kategori ${newTemplateCat}.`, 'success');
  };

  const handleDeletePackingItem = (id: string) => {
    const updated = PackingTemplatesRepo.delete(id);
    setPackingTemplates(updated);
    showToast('Item barang bawaan berhasil dihapus.', 'info');
  };

  const filteredTrips = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return trips.filter((t) => {
      const matchQuery =
        !q ||
        t.id.toLowerCase().includes(q) ||
        t.title.toLowerCase().includes(q) ||
        t.trip_leader_name.toLowerCase().includes(q) ||
        t.destination_name.toLowerCase().includes(q) ||
        t.meeting_point_name.toLowerCase().includes(q);
      const matchStatus = statusFilter === 'all' || t.status === statusFilter;
      const matchCat = categoryFilter === 'all' || t.travel_category === categoryFilter;
      return matchQuery && matchStatus && matchCat;
    });
  }, [trips, searchQuery, statusFilter, categoryFilter]);

  const totalRevenue = useMemo(() => {
    if (paymentsSynced && liveTotalRevenue !== null) {
      return liveTotalRevenue;
    }
    return transactions
      .filter((t) => t.status === 'BERHASIL')
      .reduce((sum, t) => sum + t.amount_idr, 0);
  }, [transactions, paymentsSynced, liveTotalRevenue]);

  const getNormalizedTxRawStatus = (
    tx: OpenTripTransaction
  ): 'ESCROW_LOCKED' | 'RELEASED' | 'PENDING_PAYMENT' | 'REFUNDED' => {
    const raw = (tx.raw_status || '').toUpperCase();
    if (
      raw === 'ESCROW_LOCKED' ||
      raw === 'RELEASED' ||
      raw === 'PENDING_PAYMENT' ||
      raw === 'REFUNDED'
    ) {
      return raw;
    }
    if (tx.status === 'BERHASIL') return 'ESCROW_LOCKED';
    if (tx.status === 'REFUND') return 'REFUNDED';
    return 'PENDING_PAYMENT';
  };

  const getEscrowPaymentBadge = (
    tx: OpenTripTransaction
  ): { tone: 'success' | 'info' | 'danger' | 'warning'; label: string } => {
    const status = getNormalizedTxRawStatus(tx);
    switch (status) {
      case 'ESCROW_LOCKED':
        return { tone: 'success', label: 'Lunas · Escrow Aktif' };
      case 'RELEASED':
        return { tone: 'info', label: 'Selesai · Dana Dicairkan' };
      case 'REFUNDED':
        return { tone: 'danger', label: 'Dibatalkan · Refund' };
      case 'PENDING_PAYMENT':
      default:
        return { tone: 'warning', label: 'Menunggu Bayar' };
    }
  };

  const filteredTransactions = useMemo(() => {
    const q = txSearch.trim().toLowerCase();
    return transactions.filter((tx) => {
      const normalizedStatus = getNormalizedTxRawStatus(tx);
      const matchStatus = txStatusFilter === 'all' || normalizedStatus === txStatusFilter;
      const matchQuery =
        !q ||
        tx.transaction_code.toLowerCase().includes(q) ||
        tx.trip_title.toLowerCase().includes(q) ||
        tx.participant_name.toLowerCase().includes(q) ||
        tx.participant_phone.toLowerCase().includes(q) ||
        (tx.eticket_code || '').toLowerCase().includes(q) ||
        (tx.emergency_contact || '').toLowerCase().includes(q);
      return matchStatus && matchQuery;
    });
  }, [transactions, txStatusFilter, txSearch]);

  const verifiedOrganizersCount = organizers.filter((o) => o.status === 'Terverifikasi').length;
  const pendingOrganizersCount = organizers.filter((o) => o.status === 'Menunggu').length;
  const pendingTrips = trips.filter((t) => t.verification_status === 'pending_admin');

  const handleVerifyTripSubmission = async (decision: 'approved' | 'rejected') => {
    if (!reviewingTrip || isVerifying) return;
    if (decision === 'rejected' && !rejectionReason.trim()) {
      showToast('Isi alasan penolakan agar penyelenggara bisa melengkapi berkasnya.', 'warning');
      return;
    }
    setIsVerifying(true);
    try {
      const res = await verifyAdminOpenTripWithBridge(
        reviewingTrip.id,
        decision,
        rejectionReason.trim() || undefined
      );
      if (!res.ok) {
        showToast(res.message, 'error');
        return;
      }
      await loadLiveTrips(false);
      onTripsChanged?.();
      showToast(
        res.message ||
          (decision === 'approved'
            ? `Open Trip "${reviewingTrip.title}" disetujui & tayang di Trip Wisatawan!`
            : `Pengajuan "${reviewingTrip.title}" ditolak dan alasan dikirim ke penyelenggara.`),
        decision === 'approved' ? 'success' : 'info'
      );
      setReviewingTrip(null);
      setRejectionReason('');
    } finally {
      setIsVerifying(false);
    }
  };

  const handleAdvanceReadiness = (trip: OpenTrip, stage: TripReadinessStage) => {
    const updated = OpenTripsRepo.advanceReadinessStage(trip.id, stage);
    setTrips(updated);
    const refreshed = updated.find((t) => t.id === trip.id) || null;
    if (selectedPlannerTrip?.id === trip.id) setSelectedPlannerTrip(refreshed);
    const labelMap: Record<TripReadinessStage, string> = {
      jadwal: '1. Jadwal',
      persiapan: '2. Persiapan',
      barang_bawaan: '3. Barang Bawaan',
      terfinalisasi: '4. Terfinalisasi (Pengingat Keberangkatan Terkirim)',
    };
    showToast(`Tahap kesiapan diperbarui ke: ${labelMap[stage]}`, 'success');
  };

  return (
    <div className="space-y-5">
      {/* SUB-TAB NAVIGASI MODUL TRIP GO (5 Ruang Kerja Tegas, Kontras Tinggi) */}
      <nav
        aria-label="Sub-tab Trip Go"
        className="flex flex-wrap items-center justify-between gap-2 p-1.5 bg-white rounded-xl border border-[#234B24]/10 shadow-sm"
      >
        <div className="flex flex-wrap items-center gap-1">
          <button
            type="button"
            onClick={() => setActiveModuleTab('pending_approvals')}
            className={`h-9 px-3 rounded-lg text-xs font-bold transition flex items-center gap-1.5 shrink-0 ${
              activeModuleTab === 'pending_approvals'
                ? 'bg-[#234B24] text-white shadow-sm'
                : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
            }`}
          >
            <Clock className="w-3.5 h-3.5" />
            <span>Persetujuan Trip Go</span>
            <TabCountBadge
              count={pendingTrips.length}
              active={activeModuleTab === 'pending_approvals'}
              highlight={pendingTrips.length > 0 ? 'warning' : 'none'}
            />
          </button>

          <button
            type="button"
            onClick={() => setActiveModuleTab('monitoring_cards')}
            className={`h-9 px-3 rounded-lg text-xs font-bold transition flex items-center gap-1.5 shrink-0 ${
              activeModuleTab === 'monitoring_cards'
                ? 'bg-[#234B24] text-white shadow-sm'
                : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
            }`}
          >
            <Compass className="w-3.5 h-3.5" />
            <span>Trip Aktif</span>
            <TabCountBadge
              count={trips.filter((t) => t.verification_status !== 'pending_admin').length}
              active={activeModuleTab === 'monitoring_cards'}
            />
          </button>

          <button
            type="button"
            onClick={() => setActiveModuleTab('organizers_verification')}
            className={`h-9 px-3 rounded-lg text-xs font-bold transition flex items-center gap-1.5 shrink-0 ${
              activeModuleTab === 'organizers_verification'
                ? 'bg-[#234B24] text-white shadow-sm'
                : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
            }`}
          >
            <UserCheck className="w-3.5 h-3.5" />
            <span>Verifikasi Penyelenggara</span>
            <TabCountBadge
              count={pendingOrganizersCount > 0 ? `${pendingOrganizersCount} Menunggu` : organizers.length}
              active={activeModuleTab === 'organizers_verification'}
              highlight={pendingOrganizersCount > 0 ? 'warning' : 'none'}
            />
          </button>

          <button
            type="button"
            onClick={() => setActiveModuleTab('transactions_recap')}
            className={`h-9 px-3 rounded-lg text-xs font-bold transition flex items-center gap-1.5 shrink-0 ${
              activeModuleTab === 'transactions_recap'
                ? 'bg-[#234B24] text-white shadow-sm'
                : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
            }`}
          >
            <CreditCard className="w-3.5 h-3.5" />
            <span>Transaksi Escrow</span>
            <TabCountBadge
              count={transactions.length}
              active={activeModuleTab === 'transactions_recap'}
            />
          </button>

          <button
            type="button"
            onClick={() => setActiveModuleTab('packing_templates')}
            className={`h-9 px-3 rounded-lg text-xs font-bold transition flex items-center gap-1.5 shrink-0 ${
              activeModuleTab === 'packing_templates'
                ? 'bg-[#234B24] text-white shadow-sm'
                : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
            }`}
          >
            <Luggage className="w-3.5 h-3.5" />
            <span>Template Bawaan</span>
          </button>
        </div>

        <div className="flex items-center gap-2 px-3 py-1.5 rounded-lg bg-[#F6F3EC] border border-[#234B24]/10 text-[11px] font-semibold text-[#4A5248] shrink-0">
          <Receipt className="w-3.5 h-3.5 text-[#234B24]" />
          <span>Escrow:</span>
          <strong className="text-[#234B24] font-mono">{formatRupiah(totalRevenue)}</strong>
        </div>
      </nav>

      {/* 0. SUB-TAB: PERSETUJUAN PENGAJUAN TRIP GO (RUANG KERJA KHUSUS) */}
      {activeModuleTab === 'pending_approvals' && (
        <div className="space-y-4">
          <div className="bg-white rounded-2xl border border-[#234B24]/10 shadow-sm overflow-hidden">
            <div className="px-5 py-4 border-b border-[#234B24]/10 flex flex-col sm:flex-row sm:items-center justify-between gap-2">
              <div>
                <h2 className="text-sm font-extrabold text-[#1B1F1A]">
                  Antrean Persetujuan Pengajuan Trip Go
                </h2>
                <p className="text-xs text-[#4A5248] mt-0.5">
                  Tinjau data penyelenggara, e-KTP, titik kumpul, serta lisensi jalur sebelum paket tayang di aplikasi wisatawan.
                </p>
              </div>
              <div className="flex items-center gap-2 flex-wrap">
                <StatusBadge tone={backendSynced ? 'success' : 'neutral'}>
                  {backendSynced ? 'Live PostgreSQL' : 'Cache Lokal'}
                </StatusBadge>
                <StatusBadge tone={pendingTrips.length > 0 ? 'warning' : 'success'}>
                  {pendingTrips.length > 0 ? `${pendingTrips.length} Menunggu Persetujuan` : 'Antrean Bersih'}
                </StatusBadge>
                <button
                  type="button"
                  disabled={isLoadingTrips}
                  onClick={() => void loadLiveTrips(true)}
                  className="px-3 py-1.5 rounded-lg bg-[#F6F3EC] hover:bg-[#234B24]/10 border border-[#234B24]/15 text-[#234B24] text-xs font-bold inline-flex items-center gap-1.5 transition disabled:opacity-60"
                >
                  <RefreshCw className={`w-3.5 h-3.5 ${isLoadingTrips ? 'animate-spin' : ''}`} />
                  <span>{isLoadingTrips ? 'Memuat...' : 'Muat Ulang'}</span>
                </button>
              </div>
            </div>

            {pendingTrips.length === 0 ? (
              <div className="p-10 text-center space-y-2">
                <CheckCircle2 className="w-10 h-10 text-emerald-600 mx-auto" />
                <p className="text-sm font-bold text-[#1B1F1A]">
                  Semua pengajuan Trip Go telah selesai ditinjau
                </p>
                <p className="text-xs text-[#4A5248]">
                  Pengajuan baru dari penyelenggara akan otomatis muncul di tab ini.
                </p>
              </div>
            ) : (
              <div className="overflow-x-auto">
                <table className="w-full text-left border-collapse text-xs">
                  <thead>
                    <tr className="bg-[#F6F3EC] border-b border-[#234B24]/10 text-[#4A5248] font-extrabold uppercase tracking-wider text-[11px]">
                      <th className="py-3 px-4">Paket &amp; Destinasi</th>
                      <th className="py-3 px-4">Penyelenggara</th>
                      <th className="py-3 px-4">Jadwal Berangkat</th>
                      <th className="py-3 px-4 text-center">Jalur &amp; Berkas</th>
                      <th className="py-3 px-4 text-right">Biaya / Org</th>
                      <th className="py-3 px-4 text-right whitespace-nowrap">Tindakan</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-[#234B24]/8">
                    {pendingTrips.map((trip) => (
                      <tr key={trip.id} className="hover:bg-[#F6F3EC]/50 transition">
                        <td className="py-3.5 px-4">
                          <div className="font-bold text-[#1B1F1A]">{trip.title}</div>
                          <div className="text-[11px] text-[#4A5248] mt-0.5">
                            {trip.destination_name || trip.singleDestination}
                          </div>
                        </td>
                        <td className="py-3.5 px-4">
                          <div className="font-semibold text-[#1B1F1A]">{trip.trip_leader_name}</div>
                          <div className="text-[11px] text-[#5A655A]">{trip.organizer_instagram || '-'}</div>
                        </td>
                        <td className="py-3.5 px-4 whitespace-nowrap font-medium text-[#1B1F1A]">
                          {formatDateIndo(trip.departure_date, { withTime: true })}
                        </td>
                        <td className="py-3.5 px-4 text-center">
                          <div className="inline-flex items-center gap-1.5 flex-wrap justify-center">
                            <StatusBadge tone={trip.is_hard_track ? 'danger' : 'neutral'}>
                              {trip.is_hard_track ? 'Jalur Berat' : 'Jalur Umum'}
                            </StatusBadge>
                            <StatusBadge tone={trip.organizer_ktp_uploaded ? 'success' : 'warning'}>
                              {trip.organizer_ktp_uploaded ? 'e-KTP Ada' : 'Belum e-KTP'}
                            </StatusBadge>
                          </div>
                        </td>
                        <td className="py-3.5 px-4 text-right font-mono font-bold text-[#234B24] whitespace-nowrap">
                          {formatRupiah(trip.cost_per_person)}
                        </td>
                        <td className="py-3.5 px-4 text-right whitespace-nowrap">
                          <button
                            type="button"
                            onClick={() => {
                              setReviewingTrip(trip);
                              setRejectionReason('');
                            }}
                            className="px-3.5 py-1.5 rounded-lg bg-[#234B24] hover:bg-[#1B3B1C] text-white font-bold text-xs inline-flex items-center gap-1.5 whitespace-nowrap transition shadow-xs"
                          >
                            <Eye className="w-3.5 h-3.5" />
                            <span>Tinjau Pengajuan</span>
                          </button>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </div>
      )}

      {/* 1. SUB-TAB: TRIP AKTIF */}
      {activeModuleTab === 'monitoring_cards' && (
        <div className="space-y-5">
          <div className="bg-white p-4 rounded-2xl border border-[#234B24]/10 flex flex-col lg:flex-row lg:items-center justify-between gap-3">
            <div className="flex items-center gap-2 flex-wrap flex-1">
              <div className="relative min-w-[220px] flex-1 max-w-sm">
                <Search className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-[#767676]" />
                <input
                  type="search"
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  placeholder="Cari Trip Go, ketua rombongan, atau titik kumpul..."
                  className="w-full min-h-[40px] pl-9 pr-3.5 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs text-[#1B1F1A]"
                />
              </div>

              <select
                value={categoryFilter}
                onChange={(e) => setCategoryFilter(e.target.value)}
                className="min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
              >
                <option value="all">Semua Kategori</option>
                {MASTER_DESTINATION_CATEGORIES.map((cat) => (
                  <option key={cat} value={cat}>
                    {cat}
                  </option>
                ))}
              </select>

              <select
                value={statusFilter}
                onChange={(e) => setStatusFilter(e.target.value)}
                className="min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
              >
                <option value="all">Semua Status</option>
                <option value="Terverifikasi">Terverifikasi</option>
                <option value="Menunggu">Menunggu</option>
                <option value="Ditangguhkan">Ditangguhkan</option>
              </select>
            </div>

            <div className="flex items-center gap-3 shrink-0">
              <span className="text-xs font-semibold text-[#4A5248]">
                <strong className="text-[#234B24]">{filteredTrips.length}</strong> Trip Go
              </span>
              <button
                type="button"
                onClick={handleOpenCreateTrip}
                className="min-h-[40px] px-4 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] text-xs font-bold inline-flex items-center gap-1.5 shadow-sm transition whitespace-nowrap"
              >
                <Plus className="w-4 h-4 text-[#F26B4B]" />
                <span>Buat Trip Go Baru</span>
              </button>
            </div>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-5">
            {filteredTrips.map((trip) => {
              const destName = trip.destination_name || trip.singleDestination || 'Destinasi Terdaftar';
              const catName = normalizeDestinationCategory(trip.travel_category);
              const gmapsUrl =
                trip.meeting_point_gmaps_url ||
                buildGoogleMapsUrl(trip.meeting_point_lat, trip.meeting_point_lng);
              const chatCount = trip.trip_planner?.messages?.length || 0;

              return (
                <div
                  key={trip.id}
                  className="bg-white rounded-2xl p-5 border border-[#234B24]/10 shadow-[0_2px_16px_rgba(35,75,36,0.04)] hover:shadow-[0_6px_24px_rgba(35,75,36,0.08)] hover:border-[#234B24]/25 transition-all flex flex-col justify-between gap-4"
                >
                  <div className="space-y-3.5">
                    {/* Top Header: Kategori + Status + Aksi Edit/Hapus lega */}
                    <div className="flex items-center justify-between gap-2 flex-wrap">
                      <span className="px-2.5 py-1 rounded-full text-[11px] font-bold bg-[#F6F3EC] text-[#234B24] border border-[#234B24]/12 inline-flex items-center gap-1.5">
                        <img
                          src={getCategorySvgPath(catName)}
                          alt=""
                          className="w-3.5 h-3.5 object-contain"
                        />
                        <span>{catName}</span>
                      </span>
                      <div className="flex items-center gap-1.5">
                        <StatusBadge
                          tone={
                            trip.verification_status === 'pending_admin'
                              ? 'warning'
                              : trip.verification_status === 'rejected'
                                ? 'danger'
                                : 'success'
                          }
                        >
                          {trip.verification_status === 'pending_admin'
                            ? 'Menunggu ACC'
                            : trip.verification_status === 'rejected'
                              ? 'Ditolak'
                              : trip.is_finalized
                                ? 'Terfinalisasi'
                                : trip.status || 'Terverifikasi'}
                        </StatusBadge>
                        <button
                          type="button"
                          onClick={() => handleOpenEditTrip(trip)}
                          className="p-1.5 rounded-lg text-[#4A5248] hover:text-[#234B24] hover:bg-[#F6F3EC] transition"
                          title="Edit Trip Go"
                        >
                          <Edit3 className="w-3.5 h-3.5" />
                        </button>
                        <button
                          type="button"
                          onClick={() => handleDeleteTrip(trip)}
                          className="p-1.5 rounded-lg text-[#D95637] hover:bg-red-50 transition"
                          title="Hapus Trip Go"
                        >
                          <Trash2 className="w-3.5 h-3.5" />
                        </button>
                      </div>
                    </div>

                    {/* Judul, Destinasi & Tanggal Humanized */}
                    <div>
                      <h4 className="text-base font-extrabold text-[#1B1F1A] line-clamp-2 leading-snug">
                        {trip.title}
                      </h4>
                      <div className="flex items-center gap-1.5 mt-1.5 text-xs font-bold text-[#234B24]">
                        <MapPin className="w-3.5 h-3.5 text-[#F26B4B] shrink-0" />
                        <span className="truncate">{destName}</span>
                      </div>
                      <p className="text-xs text-[#5A655A] mt-1">
                        Berangkat:{' '}
                        <strong className="text-[#1B1F1A]">
                          {formatDateIndo(trip.departure_date, { withTime: true })}
                        </strong>
                      </p>
                    </div>

                    {/* Meeting Point bersih tanpa GPS mentah */}
                    <div className="pt-3 border-t border-[#234B24]/8 flex items-start justify-between gap-2 text-xs">
                      <div className="min-w-0">
                        <span className="text-[10px] font-bold text-[#5A655A] uppercase tracking-wider block">
                          Titik Kumpul
                        </span>
                        <span className="font-semibold text-[#1B1F1A] block truncate mt-0.5">
                          {trip.meeting_point_name}
                        </span>
                      </div>
                      <a
                        href={gmapsUrl}
                        target="_blank"
                        rel="noopener noreferrer"
                        title={`Koordinat: ${trip.meeting_point_lat}, ${trip.meeting_point_lng}`}
                        className="text-[#234B24] hover:underline inline-flex items-center gap-1 text-[11px] font-bold shrink-0 mt-0.5 whitespace-nowrap"
                      >
                        <span>Buka Maps</span>
                        <ExternalLink className="w-3 h-3" />
                      </a>
                    </div>

                    {/* Ketua, Kuota & Biaya — Flat tanpa card-in-card */}
                    <div className="pt-3 border-t border-[#234B24]/8 grid grid-cols-2 gap-3 text-xs">
                      <div className="min-w-0">
                        <span className="text-[10px] font-semibold text-[#5A655A] block">
                          Penyelenggara
                        </span>
                        <strong className="text-[#1B1F1A] truncate block mt-0.5">
                          {trip.trip_leader_name}
                        </strong>
                      </div>
                      <div className="text-right">
                        <span className="text-[10px] font-semibold text-[#5A655A] block">
                          Kuota &amp; Biaya
                        </span>
                        <strong className="text-[#234B24] font-mono block mt-0.5">
                          {formatRupiah(trip.cost_per_person)}
                        </strong>
                        <span className="text-[11px] font-bold text-emerald-700">
                          Sisa {trip.available_seats} kuota
                        </span>
                      </div>
                    </div>

                    {trip.includes && trip.includes.length > 0 && (
                      <div className="space-y-1 pt-1 text-[11px]">
                        <span className="text-[#4A5248] font-bold block">Fasilitas Termasuk:</span>
                        <div className="flex flex-wrap gap-1">
                          {trip.includes.slice(0, 2).map((inc, i) => (
                            <span
                              key={i}
                              className="px-2 py-0.5 rounded-md bg-[#16A34A]/10 text-[#166534] font-medium text-[10px]"
                            >
                              ✓ {inc}
                            </span>
                          ))}
                          {trip.includes.length > 2 && (
                            <span className="text-[10px] text-[#767676] font-bold self-center">
                              +{trip.includes.length - 2} lainnya
                            </span>
                          )}
                        </div>
                      </div>
                    )}

                    {/* Status Rekening Penampung Escrow */}
                    <div className="p-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/10 space-y-2">
                      <div className="flex items-center justify-between text-xs">
                        <span className="font-extrabold text-[#234B24] flex items-center gap-1.5 text-[11px]">
                          <ShieldCheck className="w-3.5 h-3.5 text-[#16A34A]" />
                          <span>Escrow Trip Go</span>
                        </span>
                        <span
                          className={`px-2 py-0.5 rounded-md text-[10px] font-black ${trip.escrow_status === 'DICAIRKAN_KE_PENYELENGGARA'
                              ? 'bg-emerald-100 text-emerald-800'
                              : trip.escrow_status === 'DILAPORKAN_INSIDEN'
                                ? 'bg-red-100 text-red-700 animate-pulse'
                                : 'bg-amber-100 text-amber-800'
                            }`}
                        >
                          {trip.escrow_status === 'DICAIRKAN_KE_PENYELENGGARA'
                            ? 'Dicairkan ke Host'
                            : trip.escrow_status === 'DILAPORKAN_INSIDEN'
                              ? 'Dibekukan (Insiden)'
                              : 'Ditahan di Escrow'}
                        </span>
                      </div>
                      <div className="flex items-center justify-between text-[11px] font-mono text-[#4A5248]">
                        <span>Dana Escrow:</span>
                        <strong className="text-[#234B24]">
                          Rp {Math.max(0, Number(trip.escrow_amount_idr ?? 0)).toLocaleString('id-ID')}
                        </strong>
                      </div>
                      <div className="flex items-center justify-between text-[11px] text-[#4A5248]">
                        <span>Peserta Terkonfirmasi:</span>
                        <strong className="font-mono text-[#1B1F1A]">
                          {trip.participant_roster
                            ? `${trip.participant_roster.length} pendaftar · ${trip.quota_filled ?? 0}${trip.quota_max ? `/${trip.quota_max}` : ''} kursi`
                            : `${trip.quota_filled ?? 0} kursi terisi`}
                        </strong>
                      </div>
                      <div className="flex items-center gap-1.5 pt-0.5">
                        {trip.escrow_status !== 'DICAIRKAN_KE_PENYELENGGARA' && (
                          <button
                            type="button"
                            onClick={() =>
                              handleUpdateTripEscrow(trip.id, 'DICAIRKAN_KE_PENYELENGGARA')
                            }
                            className="flex-1 py-1 px-2 rounded-lg bg-[#234B24] hover:bg-[#1B3B1C] text-white text-[10px] font-bold transition text-center shadow-sm"
                          >
                            Cairkan Escrow
                          </button>
                        )}
                        {trip.escrow_status !== 'DILAPORKAN_INSIDEN' && (
                          <button
                            type="button"
                            onClick={() => handleUpdateTripEscrow(trip.id, 'DILAPORKAN_INSIDEN')}
                            className="flex-1 py-1 px-2 rounded-lg bg-red-100 hover:bg-red-200 text-red-700 text-[10px] font-bold transition text-center"
                          >
                            Bekukan (Sengketa)
                          </button>
                        )}
                        {trip.escrow_status === 'DILAPORKAN_INSIDEN' && (
                          <button
                            type="button"
                            onClick={() => handleUpdateTripEscrow(trip.id, 'DITAHAN_DI_ESCROW')}
                            className="flex-1 py-1 px-2 rounded-lg bg-amber-100 hover:bg-amber-200 text-amber-800 text-[10px] font-bold transition text-center"
                          >
                            Buka Pembekuan
                          </button>
                        )}
                      </div>
                    </div>

                    {trip.external_activity_terms && (
                      <div className="p-2.5 rounded-xl bg-amber-50/70 border border-amber-200/60 text-[11px] text-amber-900 leading-relaxed">
                        <strong>Ketentuan Khusus:</strong> {trip.external_activity_terms}
                      </div>
                    )}
                  </div>

                  {/* Tombol Aksi: Detail Trip Planner & Forum Chat */}
                  <div className="mt-4 pt-3.5 border-t border-[#234B24]/8">
                    <button
                      type="button"
                      onClick={() => setSelectedPlannerTrip(trip)}
                      className="w-full min-h-[42px] px-4 rounded-xl bg-[#234B24] text-white text-xs font-bold hover:bg-[#1B3B1C] transition duration-200 flex items-center justify-center gap-2 shadow-sm"
                    >
                      <ListChecks className="w-4 h-4 text-[#F26B4B]" />
                      <span>Detail Trip Planner &amp; Chat ({chatCount})</span>
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      )}

      {/* 2. SUB-TAB: VERIFIKASI PENYELENGGARA TRIP GO */}
      {activeModuleTab === 'organizers_verification' && (
        <div className="space-y-4">
          <div className="bg-white p-5 rounded-3xl border border-[#234B24]/10 shadow-sm space-y-4">
            <div className="flex flex-col md:flex-row md:items-center justify-between gap-3">
              <div>
                <h3
                  id="kyc-organizers-table-heading"
                  className="text-base font-extrabold text-[#234B24] flex items-center gap-2"
                >
                  <ShieldCheck className="w-5 h-5 text-[#1E9E5A]" />
                  <span>Verifikasi &amp; Legalitas Penyelenggara Trip Go</span>
                </h3>
                <p className="text-xs text-[#4A5248] mt-0.5">
                  Pemeriksaan berkas legalitas penyelenggara: e-KTP Dukcapil (wajib), SK Pokdarwis/Nagari, dan Sertifikat Pemandu HPI/BNSP.
                </p>
              </div>
              <div className="flex flex-wrap items-center gap-2 text-xs font-bold">
                <StatusBadge tone={backendSynced ? 'success' : 'neutral'}>
                  {backendSynced ? 'Live PostgreSQL' : 'Cache Lokal'}
                </StatusBadge>
                <span className="px-3 py-1.5 rounded-xl bg-[#1E9E5A]/15 text-[#166534]">
                  {verifiedOrganizersCount} Penyelenggara Resmi
                </span>
                {pendingOrganizersCount > 0 && (
                  <span className="px-3 py-1.5 rounded-xl bg-amber-100 text-amber-800">
                    {pendingOrganizersCount} Menunggu Pemeriksaan
                  </span>
                )}
                <button
                  type="button"
                  disabled={isLoadingTrips}
                  onClick={() => void loadLiveTrips(true)}
                  className="px-3 py-1.5 rounded-xl bg-[#F6F3EC] hover:bg-[#234B24]/10 border border-[#234B24]/15 text-[#234B24] text-xs font-bold inline-flex items-center gap-1.5 transition disabled:opacity-60"
                >
                  <RefreshCw className={`w-3.5 h-3.5 ${isLoadingTrips ? 'animate-spin' : ''}`} />
                  <span>{isLoadingTrips ? 'Memuat...' : 'Muat Ulang'}</span>
                </button>
              </div>
            </div>

            {/* Filter Status & Pencarian Cepat */}
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pt-3 border-t border-[#234B24]/8">
              <div
                role="group"
                aria-label="Filter status verifikasi penyelenggara"
                className="inline-flex items-center p-1 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] gap-1 self-start"
              >
                {(
                  [
                    { key: 'all', label: `Semua (${organizers.length})` },
                    { key: 'Menunggu', label: `Menunggu (${pendingOrganizersCount})` },
                    { key: 'Terverifikasi', label: `Terverifikasi (${verifiedOrganizersCount})` },
                    {
                      key: 'Ditolak',
                      label: `Ditolak (${organizers.filter((o) => o.status === 'Ditolak').length})`,
                    },
                  ] as const
                ).map((item) => (
                  <button
                    key={item.key}
                    type="button"
                    onClick={() => setOrganizerStatusFilter(item.key)}
                    className={`px-2.5 py-1 rounded-lg text-[11px] font-bold transition ${
                      organizerStatusFilter === item.key
                        ? 'bg-[#234B24] text-white shadow-xs'
                        : 'text-[#4A5248] hover:text-[#234B24]'
                    }`}
                  >
                    {item.label}
                  </button>
                ))}
              </div>

              <div className="relative w-full sm:w-64">
                <Search className="w-3.5 h-3.5 absolute left-3 top-2.5 text-[#767676]" />
                <input
                  type="search"
                  value={organizerSearch}
                  onChange={(e) => setOrganizerSearch(e.target.value)}
                  placeholder="Cari nama, komunitas, atau telepon..."
                  aria-label="Cari penyelenggara Trip Go"
                  className="w-full pl-8 pr-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs text-[#1B1F1A]"
                />
              </div>
            </div>
          </div>

          <div className="bg-white rounded-3xl border border-[#234B24]/10 shadow-sm overflow-hidden">
            <div
              tabIndex={0}
              role="region"
              aria-labelledby="kyc-organizers-table-heading"
              className="overflow-x-auto focus:outline-2 focus:outline-[#234B24]"
            >
              <table className="w-full text-left border-separate border-spacing-0 text-xs">
                <caption className="sr-only">
                  Daftar verifikasi dan kelengkapan dokumen legalitas penyelenggara Trip Go
                </caption>
                <thead>
                  <tr className="bg-[#F6F3EC] text-[#4A5248] text-[11px] font-extrabold uppercase tracking-wider">
                    <th scope="col" className="py-3.5 px-5 border-b border-[#CFD8BE]">
                      Penyelenggara &amp; Komunitas
                    </th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE] whitespace-nowrap">
                      Kontak Internal
                    </th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE] whitespace-nowrap">
                      Kelengkapan Berkas (3 Dokumen)
                    </th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE] text-center whitespace-nowrap">
                      Status
                    </th>
                    <th scope="col" className="py-3.5 px-5 border-b border-[#CFD8BE] text-right whitespace-nowrap">
                      Tindakan Admin
                    </th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E4E9DA]">
                  {filteredOrganizers.length === 0 ? (
                    <tr>
                      <td colSpan={5} className="py-10 px-5 text-center text-xs text-[#4A5248]">
                        Tidak ada data penyelenggara yang cocok dengan filter atau pencarian saat ini.
                      </td>
                    </tr>
                  ) : (
                    filteredOrganizers.map((org) => {
                      const docSlots: Array<{
                        key: 'ktp' | 'sk' | 'cert';
                        shortLabel: string;
                        fullLabel: string;
                        url?: string;
                      }> = [
                        {
                          key: 'ktp',
                          shortLabel: 'e-KTP',
                          fullLabel: 'e-KTP Dukcapil',
                          url: org.doc_ktp_url,
                        },
                        {
                          key: 'sk',
                          shortLabel: 'SK',
                          fullLabel: 'SK Pokdarwis / Nagari',
                          url: org.doc_sk_pokdarwis_url,
                        },
                        {
                          key: 'cert',
                          shortLabel: 'Sertifikat',
                          fullLabel: 'Sertifikat Pemandu HPI / BNSP',
                          url: org.doc_guide_cert_url,
                        },
                      ];
                      const uploadedCount = docSlots.filter((d) => Boolean(d.url)).length;

                      return (
                        <tr key={org.id} className="hover:bg-[#F6F3EC]/50 transition">
                          <th scope="row" className="py-4 px-5 align-middle font-normal">
                            <div className="font-bold text-[#1B1F1A] text-[13px] leading-snug">
                              {org.name}
                            </div>
                            <div className="text-[11px] text-[#4A5248] mt-0.5">
                              {org.agency_name}
                            </div>
                          </th>
                          <td className="py-4 px-4 align-middle whitespace-nowrap">
                            <div className="font-mono font-semibold text-[#234B24]">
                              +{org.phone_number}
                            </div>
                            {org.experience_years && (
                              <div className="text-[10px] text-[#767676] mt-0.5">
                                {org.experience_years}
                              </div>
                            )}
                          </td>
                          <td className="py-4 px-4 align-middle">
                            <div className="space-y-1.5">
                              <div className="flex items-center gap-1.5 flex-nowrap">
                                {docSlots.map((slot) =>
                                  slot.url ? (
                                    <button
                                      key={slot.key}
                                      type="button"
                                      title={`Lihat ${slot.fullLabel}`}
                                      onClick={() => openOrganizerKycModal(org, slot.key)}
                                      className="px-2.5 py-1 rounded-lg bg-[#F6F3EC] hover:bg-[#234B24]/10 border border-[#234B24]/20 text-[#234B24] font-bold text-[11px] inline-flex items-center gap-1 whitespace-nowrap transition"
                                    >
                                      <CheckCircle2 className="w-3 h-3 text-[#1E9E5A] shrink-0" />
                                      <span>{slot.shortLabel}</span>
                                    </button>
                                  ) : (
                                    <button
                                      key={slot.key}
                                      type="button"
                                      title={`${slot.fullLabel} belum diunggah`}
                                      onClick={() => openOrganizerKycModal(org, slot.key)}
                                      className="px-2.5 py-1 rounded-lg bg-white border border-dashed border-[#CFD8BE] text-[#767676] font-semibold text-[11px] inline-flex items-center gap-1 whitespace-nowrap hover:border-[#234B24]/30 transition"
                                    >
                                      <span aria-hidden="true">—</span>
                                      <span>{slot.shortLabel}</span>
                                    </button>
                                  )
                                )}
                              </div>
                              <div className="text-[10px] font-semibold text-[#4A5248]">
                                {uploadedCount === 3 ? (
                                  <span className="text-[#166534]">3/3 berkas lengkap</span>
                                ) : (
                                  <span className="text-amber-700">
                                    {uploadedCount}/3 berkas terunggah ({3 - uploadedCount} belum dilengkapi)
                                  </span>
                                )}
                              </div>
                            </div>
                          </td>
                          <td className="py-4 px-4 align-middle text-center whitespace-nowrap">
                            <StatusBadge
                              tone={
                                org.status === 'Terverifikasi'
                                  ? 'success'
                                  : org.status === 'Menunggu'
                                    ? 'warning'
                                    : 'danger'
                              }
                            >
                              {org.status}
                            </StatusBadge>
                          </td>
                          <td className="py-4 px-5 align-middle text-right whitespace-nowrap">
                            <button
                              type="button"
                              onClick={() => openOrganizerKycModal(org, 'ktp')}
                              className={`px-3.5 py-2 rounded-xl text-xs font-bold inline-flex items-center gap-1.5 whitespace-nowrap transition ${
                                org.status === 'Menunggu'
                                  ? 'bg-[#234B24] hover:bg-[#1B3B1C] text-white shadow-xs'
                                  : 'bg-[#F6F3EC] hover:bg-[#234B24]/10 text-[#234B24] border border-[#234B24]/15'
                              }`}
                            >
                              <Eye className="w-3.5 h-3.5" />
                              <span>{org.status === 'Menunggu' ? 'Periksa KYC' : 'Lihat Berkas'}</span>
                            </button>
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* 3. SUB-TAB: TRANSAKSI ESCROW TRIP GO */}
      {activeModuleTab === 'transactions_recap' && (
        <div className="space-y-4">
          <div className="bg-white p-5 rounded-3xl border border-[#234B24]/10 shadow-sm space-y-4">
            <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4">
              <div>
                <h3
                  id="escrow-transactions-heading"
                  className="text-base font-extrabold text-[#234B24] flex items-center gap-2 flex-wrap"
                >
                  <Receipt className="w-5 h-5 text-[#F26B4B]" />
                  <span>Rekap Transaksi Escrow Khusus Trip Go</span>
                  <StatusBadge tone={paymentsSynced ? 'success' : 'neutral'}>
                    {paymentsSynced ? 'Live PostgreSQL' : 'Cache Lokal'}
                  </StatusBadge>
                </h3>
                <p className="text-xs text-[#4A5248] mt-0.5">
                  Audit pembayaran kuota Trip Go (QRIS, WISGO Pay, Virtual Account) mode baca-saja dari <code>/api/v1/admin/community/payments</code> — hanya menampilkan <strong>booking_code</strong> tanpa QR mentah demi keamanan e-Tiket.
                </p>
              </div>
              <div className="flex flex-wrap items-center gap-3">
                <button
                  type="button"
                  disabled={isLoadingTrips}
                  onClick={() => void loadLiveTrips(true)}
                  className="min-h-[40px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] hover:bg-[#234B24]/10 border border-[#234B24]/15 text-[#234B24] text-xs font-bold inline-flex items-center gap-1.5 transition disabled:opacity-60"
                >
                  <RefreshCw className={`w-3.5 h-3.5 ${isLoadingTrips ? 'animate-spin' : ''}`} />
                  <span>{isLoadingTrips ? 'Memuat...' : 'Muat Ulang'}</span>
                </button>
                <div className="px-4 py-2.5 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] text-right">
                  <span className="text-[10px] font-bold uppercase tracking-wider text-[#767676] block">
                    Total Penerimaan Escrow
                  </span>
                  <strong className="text-lg font-black text-[#234B24] font-mono">
                    Rp {totalRevenue.toLocaleString('id-ID')}
                  </strong>
                </div>
              </div>
            </div>

            {/* Filter Status & Pencarian Transaksi */}
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pt-3 border-t border-[#234B24]/8">
              <div
                role="group"
                aria-label="Filter status transaksi escrow"
                className="inline-flex flex-wrap items-center p-1 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] gap-1 self-start"
              >
                {(
                  [
                    { key: 'all', label: `Semua (${transactions.length})` },
                    {
                      key: 'ESCROW_LOCKED',
                      label: `Escrow Aktif (${transactions.filter((t) => getNormalizedTxRawStatus(t) === 'ESCROW_LOCKED').length})`,
                    },
                    {
                      key: 'RELEASED',
                      label: `Dana Dicairkan (${transactions.filter((t) => getNormalizedTxRawStatus(t) === 'RELEASED').length})`,
                    },
                    {
                      key: 'PENDING_PAYMENT',
                      label: `Menunggu Bayar (${transactions.filter((t) => getNormalizedTxRawStatus(t) === 'PENDING_PAYMENT').length})`,
                    },
                    {
                      key: 'REFUNDED',
                      label: `Refund (${transactions.filter((t) => getNormalizedTxRawStatus(t) === 'REFUNDED').length})`,
                    },
                  ] as const
                ).map((item) => (
                  <button
                    key={item.key}
                    type="button"
                    onClick={() => setTxStatusFilter(item.key)}
                    className={`px-2.5 py-1 rounded-lg text-[11px] font-bold transition ${
                      txStatusFilter === item.key
                        ? 'bg-[#234B24] text-white shadow-xs'
                        : 'text-[#4A5248] hover:text-[#234B24]'
                    }`}
                  >
                    {item.label}
                  </button>
                ))}
              </div>

              <div className="relative w-full sm:w-64">
                <Search className="w-3.5 h-3.5 absolute left-3 top-2.5 text-[#767676]" />
                <input
                  type="search"
                  value={txSearch}
                  onChange={(e) => setTxSearch(e.target.value)}
                  placeholder="Cari kode booking, peserta, trip..."
                  aria-label="Cari transaksi pembayaran escrow"
                  className="w-full pl-8 pr-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs text-[#1B1F1A]"
                />
              </div>
            </div>
          </div>

          <div className="bg-white rounded-3xl border border-[#234B24]/10 shadow-sm overflow-hidden">
            <div
              tabIndex={0}
              role="region"
              aria-labelledby="escrow-transactions-heading"
              className="overflow-x-auto focus:outline-2 focus:outline-[#234B24]"
            >
              <table className="w-full text-left border-separate border-spacing-0 text-xs">
                <caption className="sr-only">
                  Daftar transaksi pembayaran dan dana Escrow Open Trip WISGO
                </caption>
                <thead>
                  <tr className="bg-[#F6F3EC] text-[#4A5248] text-[11px] font-extrabold uppercase tracking-wider">
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE]">Kode Transaksi</th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE] min-w-[190px]">Agenda Trip Go</th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE] min-w-[200px]">Peserta &amp; Kontak Darurat</th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE] text-center">Kuota</th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE] text-right">Nominal (IDR)</th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE]">Kanal</th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE]">Kode e-Tiket (Audit)</th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE] text-center">Status Escrow</th>
                    <th scope="col" className="py-3.5 px-4 border-b border-[#CFD8BE] text-center">Waktu Bayar</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E4E9DA]">
                  {isLoadingTrips && transactions.length === 0 ? (
                    <tr>
                      <td colSpan={9} className="py-10 px-5 text-center text-xs text-[#4A5248]">
                        Memuat daftar transaksi pembayaran Open Trip dari PostgreSQL...
                      </td>
                    </tr>
                  ) : filteredTransactions.length === 0 ? (
                    <tr>
                      <td colSpan={9} className="py-10 px-5 text-center text-xs text-[#4A5248]">
                        {transactions.length === 0
                          ? 'Belum ada transaksi pembayaran Open Trip tercatat di database.'
                          : 'Tidak ada transaksi yang cocok dengan filter atau pencarian saat ini.'}
                      </td>
                    </tr>
                  ) : (
                    filteredTransactions.map((tx) => {
                      const displayPhone = tx.participant_phone
                        ? tx.participant_phone.startsWith('+') || tx.participant_phone.startsWith('0')
                          ? tx.participant_phone
                          : `+${tx.participant_phone}`
                        : '-';
                      const badge = getEscrowPaymentBadge(tx);
                      const auditBookingCode = tx.eticket_code || tx.transaction_code;
                      const isPaid =
                        getNormalizedTxRawStatus(tx) === 'ESCROW_LOCKED' ||
                        getNormalizedTxRawStatus(tx) === 'RELEASED';
                      return (
                        <tr key={tx.id} className="hover:bg-[#F6F3EC]/50 transition">
                          <th scope="row" className="py-3.5 px-4 font-mono font-bold text-[#234B24] align-top">
                            {tx.transaction_code}
                          </th>
                          <td className="py-3.5 px-4 align-top">
                            <div className="font-semibold text-[#1B1F1A]">{tx.trip_title}</div>
                            {tx.destination_route && tx.destination_route !== tx.trip_title && (
                              <div className="text-[10px] text-[#767676] mt-0.5">
                                {tx.destination_route}
                              </div>
                            )}
                          </td>
                          <td className="py-3.5 px-4 text-[#4A5248] align-top">
                            <div className="font-bold text-[#1B1F1A]">{tx.participant_name}</div>
                            <div className="text-[10px] font-mono text-[#767676]">{displayPhone}</div>
                            {tx.emergency_contact && (
                              <div className="text-[10px] text-[#234B24] mt-1 font-semibold">
                                Darurat: {tx.emergency_contact}
                              </div>
                            )}
                            {tx.special_notes && (
                              <div className="text-[10px] text-amber-800 mt-0.5">
                                Catatan: {tx.special_notes}
                              </div>
                            )}
                          </td>
                          <td className="py-3.5 px-4 text-center font-bold align-top whitespace-nowrap">
                            {tx.seats_booked} Pax
                          </td>
                          <td className="py-3.5 px-4 text-right font-mono font-bold text-[#234B24] whitespace-nowrap align-top">
                            {formatRupiah(tx.amount_idr)}
                          </td>
                          <td className="py-3.5 px-4 font-mono font-semibold text-[#4A5248] whitespace-nowrap align-top">
                            {tx.payment_channel}
                          </td>
                          <td className="py-3.5 px-4 whitespace-nowrap align-top">
                            {isPaid && auditBookingCode ? (
                              <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-lg bg-[#E4E9DA] text-[#234B24] font-mono font-bold text-[10px]">
                                ✓ {auditBookingCode}
                              </span>
                            ) : (
                              <span className="text-[10px] text-[#767676]">
                                {getNormalizedTxRawStatus(tx) === 'REFUNDED'
                                  ? 'Tiket dibatalkan'
                                  : 'Menunggu lunas'}
                              </span>
                            )}
                          </td>
                          <td className="py-3.5 px-4 text-center whitespace-nowrap align-top">
                            <StatusBadge tone={badge.tone}>{badge.label}</StatusBadge>
                          </td>
                          <td className="py-3.5 px-4 text-center text-[11px] text-[#5A655A] whitespace-nowrap align-top">
                            {formatDateIndo(tx.paid_at, { withTime: true })}
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* 4. SUB-TAB: TEMPLATE BARANG BAWAAN (5 KATEGORI MASTER) */}
      {activeModuleTab === 'packing_templates' && (
        <div className="space-y-6">
          <div className="bg-white p-5 rounded-3xl border border-[#234B24]/10 shadow-sm">
            <h3 className="text-base font-extrabold text-[#234B24] flex items-center gap-2">
              <Luggage className="w-5 h-5 text-[#F26B4B]" />
              Template Rekomendasi Checklist Barang Bawaan Trip Go
            </h3>
            <p className="text-xs text-[#4A5248] mt-0.5">
              Kelola barang bawaan default per kategori destinasi WISGO untuk menyuplai tab Barang Bawaan peserta.
            </p>
          </div>

          <form
            onSubmit={handleAddPackingItem}
            className="p-5 rounded-3xl bg-[#F6F3EC] border border-[#CFD8BE] grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3 items-end"
          >
            <div>
              <label className="text-[11px] font-bold text-[#4A5248] uppercase block mb-1">
                5 Kategori Master *
              </label>
              <select
                value={newTemplateCat}
                onChange={(e) => setNewTemplateCat(e.target.value as MasterDestinationCategory)}
                className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-white border border-[#CFD8BE] text-xs font-bold text-[#234B24]"
              >
                {MASTER_DESTINATION_CATEGORIES.map((cat) => (
                  <option key={cat} value={cat}>
                    {cat}
                  </option>
                ))}
              </select>
            </div>

            <div>
              <label className="text-[11px] font-bold text-[#4A5248] uppercase block mb-1">
                Nama Barang / Perlengkapan *
              </label>
              <input
                type="text"
                value={newTemplateItem}
                onChange={(e) => setNewTemplateItem(e.target.value)}
                placeholder="Contoh: Sepatu trekking anti-selip"
                className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-white border border-[#CFD8BE] text-xs font-semibold text-[#1B1F1A]"
              />
            </div>

            <div>
              <label className="text-[11px] font-bold text-[#4A5248] uppercase block mb-1">
                Catatan Penggunaan
              </label>
              <input
                type="text"
                value={newTemplateNotes}
                onChange={(e) => setNewTemplateNotes(e.target.value)}
                placeholder="Contoh: Wajib untuk keselamatan jalur"
                className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-white border border-[#CFD8BE] text-xs text-[#1B1F1A]"
              />
            </div>

            <div className="flex items-center gap-3">
              <label className="flex items-center gap-2 text-xs font-bold text-[#234B24] cursor-pointer pb-2">
                <input
                  type="checkbox"
                  checked={newTemplateMandatory}
                  onChange={(e) => setNewTemplateMandatory(e.target.checked)}
                  className="rounded border-[#CFD8BE] accent-[#234B24]"
                />
                <span>Wajib</span>
              </label>
              <button
                type="submit"
                className="flex-1 min-h-[42px] px-4 rounded-xl bg-[#234B24] text-white text-xs font-bold hover:bg-[#1B3A1C] transition flex items-center justify-center gap-1.5 shadow-sm"
              >
                <Plus className="w-4 h-4" />
                <span>Tambah Item</span>
              </button>
            </div>
          </form>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-5">
            {MASTER_DESTINATION_CATEGORIES.map((cat) => {
              const items = packingTemplates.filter((p) => p.category_name === cat);
              return (
                <div
                  key={cat}
                  className="bg-white rounded-3xl p-5 border border-[#234B24]/10 flex flex-col justify-between"
                >
                  <div>
                    <div className="flex items-center justify-between pb-3 border-b border-[#234B24]/10">
                      <h4 className="text-sm font-extrabold text-[#234B24] flex items-center gap-2">
                        <img
                          src={getCategorySvgPath(cat)}
                          alt=""
                          className="w-4 h-4 object-contain"
                        />
                        <span>{cat}</span>
                      </h4>
                      <span className="px-2 py-0.5 rounded-full text-[10px] font-black bg-[#234B24]/10 text-[#234B24]">
                        {items.length} Item
                      </span>
                    </div>

                    <div className="mt-3.5 space-y-2">
                      {items.length === 0 ? (
                        <p className="text-xs text-[#767676] italic py-2">
                          Belum ada rekomendasi barang bawaan untuk kategori ini.
                        </p>
                      ) : (
                        items.map((item) => (
                          <div
                            key={item.id}
                            className="p-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]/70 flex items-start justify-between gap-2"
                          >
                            <div className="text-xs">
                              <div className="flex items-center gap-1.5 font-bold text-[#1B1F1A]">
                                {item.is_mandatory && (
                                  <span className="w-1.5 h-1.5 rounded-full bg-red-500 shrink-0" />
                                )}
                                <span>{item.item_name}</span>
                              </div>
                              {item.notes && (
                                <p className="text-[10px] text-[#767676] mt-0.5">{item.notes}</p>
                              )}
                            </div>
                            <button
                              type="button"
                              onClick={() => handleDeletePackingItem(item.id)}
                              className="text-red-600 hover:text-red-800 p-1"
                              title="Hapus"
                            >
                              <Trash2 className="w-3.5 h-3.5" />
                            </button>
                          </div>
                        ))
                      )}
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      )}

      {/* ==================================================================== */}
      {/* MODAL BUAT / EDIT TRIP GO (1 DESTINASI TUNGGAL AUTO-LOCK KATEGORI)   */}
      {/* ==================================================================== */}
      {isTripModalOpen && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <div className="bg-white rounded-3xl border border-[#CFD8BE] shadow-2xl w-full max-w-2xl max-h-[92vh] flex flex-col overflow-hidden">
            <div className="p-5 bg-[#234B24] text-[#F6F3EC] flex items-center justify-between">
              <div>
                <span className="text-[10px] font-bold uppercase tracking-wider text-[#A7F3D0]">
                  Trip Go • 1 Destinasi Tunggal &amp; Escrow Terlindungi
                </span>
                <h3 className="text-base font-extrabold">
                  {editingTrip ? `Edit Trip Go: ${editingTrip.title}` : 'Buat Agenda Trip Go Baru'}
                </h3>
              </div>
              <button
                type="button"
                onClick={() => setIsTripModalOpen(false)}
                className="w-8 h-8 rounded-full bg-white/10 hover:bg-white/20 flex items-center justify-center text-white"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <form onSubmit={handleSaveTripSubmit} className="p-6 overflow-y-auto space-y-4 text-xs">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="sm:col-span-2">
                  <label className="block font-bold text-[#1B1F1A] mb-1">Judul Trip Go *</label>
                  <input
                    type="text"
                    required
                    value={formTitle}
                    onChange={(e) => setFormTitle(e.target.value)}
                    placeholder="Contoh: Jelajah Geopark Lembah Harau & Sarasah Bunta"
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-semibold"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">
                    Destinasi Tunggal (1 Lokasi) *
                  </label>
                  <select
                    value={formDestId}
                    onChange={(e) => {
                      const nextId = e.target.value;
                      setFormDestId(nextId);
                      const matched = destinations.find((d) => d.id === nextId);
                      if (matched) {
                        setFormMeetingLat(matched.latitude);
                        setFormMeetingLng(matched.longitude);
                        setFormMeetingName(`Titik Kumpul Resmi ${matched.name} (Auto GMaps)`);
                        setFormMeetingAddress(`${matched.city_regency}, Sumatera Barat`);
                      }
                    }}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-bold text-[#234B24]"
                  >
                    {destinations.map((d) => (
                      <option key={d.id} value={d.id}>
                        {d.name} ({d.city_regency})
                      </option>
                    ))}
                  </select>
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1 flex items-center gap-1">
                    <Lock className="w-3 h-3 text-[#234B24]" />
                    <span>Kategori Otomatis (Terkunci)</span>
                  </label>
                  <div className="min-h-[42px] px-3.5 py-2 rounded-xl bg-[#E4E9DA]/80 border border-[#CFD8BE] flex items-center gap-2 font-extrabold text-[#234B24]">
                    <img
                      src={getCategorySvgPath(lockedTravelCategory)}
                      alt=""
                      className="w-4 h-4 object-contain"
                    />
                    <span>{lockedTravelCategory}</span>
                  </div>
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Tanggal Berangkat *</label>
                  <input
                    type="date"
                    required
                    value={formDepartureDate}
                    onChange={(e) => setFormDepartureDate(e.target.value)}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-mono"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Status Publikasi</label>
                  <select
                    value={formStatus}
                    onChange={(e) => setFormStatus(e.target.value as OpenTripStatus)}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-bold"
                  >
                    <option value="Terverifikasi">Terverifikasi</option>
                    <option value="Menunggu">Menunggu</option>
                    <option value="Ditangguhkan">Ditangguhkan</option>
                  </select>
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Tingkat Kesulitan Trip</label>
                  <select
                    value={formDifficultyLevel}
                    onChange={(e) => setFormDifficultyLevel(e.target.value)}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-semibold"
                  >
                    <option value="Mudah / Santai">Mudah / Santai</option>
                    <option value="Sedang">Sedang</option>
                    <option value="Menantang / Ekstrem">Menantang / Ekstrem</option>
                  </select>
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Kuota Peserta Tersedia *</label>
                  <input
                    type="number"
                    min={1}
                    max={60}
                    required
                    value={formAvailableSeats}
                    onChange={(e) => setFormAvailableSeats(Number(e.target.value))}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-mono font-bold"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Biaya / Orang (IDR) *</label>
                  <input
                    type="number"
                    min={0}
                    step={5000}
                    required
                    value={formCostPerPerson}
                    onChange={(e) => setFormCostPerPerson(Number(e.target.value))}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-mono font-bold"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Ketua Rombongan / Host *</label>
                  <input
                    type="text"
                    required
                    value={formLeaderName}
                    onChange={(e) => setFormLeaderName(e.target.value)}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Kontak Darurat Host (Internal Admin · Non-Publik)</label>
                  <input
                    type="tel"
                    required
                    value={formContactWa}
                    onChange={(e) => setFormContactWa(e.target.value)}
                    placeholder="62812xxxxxxxx"
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-mono"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Titik Kumpul (Meeting Point) *</label>
                  <input
                    type="text"
                    required
                    value={formMeetingName}
                    onChange={(e) => setFormMeetingName(e.target.value)}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Alamat Titik Kumpul</label>
                  <input
                    type="text"
                    value={formMeetingAddress}
                    onChange={(e) => setFormMeetingAddress(e.target.value)}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Latitude Meeting Point</label>
                  <input
                    type="number"
                    step="0.0001"
                    value={formMeetingLat}
                    onChange={(e) => setFormMeetingLat(Number(e.target.value))}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-mono"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">Longitude Meeting Point</label>
                  <input
                    type="number"
                    step="0.0001"
                    value={formMeetingLng}
                    onChange={(e) => setFormMeetingLng(Number(e.target.value))}
                    className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-mono"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">
                    Fasilitas Termasuk (1 per baris)
                  </label>
                  <textarea
                    rows={3}
                    value={formIncludesText}
                    onChange={(e) => setFormIncludesText(e.target.value)}
                    className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[#1B1F1A] mb-1">
                    Tidak Termasuk (1 per baris)
                  </label>
                  <textarea
                    rows={3}
                    value={formExcludesText}
                    onChange={(e) => setFormExcludesText(e.target.value)}
                    className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label className="block font-bold text-[#1B1F1A] mb-1">
                    Peraturan &amp; SOP Perjalanan Khusus Destinasi (1 per baris)
                  </label>
                  <textarea
                    rows={2}
                    value={formSopText}
                    onChange={(e) => setFormSopText(e.target.value)}
                    placeholder="Contoh: Wajib mematuhi barisan pemandu&#10;Bawa pulang sampah pribadi (Zero Waste)"
                    className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label className="block font-bold text-[#1B1F1A] mb-1">
                    Ketentuan Aktivitas di Luar Aplikasi
                  </label>
                  <textarea
                    rows={2}
                    value={formExternalTerms}
                    onChange={(e) => setFormExternalTerms(e.target.value)}
                    className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]"
                  />
                </div>
              </div>

              <div className="pt-3 border-t border-[#234B24]/10 flex items-center justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setIsTripModalOpen(false)}
                  className="min-h-[42px] px-4 py-2 rounded-xl bg-[#F6F3EC] text-[#4A5248] font-bold hover:bg-[#E4E9DA]"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="min-h-[42px] px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white font-bold inline-flex items-center gap-2 shadow-sm"
                >
                  <Save className="w-4 h-4 text-[#F26B4B]" />
                  <span>{editingTrip ? 'Simpan Perubahan' : 'Terbitkan Trip Go'}</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* ==================================================================== */}
      {/* MODAL DETAIL TRIP PLANNER & FORUM CHAT IN-APP (5 FITUR FE-2)         */}
      {/* ==================================================================== */}
      {selectedPlannerTrip && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm">
          <div className="bg-white rounded-3xl border border-[#CFD8BE] shadow-2xl w-full max-w-2xl max-h-[92vh] flex flex-col overflow-hidden">
            <div className="p-5 border-b border-[#234B24]/10 bg-[#F6F3EC] flex items-center justify-between">
              <div>
                <span className="text-[10px] font-black uppercase tracking-wider text-[#234B24] px-2 py-0.5 rounded bg-white border border-[#234B24]/15">
                  Rencana &amp; Persiapan Trip Go
                </span>
                <h3 className="text-base font-extrabold text-[#1B1F1A] mt-1">
                  {selectedPlannerTrip.title}
                </h3>
                <p className="text-xs text-[#4A5248]">
                  Destinasi: <strong>{selectedPlannerTrip.destination_name}</strong> •{' '}
                  {selectedPlannerTrip.travel_category}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setSelectedPlannerTrip(null)}
                className="w-8 h-8 rounded-full bg-white text-[#767676] hover:text-[#1B1F1A] hover:bg-gray-100 flex items-center justify-center"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="p-6 overflow-y-auto space-y-6 flex-1 text-xs">
              {/* 3-Step Sequential Readiness Flow (Sinkron FE-2: Jadwal -> Persiapan -> Barang Bawaan -> Finalisasi) */}
              <div className="p-4 rounded-2xl bg-[#234B24]/5 border border-[#234B24]/15 space-y-3">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="font-extrabold text-[#234B24] text-xs">
                    Alur Kesiapan Berurutan (3-Step → Finalisasi Keberangkatan)
                  </span>
                  <span className="px-2.5 py-0.5 rounded-full text-[10px] font-black bg-[#234B24] text-white">
                    {selectedPlannerTrip.is_finalized ? 'TERFINALISASI' : (selectedPlannerTrip.readiness_stage || 'persiapan').toUpperCase()}
                  </span>
                </div>
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                  {(
                    [
                      { key: 'jadwal', label: '1. Jadwal' },
                      { key: 'persiapan', label: '2. Persiapan' },
                      { key: 'barang_bawaan', label: '3. Barang Bawaan' },
                      { key: 'terfinalisasi', label: '4. Finalisasi' },
                    ] as const
                  ).map((step) => {
                    const order = ['jadwal', 'persiapan', 'barang_bawaan', 'terfinalisasi'];
                    const currentIdx = order.indexOf(selectedPlannerTrip.readiness_stage || 'persiapan');
                    const stepIdx = order.indexOf(step.key);
                    const done = stepIdx <= currentIdx;
                    return (
                      <button
                        key={step.key}
                        type="button"
                        onClick={() => handleAdvanceReadiness(selectedPlannerTrip, step.key)}
                        className={`px-2.5 py-2 rounded-xl text-[11px] font-bold border transition ${
                          done
                            ? 'bg-[#234B24] text-white border-[#234B24]'
                            : 'bg-white text-[#4A5248] border-[#CFD8BE] hover:border-[#234B24]'
                        }`}
                      >
                        {step.label}
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* Meeting Point */}
              <div className="p-4 rounded-2xl bg-[#F6F3EC] border border-[#234B24]/10 space-y-2">
                <div className="flex items-center justify-between">
                  <span className="font-extrabold text-[#234B24] flex items-center gap-1.5 text-xs">
                    <MapPin className="w-4 h-4 text-[#F26B4B]" />
                    <span>Titik Kumpul (Meeting Point) Terintegrasi</span>
                  </span>
                  <a
                    href={
                      toSafeExternalUrl(selectedPlannerTrip.meeting_point_gmaps_url) ||
                      `https://maps.google.com/?q=${selectedPlannerTrip.meeting_point_lat},${selectedPlannerTrip.meeting_point_lng}`
                    }
                    target="_blank"
                    rel="noopener noreferrer"
                    className="min-h-[28px] px-2.5 py-1 rounded-lg bg-[#0D9488] hover:bg-[#0F766E] text-white font-extrabold text-[10px] flex items-center gap-1 transition"
                  >
                    <span>Buka Google Maps</span>
                    <ExternalLink className="w-3 h-3" />
                  </a>
                </div>
                <p className="font-bold text-[#1B1F1A]">{selectedPlannerTrip.meeting_point_name}</p>
                {selectedPlannerTrip.meeting_point_address && (
                  <p className="text-[11px] text-[#4A5248]">
                    {selectedPlannerTrip.meeting_point_address}
                  </p>
                )}
                <p className="text-[10px] font-mono text-[#767676]">
                  Koordinat GPS: {selectedPlannerTrip.meeting_point_lat},{' '}
                  {selectedPlannerTrip.meeting_point_lng}
                </p>
              </div>

              {/* Includes vs Excludes */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div className="p-3.5 rounded-2xl bg-emerald-50/70 border border-emerald-200/80 space-y-2">
                  <span className="font-extrabold text-emerald-900 block text-xs">
                    Fasilitas Termasuk (Include):
                  </span>
                  <ul className="space-y-1.5 text-[11px] text-emerald-800">
                    {(selectedPlannerTrip.includes || []).map((inc, i) => (
                      <li key={i} className="flex items-start gap-1.5">
                        <span className="font-black text-emerald-700">✓</span>
                        <span>{inc}</span>
                      </li>
                    ))}
                  </ul>
                </div>
                <div className="p-3.5 rounded-2xl bg-rose-50/70 border border-rose-200/80 space-y-2">
                  <span className="font-extrabold text-rose-900 block text-xs">
                    Tidak Termasuk (Exclude):
                  </span>
                  <ul className="space-y-1.5 text-[11px] text-rose-800">
                    {(selectedPlannerTrip.excludes || []).map((exc, i) => (
                      <li key={i} className="flex items-start gap-1.5">
                        <span className="font-black text-rose-600">✕</span>
                        <span>{exc}</span>
                      </li>
                    ))}
                  </ul>
                </div>
              </div>

              {/* SOP Perjalanan Khusus Destinasi */}
              {(selectedPlannerTrip.sop_rules && selectedPlannerTrip.sop_rules.length > 0) && (
                <div className="p-3.5 rounded-2xl bg-amber-50/70 border border-amber-200 space-y-2">
                  <span className="font-extrabold text-amber-950 block text-xs">
                    Peraturan &amp; SOP Perjalanan Khusus Destinasi:
                  </span>
                  <ul className="space-y-1 text-[11px] text-amber-900 list-disc pl-4">
                    {selectedPlannerTrip.sop_rules.map((rule, i) => (
                      <li key={i}>{rule}</li>
                    ))}
                  </ul>
                </div>
              )}

              {/* 1. Jadwal & Rundown Perjalanan (Tab 1 Mobile) */}
              <div className="space-y-2.5">
                <h4 className="text-xs font-black uppercase tracking-wider text-[#234B24] flex items-center gap-1.5">
                  <Clock className="w-4 h-4 text-[#1E9E5A]" />
                  1. Jadwal &amp; Rundown Perjalanan
                </h4>
                <div className="space-y-2">
                  {(selectedPlannerTrip.trip_planner?.itinerary || []).map((iti, i) => (
                    <div
                      key={i}
                      className="p-3 rounded-xl bg-gray-50 border border-gray-200 flex items-start gap-3"
                    >
                      <span className="px-2 py-0.5 rounded bg-gray-200 font-mono text-[10px] font-bold text-[#234B24] shrink-0">
                        Hari {iti.day} · {iti.time}
                      </span>
                      <p className="text-xs font-semibold text-[#1B1F1A]">{iti.activity}</p>
                    </div>
                  ))}
                </div>
              </div>

              {/* 2. Checklist Barang Bawaan Peserta (Tab 2 Mobile) */}
              <div className="space-y-2.5">
                <h4 className="text-xs font-black uppercase tracking-wider text-[#234B24] flex items-center gap-1.5">
                  <Luggage className="w-4 h-4 text-amber-600" />
                  2. Checklist Barang Bawaan Peserta
                </h4>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-1.5">
                  {(selectedPlannerTrip.trip_planner?.packing_checklist || []).map((item, i) => (
                    <div
                      key={i}
                      className="p-2 rounded-lg bg-amber-50/70 border border-amber-200 flex items-center gap-2"
                    >
                      <span className="w-1.5 h-1.5 rounded-full bg-amber-600 shrink-0" />
                      <span className="font-medium text-[#1B1F1A]">{item}</span>
                    </div>
                  ))}
                </div>
              </div>

              {/* 3. Persiapan Penyelenggara (Tab 3 Mobile — Info-Only untuk Peserta) */}
              <div className="space-y-2.5">
                <h4 className="text-xs font-black uppercase tracking-wider text-[#234B24] flex items-center gap-1.5">
                  <ListChecks className="w-4 h-4 text-[#F26B4B]" />
                  3. Persiapan Penyelenggara
                </h4>
                <div className="space-y-1.5">
                  {(selectedPlannerTrip.trip_planner?.checklist || []).map((chk, i) => (
                    <div key={i} className="flex items-center gap-2 p-2.5 rounded-xl bg-[#F6F3EC]">
                      <CheckCircle2 className="w-4 h-4 text-[#1E9E5A] shrink-0" />
                      <span className="font-semibold text-[#1B1F1A]">{chk}</span>
                    </div>
                  ))}
                </div>
              </div>

              {/* 4B. Roster Peserta Terkonfirmasi & Kontak Darurat (Sinkron BE-2 000024) */}
              {(() => {
                const rosterFromTrip = Array.isArray(selectedPlannerTrip.participant_roster)
                  ? selectedPlannerTrip.participant_roster
                  : [];
                const fallbackFromTx = transactions
                  .filter(
                    (tx) => tx.trip_id === selectedPlannerTrip.id && tx.status === 'BERHASIL'
                  )
                  .map((tx) => ({
                    id: tx.id,
                    name: tx.participant_name,
                    phone_number: tx.participant_phone,
                    booking_code: tx.transaction_code,
                    qr_ticket_code: tx.eticket_code,
                    seat_count: tx.seats_booked,
                    payment_method: tx.payment_channel,
                    total_paid: tx.amount_idr,
                    emergency_contact: tx.emergency_contact,
                    special_notes: tx.special_notes,
                  }));
                const roster = rosterFromTrip.length > 0 ? rosterFromTrip : fallbackFromTx;
                return (
                  <div className="space-y-2.5 p-4 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE]">
                    <div className="flex items-center justify-between gap-2 flex-wrap">
                      <h4 className="text-xs font-black uppercase tracking-wider text-[#234B24] flex items-center gap-1.5">
                        <Users className="w-4 h-4 text-[#234B24]" />
                        Roster Peserta Lunas &amp; Kontak Darurat ({roster.length} Pendaftar)
                      </h4>
                      <div className="flex items-center gap-1.5">
                        <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-white border border-[#CFD8BE] text-[#234B24] font-mono">
                          Escrow: {formatRupiah(selectedPlannerTrip.escrow_amount_idr ?? 0)}
                        </span>
                        <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-[#1E9E5A]/15 text-[#166534]">
                          {roster.length > 0 ? 'Chat Terbuka' : 'Belum Ada Peserta'}
                        </span>
                      </div>
                    </div>
                    {roster.length === 0 ? (
                      <p className="text-[11px] text-[#5A655A] italic">
                        Belum ada peserta terkonfirmasi lunas pada paket Trip Go ini.
                      </p>
                    ) : (
                      <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                        {roster.map((p) => (
                          <div
                            key={p.id}
                            className="p-3 rounded-xl bg-white border border-[#CFD8BE] space-y-1.5 text-[11px]"
                          >
                            <div className="flex items-start justify-between gap-2">
                              <div className="min-w-0">
                                <div className="font-extrabold text-[#1B1F1A] truncate">
                                  {p.name}
                                </div>
                                {p.phone_number && (
                                  <div className="text-[10px] font-mono text-[#5A655A]">
                                    {p.phone_number}
                                  </div>
                                )}
                              </div>
                              <span className="px-2 py-0.5 rounded-full text-[9px] font-black bg-[#E4E9DA] text-[#234B24] shrink-0">
                                {selectedPlannerTrip.is_finalized ? 'Siap Berangkat' : 'Terdaftar'}
                              </span>
                            </div>
                            <div className="text-[10px] font-mono text-[#234B24] flex flex-wrap items-center gap-x-2 gap-y-0.5">
                              <span>{p.booking_code || '-'}</span>
                              <span>·</span>
                              <span>{p.seat_count} kursi</span>
                              <span>·</span>
                              <span>
                                {formatRupiah(p.total_paid)} ({p.payment_method})
                              </span>
                            </div>
                            {p.emergency_contact && (
                              <div className="px-2 py-1 rounded-lg bg-[#F6F3EC] text-[10px] text-[#1B1F1A]">
                                <strong className="text-[#234B24]">Kontak Darurat:</strong>{' '}
                                {p.emergency_contact}
                              </div>
                            )}
                            {p.special_notes && (
                              <div className="px-2 py-1 rounded-lg bg-amber-50 border border-amber-200/70 text-[10px] text-amber-900">
                                <strong>Catatan Khusus:</strong> {p.special_notes}
                              </div>
                            )}
                          </div>
                        ))}
                      </div>
                    )}
                  </div>
                );
              })()}

              {/* 5. Forum Chat In-App — Mode Audit Read-Only (Sinkron BE b8b449c: Host & Peserta Lunas, Retensi 90 Hari) */}
              <div className="space-y-3 p-4 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE]">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <h4 className="text-xs font-black uppercase tracking-wider text-[#234B24] flex items-center gap-1.5">
                    <MessageSquare className="w-4 h-4 text-[#234B24]" />
                    5. Audit Forum Chat Grup (Read-Only · Host &amp; Peserta Lunas)
                  </h4>
                  <div className="flex items-center gap-1.5">
                    <span
                      className={`px-2 py-0.5 rounded-full text-[10px] font-bold ${
                        chatSyncedBackend
                          ? 'bg-emerald-100 text-emerald-800'
                          : 'bg-amber-100 text-amber-800'
                      }`}
                    >
                      {chatSyncedBackend ? 'Live BE (90 Hari)' : 'Cache Lokal (90 Hari)'}
                    </span>
                    <button
                      type="button"
                      disabled={purgingChat}
                      onClick={() => void handlePurgeExpiredChats()}
                      className="px-2.5 py-1 rounded-lg bg-white border border-[#CFD8BE] hover:bg-[#E4E9DA] text-[10px] font-bold text-[#234B24] inline-flex items-center gap-1"
                    >
                      <RefreshCw className={`w-3 h-3 ${purgingChat ? 'animate-spin' : ''}`} />
                      <span>Purge &gt;90 Hari</span>
                    </button>
                  </div>
                </div>

                <div className="p-2.5 rounded-xl bg-white border border-[#234B24]/15 text-[11px] text-[#4A5248] flex items-center gap-2">
                  <Lock className="w-3.5 h-3.5 text-[#234B24] shrink-0" />
                  <span>
                    <strong>Mode Pemantauan &amp; Audit Sengketa:</strong> Sesuai aturan Backend (<code>PAID_PARTICIPANTS_AND_HOST_ONLY</code>), pengirim chat hanya <strong>Host</strong> dan <strong>Peserta Lunas</strong>. Pesan otomatis terhapus setelah <strong>90 hari</strong>.
                  </span>
                </div>

                <div className="space-y-2 max-h-56 overflow-y-auto pr-1">
                  {chatLoading ? (
                    <p className="text-[11px] text-[#767676] italic">Memuat riwayat percakapan...</p>
                  ) : liveChatMessages.length === 0 ? (
                    <p className="text-[11px] text-[#767676] italic">
                      Belum ada percakapan di ruang grup Trip Go ini.
                    </p>
                  ) : (
                    liveChatMessages.map((msg) => (
                      <div
                        key={msg.id}
                        className={`p-3 rounded-xl border ${msg.is_pinned_notice
                            ? 'bg-amber-50 border-amber-300'
                            : msg.sender_role === 'Host'
                              ? 'bg-white border-[#234B24]/20'
                              : 'bg-white/80 border-[#CFD8BE]'
                          }`}
                      >
                        <div className="flex items-center justify-between gap-2">
                          <div className="flex items-center gap-1.5">
                            <strong className="text-[#1B1F1A]">{msg.sender_name}</strong>
                            <span
                              className={`px-1.5 py-0.5 rounded text-[9px] font-black uppercase ${msg.sender_role === 'Host'
                                  ? 'bg-[#234B24] text-white'
                                  : 'bg-[#E4E9DA] text-[#234B24]'
                                }`}
                            >
                              {msg.sender_role}
                            </span>
                            {msg.is_pinned_notice && (
                              <span className="inline-flex items-center gap-0.5 text-[9px] font-black text-amber-800 bg-amber-200/80 px-1.5 py-0.5 rounded">
                                <Pin className="w-2.5 h-2.5" />
                                Pengumuman
                              </span>
                            )}
                          </div>
                          <span className="text-[10px] font-mono text-[#767676]">
                            {new Date(msg.timestamp).toLocaleTimeString('id-ID', {
                              hour: '2-digit',
                              minute: '2-digit',
                            })}
                          </span>
                        </div>
                        <p className="text-[11px] text-[#1B1F1A] mt-1 leading-relaxed">
                          {msg.message}
                        </p>
                      </div>
                    ))
                  )}
                </div>
              </div>

              {/* 6. SOP & Ketentuan */}
              {selectedPlannerTrip.offline_rules && selectedPlannerTrip.offline_rules.length > 0 && (
                <div className="p-3.5 rounded-2xl bg-amber-50/70 border border-amber-200/80 space-y-2">
                  <span className="font-extrabold text-amber-900 block text-xs">
                    SOP Keamanan &amp; Adat Aktivitas Lapangan:
                  </span>
                  <div className="space-y-1.5">
                    {selectedPlannerTrip.offline_rules.map((rule, i) => (
                      <div key={i} className="text-[11px] text-amber-950">
                        <strong>• {rule.title}:</strong> {rule.ruleDescription}
                      </div>
                    ))}
                  </div>
                </div>
              )}
            </div>

            <div className="p-4 border-t border-[#234B24]/10 bg-[#F6F3EC] flex items-center justify-end">
              <button
                type="button"
                onClick={() => setSelectedPlannerTrip(null)}
                className="px-5 py-2 rounded-xl bg-[#234B24] text-white text-xs font-bold hover:bg-[#1B3A1C]"
              >
                Tutup Pratinjau
              </button>
            </div>
          </div>
        </div>
      )}

      {/* MODAL VERIFIKASI KYC PENYELENGGARA (2-KOLOM TERSTRUKTUR + 3 SLOT BERKAS JELAS) */}
      {selectedOrganizerFor7Points && (() => {
        const org = selectedOrganizerFor7Points;
        const docItems: Array<{
          key: 'ktp' | 'sk' | 'cert';
          stepLabel: string;
          shortTitle: string;
          fullTitle: string;
          requirement: string;
          url?: string;
        }> = [
          {
            key: 'ktp',
            stepLabel: 'Berkas 1 · Wajib',
            shortTitle: 'e-KTP Asli',
            fullTitle: 'Dokumen e-KTP Dukcapil (≤250 KB)',
            requirement: 'Wajib diunggah seluruh penyelenggara Trip Go',
            url: org.doc_ktp_url,
          },
          {
            key: 'sk',
            stepLabel: 'Berkas 2 · Legalitas',
            shortTitle: 'SK Pokdarwis',
            fullTitle: 'SK Pokdarwis / Rekomendasi Nagari',
            requirement: 'Bukti naungan resmi komunitas atau asosiasi lokal',
            url: org.doc_sk_pokdarwis_url,
          },
          {
            key: 'cert',
            stepLabel: 'Berkas 3 · Kompetensi',
            shortTitle: 'Sertifikat HPI/BNSP',
            fullTitle: 'Sertifikat Pemandu HPI / BNSP / BST',
            requirement: 'Wajib untuk jalur berat (hard) & wisata bahari',
            url: org.doc_guide_cert_url,
          },
        ];
        const activeDoc = docItems.find((d) => d.key === kycPreviewDoc) || docItems[0];
        const uploadedDocsCount = docItems.filter((d) => Boolean(d.url)).length;
        const missingDocNames = docItems.filter((d) => !d.url).map((d) => d.shortTitle);

        const publicCriteria = [
          {
            no: 1,
            title: 'Lisensi Kepemanduan HPI / Pokdarwis',
            value: org.license_number || 'Belum ada nomor lisensi terverifikasi',
          },
          {
            no: 2,
            title: 'Sertifikasi Kompetensi & P3K BNSP',
            value: org.special_competency || 'Belum melampirkan sertifikasi kompetensi',
          },
          {
            no: 3,
            title: 'Rating & Rekam Jejak Trip Go Selesai',
            value: `Rating ${org.rating || 4.95} ★ · ${org.completed_trips || 0} Perjalanan Selesai`,
          },
          {
            no: 4,
            title: 'Media Sosial & Jam Terbang Lapangan',
            value: `${org.social_media || '-'} · ${org.experience_years || '-'}`,
          },
          {
            no: 5,
            title: 'Perlindungan Rekening Penampung (Escrow)',
            value:
              org.escrow_protection_note ||
              'Dana peserta ditahan di Rekening Escrow WISGO dan diteruskan setelah perjalanan tuntas tanpa insiden.',
          },
        ];

        return (
          <ModalShell
            isOpen={true}
            onClose={() => setSelectedOrganizerFor7Points(null)}
            headerTone="forest"
            maxWidthClass="max-w-4xl"
            title={org.name}
            subtitle={`${org.agency_name} · Kontak Internal: +${org.phone_number}`}
            badge={
              <>
                <StatusBadge
                  tone={
                    org.status === 'Terverifikasi'
                      ? 'success'
                      : org.status === 'Menunggu'
                        ? 'warning'
                        : 'danger'
                  }
                >
                  {org.status}
                </StatusBadge>
                <span className="text-[10px] font-bold uppercase tracking-wider text-white/80">
                  Pemeriksaan Berkas KYC ({uploadedDocsCount}/3 Dokumen)
                </span>
              </>
            }
            footer={
              <div className="w-full flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                {org.status === 'Menunggu' ? (
                  <input
                    type="text"
                    value={kycRejectionNote}
                    onChange={(e) => setKycRejectionNote(e.target.value)}
                    placeholder="Catatan penolakan atau permintaan kelengkapan berkas (opsional)..."
                    className="flex-1 min-h-[38px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs text-[#1B1F1A]"
                  />
                ) : (
                  <span className="text-xs text-[#4A5248]">
                    Status saat ini: <strong className="text-[#1B1F1A]">{org.status}</strong> ·{' '}
                    {uploadedDocsCount}/3 berkas terunggah
                  </span>
                )}
                <div className="flex items-center justify-end gap-2 shrink-0">
                  <button
                    type="button"
                    onClick={() => setSelectedOrganizerFor7Points(null)}
                    className="px-4 py-2 rounded-xl bg-[#F6F3EC] hover:bg-[#234B24]/10 text-[#1B1F1A] text-xs font-bold transition whitespace-nowrap"
                  >
                    Tutup
                  </button>
                  {org.status !== 'Ditolak' && (
                    <button
                      type="button"
                      onClick={() => {
                        handleUpdateOrganizerStatus(org.id, 'Ditolak', kycRejectionNote);
                        setSelectedOrganizerFor7Points(null);
                      }}
                      className="px-4 py-2 rounded-xl bg-red-600 hover:bg-red-700 text-white text-xs font-bold transition whitespace-nowrap"
                    >
                      Tolak
                    </button>
                  )}
                  {org.status !== 'Terverifikasi' && (
                    <button
                      type="button"
                      onClick={() => {
                        handleUpdateOrganizerStatus(org.id, 'Terverifikasi');
                        setSelectedOrganizerFor7Points(null);
                      }}
                      className="px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold transition whitespace-nowrap shadow-xs"
                    >
                      Setujui Penyelenggara
                    </button>
                  )}
                </div>
              </div>
            }
          >
            <div className="grid grid-cols-1 lg:grid-cols-12 gap-5 text-xs items-start">
              {/* KOLOM KIRI: PEMERIKSA 3 BERKAS LEGALITAS (SEJAJAR & TIDAK AMBIGU) */}
              <section className="lg:col-span-7 bg-white rounded-2xl p-4 sm:p-5 border border-[#234B24]/12 space-y-4">
                <div className="flex items-center justify-between gap-2 flex-wrap border-b border-[#234B24]/8 pb-3">
                  <div>
                    <span className="text-[10px] font-extrabold uppercase tracking-wider text-amber-800 block">
                      Seksi 1 · Rahasia Internal Admin
                    </span>
                    <h4 className="text-sm font-extrabold text-[#1B1F1A]">
                      Berkas Legalitas Penyelenggara
                    </h4>
                  </div>
                  <StatusBadge tone={uploadedDocsCount === 3 ? 'success' : 'warning'}>
                    {uploadedDocsCount}/3 Berkas Terunggah
                  </StatusBadge>
                </div>

                {/* 3 Kartu Pemilih Berkas — Selalu Tampil Ketiganya */}
                <div className="grid grid-cols-3 gap-2" role="tablist" aria-label="Pilih berkas legalitas">
                  {docItems.map((doc) => {
                    const isSelected = kycPreviewDoc === doc.key;
                    const hasFile = Boolean(doc.url);
                    return (
                      <button
                        key={doc.key}
                        type="button"
                        role="tab"
                        aria-selected={isSelected}
                        onClick={() => {
                          setKycPreviewDoc(doc.key);
                          setKycImgError(false);
                        }}
                        className={`p-2.5 rounded-xl border text-left transition space-y-1 ${
                          isSelected
                            ? 'bg-[#234B24] text-white border-[#234B24] shadow-xs'
                            : 'bg-[#F6F3EC] text-[#1B1F1A] border-[#CFD8BE] hover:border-[#234B24]/40'
                        }`}
                      >
                        <div className="flex items-center justify-between gap-1">
                          <span
                            className={`text-[9px] font-bold uppercase tracking-wide ${
                              isSelected ? 'text-white/75' : 'text-[#4A5248]'
                            }`}
                          >
                            {doc.stepLabel.split(' · ')[0]}
                          </span>
                          <span
                            className={`px-1.5 py-0.5 rounded text-[9px] font-extrabold ${
                              hasFile
                                ? isSelected
                                  ? 'bg-white/20 text-white'
                                  : 'bg-[#1E9E5A]/15 text-[#166534]'
                                : isSelected
                                  ? 'bg-amber-400/25 text-amber-100'
                                  : 'bg-amber-100 text-amber-800'
                            }`}
                          >
                            {hasFile ? 'Ada' : 'Kosong'}
                          </span>
                        </div>
                        <div className="font-extrabold text-[11px] truncate">{doc.shortTitle}</div>
                      </button>
                    );
                  })}
                </div>

                {/* Header Metadata Berkas Aktif + Tombol Buka Penuh */}
                <div className="flex items-center justify-between gap-3 px-3.5 py-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE]">
                  <div className="min-w-0">
                    <div className="font-bold text-[#1B1F1A] truncate">{activeDoc.fullTitle}</div>
                    <div className="text-[11px] text-[#4A5248] truncate">{activeDoc.requirement}</div>
                  </div>
                  {activeDoc.url ? (
                    <button
                      type="button"
                      onClick={() => {
                        void fetchProtectedKycImageBlobUrl(activeDoc.url).then((resolved) => {
                          const targetUrl = toSafeExternalUrl(resolved || activeDoc.url, {
                            allowBlob: true,
                            allowRelative: true,
                          });
                          if (targetUrl) {
                            window.open(targetUrl, '_blank', 'noopener,noreferrer');
                          }
                        });
                      }}
                      className="px-2.5 py-1.5 rounded-lg bg-white hover:bg-[#234B24]/5 border border-[#234B24]/20 text-[#234B24] text-[11px] font-bold inline-flex items-center gap-1 shrink-0 transition"
                    >
                      <ExternalLink className="w-3 h-3" />
                      <span>Buka Penuh</span>
                    </button>
                  ) : (
                    <span className="px-2.5 py-1 rounded-lg bg-amber-100 text-amber-800 text-[10px] font-bold shrink-0">
                      Belum Diunggah
                    </span>
                  )}
                </div>

                {/* Kanvas Pratinjau Visual Dokumen (Mendukung Berkas KYC Terenkripsi BE-2) */}
                <div className="rounded-2xl overflow-hidden border border-[#234B24]/15 bg-[#F6F3EC]/60 h-[260px] sm:h-[300px] flex items-center justify-center">
                  {activeDoc.url && !kycImgError ? (
                    <ProtectedKycPreview
                      url={activeDoc.url}
                      alt={activeDoc.fullTitle}
                      onError={() => setKycImgError(true)}
                      className="w-full h-full object-contain bg-white p-2"
                    />
                  ) : (
                    <div className="p-6 text-center space-y-2 max-w-xs">
                      <div className="w-11 h-11 rounded-2xl bg-white border border-[#CFD8BE] flex items-center justify-center mx-auto">
                        <FileText className="w-5 h-5 text-[#4A5248]" />
                      </div>
                      <p className="text-xs font-extrabold text-[#1B1F1A]">{activeDoc.fullTitle}</p>
                      <p className="text-[11px] text-[#4A5248] leading-relaxed">
                        {activeDoc.url
                          ? 'Pratinjau gambar tidak dapat dimuat langsung di browser. Gunakan tombol "Buka Penuh" di atas untuk memeriksa berkas asli.'
                          : 'Penyelenggara belum mengunggah berkas ini. Admin dapat meminta kelengkapan sebelum menyetujui.'}
                      </p>
                    </div>
                  )}
                </div>

                {/* Catatan Pemeriksaan / Kelengkapan KYC */}
                {org.notes && (
                  <div className="p-3 rounded-xl bg-[#F6F3EC]/70 border border-[#CFD8BE] flex items-start gap-2.5">
                    <AlertCircle className="w-4 h-4 text-[#234B24] shrink-0 mt-0.5" />
                    <div className="min-w-0">
                      <span className="text-[10px] font-extrabold uppercase tracking-wider text-[#234B24] block">
                        Catatan Pemeriksaan Berkas
                      </span>
                      <p className="text-[11px] text-[#4A5248] mt-0.5 leading-relaxed">
                        {org.notes}
                      </p>
                    </div>
                  </div>
                )}
              </section>

              {/* KOLOM KANAN: RINGKASAN KELAYAKAN INTERNAL + 5 PROFIL PUBLIK */}
              <div className="lg:col-span-5 space-y-4">
                {/* Ringkasan Status Validasi (Jujur sesuai status sebenarnya) */}
                <section className="bg-white rounded-2xl p-4 border border-[#234B24]/12 space-y-3">
                  <div className="flex items-center justify-between gap-2 border-b border-[#234B24]/8 pb-2.5">
                    <h4 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24]">
                      Ringkasan Kelayakan KYC
                    </h4>
                    <span className="text-[10px] font-bold text-[#4A5248]">
                      Khusus Admin
                    </span>
                  </div>

                  <div className="space-y-2">
                    <div className="p-2.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/10 flex items-start gap-2.5">
                      {org.doc_ktp_url && org.status === 'Terverifikasi' ? (
                        <CheckCircle2 className="w-4 h-4 text-[#1E9E5A] shrink-0 mt-0.5" />
                      ) : (
                        <Clock className="w-4 h-4 text-amber-600 shrink-0 mt-0.5" />
                      )}
                      <div className="min-w-0">
                        <strong className="text-[#1B1F1A] block">Identitas e-KTP</strong>
                        <span className="text-[11px] text-[#4A5248] block">
                          {org.doc_ktp_url
                            ? org.status === 'Terverifikasi'
                              ? org.ktp_status || 'e-KTP terverifikasi admin'
                              : 'Berkas e-KTP terunggah — menunggu verifikasi admin'
                            : 'Berkas e-KTP belum diunggah'}
                        </span>
                      </div>
                    </div>

                    <div className="p-2.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/10 flex items-start gap-2.5">
                      {missingDocNames.length === 0 ? (
                        <CheckCircle2 className="w-4 h-4 text-[#1E9E5A] shrink-0 mt-0.5" />
                      ) : (
                        <AlertCircle className="w-4 h-4 text-amber-600 shrink-0 mt-0.5" />
                      )}
                      <div className="min-w-0">
                        <strong className="text-[#1B1F1A] block">Kelengkapan Lampiran</strong>
                        <span className="text-[11px] text-[#4A5248] block">
                          {missingDocNames.length === 0
                            ? 'Semua berkas (e-KTP, SK, Sertifikat) telah diunggah.'
                            : `Belum melampirkan: ${missingDocNames.join(' & ')}.`}
                        </span>
                      </div>
                    </div>
                  </div>
                </section>

                {/* SEKSI 2: 5 INFORMASI PROFIL PUBLIK */}
                <section className="bg-white rounded-2xl p-4 border border-[#234B24]/12 space-y-2.5">
                  <div className="flex items-center justify-between gap-2 border-b border-[#234B24]/8 pb-2.5">
                    <div>
                      <span className="text-[10px] font-extrabold uppercase tracking-wider text-[#234B24] block">
                        Seksi 2 · Profil Publik Wisatawan
                      </span>
                      <h4 className="text-xs font-extrabold text-[#1B1F1A]">
                        5 Informasi Profil Penyelenggara
                      </h4>
                    </div>
                    <StatusBadge tone="brand">5 Poin</StatusBadge>
                  </div>

                  <ol className="divide-y divide-[#234B24]/8">
                    {publicCriteria.map((item) => (
                      <li key={item.no} className="py-2 flex items-start gap-2.5">
                        <span className="w-5 h-5 rounded-full bg-[#234B24]/10 text-[#234B24] text-[10px] font-extrabold flex items-center justify-center shrink-0 mt-0.5">
                          {item.no}
                        </span>
                        <div className="min-w-0">
                          <strong className="text-[#1B1F1A] text-[11px] block">{item.title}</strong>
                          <span className="text-[#4A5248] text-[11px] leading-snug block mt-0.5">
                            {item.value}
                          </span>
                        </div>
                      </li>
                    ))}
                  </ol>
                </section>
              </div>
            </div>
          </ModalShell>
        );
      })()}

      {/* MODAL VERIFIKASI PENGAJUAN OPEN TRIP BARU (WIZARD 3-LANGKAH PENYELENGGARA origin/dev 5ca362c) */}
      {reviewingTrip && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <div className="bg-white rounded-3xl border border-[#CFD8BE] shadow-2xl w-full max-w-xl max-h-[92vh] flex flex-col overflow-hidden">
            <div className="p-5 border-b border-[#234B24]/10 bg-[#234B24] text-white flex items-center justify-between">
              <div>
                <span className="text-[10px] font-black uppercase tracking-wider px-2 py-0.5 rounded bg-[#F26B4B] text-white">
                  Verifikasi Admin · Wizard 3-Langkah Penyelenggara
                </span>
                <h3 className="text-base font-extrabold mt-1">{reviewingTrip.title}</h3>
                <p className="text-xs text-[#E4E9DA]">
                  Destinasi: <strong>{reviewingTrip.destination_name}</strong> ·{' '}
                  {reviewingTrip.is_hard_track ? 'Jalur Berat (Hard — Wajib Lisensi)' : 'Jalur Umum'}
                </p>
              </div>
              <button
                type="button"
                onClick={() => setReviewingTrip(null)}
                className="w-8 h-8 rounded-full bg-white/15 hover:bg-white/25 text-white flex items-center justify-center"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="p-6 overflow-y-auto space-y-4 flex-1 text-xs bg-[#F6F3EC]">
              {/* Langkah 1: Data Diri */}
              <div className="p-4 rounded-2xl bg-white border border-[#CFD8BE] space-y-1">
                <span className="text-[10px] font-black uppercase text-[#234B24]">
                  Langkah 1 · Data Diri Penyelenggara
                </span>
                <div className="font-extrabold text-sm text-[#1B1F1A]">
                  {reviewingTrip.trip_leader_name}
                </div>
                <div className="text-[#4A5248] flex flex-wrap gap-3">
                  <span>Kontak Internal: +{reviewingTrip.contact_wa}</span>
                  <span>Instagram: <strong>{reviewingTrip.organizer_instagram || '-'}</strong></span>
                </div>
              </div>

              {/* Langkah 2: Upload e-KTP (<=250KB) — Verifikasi wajah dihapus sesuai Frontend-2 */}
              <div className="p-4 rounded-2xl bg-white border border-[#CFD8BE] space-y-3">
                <div className="flex items-center justify-between gap-3">
                  <div className="space-y-0.5">
                    <span className="text-[10px] font-black uppercase text-[#234B24] block">
                      Langkah 2 · Upload e-KTP Penyelenggara (≤250 KB)
                    </span>
                    <span className="font-bold text-[#1B1F1A] block">
                      {reviewingTrip.organizer_ktp_uploaded
                        ? reviewingTrip.organizer_ktp_size_kb
                          ? `Dokumen e-KTP terunggah (${reviewingTrip.organizer_ktp_size_kb} KB)`
                          : 'Dokumen e-KTP terunggah di server privat'
                        : 'Belum mengunggah dokumen e-KTP'}
                    </span>
                  </div>
                  <span
                    className={`px-2.5 py-1 rounded-full text-[10px] font-black shrink-0 ${
                      reviewingTrip.organizer_ktp_uploaded
                        ? 'bg-emerald-100 text-emerald-800'
                        : 'bg-red-100 text-red-700'
                    }`}
                  >
                    {reviewingTrip.organizer_ktp_uploaded ? '✓ e-KTP Valid' : '✕ Belum'}
                  </span>
                </div>
                {reviewingTrip.organizer_ktp_url && (
                  <div className="rounded-xl overflow-hidden border border-[#234B24]/15 bg-[#F6F3EC] min-h-[120px] flex items-center justify-center">
                    <ProtectedKycPreview
                      url={reviewingTrip.organizer_ktp_url}
                      alt={`e-KTP ${reviewingTrip.trip_leader_name}`}
                      className="w-full max-h-56 object-contain bg-white"
                    />
                  </div>
                )}
              </div>

              {/* Langkah 3: Lisensi Hard / Pengalaman Umum */}
              <div className="p-4 rounded-2xl bg-white border border-[#CFD8BE] space-y-2">
                <span className="text-[10px] font-black uppercase text-[#234B24] block">
                  Langkah 3 · {reviewingTrip.is_hard_track ? 'Lisensi Pemandu Jalur Hard (Wajib)' : 'Pengalaman Penyelenggara (Tempat Umum)'}
                </span>
                {reviewingTrip.is_hard_track && (
                  <p className="font-bold text-[#1B1F1A]">
                    No. Lisensi: {reviewingTrip.organizer_license_number || 'Belum diisi'}
                  </p>
                )}
                <p className="text-[#4A5248]">
                  Pengalaman: <strong>{reviewingTrip.organizer_experience || '-'}</strong>
                </p>
                {reviewingTrip.organizer_license_photo_url && (
                  <div className="rounded-xl overflow-hidden border border-[#234B24]/15 bg-[#F6F3EC] min-h-[120px] flex items-center justify-center">
                    <ProtectedKycPreview
                      url={reviewingTrip.organizer_license_photo_url}
                      alt={`Lisensi Pemandu ${reviewingTrip.trip_leader_name}`}
                      className="w-full max-h-56 object-contain bg-white"
                    />
                  </div>
                )}
              </div>

              {/* Include / Exclude & SOP */}
              <div className="p-4 rounded-2xl bg-white border border-[#CFD8BE] space-y-2">
                <span className="text-[10px] font-black uppercase text-[#234B24] block">
                  Ringkasan Include, Exclude &amp; SOP Perjalanan
                </span>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2 text-[11px]">
                  <div>
                    <strong className="text-emerald-800">Include ({reviewingTrip.includes.length}):</strong>
                    <ul className="list-disc pl-4 text-[#4A5248] mt-0.5">
                      {reviewingTrip.includes.slice(0, 3).map((x, i) => (
                        <li key={i}>{x}</li>
                      ))}
                    </ul>
                  </div>
                  <div>
                    <strong className="text-rose-800">Exclude ({reviewingTrip.excludes.length}):</strong>
                    <ul className="list-disc pl-4 text-[#4A5248] mt-0.5">
                      {reviewingTrip.excludes.slice(0, 3).map((x, i) => (
                        <li key={i}>{x}</li>
                      ))}
                    </ul>
                  </div>
                </div>
                {reviewingTrip.sop_rules && reviewingTrip.sop_rules.length > 0 && (
                  <div className="pt-2 border-t border-[#E4E9DA] text-[11px]">
                    <strong className="text-amber-900">SOP Khusus Destinasi:</strong>
                    <ul className="list-disc pl-4 text-[#4A5248] mt-0.5">
                      {reviewingTrip.sop_rules.map((r, i) => (
                        <li key={i}>{r}</li>
                      ))}
                    </ul>
                  </div>
                )}
              </div>

              <div>
                <label className="block font-bold text-[#1B1F1A] mb-1">
                  Catatan / Alasan Penolakan (wajib diisi jika menolak)
                </label>
                <textarea
                  rows={2}
                  value={rejectionReason}
                  onChange={(e) => setRejectionReason(e.target.value)}
                  placeholder="Contoh: Nomor lisensi pemandu jalur hard belum terbaca jelas..."
                  className="w-full p-3 rounded-xl bg-white border border-[#CFD8BE] text-xs"
                />
              </div>
            </div>

            <div className="p-4 border-t border-[#CFD8BE] bg-white flex flex-wrap items-center justify-end gap-2">
              <button
                type="button"
                disabled={isVerifying}
                onClick={() => void handleVerifyTripSubmission('rejected')}
                className="min-h-[40px] px-4 py-2 rounded-xl bg-red-50 hover:bg-red-100 text-red-700 border border-red-200 text-xs font-bold disabled:opacity-60"
              >
                {isVerifying ? 'Memproses...' : 'Tolak Pengajuan'}
              </button>
              <button
                type="button"
                disabled={isVerifying}
                onClick={() => void handleVerifyTripSubmission('approved')}
                className="min-h-[40px] px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold disabled:opacity-60"
              >
                {isVerifying ? 'Memproses...' : 'Setujui & Aktifkan Manajemen Penyelenggara'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
