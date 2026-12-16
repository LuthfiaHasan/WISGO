import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  AlertCircle,
  Award,
  Camera,
  CheckCheck,
  CheckCircle2,
  Compass,
  Edit3,
  FileCheck,
  HeartHandshake,
  Loader2,
  MapPin,
  Plus,
  RefreshCw,
  Search,
  Share2,
  Shield,
  Sliders,
  Sparkles,
  Stamp,
  Trash2,
  Trophy,
  Upload,
  Users,
  X,
} from 'lucide-react';
import {
  AdminIconicSpotInput,
  AdventurerLevelConfig,
  Challenge,
  Destination,
  JejakHistoryItem,
  JejakWisgoSource,
  PassportSpotConfig,
  PostingShareTemplate,
  UpdateAdventurerLevelPayload,
  UpsertChallengePayload,
  UserChallengeReward,
  UserProfileExperience,
} from '../types/contract';
import { TabCountBadge } from '../components/ui/StatusBadge';
import { ModalShell } from '../components/ui/ModalShell';
import { wisgoConfirm } from '../components/ui/WisgoDialogHost';
import { optimizeImageFile } from '../utils/imageOptimizer';
import {
  approveChallengeClaim,
  createChallenge,
  deleteChallenge,
  extractApiErrorMessage,
  fetchAdminProfiles,
  fetchAdventurerLevels,
  fetchChallengeClaims,
  fetchChallenges,
  fetchPassportSpots,
  fetchShareTemplates,
  updateAdventurerLevel,
  updateChallenge,
  updatePassportIconicSpots,
  updateShareTemplate,
  verifyUserXP,
} from '../services/api';
import { MASTER_DESTINATION_CATEGORIES } from '../data/mockDestinations';

interface ChallengePageProps {
  destinations: Destination[];
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

const SOURCE_LABELS: Record<JejakWisgoSource, { label: string; color: string }> = {
  GPS_CHECKIN: { label: 'Check-in GPS', color: 'bg-emerald-100 text-emerald-800' },
  CHALLENGE_REWARD: { label: 'Hadiah Tantangan', color: 'bg-purple-100 text-purple-800' },
  ADMIN_VERIFY: { label: 'Verifikasi Admin', color: 'bg-indigo-100 text-indigo-800' },
  TRIP_GO: { label: 'Trip Go', color: 'bg-blue-100 text-blue-800' },
  TICKET_SCAN: { label: 'Scan Tiket QR', color: 'bg-amber-100 text-amber-800' },
};

// 4 Preset Foto Destinasi Asli Sumatera Barat (Sinkron 1:1 dengan FE-2 profile_achievement_share_sheet.dart)
const SUMBAR_SHARE_PRESET_PHOTOS = [
  {
    id: 'lembah_anai',
    label: 'Lembah Anai',
    src: '/assets/scenery/activity_lembah_anai.jpg',
  },
  {
    id: 'pagaruyung',
    label: 'Istano Basa Pagaruyung',
    src: '/assets/scenery/activity_pagaruyung.jpg',
  },
  {
    id: 'kelok9',
    label: 'Kelok 9',
    src: '/assets/scenery/activity_kelok9.jpg',
  },
  {
    id: 'pariangan',
    label: 'Nagari Pariangan',
    src: '/assets/scenery/activity_pariangan.jpg',
  },
] as const;

// 3 Tingkatan Tier Kontributor WISGO (Sinkron 1:1 dengan FE-2 gamification_model.dart commit 9786560)
const CONTRIBUTOR_TIERS_3 = [
  {
    tier: 1,
    name: 'Kontributor Pemula',
    rangeLabel: '0 – 2 Kontribusi',
    badgeColor: '#234B24',
    description:
      'Baru mulai berkontribusi mengusulkan lokasi, foto destinasi, atau info kondisi lapangan.',
  },
  {
    tier: 2,
    name: 'Kontributor Aktif',
    rangeLabel: '3 – 7 Kontribusi',
    badgeColor: '#2563EB',
    description:
      'Rutin memperkaya foto per destinasi, usulan hidden gem, dan laporan lapangan terverifikasi.',
  },
  {
    tier: 3,
    name: 'Kontributor Utama',
    rangeLabel: '8+ Kontribusi',
    badgeColor: '#D97706',
    description:
      'Kontributor terpercaya & kurator utama rekomendasi wisata Sumatera Barat.',
  },
] as const;

function getContributorMetrics(user: UserProfileExperience | null) {
  const proposedCount = Math.max(0, Number(user?.approved_proposals ?? 0) || 0);
  const reviewAndReportCount = Math.max(0, Number(user?.review_report_count ?? 0) || 0);
  const hostedTripsCount = Math.max(
    0,
    Number(user?.hosted_trips_count ?? (user?.total_trips ? Math.min(user.total_trips, 1) : 0)) || 0
  );
  const totalContrib = proposedCount + reviewAndReportCount + hostedTripsCount;
  const tierLabel =
    user?.contributor_tier ||
    (totalContrib >= 8
      ? 'Kontributor Utama'
      : totalContrib >= 3
      ? 'Kontributor Aktif'
      : 'Kontributor Pemula');
  return {
    proposedCount,
    reviewAndReportCount,
    hostedTripsCount,
    totalContrib,
    tierLabel,
  };
}

function getSpotId(spot: PassportSpotConfig): string {
  return spot.id || spot.destination_id || '';
}

function getSpotName(spot: PassportSpotConfig): string {
  return spot.name || spot.destination_title || '';
}

function getSpotCode(spot: PassportSpotConfig): string {
  return spot.code || spot.qr_placard_code || spot.id;
}

function getSpotRegion(spot: PassportSpotConfig): string {
  return spot.regency || spot.region || '-';
}

function matchesGpsSpot(item: JejakHistoryItem, spot: PassportSpotConfig): boolean {
  if (item.source !== 'GPS_CHECKIN') return false;
  const spotId = getSpotId(spot).toLowerCase();
  const spotName = getSpotName(spot).toLowerCase();
  const itemDestId = (item.destination_id || '').trim().toLowerCase();
  const itemDestName = (item.destination_name || '').trim().toLowerCase();
  return (
    (itemDestId !== '' && (itemDestId === spotId || itemDestId === (spot.destination_id || '').toLowerCase())) ||
    (itemDestName !== '' && itemDestName === spotName)
  );
}

function resolveChallengeSpotIds(ch: Challenge, spots: PassportSpotConfig[]): string[] {
  const byId = new Map<string, string>();
  const byName = new Map<string, string>();
  spots.forEach((spot) => {
    const id = getSpotId(spot);
    const name = getSpotName(spot);
    if (id) byId.set(id.toLowerCase(), id);
    if (name) byName.set(name.toLowerCase(), id);
  });

  const resolved: string[] = [];
  const pushUnique = (raw: string) => {
    const key = raw.trim().toLowerCase();
    const matched = byId.get(key) || byName.get(key);
    if (matched && !resolved.includes(matched)) {
      resolved.push(matched);
    }
  };

  (ch.target_destination_ids || []).forEach(pushUnique);
  (ch.target_destinations || []).forEach(pushUnique);
  return resolved;
}

export const ChallengePage: React.FC<ChallengePageProps> = ({
  destinations,
  showToast,
}) => {
  const [activeTab, setActiveTab] = useState<'checkin' | 'levels' | 'profiles' | 'templates'>(
    'checkin'
  );
  const [checkinSubView, setCheckinSubView] = useState<'challenges' | 'claims'>('challenges');

  // Live API Data States
  const [challenges, setChallenges] = useState<Challenge[]>([]);
  const [claims, setClaims] = useState<UserChallengeReward[]>([]);
  const [passportSpots, setPassportSpots] = useState<PassportSpotConfig[]>([]);
  const [adventurerLevels, setAdventurerLevels] = useState<AdventurerLevelConfig[]>([]);
  const [userProfiles, setUserProfiles] = useState<UserProfileExperience[]>([]);
  const [postingTemplates, setPostingTemplates] = useState<PostingShareTemplate[]>([]);

  // Global Loading & Error States
  const [isLoading, setIsLoading] = useState(true);
  const [isRefreshing, setIsRefreshing] = useState(false);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);
  const [actionSuccess, setActionSuccess] = useState<string | null>(null);

  // Tab 1: Challenge Modal Form & Actions
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [editingChallenge, setEditingChallenge] = useState<Challenge | null>(null);
  const [formTitle, setFormTitle] = useState('');
  const [formTagline, setFormTagline] = useState('Kumpulkan Stempel Paspor Digital Minang!');
  const [formDescription, setFormDescription] = useState('');
  const [formCategory, setFormCategory] = useState<string>('Alam & Geopark');
  const [formRewardType, setFormRewardType] = useState<string>('Sertifikat & XP');
  const [formReward, setFormReward] = useState('');
  const [formRewardPoints, setFormRewardPoints] = useState<number>(300);
  const [formTargetCount, setFormTargetCount] = useState<number>(1);
  const [formDuration, setFormDuration] = useState<number>(60);
  const [formSelectedSpotIds, setFormSelectedSpotIds] = useState<string[]>([]);
  const [challengeModalError, setChallengeModalError] = useState<string | null>(null);
  const [isSavingChallenge, setIsSavingChallenge] = useState(false);
  const [busyChallengeId, setBusyChallengeId] = useState<string | null>(null);

  // Tab 1: Claim Filters & Reward Modal
  const [searchTerm, setSearchTerm] = useState('');
  const [claimStatusFilter, setClaimStatusFilter] = useState<
    'ALL' | 'DALAM_PROGRES' | 'SIAP_KLAIM' | 'HADIAH_TERKIRIM'
  >('ALL');
  const [selectedClaimForReward, setSelectedClaimForReward] =
    useState<UserChallengeReward | null>(null);
  const [rewardNotesInput, setRewardNotesInput] = useState('');
  const [claimModalError, setClaimModalError] = useState<string | null>(null);
  const [isApprovingClaim, setIsApprovingClaim] = useState(false);

  // Tab 2: 5 Levels (Single Auto-Cascading Editor) & 10 Iconic Spots State
  const [selectedPassportUserId, setSelectedPassportUserId] = useState<string>('');
  const [isLevelEditorOpen, setIsLevelEditorOpen] = useState(false);
  const [levelXpStepInput, setLevelXpStepInput] = useState<number>(300);
  const [levelTripStepInput, setLevelTripStepInput] = useState<number>(1);
  const [levelModalError, setLevelModalError] = useState<string | null>(null);
  const [isSavingLevel, setIsSavingLevel] = useState(false);

  const [editingSpot, setEditingSpot] = useState<PassportSpotConfig | null>(null);
  const [spotFormBadgeName, setSpotFormBadgeName] = useState('');
  const [spotFormSortOrder, setSpotFormSortOrder] = useState(1);
  const [spotModalError, setSpotModalError] = useState<string | null>(null);
  const [isSavingSpot, setIsSavingSpot] = useState(false);

  // Tab 3: Jejak WISGO Profiles & Manual Verify XP (+Penjelajah & +Kontributor)
  const [profileSearchTerm, setProfileSearchTerm] = useState('');
  const [profileRoleFilter, setProfileRoleFilter] = useState<'ALL' | 'PENJELAJAH' | 'KONTRIBUTOR'>(
    'ALL'
  );
  const [sourceFilter, setSourceFilter] = useState<'ALL' | JejakWisgoSource>('ALL');
  const [selectedUserForDetail, setSelectedUserForDetail] =
    useState<UserProfileExperience | null>(null);
  const [verifySpotChoice, setVerifySpotChoice] = useState<string>('');
  const [verifyCustomDestName, setVerifyCustomDestName] = useState<string>('');
  const [verifyXpDelta, setVerifyXpDelta] = useState<number>(100);
  const [verifyBadgeTitle, setVerifyBadgeTitle] = useState<string>('');
  const [verifyNotes, setVerifyNotes] = useState<string>('');
  const [verifyXpError, setVerifyXpError] = useState<string | null>(null);
  const [isVerifyingXp, setIsVerifyingXp] = useState(false);

  // Tab 4: Jejak WISGO Share Templates (Photo-Based +Penjelajah & +Kontributor)
  const [selectedTemplate, setSelectedTemplate] = useState<PostingShareTemplate | null>(null);
  const [templateName, setTemplateName] = useState('');
  const [templateWatermark, setTemplateWatermark] = useState('');
  const [templateQrUrl, setTemplateQrUrl] = useState('');
  const [templateBannerUrl, setTemplateBannerUrl] = useState('');
  const [templateBadgePlaceholder, setTemplateBadgePlaceholder] = useState('');
  const [previewUserId, setPreviewUserId] = useState<string>('');
  const [sharePreviewRole, setSharePreviewRole] = useState<'penjelajah' | 'kontributor'>(
    'penjelajah'
  );
  const [selectedPresetPhotoIdx, setSelectedPresetPhotoIdx] = useState<number>(0);
  const [customPreviewPhotoUrl, setCustomPreviewPhotoUrl] = useState<string>('');
  const [templateError, setTemplateError] = useState<string | null>(null);
  const [isSavingTemplate, setIsSavingTemplate] = useState(false);

  const syncTemplateForm = useCallback((tpl: PostingShareTemplate) => {
    setSelectedTemplate(tpl);
    setTemplateName(tpl.template_name || '');
    setTemplateWatermark(tpl.watermark_text || '');
    setTemplateQrUrl(tpl.qr_download_url || '');
    setTemplateBannerUrl(tpl.background_banner_url || '');
    setTemplateBadgePlaceholder(tpl.badge_placeholder_text || '');
    setTemplateError(null);
  }, []);

  const loadAllData = useCallback(
    async (isManualRefresh = false) => {
      if (isManualRefresh) {
        setIsRefreshing(true);
      } else {
        setIsLoading(true);
      }
      setLoadError(null);

      try {
        const [
          challengeList,
          claimList,
          spotList,
          levelList,
          profileList,
          templateList,
        ] = await Promise.all([
          fetchChallenges(),
          fetchChallengeClaims(),
          fetchPassportSpots(),
          fetchAdventurerLevels(),
          fetchAdminProfiles(),
          fetchShareTemplates(),
        ]);

        setChallenges(challengeList);
        setClaims(claimList);
        setPassportSpots(spotList);
        setAdventurerLevels(levelList);
        setUserProfiles(profileList);
        setPostingTemplates(templateList);

        setSelectedPassportUserId((prev) =>
          prev && profileList.some((p) => p.user_id === prev)
            ? prev
            : profileList[0]?.user_id || ''
        );

        setPreviewUserId((prev) =>
          prev && profileList.some((p) => p.id === prev) ? prev : profileList[0]?.id || ''
        );

        setSelectedUserForDetail((prev) =>
          prev ? profileList.find((p) => p.user_id === prev.user_id) || prev : null
        );

        if (templateList.length > 0) {
          const preferredDefault =
            templateList.find((t) => t.preview_mode === 'full_card') || templateList[0];
          setSelectedTemplate((prev) => {
            const matched = prev
              ? templateList.find((t) => t.id === prev.id) || preferredDefault
              : preferredDefault;
            setTemplateName(matched.template_name || '');
            setTemplateWatermark(matched.watermark_text || '');
            setTemplateQrUrl(matched.qr_download_url || '');
            setTemplateBannerUrl(matched.background_banner_url || '');
            setTemplateBadgePlaceholder(matched.badge_placeholder_text || '');
            return matched;
          });
        } else {
          setSelectedTemplate(null);
        }
      } catch (err) {
        const message = extractApiErrorMessage(
          err,
          'Gagal memuat data gamifikasi & paspor digital dari server.'
        );
        setLoadError(message);
        if (isManualRefresh) {
          showToast(message, 'error');
        }
      } finally {
        setIsLoading(false);
        setIsRefreshing(false);
      }
    },
    [showToast]
  );

  useEffect(() => {
    void loadAllData(false);
  }, [loadAllData]);

  const getLevelBadgeSvg = (level: number) => {
    switch (level) {
      case 1:
        return '/assets/synced/badge_level_1_beginner.svg';
      case 2:
        return '/assets/synced/badge_level_2_explorer.svg';
      case 3:
        return '/assets/synced/badge_level_3_adventurer.svg';
      case 4:
        return '/assets/synced/badge_level_4_trailblazer.svg';
      case 5:
      default:
        return '/assets/synced/badge_level_5_wanderer.svg';
    }
  };

  // Tab 1 Handlers
  const handleOpenCreateModal = () => {
    setEditingChallenge(null);
    setFormTitle('');
    setFormTagline('Kumpulkan Stempel Paspor Digital Minang!');
    setFormDescription('');
    setFormCategory('Alam & Geopark');
    setFormRewardType('Sertifikat & XP');
    setFormReward('');
    setFormRewardPoints(350);
    setFormDuration(60);
    setFormSelectedSpotIds([]);
    setFormTargetCount(1);
    setChallengeModalError(null);
    setIsModalOpen(true);
  };

  const handleOpenEditModal = (ch: Challenge) => {
    const matchedIds = resolveChallengeSpotIds(ch, passportSpots);
    setEditingChallenge(ch);
    setFormTitle(ch.title);
    setFormTagline(ch.checkin_tagline || '');
    setFormDescription(ch.description || '');
    setFormCategory(ch.category || 'Alam & Geopark');
    setFormRewardType(ch.reward_type || 'Sertifikat & XP');
    setFormReward(ch.reward_title);
    setFormRewardPoints(ch.reward_points || 300);
    setFormDuration(ch.duration_days ?? 60);
    setFormSelectedSpotIds(matchedIds);
    setFormTargetCount(ch.target_destination_count || Math.max(1, matchedIds.length));
    setChallengeModalError(null);
    setIsModalOpen(true);
  };

  const handleToggleTargetSpot = (spotId: string, checked: boolean) => {
    setFormSelectedSpotIds((prev) => {
      const next = checked
        ? prev.includes(spotId)
          ? prev
          : [...prev, spotId]
        : prev.filter((id) => id !== spotId);
      setFormTargetCount(Math.max(1, next.length));
      return next;
    });
    setChallengeModalError(null);
  };

  const handleSaveChallenge = async (e: React.FormEvent) => {
    e.preventDefault();
    setChallengeModalError(null);
    setActionError(null);

    if (!formTitle.trim() || !formReward.trim()) {
      setChallengeModalError('Judul tantangan dan detail hadiah wajib diisi.');
      return;
    }

    const selectedSpots = passportSpots.filter((spot) =>
      formSelectedSpotIds.includes(getSpotId(spot))
    );
    if (selectedSpots.length === 0) {
      setChallengeModalError(
        'Pilih minimal 1 destinasi dari 10 Spot Paspor Digital Minang.'
      );
      return;
    }

    const targetIds = selectedSpots.map(getSpotId);
    const targetNames = selectedSpots.map(getSpotName);
    const parsedTargetCount = Number(formTargetCount) || targetIds.length;
    if (parsedTargetCount < 1 || parsedTargetCount > targetIds.length) {
      setChallengeModalError(
        `Target destinasi harus berada di antara 1 sampai ${targetIds.length} (sesuai spot terpilih).`
      );
      return;
    }

    const payload: UpsertChallengePayload = {
      title: formTitle.trim(),
      checkin_tagline: formTagline.trim(),
      category: formCategory,
      description: formDescription.trim(),
      target_destination_count: parsedTargetCount,
      target_destination_ids: targetIds,
      target_destinations: targetNames,
      reward_title: formReward.trim(),
      reward_type: formRewardType,
      reward_points: Math.max(0, Number(formRewardPoints) || 0),
      duration_days: Math.max(0, Number(formDuration) || 0),
      is_active: editingChallenge ? editingChallenge.is_active : true,
    };

    setIsSavingChallenge(true);
    try {
      if (editingChallenge) {
        await updateChallenge(editingChallenge.id, payload);
      } else {
        await createChallenge(payload);
      }
      const refreshed = await fetchChallenges();
      setChallenges(refreshed);
      setIsModalOpen(false);
      const msg = editingChallenge
        ? 'Tantangan berhasil diperbarui di database.'
        : 'Tantangan baru berhasil dibuat.';
      setActionSuccess(msg);
      showToast(msg, 'success');
    } catch (err) {
      const msg = extractApiErrorMessage(err, 'Gagal menyimpan tantangan.');
      setChallengeModalError(msg);
      showToast(msg, 'error');
    } finally {
      setIsSavingChallenge(false);
    }
  };

  const handleToggleActive = async (ch: Challenge) => {
    setActionError(null);
    setBusyChallengeId(ch.id);
    try {
      const matchedSpots = passportSpots.filter((spot) =>
        resolveChallengeSpotIds(ch, passportSpots).includes(getSpotId(spot))
      );
      const targetIds =
        matchedSpots.length > 0
          ? matchedSpots.map(getSpotId)
          : ch.target_destination_ids || [];
      const targetNames =
        matchedSpots.length > 0
          ? matchedSpots.map(getSpotName)
          : ch.target_destinations || [];

      const payload: UpsertChallengePayload = {
        title: ch.title,
        checkin_tagline: ch.checkin_tagline || '',
        category: ch.category || 'Alam & Geopark',
        description: ch.description || '',
        target_destination_count: Math.min(
          Math.max(1, ch.target_destination_count || targetIds.length || 1),
          Math.max(1, targetIds.length)
        ),
        target_destination_ids: targetIds,
        target_destinations: targetNames,
        reward_title: ch.reward_title,
        reward_type: ch.reward_type || 'Sertifikat & XP',
        reward_points: ch.reward_points || 0,
        duration_days: ch.duration_days ?? 60,
        is_active: !ch.is_active,
      };

      await updateChallenge(ch.id, payload);
      const refreshed = await fetchChallenges();
      setChallenges(refreshed);
      showToast(`Status tantangan "${ch.title}" diperbarui.`, 'info');
    } catch (err) {
      const msg = extractApiErrorMessage(err, 'Gagal mengubah status tantangan.');
      setActionError(msg);
      showToast(msg, 'error');
    } finally {
      setBusyChallengeId(null);
    }
  };

  const handleDeleteChallenge = async (ch: Challenge) => {
    const confirmed = await wisgoConfirm({
      title: 'Hapus Tantangan Wisata',
      message: `Hapus tantangan "${ch.title}" secara permanen dari program Challenge WISGO?`,
      confirmLabel: 'Ya, Hapus Permanen',
      tone: 'danger',
    });
    if (!confirmed) return;
    setActionError(null);
    setBusyChallengeId(ch.id);
    try {
      await deleteChallenge(ch.id);
      const refreshed = await fetchChallenges();
      setChallenges(refreshed);
      const msg = `Tantangan "${ch.title}" berhasil dihapus.`;
      setActionSuccess(msg);
      showToast(msg, 'info');
    } catch (err) {
      const msg = extractApiErrorMessage(err, 'Gagal menghapus tantangan.');
      setActionError(msg);
      showToast(msg, 'error');
    } finally {
      setBusyChallengeId(null);
    }
  };

  const handleConfirmSendReward = async () => {
    if (!selectedClaimForReward) return;
    setClaimModalError(null);
    setActionError(null);
    setIsApprovingClaim(true);

    const isCert = (selectedClaimForReward.jenis_reward || '').toLowerCase().includes('sertifikat');
    const isVoucher = (selectedClaimForReward.jenis_reward || '').toLowerCase().includes('voucher');
    const notes =
      rewardNotesInput.trim() ||
      (isCert
        ? 'E-Sertifikat Gubernur & hadiah diterbitkan resmi oleh Dinas Pariwisata Sumbar.'
        : isVoucher
          ? 'Kode voucher UMKM & hadiah resmi diterbitkan oleh Dinas Pariwisata Sumbar.'
          : 'Hadiah lencana & XP dikonfirmasi resmi oleh Dinas Pariwisata Sumbar.');

    try {
      await approveChallengeClaim(selectedClaimForReward.id, notes);
      const [freshClaims, freshChallenges, freshProfiles] = await Promise.all([
        fetchChallengeClaims(),
        fetchChallenges(),
        fetchAdminProfiles(),
      ]);
      setClaims(freshClaims);
      setChallenges(freshChallenges);
      setUserProfiles(freshProfiles);

      const msg = isCert
        ? `E-Sertifikat & Hadiah untuk ${selectedClaimForReward.tourist_name} berhasil diterbitkan!`
        : isVoucher
          ? `Kode Voucher & Hadiah untuk ${selectedClaimForReward.tourist_name} berhasil dikirim!`
          : `Hadiah Lencana & XP untuk ${selectedClaimForReward.tourist_name} berhasil dikonfirmasi!`;
      setActionSuccess(msg);
      showToast(msg, 'success');
      setSelectedClaimForReward(null);
      setRewardNotesInput('');
    } catch (err) {
      const msg = extractApiErrorMessage(err, 'Gagal menerbitkan hadiah klaim tantangan.');
      setClaimModalError(msg);
      showToast(msg, 'error');
    } finally {
      setIsApprovingClaim(false);
    }
  };

  // Tab 2 Handlers (Single Auto-Cascading 5 Levels & 10 Iconic Spots)
  const previewScaledLevels = useMemo(() => {
    const safeXpStep = Number.isFinite(levelXpStepInput) && levelXpStepInput >= 2 ? Math.round(levelXpStepInput) : 20;
    const safeTripStep = Number.isFinite(levelTripStepInput) && levelTripStepInput >= 1 ? Math.round(levelTripStepInput) : 1;
    const sorted = [...adventurerLevels].sort((a, b) => a.level - b.level);
    return sorted.map((lvl) => {
      const idx = Math.max(0, lvl.level - 1);
      const minXp = idx === 0 ? 0 : idx * safeXpStep + 1;
      const maxXp = (idx + 1) * safeXpStep;
      const minTrips = (idx + 1) * safeTripStep;
      return {
        ...lvl,
        min_xp: minXp,
        max_xp: maxXp,
        min_trips: minTrips,
        min_contributions: minTrips,
      };
    });
  }, [adventurerLevels, levelXpStepInput, levelTripStepInput]);

  const handleOpenUnifiedLevelEditor = () => {
    const level1 = adventurerLevels.find((l) => l.level === 1) || adventurerLevels[0];
    setLevelXpStepInput(level1 && level1.max_xp >= 2 ? level1.max_xp : 300);
    setLevelTripStepInput(level1 && level1.min_trips >= 1 ? level1.min_trips : 1);
    setLevelModalError(null);
    setIsLevelEditorOpen(true);
  };

  const handleSaveAllLevelsAuto = async (e: React.FormEvent) => {
    e.preventDefault();
    setLevelModalError(null);
    setActionError(null);

    const xpStep = Math.round(Number(levelXpStepInput));
    const tripStep = Math.round(Number(levelTripStepInput));
    if (!Number.isFinite(xpStep) || xpStep < 2) {
      setLevelModalError('Rentang XP per level minimal 2 XP (contoh: 20, 50, 100, atau 300).');
      return;
    }
    if (!Number.isFinite(tripStep) || tripStep < 1) {
      setLevelModalError('Kelipatan Min. Trip & Kontribusi per level minimal 1.');
      return;
    }

    setIsSavingLevel(true);
    try {
      await Promise.all(
        previewScaledLevels.map((lvl) => {
          const payload: UpdateAdventurerLevelPayload = {
            name: lvl.name,
            title: lvl.title,
            min_trips: lvl.min_trips,
            min_checkpoints: lvl.min_contributions ?? lvl.min_trips,
            min_xp: lvl.min_xp,
            max_xp: lvl.max_xp,
            badge_color: lvl.badge_color,
            badge_icon: lvl.badge_icon,
            perk_description: lvl.perk_description,
          };
          return updateAdventurerLevel(lvl.level, payload);
        })
      );

      const [freshLevels, freshProfiles] = await Promise.all([
        fetchAdventurerLevels(),
        fetchAdminProfiles(),
      ]);
      setAdventurerLevels(freshLevels);
      setUserProfiles(freshProfiles);

      const msg = `Seluruh 5 level otomatis diperbarui (kelipatan ${xpStep} XP: 0–${xpStep}, ${xpStep + 1}–${xpStep * 2}, ..., ${xpStep * 4 + 1}+ XP).`;
      setActionSuccess(msg);
      showToast(msg, 'success');
      setIsLevelEditorOpen(false);
    } catch (err) {
      const msg = extractApiErrorMessage(err, 'Gagal menyimpan pengaturan otomatis 5 level.');
      setLevelModalError(msg);
      showToast(msg, 'error');
    } finally {
      setIsSavingLevel(false);
    }
  };

  const handleOpenEditSpot = (spot: PassportSpotConfig, currentOrder: number) => {
    setEditingSpot(spot);
    setSpotFormBadgeName(spot.badge_name || '');
    setSpotFormSortOrder(currentOrder);
    setSpotModalError(null);
  };

  const handleSaveSpot = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingSpot) return;
    setSpotModalError(null);
    setActionError(null);

    const trimmedBadge = spotFormBadgeName.trim();
    if (!trimmedBadge) {
      setSpotModalError('Nama lencana (badge_name) wajib diisi.');
      return;
    }

    const editingId = getSpotId(editingSpot);
    const otherSpots = passportSpots.filter((s) => getSpotId(s) !== editingId);
    const targetIdx = Math.min(
      Math.max(0, (Number(spotFormSortOrder) || 1) - 1),
      otherSpots.length
    );

    const reordered: PassportSpotConfig[] = [
      ...otherSpots.slice(0, targetIdx),
      { ...editingSpot, badge_name: trimmedBadge },
      ...otherSpots.slice(targetIdx),
    ];

    const payload: AdminIconicSpotInput[] = reordered.map((spot, idx) => ({
      destination_id: getSpotId(spot),
      badge_name: spot.badge_name,
      sort_order: idx + 1,
    }));

    setIsSavingSpot(true);
    try {
      const updatedSpots = await updatePassportIconicSpots(payload);
      setPassportSpots(updatedSpots);
      const msg = `Lencana & urutan spot "${getSpotName(editingSpot)}" berhasil diperbarui.`;
      setActionSuccess(msg);
      showToast(msg, 'success');
      setEditingSpot(null);
    } catch (err) {
      const msg = extractApiErrorMessage(err, 'Gagal memperbarui spot Paspor Digital.');
      setSpotModalError(msg);
      showToast(msg, 'error');
    } finally {
      setIsSavingSpot(false);
    }
  };

  // Tab 3 Handlers (Profile Detail & Verify XP Manual)
  const handleOpenProfileDetail = (profile: UserProfileExperience) => {
    setSelectedUserForDetail(profile);
    const firstSpot = passportSpots[0];
    setVerifySpotChoice(firstSpot ? getSpotId(firstSpot) : '__custom__');
    setVerifyCustomDestName('');
    setVerifyXpDelta(100);
    setVerifyBadgeTitle(firstSpot?.badge_name || '');
    setVerifyNotes('');
    setVerifyXpError(null);
  };

  const handleSpotChoiceChange = (value: string) => {
    setVerifySpotChoice(value);
    if (value !== '__custom__') {
      const found = passportSpots.find((s) => getSpotId(s) === value);
      if (found && !verifyBadgeTitle.trim()) {
        setVerifyBadgeTitle(found.badge_name);
      }
    }
  };

  const handleVerifyManualXP = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedUserForDetail) return;
    setVerifyXpError(null);
    setActionError(null);

    const delta = Number(verifyXpDelta);
    if (!Number.isFinite(delta) || delta < 1 || delta > 10000) {
      setVerifyXpError('Jumlah XP (xp_delta) harus berada di antara 1 hingga 10.000.');
      return;
    }

    const selectedSpot =
      verifySpotChoice !== '__custom__'
        ? passportSpots.find((s) => getSpotId(s) === verifySpotChoice)
        : undefined;
    const destinationName = selectedSpot
      ? getSpotName(selectedSpot)
      : verifyCustomDestName.trim();

    if (!destinationName) {
      setVerifyXpError('Pilih spot Paspor Digital atau masukkan nama destinasi/aktivitas.');
      return;
    }

    setIsVerifyingXp(true);
    try {
      const updatedProfile = await verifyUserXP(selectedUserForDetail.user_id, {
        destination_id: selectedSpot ? getSpotId(selectedSpot) : undefined,
        destination_name: destinationName,
        xp_delta: Math.round(delta),
        badge_title: verifyBadgeTitle.trim() || undefined,
        notes: verifyNotes.trim() || undefined,
      });

      const freshProfiles = await fetchAdminProfiles();
      setUserProfiles(freshProfiles);
      const syncedDetail =
        freshProfiles.find((p) => p.user_id === selectedUserForDetail.user_id) || updatedProfile;
      setSelectedUserForDetail(syncedDetail);

      setVerifyNotes('');
      setVerifyCustomDestName('');
      const msg = `+${Math.round(delta)} XP terverifikasi untuk ${syncedDetail.full_name} (Level ${syncedDetail.current_level} ${syncedDetail.level_name}).`;
      setActionSuccess(msg);
      showToast(msg, 'success');
    } catch (err) {
      const msg = extractApiErrorMessage(err, 'Gagal memverifikasi XP manual wisatawan.');
      setVerifyXpError(msg);
      showToast(msg, 'error');
    } finally {
      setIsVerifyingXp(false);
    }
  };

  // Tab 4 Handler (Share Templates)
  const handleSavePostingTemplate = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedTemplate) return;
    setTemplateError(null);
    setActionError(null);

    if (!templateWatermark.trim()) {
      setTemplateError('Teks watermark resmi wajib diisi.');
      return;
    }
    if (!templateQrUrl.trim()) {
      setTemplateError('URL target QR unduh aplikasi wajib diisi.');
      return;
    }

    setIsSavingTemplate(true);
    try {
      const updated = await updateShareTemplate(selectedTemplate.id, {
        template_name: templateName.trim() || selectedTemplate.template_name,
        watermark_text: templateWatermark.trim(),
        qr_download_url: templateQrUrl.trim(),
        background_banner_url: templateBannerUrl.trim(),
        badge_placeholder_text: templateBadgePlaceholder.trim(),
      });

      setPostingTemplates((prev) =>
        prev.map((item) => (item.id === updated.id ? updated : item))
      );
      syncTemplateForm(updated);
      const msg = 'Template Share Jejak WISGO & QR resmi berhasil disimpan.';
      setActionSuccess(msg);
      showToast(msg, 'success');
    } catch (err) {
      const msg = extractApiErrorMessage(err, 'Gagal memperbarui template share Jejak WISGO.');
      setTemplateError(msg);
      showToast(msg, 'error');
    } finally {
      setIsSavingTemplate(false);
    }
  };

  // Derived KPI & Filtered Metrics (No localStorage / mock fixtures)
  const totalActiveChallenges = challenges.filter((c) => c.is_active).length;
  const participantSum = challenges.reduce((sum, c) => sum + (c.participant_count || 0), 0);
  const totalParticipants = participantSum > 0 ? participantSum : userProfiles.length;
  const totalReadyToClaim = claims.filter((c) => c.status === 'SIAP_KLAIM').length;

  const totalVerifiedGpsStamps = useMemo(
    () =>
      userProfiles.reduce(
        (sum, profile) =>
          sum + profile.experience_history.filter((item) => item.source === 'GPS_CHECKIN').length,
        0
      ),
    [userProfiles]
  );

  const filteredClaims = claims.filter((clm) => {
    const q = searchTerm.trim().toLowerCase();
    const matchesSearch =
      !q ||
      (clm.tourist_name || '').toLowerCase().includes(q) ||
      (clm.tourist_phone || '').toLowerCase().includes(q) ||
      (clm.challenge_title || clm.reward || '').toLowerCase().includes(q);
    const matchesStatus = claimStatusFilter === 'ALL' || clm.status === claimStatusFilter;
    return matchesSearch && matchesStatus;
  });

  const filteredProfiles = userProfiles.filter((u) => {
    const q = profileSearchTerm.trim().toLowerCase();
    const matchesQuery =
      !q ||
      (u.full_name || '').toLowerCase().includes(q) ||
      (u.user_id || '').toLowerCase().includes(q) ||
      (u.phone_number || '').toLowerCase().includes(q) ||
      (u.email || '').toLowerCase().includes(q) ||
      (u.level_name || '').toLowerCase().includes(q);
    const matchesSource =
      sourceFilter === 'ALL' || u.experience_history.some((h) => h.source === sourceFilter);
    const contrib = getContributorMetrics(u);
    const matchesRole =
      profileRoleFilter === 'ALL' ||
      (profileRoleFilter === 'PENJELAJAH' && (u.visited_count > 0 || u.total_xp > 0)) ||
      (profileRoleFilter === 'KONTRIBUTOR' && contrib.totalContrib > 0);
    return matchesQuery && matchesSource && matchesRole;
  });

  const previewUser =
    userProfiles.find((u) => u.id === previewUserId) || userProfiles[0] || null;
  const previewContributor = useMemo(() => getContributorMetrics(previewUser), [previewUser]);
  const previewAchievementLocations = useMemo(() => {
    const fromHistory = Array.from(
      new Set(
        (previewUser?.experience_history || [])
          .map((item) => item.destination_name)
          .filter((name): name is string => Boolean(name && name.trim()))
      )
    );
    if (fromHistory.length > 0) return fromHistory.slice(0, 3);
    return sharePreviewRole === 'kontributor'
      ? ['Istano Basa Pagaruyung', 'Lembah Anai']
      : ['Jam Gadang', 'Lembah Harau', 'Nagari Pariangan'];
  }, [previewUser, sharePreviewRole]);

  const inspectedPassportUser =
    userProfiles.find((u) => u.user_id === selectedPassportUserId) || userProfiles[0] || null;

  const inspectedUserStampCount = useMemo(() => {
    if (!inspectedPassportUser) return 0;
    return passportSpots.filter((spot) =>
      inspectedPassportUser.experience_history.some((item) => matchesGpsSpot(item, spot))
    ).length;
  }, [inspectedPassportUser, passportSpots]);

  const activePresetPhoto =
    SUMBAR_SHARE_PRESET_PHOTOS[selectedPresetPhotoIdx] || SUMBAR_SHARE_PRESET_PHOTOS[0];
  const isLocalBannerUrl =
    templateBannerUrl.trim().startsWith('/') ||
    templateBannerUrl.trim().startsWith('http://') ||
    templateBannerUrl.trim().startsWith('https://') ||
    templateBannerUrl.trim().startsWith('data:image/');
  const activeBannerUrl =
    customPreviewPhotoUrl ||
    (isLocalBannerUrl ? templateBannerUrl.trim() : '') ||
    activePresetPhoto.src;
  const activeShareTagline =
    templateBadgePlaceholder.trim() &&
    !templateBadgePlaceholder.toUpperCase().includes('STIKER TIPOGRAFI')
      ? templateBadgePlaceholder.trim()
      : sharePreviewRole === 'kontributor'
        ? 'Ikut berkontribusi memetakan wisata Sumbar'
        : 'Jelajahi ranah Minang tanpa sinyal di WISGO';

  const handleCustomPreviewPhotoUpload = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const optimized = await optimizeImageFile(file, {
        maxWidth: 1600,
        maxHeight: 1600,
        quality: 0.86,
        format: 'image/webp',
      });
      setCustomPreviewPhotoUrl(optimized.dataUrl);
    } catch (err: unknown) {
      showToast(
        err instanceof Error
          ? err.message
          : 'Foto pratinjau harus berupa gambar JPG, PNG, atau WebP asli maksimal 5 MB.',
        'error'
      );
    } finally {
      e.target.value = '';
    }
  };

  return (
    <div className="space-y-6 overflow-x-hidden">
      <header className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-xl lg:text-2xl font-extrabold text-[#1B1F1A]">
            Gamifikasi, Paspor Digital &amp; Jejak WISGO
          </h1>
          <p className="text-xs text-[#4A5248] mt-0.5">
            Tantangan check-in GPS, 5 Level Petualang, Paspor Digital 10 Spot Minang, Jejak WISGO, dan stiker share resmi.
          </p>
        </div>

        <div className="flex items-center gap-2 shrink-0">
          <button
            type="button"
            disabled={isLoading || isRefreshing}
            onClick={() => void loadAllData(true)}
            className="min-h-[40px] px-3.5 rounded-xl bg-white hover:bg-[#F6F3EC] border border-[#CFD8BE] text-[#234B24] font-bold text-xs flex items-center gap-2 disabled:opacity-60"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${isRefreshing ? 'animate-spin' : ''}`} />
            <span>{isRefreshing ? 'Memuat...' : 'Muat Ulang Data'}</span>
          </button>

          {activeTab === 'checkin' && (
            <button
              type="button"
              disabled={isLoading}
              onClick={handleOpenCreateModal}
              className="min-h-[40px] px-4 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] font-bold text-xs flex items-center gap-2 shadow-xs disabled:opacity-60"
            >
              <Plus className="w-4 h-4 text-[#F26B4B]" />
              <span>Buat Tantangan</span>
            </button>
          )}
        </div>
      </header>

      {/* Load Error / Action Feedback Banners */}
      {loadError && (
        <div
          role="alert"
          className="p-4 rounded-2xl bg-red-50 border border-red-200 text-red-800 flex flex-col sm:flex-row sm:items-center justify-between gap-3"
        >
          <div className="flex items-start gap-2.5 text-xs">
            <AlertCircle className="w-4 h-4 text-red-600 shrink-0 mt-0.5" />
            <div>
              <strong className="block font-extrabold">Gagal Memuat Data Live Gamifikasi</strong>
              <span>{loadError}</span>
            </div>
          </div>
          <button
            type="button"
            onClick={() => void loadAllData(true)}
            disabled={isRefreshing}
            className="px-3.5 py-2 rounded-xl bg-red-600 hover:bg-red-700 text-white text-xs font-bold flex items-center gap-1.5 shrink-0"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${isRefreshing ? 'animate-spin' : ''}`} />
            <span>Muat Ulang Data</span>
          </button>
        </div>
      )}

      {actionError && (
        <div
          role="alert"
          className="p-3.5 rounded-2xl bg-red-50 border border-red-200 text-red-800 flex items-center justify-between gap-3 text-xs"
        >
          <div className="flex items-center gap-2">
            <AlertCircle className="w-4 h-4 text-red-600 shrink-0" />
            <span>{actionError}</span>
          </div>
          <button type="button" onClick={() => setActionError(null)} className="p-1">
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {actionSuccess && (
        <div
          role="status"
          className="p-3.5 rounded-2xl bg-emerald-50 border border-emerald-200 text-emerald-800 flex items-center justify-between gap-3 text-xs"
        >
          <div className="flex items-center gap-2">
            <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
            <span>{actionSuccess}</span>
          </div>
          <button type="button" onClick={() => setActionSuccess(null)} className="p-1">
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {/* 4 KPI */}
      <section className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        <div className="p-4 sm:p-5 rounded-2xl bg-white border border-[#234B24]/10 shadow-sm">
          <div className="flex items-center justify-between">
            <span className="text-xs text-slate-500 font-semibold">Tantangan Aktif</span>
            <Trophy className="w-4 h-4 text-[#234B24]/70" />
          </div>
          <div className="my-2 text-2xl font-bold text-[#234B24]">{totalActiveChallenges}</div>
          <p className="text-xs text-slate-500">Dari {challenges.length} misi gamifikasi</p>
        </div>

        <div className="p-4 sm:p-5 rounded-2xl bg-white border border-[#234B24]/10 shadow-sm">
          <div className="flex items-center justify-between">
            <span className="text-xs text-slate-500 font-semibold">Wisatawan Ikut Serta</span>
            <Users className="w-4 h-4 text-[#1E9E5A]" />
          </div>
          <div className="my-2 text-2xl font-bold text-[#234B24]">
            {totalParticipants.toLocaleString('id-ID')}
          </div>
          <p className="text-xs text-slate-500">
            {totalVerifiedGpsStamps} stempel GPS terverifikasi · {userProfiles.length} profil
          </p>
        </div>

        <div className="p-4 sm:p-5 rounded-2xl bg-white border border-[#234B24]/10 shadow-sm">
          <div className="flex items-center justify-between">
            <span className="text-xs text-slate-500 font-semibold">Siap Klaim Hadiah</span>
            <Sparkles className="w-4 h-4 text-[#F26B4B]" />
          </div>
          <div className="my-2 text-2xl font-bold text-[#F26B4B]">
            {totalReadyToClaim} Wisatawan
          </div>
          <p className="text-xs text-slate-500">Menunggu penerbitan Dispar Sumbar</p>
        </div>

        <div className="p-4 sm:p-5 rounded-2xl bg-white border border-[#234B24]/10 shadow-sm">
          <div className="flex items-center justify-between">
            <span className="text-xs text-slate-500 font-semibold">Paspor Digital Minang</span>
            <Stamp className="w-4 h-4 text-[#234B24]/70" />
          </div>
          <div className="my-2 text-2xl font-bold text-[#234B24]">
            {passportSpots.length} Spot Resmi
          </div>
          <p className="text-xs text-slate-500">Sinkron 10 Spot Paspor Ikonik</p>
        </div>
      </section>

      {/* 4 Sub-Tab Bar */}
      <nav
        aria-label="Tab Gamifikasi"
        className="flex overflow-x-auto no-scrollbar whitespace-nowrap shrink-0 gap-2 p-1.5 bg-white rounded-xl border border-[#234B24]/10 shadow-sm"
      >
        {(
          [
            {
              key: 'checkin',
              label: 'Check-In & Tantangan',
              icon: <img src="/assets/icons/ikon-kategori/cat_checkin.png" alt="" className="w-4 h-4 object-contain shrink-0" />,
              count: totalReadyToClaim > 0 ? `${totalReadyToClaim} Klaim` : challenges.length,
              highlight: totalReadyToClaim > 0 ? ('warning' as const) : ('none' as const),
            },
            { key: 'levels', label: '5 Level & Paspor Digital', icon: <img src="/assets/icons/ikon-kategori/cat_paspor.png" alt="" className="w-4 h-4 object-contain shrink-0" /> },
            { key: 'profiles', label: 'Jejak WISGO & Riwayat', icon: <img src="/assets/icons/ikon-kategori/cat_peta.png" alt="" className="w-4 h-4 object-contain shrink-0" /> },
            { key: 'templates', label: 'Branding Kartu Foto Share', icon: <Share2 className="w-3.5 h-3.5 text-[#F26B4B]" /> },
          ] as const
        ).map((tab) => (
          <button
            key={tab.key}
            type="button"
            onClick={() => setActiveTab(tab.key)}
            className={`h-9 px-3.5 rounded-lg text-xs font-bold transition flex items-center gap-2 shrink-0 ${activeTab === tab.key
                ? 'bg-[#234B24] text-white shadow-sm'
                : 'text-[#4A5248] hover:text-[#234B24] hover:bg-[#234B24]/5'
            }`}
          >
            {tab.icon}
            <span>{tab.label}</span>
            {'count' in tab && (
              <TabCountBadge
                count={tab.count}
                active={activeTab === tab.key}
                highlight={'highlight' in tab ? tab.highlight : 'none'}
              />
            )}
          </button>
        ))}
      </nav>

      {isLoading ? (
        <div className="bg-white rounded-2xl p-12 border border-[#234B24]/10 flex flex-col items-center justify-center gap-3 text-xs text-[#4A5248]">
          <Loader2 className="w-7 h-7 animate-spin text-[#234B24]" />
          <span className="font-bold">Memuat data live gamifikasi &amp; Paspor Digital dari server...</span>
        </div>
      ) : (
        <>
          {/* ==================================================================== */}
          {/* TAB 1: CHECK-IN & TANTANGAN                                          */}
          {/* ==================================================================== */}
          {activeTab === 'checkin' && (
            <section className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-xs space-y-6">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-[#234B24]/10">
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    onClick={() => setCheckinSubView('challenges')}
                    className={`px-4 py-1.5 rounded-lg text-xs font-extrabold ${
                      checkinSubView === 'challenges'
                        ? 'bg-[#234B24] text-white'
                        : 'bg-[#F6F3EC] text-[#4A5248]'
                    }`}
                  >
                    Program Tantangan ({challenges.length})
                  </button>
                  <button
                    type="button"
                    onClick={() => setCheckinSubView('claims')}
                    className={`px-4 py-1.5 rounded-lg text-xs font-extrabold flex items-center gap-1.5 ${
                      checkinSubView === 'claims'
                        ? 'bg-[#234B24] text-white'
                        : 'bg-[#F6F3EC] text-[#4A5248]'
                    }`}
                  >
                    <span>Klaim Hadiah &amp; Apresiasi</span>
                    {totalReadyToClaim > 0 && (
                      <span className="w-4 h-4 rounded-full bg-[#F26B4B] text-white text-[9px] flex items-center justify-center font-black">
                        {totalReadyToClaim}
                      </span>
                    )}
                  </button>
                </div>
              </div>

              {checkinSubView === 'challenges' && (
                <>
                  {challenges.length === 0 ? (
                    <div className="p-8 rounded-2xl bg-[#F6F3EC]/60 border border-dashed border-[#CFD8BE] text-center text-xs text-[#4A5248]">
                      Belum ada program tantangan di server. Klik <strong>Buat Tantangan</strong> untuk membuat tantangan baru berbasis 10 Spot Paspor Digital.
                    </div>
                  ) : (
                    <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                      {challenges.map((ch) => {
                        const isBusy = busyChallengeId === ch.id;
                        const spotLabels =
                          ch.target_destinations && ch.target_destinations.length > 0
                            ? ch.target_destinations
                            : resolveChallengeSpotIds(ch, passportSpots).map((id) => {
                                const found = passportSpots.find((s) => getSpotId(s) === id);
                                return found ? getSpotName(found) : id;
                              });

                        return (
                          <div
                            key={ch.id}
                            className="p-5 rounded-2xl bg-[#F6F3EC]/70 border border-[#CFD8BE] flex flex-col justify-between space-y-4"
                          >
                            <div className="space-y-2.5">
                              <div className="flex items-start justify-between gap-2">
                                <span className="px-2.5 py-1 rounded-md bg-[#234B24]/10 text-[#234B24] font-extrabold text-[10px] uppercase">
                                  {ch.category || 'Alam & Geopark'}
                                </span>
                                <span className="px-2 py-0.5 rounded-md bg-blue-50 text-blue-700 font-bold text-[10px]">
                                  +{ch.reward_points} XP · {ch.reward_type}
                                </span>
                              </div>

                              {ch.checkin_tagline && (
                                <div className="p-2.5 rounded-xl bg-white border border-[#CFD8BE]/80 text-[11px] font-bold text-[#234B24] flex items-center gap-2">
                                  <Sparkles className="w-3.5 h-3.5 text-[#F26B4B] shrink-0" />
                                  <span>{ch.checkin_tagline}</span>
                                </div>
                              )}

                              <h3 className="text-base font-extrabold text-[#1B1F1A]">{ch.title}</h3>
                              <p className="text-xs text-[#4A5248]">{ch.description}</p>

                              {spotLabels.length > 0 && (
                                <div className="flex flex-wrap gap-1">
                                  {spotLabels.map((name) => (
                                    <span
                                      key={name}
                                      className="px-2 py-0.5 rounded-md bg-white border border-[#CFD8BE] text-[10px] font-semibold text-[#234B24]"
                                    >
                                      {name}
                                    </span>
                                  ))}
                                </div>
                              )}

                              <div className="p-3 rounded-xl bg-[#FFEDD5]/60 border border-[#FDBA74] text-xs">
                                <span className="font-extrabold text-[#9A3412] block">
                                  Hadiah: {ch.reward_title}
                                </span>
                                <span className="text-[11px] text-[#C2410C] mt-0.5 block">
                                  Target: {ch.target_destination_count} Destinasi · Durasi:{' '}
                                  {ch.duration_days ?? 60} Hari · Peserta:{' '}
                                  {ch.participant_count ?? 0}
                                </span>
                              </div>
                            </div>

                            <div className="pt-3 border-t border-[#CFD8BE] flex items-center justify-between">
                              <button
                                type="button"
                                disabled={isBusy}
                                onClick={() => void handleToggleActive(ch)}
                                className={`px-3 py-1 rounded-full text-xs font-bold disabled:opacity-50 ${
                                  ch.is_active
                                    ? 'bg-[#1E9E5A]/15 text-[#166534]'
                                    : 'bg-gray-200 text-[#767676]'
                                }`}
                              >
                                {isBusy
                                  ? 'Memproses...'
                                  : ch.is_active
                                    ? 'Tantangan Aktif'
                                    : 'Non-Aktif'}
                              </button>

                              <div className="flex items-center gap-1.5">
                                <button
                                  type="button"
                                  disabled={isBusy}
                                  onClick={() => handleOpenEditModal(ch)}
                                  className="p-2 rounded-xl text-[#234B24] hover:bg-[#234B24]/10 disabled:opacity-50"
                                  title="Edit Tantangan"
                                >
                                  <Edit3 className="w-4 h-4" />
                                </button>
                                <button
                                  type="button"
                                  disabled={isBusy}
                                  onClick={() => void handleDeleteChallenge(ch)}
                                  className="p-2 rounded-xl text-red-600 hover:bg-red-50 disabled:opacity-50"
                                  title="Hapus Tantangan"
                                >
                                  <Trash2 className="w-4 h-4" />
                                </button>
                              </div>
                            </div>
                          </div>
                        );
                      })}
                    </div>
                  )}
                </>
              )}

              {checkinSubView === 'claims' && (
                <div className="space-y-4">
                  <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                    <div className="relative flex-1 max-w-sm">
                      <Search className="w-4 h-4 absolute left-3.5 top-3 text-[#767676]" />
                      <input
                        type="text"
                        value={searchTerm}
                        onChange={(e) => setSearchTerm(e.target.value)}
                        placeholder="Cari nama atau nomor wisatawan..."
                        className="w-full pl-9 pr-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                      />
                    </div>
                    <select
                      value={claimStatusFilter}
                      onChange={(e) =>
                        setClaimStatusFilter(
                          e.target.value as
                            | 'ALL'
                            | 'DALAM_PROGRES'
                            | 'SIAP_KLAIM'
                            | 'HADIAH_TERKIRIM'
                        )
                      }
                      className="px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                    >
                      <option value="ALL">Semua Status Klaim</option>
                      <option value="SIAP_KLAIM">Menunggu Penerbitan (SIAP_KLAIM)</option>
                      <option value="HADIAH_TERKIRIM">Hadiah Terkirim (HADIAH_TERKIRIM)</option>
                      <option value="DALAM_PROGRES">Dalam Progres (DALAM_PROGRES)</option>
                    </select>
                  </div>

                  <div className="overflow-x-auto rounded-2xl border border-[#CFD8BE]">
                    <table className="w-full text-left text-xs">
                      <thead className="bg-[#234B24] text-[#F6F3EC] font-bold">
                        <tr>
                          <th className="py-3 px-4">Wisatawan</th>
                          <th className="py-3 px-4">Tantangan</th>
                          <th className="py-3 px-4">Progress</th>
                          <th className="py-3 px-4">Reward &amp; E-Sertifikat</th>
                          <th className="py-3 px-4">Status</th>
                          <th className="py-3 px-4 text-right">Tindakan</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-[#E4E9DA]">
                        {filteredClaims.length === 0 ? (
                          <tr>
                            <td colSpan={6} className="py-8 px-4 text-center text-[#767676]">
                              Tidak ada klaim hadiah yang cocok dengan filter saat ini.
                            </td>
                          </tr>
                        ) : (
                          filteredClaims.map((clm) => (
                            <tr key={clm.id} className="hover:bg-[#F6F3EC]/50">
                              <td className="py-3 px-4">
                                <span className="font-extrabold block">{clm.tourist_name}</span>
                                <span className="text-[10px] font-mono text-[#767676]">
                                  {clm.tourist_phone || clm.user_id}
                                </span>
                              </td>
                              <td className="py-3 px-4 font-semibold">{clm.challenge_title || '-'}</td>
                              <td className="py-3 px-4 font-bold text-[#234B24]">
                                {clm.progress_count} / {clm.target_destination_count} Destinasi
                              </td>
                              <td className="py-3 px-4">
                                <div className="font-bold text-[#C2410C]">{clm.reward}</div>
                                {clm.certificate_code && (
                                  <span className="text-[10px] font-mono text-[#234B24] font-bold block">
                                    Sertifikat: {clm.certificate_code}
                                  </span>
                                )}
                                {clm.reward_notes && (
                                  <span className="text-[10px] text-[#4A5248] block">
                                    {clm.reward_notes}
                                  </span>
                                )}
                              </td>
                              <td className="py-3 px-4">
                                <span
                                  className={`px-2.5 py-1 rounded-full text-[10px] font-bold ${
                                    clm.status === 'SIAP_KLAIM'
                                      ? 'bg-[#FFEDD5] text-[#C2410C]'
                                      : clm.status === 'HADIAH_TERKIRIM'
                                        ? 'bg-[#CCFBF1] text-[#0D9488]'
                                        : 'bg-gray-100 text-[#4A5248]'
                                  }`}
                                >
                                  {clm.status}
                                </span>
                              </td>
                              <td className="py-3 px-4 text-right">
                                {clm.status === 'SIAP_KLAIM' && (
                                  <button
                                    type="button"
                                    onClick={() => {
                                      setSelectedClaimForReward(clm);
                                      setRewardNotesInput('');
                                      setClaimModalError(null);
                                    }}
                                    className="px-3 py-1.5 rounded-xl bg-[#F26B4B] hover:bg-[#D95637] text-white font-bold text-[11px]"
                                  >
                                    Terbitkan Hadiah
                                  </button>
                                )}
                              </td>
                            </tr>
                          ))
                        )}
                      </tbody>
                    </table>
                  </div>
                </div>
              )}
            </section>
          )}

          {/* ==================================================================== */}
          {/* TAB 2: 5 LEVEL PETUALANG & PASPOR DIGITAL MINANG (10 SPOT)           */}
          {/* ==================================================================== */}
          {activeTab === 'levels' && (
            <div className="space-y-6">
              <section className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-xs space-y-5">
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                  <div>
                    <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
                      <Award className="w-5 h-5 text-[#F59E0B]" />
                      <span>5 Tingkatan Level Petualang</span>
                    </h2>
                    <p className="text-xs text-[#4A5248] mt-0.5">
                      Cukup 1 kali atur rentang Level 1 — seluruh level dari Beginner sampai Wanderer otomatis menyesuaikan kelipatannya di database.
                    </p>
                  </div>
                  <button
                    type="button"
                    onClick={handleOpenUnifiedLevelEditor}
                    className="min-h-[40px] px-4 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold inline-flex items-center gap-2 self-start sm:self-auto shadow-xs shrink-0 transition"
                  >
                    <Sliders className="w-3.5 h-3.5" />
                    <span>Atur Kriteria 5 Level</span>
                  </button>
                </div>

                <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
                  {adventurerLevels.map((lvl) => (
                    <div
                      key={lvl.level}
                      className="p-5 rounded-3xl border-2 border-[#CFD8BE] bg-[#F6F3EC]/50 flex flex-col justify-between space-y-4"
                    >
                      <div className="space-y-3">
                        <div className="flex items-center justify-between">
                          <span
                            className="px-3 py-1 rounded-full text-xs font-black text-white"
                            style={{ backgroundColor: lvl.badge_color }}
                          >
                            LEVEL {lvl.level}
                          </span>
                          <img
                            src={getLevelBadgeSvg(lvl.level)}
                            alt={lvl.name}
                            className="w-12 h-14 object-contain"
                          />
                        </div>
                        <div>
                          <h3 className="text-lg font-black text-[#1B1F1A]">{lvl.name}</h3>
                          <div className="text-xs font-bold text-[#234B24]">{lvl.title}</div>
                        </div>
                        <div className="p-3 rounded-2xl bg-white border border-[#234B24]/10 text-xs space-y-1.5">
                          <div className="flex justify-between">
                            <span className="text-[#767676]">Ambang XP:</span>
                            <strong className="font-mono text-[#234B24]">
                              {lvl.level === 5 ? `${lvl.min_xp}+ XP` : `${lvl.min_xp} – ${lvl.max_xp} XP`}
                            </strong>
                          </div>
                          <div className="flex justify-between">
                            <span className="text-[#767676]">Min. Trip / Kontribusi:</span>
                            <strong className="font-mono">
                              {lvl.min_trips} Trip · {lvl.min_contributions ?? lvl.min_trips} Kontribusi
                            </strong>
                          </div>
                        </div>
                        <div className="p-3 rounded-xl bg-[#E4E9DA]/50 text-xs text-[#234B24]">
                          <strong>Hak Istimewa:</strong> {lvl.perk_description}
                        </div>
                      </div>
                    </div>
                  ))}
                </div>

                {/* 3 TIER KONTRIBUTOR WISGO (Sistem Tier 5+3 Sinkron FE-2 9786560) */}
                <div className="pt-4 border-t border-[#234B24]/10 space-y-3">
                  <div>
                    <h3 className="text-sm font-extrabold text-[#1B1F1A] flex items-center gap-2">
                      <HeartHandshake className="w-4 h-4 text-[#F26B4B]" />
                      <span>3 Tingkatan Tier Kontributor</span>
                    </h3>
                    <p className="text-xs text-[#4A5248] mt-0.5">
                      Terpisah dari 5 Level Penjelajah: dihitung dari total usulan destinasi, ulasan/laporan lapangan, dan foto kontribusi terverifikasi.
                    </p>
                  </div>
                  <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
                    {CONTRIBUTOR_TIERS_3.map((ct) => (
                      <div
                        key={ct.tier}
                        className="p-4 rounded-2xl border border-[#CFD8BE] bg-[#F6F3EC]/70 space-y-2"
                      >
                        <div className="flex items-center justify-between gap-2">
                          <span
                            className="px-2.5 py-0.5 rounded-full text-[10px] font-black text-white"
                            style={{ backgroundColor: ct.badgeColor }}
                          >
                            TIER {ct.tier}
                          </span>
                          <span className="font-mono text-[11px] font-extrabold text-[#234B24]">
                            {ct.rangeLabel}
                          </span>
                        </div>
                        <div className="text-sm font-black text-[#1B1F1A]">{ct.name}</div>
                        <p className="text-[11px] text-[#4A5248] leading-relaxed">
                          {ct.description}
                        </p>
                      </div>
                    ))}
                  </div>
                </div>
              </section>

              {/* PANEL PASPOR DIGITAL MINANG (10 SPOT RESMI) */}
              <section className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-xs space-y-5">
                <div className="flex flex-col md:flex-row md:items-center justify-between gap-3 pb-3 border-b border-[#234B24]/10">
                  <div>
                    <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
                      <Stamp className="w-5 h-5 text-[#234B24]" />
                      <span>Paspor Digital Minang ({passportSpots.length} Spot Stempel Resmi)</span>
                    </h2>
                    <p className="text-xs text-[#4A5248] mt-0.5">
                      Admin Dispar dapat mengubah nama lencana &amp; urutan stempel; koordinat GPS &amp; kode QR mengikuti master BE-1.
                    </p>
                  </div>

                  <div className="flex flex-wrap items-center gap-2">
                    <select
                      value={selectedPassportUserId}
                      onChange={(e) => setSelectedPassportUserId(e.target.value)}
                      className="min-h-[38px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                    >
                      {userProfiles.length === 0 ? (
                        <option value="">Belum ada profil wisatawan</option>
                      ) : (
                        userProfiles.map((u) => (
                          <option key={u.user_id} value={u.user_id}>
                            Inspeksi: {u.full_name} ({u.level_name})
                          </option>
                        ))
                      )}
                    </select>
                    {inspectedPassportUser && (
                      <span className="px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-extrabold text-[#234B24]">
                        {inspectedUserStampCount} / {passportSpots.length} Stempel GPS
                      </span>
                    )}
                  </div>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-3">
                  {passportSpots.map((spot, idx) => {
                    const spotId = getSpotId(spot);
                    const totalSpotVisits = userProfiles.reduce(
                      (count, profile) =>
                        count +
                        profile.experience_history.filter((item) => matchesGpsSpot(item, spot))
                          .length,
                      0
                    );
                    const hasStamp = inspectedPassportUser
                      ? inspectedPassportUser.experience_history.some((item) =>
                          matchesGpsSpot(item, spot)
                        )
                      : false;

                    return (
                      <div
                        key={spotId || idx}
                        className={`p-4 rounded-2xl border-2 flex flex-col justify-between transition ${
                          hasStamp
                            ? 'bg-[#DCFCE7]/50 border-[#1E9E5A]'
                            : 'bg-[#F6F3EC]/60 border-[#CFD8BE]'
                        }`}
                      >
                        <div>
                          <div className="flex items-center justify-between gap-1">
                            <span className="font-mono text-[10px] font-black px-2 py-0.5 rounded bg-[#234B24] text-white">
                              #{idx + 1} · {getSpotCode(spot)}
                            </span>
                            {hasStamp ? (
                              <CheckCircle2 className="w-4 h-4 text-[#1E9E5A]" />
                            ) : (
                              <span className="text-[10px] text-[#767676] font-bold">Belum</span>
                            )}
                          </div>
                          <h4 className="text-xs font-extrabold text-[#1B1F1A] mt-2 leading-snug">
                            {getSpotName(spot)}
                          </h4>
                          <div className="text-[10px] text-[#4A5248] flex items-center gap-1 mt-1">
                            <MapPin className="w-3 h-3 text-[#F26B4B]" /> {getSpotRegion(spot)}
                          </div>
                          <p className="text-[10px] italic text-[#4A5248] mt-1.5 line-clamp-2">
                            &ldquo;{spot.badge_name || spot.cultural_quote}&rdquo;
                          </p>
                        </div>

                        <div className="mt-3 pt-2 border-t border-black/5 space-y-2">
                          <div className="text-[10px] font-bold text-[#234B24]">
                            Check-in GPS Valid: {totalSpotVisits} wisatawan
                          </div>
                          <button
                            type="button"
                            onClick={() => handleOpenEditSpot(spot, idx + 1)}
                            className="w-full py-1.5 px-2.5 rounded-xl bg-white hover:bg-[#234B24] hover:text-white border border-[#CFD8BE] text-[#234B24] text-[10px] font-bold flex items-center justify-center gap-1 transition"
                          >
                            <Edit3 className="w-3 h-3" />
                            <span>Edit Lencana &amp; Urutan</span>
                          </button>
                        </div>
                      </div>
                    );
                  })}
                </div>
              </section>
            </div>
          )}

          {/* ==================================================================== */}
          {/* TAB 3: JEJAK WISGO & RIWAYAT AKTIVITAS + VERIFY XP MANUAL            */}
          {/* ==================================================================== */}
          {activeTab === 'profiles' && (
            <section className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-xs space-y-6">
              <div className="flex flex-col md:flex-row md:items-center justify-between gap-3 pb-3 border-b border-[#234B24]/10">
                <div>
                  <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
                    <Users className="w-5 h-5 text-[#3B82F6]" />
                    <span>Direktori Profil (+Penjelajah &amp; +Kontributor) &amp; Verifikasi XP</span>
                  </h2>
                  <p className="text-xs text-[#4A5248] mt-0.5">
                    Data profil peran wisatawan (+Penjelajah &amp; +Kontributor), status tier kontributor, riwayat Check-in GPS, dan verifikasi XP manual.
                  </p>
                </div>
                <div className="flex flex-wrap items-center gap-2">
                  <div
                    role="group"
                    aria-label="Filter peran profil"
                    className="inline-flex items-center p-1 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] gap-1"
                  >
                    {(
                      [
                        { key: 'ALL', label: 'Semua Peran' },
                        { key: 'PENJELAJAH', label: '+Penjelajah' },
                        { key: 'KONTRIBUTOR', label: '+Kontributor' },
                      ] as const
                    ).map((roleBtn) => (
                      <button
                        key={roleBtn.key}
                        type="button"
                        onClick={() => setProfileRoleFilter(roleBtn.key)}
                        className={`px-2.5 py-1 rounded-lg text-[11px] font-bold transition ${
                          profileRoleFilter === roleBtn.key
                            ? 'bg-[#234B24] text-white shadow-xs'
                            : 'text-[#4A5248] hover:text-[#234B24]'
                        }`}
                      >
                        {roleBtn.label}
                      </button>
                    ))}
                  </div>
                  <div className="relative">
                    <Search className="w-4 h-4 absolute left-3 top-2.5 text-[#767676]" />
                    <input
                      type="text"
                      value={profileSearchTerm}
                      onChange={(e) => setProfileSearchTerm(e.target.value)}
                      placeholder="Cari nama, user ID, atau telepon..."
                      className="pl-9 pr-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                    />
                  </div>
                  <select
                    value={sourceFilter}
                    onChange={(e) => setSourceFilter(e.target.value as 'ALL' | JejakWisgoSource)}
                    className="px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                  >
                    <option value="ALL">Semua Sumber Aktivitas</option>
                    <option value="GPS_CHECKIN">Check-in GPS</option>
                    <option value="CHALLENGE_REWARD">Hadiah Tantangan</option>
                    <option value="ADMIN_VERIFY">Verifikasi Admin</option>
                    <option value="TRIP_GO">Trip Go</option>
                    <option value="TICKET_SCAN">Scan Tiket QR</option>
                  </select>
                </div>
              </div>

              {filteredProfiles.length === 0 ? (
                <div className="p-8 rounded-2xl bg-[#F6F3EC]/60 border border-dashed border-[#CFD8BE] text-center text-xs text-[#4A5248]">
                  Tidak ada profil wisatawan yang cocok dengan pencarian/filter.
                </div>
              ) : (
                <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-5">
                  {filteredProfiles.map((user) => {
                    const initials = (user.full_name || user.user_id || 'W')
                      .trim()
                      .slice(0, 2)
                      .toUpperCase();
                    const contrib = getContributorMetrics(user);

                    return (
                      <div
                        key={user.id || user.user_id}
                        className="p-5 rounded-3xl border border-[#CFD8BE] bg-[#F6F3EC]/50 flex flex-col justify-between space-y-4"
                      >
                        <div className="space-y-3.5">
                          <div className="flex items-start gap-3">
                            {user.google_avatar ? (
                              <img
                                src={user.google_avatar}
                                alt={user.full_name}
                                className="w-12 h-12 rounded-2xl object-cover border-2 border-[#234B24]"
                              />
                            ) : (
                              <div className="w-12 h-12 rounded-2xl bg-[#234B24] text-white font-black text-sm flex items-center justify-center shrink-0">
                                {initials}
                              </div>
                            )}
                            <div className="flex-1 min-w-0">
                              <div className="flex items-center gap-1.5 flex-wrap">
                                <h3 className="text-sm font-black truncate">{user.full_name}</h3>
                                {user.is_google_auth && (
                                  <span className="px-1.5 py-0.5 rounded text-[9px] font-black bg-blue-100 text-blue-700 inline-flex items-center gap-0.5">
                                    <Shield className="w-2.5 h-2.5" /> Terverifikasi
                                  </span>
                                )}
                                {user.deletion_scheduled_at && (
                                  <span className="px-1.5 py-0.5 rounded text-[9px] font-black bg-amber-100 text-amber-800">
                                    Jadwal Hapus 7 Hari
                                  </span>
                                )}
                              </div>
                              <span className="text-[11px] text-[#767676] block truncate">
                                {user.email || user.phone_number || user.user_id}
                              </span>
                              <div className="flex flex-wrap items-center gap-1.5 mt-1.5">
                                <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-[#234B24]/10 text-[#234B24]">
                                  <img
                                    src={getLevelBadgeSvg(user.current_level)}
                                    alt=""
                                    className="w-3.5 h-4"
                                  />
                                  Penjelajah · Lv.{user.current_level} {user.level_name}
                                </span>
                                <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-[#F26B4B]/12 text-[#C2410C]">
                                  <HeartHandshake className="w-3 h-3" />
                                  {contrib.tierLabel}
                                </span>
                              </div>
                            </div>
                          </div>

                          {/* 4 Metrik Ringkas Identitas Hero (Sinkron FE-2: Check-In, Kontribusi, Trip Go, XP) */}
                          <div className="grid grid-cols-4 gap-1.5 text-center">
                            <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                              <span className="text-[9px] text-[#767676] block">Check-In</span>
                              <strong className="text-xs font-black text-[#234B24]">
                                {user.visited_count}/{passportSpots.length || destinations.length}
                              </strong>
                            </div>
                            <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                              <span className="text-[9px] text-[#767676] block">Kontribusi</span>
                              <strong className="text-xs font-black text-[#C2410C]">
                                {contrib.totalContrib}
                              </strong>
                            </div>
                            <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                              <span className="text-[9px] text-[#767676] block">Trip Go</span>
                              <strong className="text-xs font-black text-[#1B1F1A]">
                                {user.total_trips}
                              </strong>
                            </div>
                            <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                              <span className="text-[9px] text-[#767676] block">XP</span>
                              <strong className="text-xs font-black text-[#F26B4B]">
                                {user.total_xp}
                              </strong>
                            </div>
                          </div>

                          <div className="space-y-1.5">
                            <span className="text-[10px] font-black uppercase text-[#4A5248] block">
                              Jejak Terakhir:
                            </span>
                            {user.experience_history.length === 0 ? (
                              <div className="p-2.5 rounded-xl bg-white border border-[#234B24]/10 text-[11px] text-[#767676]">
                                Belum ada catatan jejak aktivitas.
                              </div>
                            ) : (
                              user.experience_history.slice(0, 2).map((exp, idx) => (
                                <div
                                  key={exp.id || idx}
                                  className="p-2.5 rounded-xl bg-white border border-[#234B24]/10 text-xs flex items-center justify-between gap-2"
                                >
                                  <div className="min-w-0">
                                    <strong className="block truncate">
                                      {exp.destination_name}
                                    </strong>
                                    <div className="flex items-center gap-1.5 mt-0.5">
                                      <span
                                        className={`px-1.5 py-0.5 rounded text-[9px] font-bold ${
                                          SOURCE_LABELS[exp.source]?.color || 'bg-gray-100'
                                        }`}
                                      >
                                        {SOURCE_LABELS[exp.source]?.label || exp.source}
                                      </span>
                                      <span className="text-[10px] text-[#767676]">
                                        Stempel #{exp.stamp_number}
                                      </span>
                                    </div>
                                  </div>
                                  <span className="font-extrabold text-[11px] text-[#234B24] shrink-0">
                                    +{exp.xp_earned} XP
                                  </span>
                                </div>
                              ))
                            )}
                          </div>
                        </div>

                        <button
                          type="button"
                          onClick={() => handleOpenProfileDetail(user)}
                          className="w-full min-h-[40px] px-3 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold flex items-center justify-center gap-1.5"
                        >
                          <FileCheck className="w-3.5 h-3.5" />
                          <span>Detail Paspor &amp; Verifikasi XP ({user.experience_history.length})</span>
                        </button>
                      </div>
                    );
                  })}
                </div>
              )}
            </section>
          )}

          {/* ==================================================================== */}
          {/* TAB 4: TEMPLATE SHARE PENCAPAIAN LOKASI BERBASIS FOTO (FE-2 SYNC)    */}
          {/* ==================================================================== */}
          {activeTab === 'templates' && (
            <section className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-xs space-y-6">
              <div className="flex flex-col md:flex-row md:items-center justify-between gap-3">
                <div>
                  <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
                    <Share2 className="w-5 h-5 text-[#F26B4B]" />
                    <span>Template Share Pencapaian Lokasi Berbasis Foto (+Penjelajah &amp; +Kontributor)</span>
                  </h2>
                  <p className="text-xs text-[#4A5248] mt-0.5">
                    Pratinjau dan pengaturan branding kartu pencapaian 4:5 berbasis foto sendiri atau 4 preset destinasi asli Sumbar, panel statistik transparan, chip lokasi, dan QR verifikasi WISGO.
                  </p>
                </div>

                {/* Switcher Mode Peran Kartu: +Penjelajah vs +Kontributor */}
                <div
                  role="tablist"
                  aria-label="Mode kartu pencapaian profil"
                  className="inline-flex items-center p-1 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] gap-1 shrink-0"
                >
                  <button
                    type="button"
                    role="tab"
                    aria-selected={sharePreviewRole === 'penjelajah'}
                    onClick={() => setSharePreviewRole('penjelajah')}
                    className={`h-8 px-3 rounded-lg text-xs font-bold inline-flex items-center gap-1.5 transition ${
                      sharePreviewRole === 'penjelajah'
                        ? 'bg-[#234B24] text-white shadow-xs'
                        : 'text-[#4A5248] hover:text-[#234B24]'
                    }`}
                  >
                    <Compass className="w-3.5 h-3.5" />
                    <span>+Penjelajah</span>
                  </button>
                  <button
                    type="button"
                    role="tab"
                    aria-selected={sharePreviewRole === 'kontributor'}
                    onClick={() => setSharePreviewRole('kontributor')}
                    className={`h-8 px-3 rounded-lg text-xs font-bold inline-flex items-center gap-1.5 transition ${
                      sharePreviewRole === 'kontributor'
                        ? 'bg-[#F26B4B] text-white shadow-xs'
                        : 'text-[#4A5248] hover:text-[#C2410C]'
                    }`}
                  >
                    <HeartHandshake className="w-3.5 h-3.5" />
                    <span>+Kontributor</span>
                  </button>
                </div>
              </div>

              {!selectedTemplate ? (
                <div className="p-8 rounded-2xl bg-[#F6F3EC]/60 border border-dashed border-[#CFD8BE] text-center text-xs text-[#4A5248]">
                  Belum ada template share yang tersedia dari server.
                </div>
              ) : (
                <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
                  <div className="lg:col-span-6 space-y-4">
                    <form
                      onSubmit={handleSavePostingTemplate}
                      className="space-y-4 p-5 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE]"
                    >
                      {templateError && (
                        <div
                          role="alert"
                          className="p-3 rounded-xl bg-red-50 border border-red-200 text-red-700 text-xs font-semibold flex items-start gap-2"
                        >
                          <AlertCircle className="w-4 h-4 shrink-0 mt-0.5" />
                          <span>{templateError}</span>
                        </div>
                      )}

                      <div>
                        <label className="block text-xs font-bold mb-1">Mode Template Share</label>
                        <select
                          value={selectedTemplate.id}
                          onChange={(e) => {
                            const found = postingTemplates.find((t) => t.id === e.target.value);
                            if (found) syncTemplateForm(found);
                          }}
                          className="w-full min-h-[44px] px-3.5 py-2 rounded-xl bg-white border border-[#CFD8BE] text-xs font-bold"
                        >
                          {postingTemplates.map((t) => (
                            <option key={t.id} value={t.id}>
                              {t.template_name} ({t.id})
                            </option>
                          ))}
                        </select>
                      </div>

                      <div>
                        <label className="block text-xs font-bold mb-1">Nama Template</label>
                        <input
                          type="text"
                          value={templateName}
                          onChange={(e) => setTemplateName(e.target.value)}
                          className="w-full min-h-[44px] px-3.5 py-2 rounded-xl bg-white border border-[#CFD8BE] text-xs font-bold"
                        />
                      </div>

                      <div>
                        <label className="block text-xs font-bold mb-1">
                          Pilih Profil Wisatawan untuk Pratinjau Dinamis
                        </label>
                        <select
                          value={previewUserId}
                          onChange={(e) => setPreviewUserId(e.target.value)}
                          className="w-full min-h-[44px] px-3.5 py-2 rounded-xl bg-white border border-[#CFD8BE] text-xs font-bold"
                        >
                          {userProfiles.length === 0 ? (
                            <option value="">Pratinjau Default Wisatawan</option>
                          ) : (
                            userProfiles.map((u) => (
                              <option key={u.id || u.user_id} value={u.id}>
                                {u.full_name} — Level {u.current_level} {u.level_name} ({u.total_xp}{' '}
                                XP)
                              </option>
                            ))
                          )}
                        </select>
                      </div>

                      {/* 4 Preset Foto Destinasi Asli Sumbar + Foto Sendiri (Sinkron Mobile) */}
                      <div className="space-y-2">
                        <div className="flex items-center justify-between gap-2">
                          <label className="block text-xs font-bold">
                            Latar Foto Pratinjau (4 Preset Asli Sumbar / Foto Sendiri)
                          </label>
                          {customPreviewPhotoUrl && (
                            <button
                              type="button"
                              onClick={() => setCustomPreviewPhotoUrl('')}
                              className="text-[11px] font-bold text-[#C2410C] hover:underline"
                            >
                              Reset ke Preset
                            </button>
                          )}
                        </div>
                        <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                          {SUMBAR_SHARE_PRESET_PHOTOS.map((preset, idx) => {
                            const isActive =
                              !customPreviewPhotoUrl &&
                              !templateBannerUrl.trim() &&
                              selectedPresetPhotoIdx === idx;
                            return (
                              <button
                                key={preset.id}
                                type="button"
                                onClick={() => {
                                  setCustomPreviewPhotoUrl('');
                                  setSelectedPresetPhotoIdx(idx);
                                  setTemplateBannerUrl(preset.src);
                                }}
                                className={`group relative rounded-xl overflow-hidden border-2 text-left transition ${
                                  isActive || templateBannerUrl.trim() === preset.src
                                    ? 'border-[#234B24] ring-2 ring-[#234B24]/25'
                                    : 'border-[#CFD8BE] hover:border-[#234B24]/50'
                                }`}
                              >
                                <img
                                  src={preset.src}
                                  alt={preset.label}
                                  loading="lazy"
                                  width={160}
                                  height={96}
                                  className="w-full h-14 object-cover"
                                />
                                <span className="block px-1.5 py-1 bg-white text-[10px] font-bold text-[#1B1F1A] truncate">
                                  {preset.label}
                                </span>
                              </button>
                            );
                          })}
                        </div>
                        <label className="inline-flex items-center gap-2 px-3 py-2 rounded-xl bg-white border border-dashed border-[#234B24]/40 text-xs font-bold text-[#234B24] hover:bg-[#234B24]/5 cursor-pointer">
                          <Upload className="w-3.5 h-3.5" />
                          <span>Uji Pratinjau dengan Foto Sendiri (Galeri Lokal)</span>
                          <input
                            type="file"
                            accept="image/jpeg,image/png,image/webp"
                            onChange={(e) => void handleCustomPreviewPhotoUpload(e)}
                            className="sr-only"
                          />
                        </label>
                      </div>

                      <div>
                        <label className="block text-xs font-bold mb-1">Teks Watermark Resmi *</label>
                        <input
                          type="text"
                          required
                          value={templateWatermark}
                          onChange={(e) => setTemplateWatermark(e.target.value)}
                          className="w-full min-h-[44px] px-3.5 py-2 rounded-xl bg-white border border-[#CFD8BE] text-xs font-bold"
                        />
                      </div>

                      <div>
                        <label className="block text-xs font-bold mb-1">
                          URL Target QR Unduh Aplikasi *
                        </label>
                        <input
                          type="url"
                          required
                          value={templateQrUrl}
                          onChange={(e) => setTemplateQrUrl(e.target.value)}
                          className="w-full min-h-[44px] px-3.5 py-2 rounded-xl bg-white border border-[#CFD8BE] text-xs font-mono"
                        />
                      </div>

                      <div>
                        <label className="block text-xs font-bold mb-1">
                          URL Banner Latar Belakang Default (Foto Destinasi)
                        </label>
                        <input
                          type="text"
                          value={templateBannerUrl}
                          onChange={(e) => setTemplateBannerUrl(e.target.value)}
                          placeholder="/assets/scenery/activity_lembah_anai.jpg atau https://..."
                          className="w-full min-h-[44px] px-3.5 py-2 rounded-xl bg-white border border-[#CFD8BE] text-xs font-mono"
                        />
                      </div>

                      <div>
                        <label className="block text-xs font-bold mb-1">
                          Teks Ajakan Footer Kartu (Tagline)
                        </label>
                        <input
                          type="text"
                          value={templateBadgePlaceholder}
                          onChange={(e) => setTemplateBadgePlaceholder(e.target.value)}
                          placeholder="Jelajahi ranah Minang tanpa sinyal di WISGO"
                          className="w-full min-h-[44px] px-3.5 py-2 rounded-xl bg-white border border-[#CFD8BE] text-xs"
                        />
                      </div>

                      <button
                        type="submit"
                        disabled={isSavingTemplate}
                        className="min-h-[44px] px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold flex items-center gap-2 disabled:opacity-60"
                      >
                        {isSavingTemplate ? (
                          <Loader2 className="w-4 h-4 animate-spin" />
                        ) : (
                          <CheckCheck className="w-4 h-4" />
                        )}
                        <span>
                          {isSavingTemplate ? 'Menyimpan...' : 'Simpan Pengaturan Template'}
                        </span>
                      </button>
                    </form>
                  </div>

                  {/* Dynamic Live Preview — Konsep 1:1 Frontend profile_achievement_share_sheet.dart (4:5 Photo-Backed) */}
                  <div className="lg:col-span-6 flex flex-col items-center gap-3">
                    <div className="relative w-full max-w-[360px] aspect-[4/5] rounded-[24px] overflow-hidden shadow-2xl border border-[#234B24]/25 text-white flex flex-col justify-between">
                      {/* 1. Background Photo (Foto Sendiri atau 4 Preset Lanskap Sumbar — BUKAN Warna Solid) */}
                      <img
                        src={activeBannerUrl}
                        alt={`Latar foto ${customPreviewPhotoUrl ? 'Foto Sendiri' : activePresetPhoto.label}`}
                        fetchPriority="high"
                        width={400}
                        height={500}
                        onError={(e) => {
                          (e.currentTarget as HTMLImageElement).src = activePresetPhoto.src;
                        }}
                        className="absolute inset-0 w-full h-full object-cover"
                      />

                      {/* 2. Subtle Scrim Vignette (persis gradasi 4-stop Frontend agar foto atas/tengah tetap jernih) */}
                      <div
                        aria-hidden="true"
                        className="absolute inset-0"
                        style={{
                          background:
                            'linear-gradient(to bottom, rgba(11, 26, 16, 0.60) 0%, rgba(11, 26, 16, 0.13) 34%, rgba(11, 26, 16, 0.80) 72%, rgba(9, 21, 13, 0.93) 100%)',
                        }}
                      />

                      {/* 3. Poster Content Overlay */}
                      <div className="relative z-10 p-4 flex flex-col h-full">
                        {/* Top Row: WISGO Role Pill + Grade/Tier Pill */}
                        <div className="flex items-center justify-between gap-2">
                          <div className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-black/45 backdrop-blur-sm border border-white/25 min-w-0">
                            <img
                              src="/assets/synced/logo_icon.png"
                              alt="WISGO"
                              width={16}
                              height={16}
                              className="w-4 h-4 object-contain shrink-0 brightness-0 invert"
                            />
                            <span className="text-[10px] font-extrabold tracking-wider text-[#F2C97D] truncate">
                              {sharePreviewRole === 'kontributor'
                                ? 'KONTRIBUTOR WISGO'
                                : 'PENJELAJAH WISGO'}
                            </span>
                          </div>

                          <div className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-[#234B24]/85 border border-[#F2C97D]/50 text-[10px] font-extrabold text-white shrink-0">
                            {sharePreviewRole === 'kontributor' ? (
                              <HeartHandshake className="w-3 h-3 text-[#F2C97D]" />
                            ) : (
                              <Award className="w-3 h-3 text-[#F2C97D]" />
                            )}
                            <span>
                              {sharePreviewRole === 'kontributor'
                                ? previewContributor.tierLabel
                                : `Grade ${previewUser?.current_level ?? 1}/5`}
                            </span>
                          </div>
                        </div>

                        {/* Spacer agar foto destinasi di tengah tetap terlihat lega */}
                        <div className="mt-auto space-y-2.5">
                          {/* Kicker, User Name & Subtitle */}
                          <div>
                            <div className="text-[10px] font-extrabold uppercase tracking-[0.1em] text-[#F2C97D]">
                              {sharePreviewRole === 'kontributor'
                                ? 'PENCAPAIAN KONTRIBUTOR LOKASI'
                                : 'PENCAPAIAN PENJELAJAH LOKASI'}
                            </div>
                            <h3 className="text-[22px] font-extrabold leading-tight tracking-tight text-white truncate mt-0.5">
                              {previewUser?.full_name || 'Wisatawan Sumbar'}
                            </h3>
                            <p className="text-[11px] font-semibold text-[#E6E1D5] truncate">
                              {sharePreviewRole === 'kontributor'
                                ? `${previewContributor.tierLabel} • ${previewUser?.origin || 'Sumatera Barat'}`
                                : `${previewUser?.level_name || 'Beginner'} • ${previewUser?.origin || 'Sumatera Barat'}`}
                            </p>
                          </div>

                          {/* 3 Translucent Glass Stat Boxes */}
                          <div className="grid grid-cols-3 gap-1.5 text-center">
                            {sharePreviewRole === 'kontributor' ? (
                              <>
                                <div className="px-2 py-2 rounded-xl bg-white/15 backdrop-blur-md border border-white/25">
                                  <div className="text-sm font-extrabold text-white leading-tight">
                                    {previewContributor.proposedCount}
                                  </div>
                                  <div className="text-[9.5px] font-semibold text-[#E6E1D5] mt-0.5 truncate">
                                    Lokasi Diusulkan
                                  </div>
                                </div>
                                <div className="px-2 py-2 rounded-xl bg-white/15 backdrop-blur-md border border-white/25">
                                  <div className="text-sm font-extrabold text-white leading-tight">
                                    {previewContributor.reviewAndReportCount}
                                  </div>
                                  <div className="text-[9.5px] font-semibold text-[#E6E1D5] mt-0.5 truncate">
                                    Ulasan &amp; Lapor
                                  </div>
                                </div>
                                <div className="px-2 py-2 rounded-xl bg-white/15 backdrop-blur-md border border-white/25">
                                  <div className="text-sm font-extrabold text-white leading-tight">
                                    {previewContributor.hostedTripsCount}
                                  </div>
                                  <div className="text-[9.5px] font-semibold text-[#E6E1D5] mt-0.5 truncate">
                                    Trip Dikelola
                                  </div>
                                </div>
                              </>
                            ) : (
                              <>
                                <div className="px-2 py-2 rounded-xl bg-white/15 backdrop-blur-md border border-white/25">
                                  <div className="text-sm font-extrabold text-white leading-tight">
                                    {previewUser?.visited_count ?? 0}
                                  </div>
                                  <div className="text-[9.5px] font-semibold text-[#E6E1D5] mt-0.5 truncate">
                                    Check-In GPS
                                  </div>
                                </div>
                                <div className="px-2 py-2 rounded-xl bg-white/15 backdrop-blur-md border border-white/25">
                                  <div className="text-sm font-extrabold text-white leading-tight">
                                    {previewUser?.visited_count ?? 0}/
                                    {passportSpots.length || 10}
                                  </div>
                                  <div className="text-[9.5px] font-semibold text-[#E6E1D5] mt-0.5 truncate">
                                    Stempel Nagari
                                  </div>
                                </div>
                                <div className="px-2 py-2 rounded-xl bg-white/15 backdrop-blur-md border border-white/25">
                                  <div className="text-sm font-extrabold text-white leading-tight">
                                    {previewUser?.total_xp ?? 0}
                                  </div>
                                  <div className="text-[9.5px] font-semibold text-[#E6E1D5] mt-0.5 truncate">
                                    Total XP
                                  </div>
                                </div>
                              </>
                            )}
                          </div>

                          {/* Location Achievement Chips */}
                          <div className="flex flex-wrap gap-1.5">
                            {previewAchievementLocations.map((loc) => (
                              <span
                                key={loc}
                                className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full bg-white/16 backdrop-blur-sm border border-white/25 text-[10px] font-bold text-white"
                              >
                                <MapPin className="w-2.5 h-2.5 text-[#F2C97D] shrink-0" />
                                <span className="truncate max-w-[130px]">{loc}</span>
                              </span>
                            ))}
                          </div>

                          {/* Footer Tagline + Watermark + Crisp White QR Box */}
                          <div className="pt-1 flex items-center justify-between gap-2.5">
                            <div className="min-w-0">
                              <div className="text-[11px] font-bold text-white leading-snug line-clamp-2">
                                {activeShareTagline}
                              </div>
                              <div className="text-[10.5px] font-semibold text-[#F2C97D] truncate mt-0.5">
                                {templateWatermark || 'wisgo.sumbar • Sumatera Barat'}
                              </div>
                            </div>
                            <img
                              src={selectedTemplate.qr_image_url}
                              alt="QR Verifikasi WISGO"
                              width={48}
                              height={48}
                              className="w-12 h-12 rounded-lg bg-white p-0.5 shrink-0 shadow-sm"
                            />
                          </div>
                        </div>
                      </div>
                    </div>

                    <p className="text-[11px] text-[#4A5248] text-center max-w-sm">
                      Kartu 4:5 Berbasis Foto · Latar:{' '}
                      <strong>
                        {customPreviewPhotoUrl
                          ? 'Foto Sendiri (Galeri Lokal)'
                          : activePresetPhoto.label}
                      </strong>{' '}
                      · Mode:{' '}
                      <strong>
                        {sharePreviewRole === 'kontributor' ? '+Kontributor' : '+Penjelajah'}
                      </strong>
                    </p>
                  </div>
                </div>
              )}
            </section>
          )}
        </>
      )}

      {/* MODAL BUAT/EDIT TANTANGAN */}
      {isModalOpen && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <div className="bg-white rounded-[28px] w-full max-w-xl p-6 shadow-2xl max-h-[90vh] flex flex-col overflow-hidden">
            <div className="flex items-center justify-between pb-3 border-b border-[#E4E9DA]">
              <h3 className="text-base font-extrabold">
                {editingChallenge ? 'Edit Tantangan' : 'Buat Tantangan Wisata Baru'}
              </h3>
              <button
                type="button"
                disabled={isSavingChallenge}
                onClick={() => setIsModalOpen(false)}
                className="p-1.5"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <form onSubmit={handleSaveChallenge} className="mt-4 space-y-4 overflow-y-auto pr-1">
              {challengeModalError && (
                <div
                  role="alert"
                  className="p-3 rounded-xl bg-red-50 border border-red-200 text-red-700 text-xs font-semibold flex items-start gap-2"
                >
                  <AlertCircle className="w-4 h-4 shrink-0 mt-0.5" />
                  <span>{challengeModalError}</span>
                </div>
              )}

              <div>
                <label className="block text-xs font-bold mb-1">Judul Tantangan *</label>
                <input
                  type="text"
                  required
                  value={formTitle}
                  onChange={(e) => setFormTitle(e.target.value)}
                  className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                />
              </div>
              <div>
                <label className="block text-xs font-bold mb-1">Tagline Check-In</label>
                <input
                  type="text"
                  value={formTagline}
                  onChange={(e) => setFormTagline(e.target.value)}
                  className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                />
              </div>
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block text-xs font-bold mb-1">5 Master Kategori</label>
                  <select
                    value={formCategory}
                    onChange={(e) => setFormCategory(e.target.value)}
                    className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                  >
                    {MASTER_DESTINATION_CATEGORIES.map((c) => (
                      <option key={c} value={c}>
                        {c}
                      </option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="block text-xs font-bold mb-1">Jenis Reward</label>
                  <select
                    value={formRewardType}
                    onChange={(e) => setFormRewardType(e.target.value)}
                    className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                  >
                    <option value="Sertifikat & XP">E-Sertifikat Gubernur &amp; XP</option>
                    <option value="Badge Khusus">Lencana Khusus</option>
                    <option value="Voucher">Voucher Wisata Nagari</option>
                    <option value="XP">XP Murni</option>
                  </select>
                </div>
              </div>
              <div>
                <label className="block text-xs font-bold mb-1">Detail Hadiah *</label>
                <input
                  type="text"
                  required
                  value={formReward}
                  onChange={(e) => setFormReward(e.target.value)}
                  className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                />
              </div>
              <div className="grid grid-cols-3 gap-3">
                <div>
                  <label className="block text-xs font-bold mb-1">Target Destinasi</label>
                  <input
                    type="number"
                    min={1}
                    max={Math.max(1, formSelectedSpotIds.length)}
                    value={formTargetCount}
                    onChange={(e) => setFormTargetCount(Number(e.target.value))}
                    className="w-full min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold mb-1">Reward XP</label>
                  <input
                    type="number"
                    min={0}
                    step={50}
                    value={formRewardPoints}
                    onChange={(e) => setFormRewardPoints(Number(e.target.value))}
                    className="w-full min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold mb-1">Durasi (Hari)</label>
                  <input
                    type="number"
                    min={1}
                    value={formDuration}
                    onChange={(e) => setFormDuration(Number(e.target.value))}
                    className="w-full min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono"
                  />
                </div>
              </div>
              <div>
                <label className="block text-xs font-bold mb-1">Deskripsi Misi</label>
                <textarea
                  rows={2}
                  value={formDescription}
                  onChange={(e) => setFormDescription(e.target.value)}
                  className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                />
              </div>
              <div>
                <div className="flex items-center justify-between mb-1">
                  <label className="block text-xs font-bold">
                    Destinasi Sasaran (Strict 10 Spot Paspor Digital) *
                  </label>
                  <span className="text-[11px] font-bold text-[#234B24]">
                    {formSelectedSpotIds.length} / {passportSpots.length} dipilih
                  </span>
                </div>
                <div className="max-h-44 overflow-y-auto p-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] space-y-1.5">
                  {passportSpots.length === 0 ? (
                    <div className="text-xs text-[#767676] py-2 text-center">
                      Daftar 10 Spot Paspor Digital belum dimuat dari server.
                    </div>
                  ) : (
                    passportSpots.map((spot) => {
                      const spotId = getSpotId(spot);
                      const checked = formSelectedSpotIds.includes(spotId);
                      return (
                        <label
                          key={spotId}
                          className={`flex items-start gap-2.5 p-2 rounded-lg border text-xs cursor-pointer transition ${
                            checked
                              ? 'bg-white border-[#234B24]'
                              : 'bg-transparent border-transparent hover:bg-white/60'
                          }`}
                        >
                          <input
                            type="checkbox"
                            checked={checked}
                            onChange={(e) => handleToggleTargetSpot(spotId, e.target.checked)}
                            className="mt-0.5"
                          />
                          <div className="min-w-0 flex-1">
                            <div className="font-bold text-[#1B1F1A]">
                              {getSpotName(spot)}{' '}
                              <span className="font-mono text-[10px] text-[#234B24]">
                                ({getSpotCode(spot)})
                              </span>
                            </div>
                            <div className="text-[10px] text-[#4A5248]">
                              {getSpotRegion(spot)} · {spot.badge_name}
                            </div>
                          </div>
                        </label>
                      );
                    })
                  )}
                </div>
              </div>
              <div className="pt-3 border-t flex justify-end gap-2">
                <button
                  type="button"
                  disabled={isSavingChallenge}
                  onClick={() => setIsModalOpen(false)}
                  className="px-4 py-2 rounded-xl text-xs font-bold text-[#4A5248]"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  disabled={isSavingChallenge || formSelectedSpotIds.length === 0}
                  className="px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold flex items-center gap-1.5 disabled:opacity-50"
                >
                  {isSavingChallenge && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
                  <span>{isSavingChallenge ? 'Menyimpan...' : 'Simpan Tantangan'}</span>
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* MODAL TERBITKAN HADIAH */}
      {selectedClaimForReward && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <div className="bg-white rounded-[28px] w-full max-w-md p-6 shadow-2xl space-y-4">
            <h3 className="text-base font-extrabold">
              {(selectedClaimForReward.jenis_reward || '').toLowerCase().includes('sertifikat')
                ? 'Terbitkan E-Sertifikat & Hadiah'
                : (selectedClaimForReward.jenis_reward || '').toLowerCase().includes('voucher')
                  ? 'Kirim Kode Voucher & Hadiah'
                  : 'Konfirmasi Hadiah Lencana & XP'}
            </h3>
            <p className="text-xs text-[#4A5248]">
              Penerima: <strong>{selectedClaimForReward.tourist_name}</strong> ·{' '}
              {selectedClaimForReward.reward}
            </p>
            {claimModalError && (
              <div
                role="alert"
                className="p-3 rounded-xl bg-red-50 border border-red-200 text-red-700 text-xs font-semibold flex items-start gap-2"
              >
                <AlertCircle className="w-4 h-4 shrink-0 mt-0.5" />
                <span>{claimModalError}</span>
              </div>
            )}
            <textarea
              rows={2}
              value={rewardNotesInput}
              onChange={(e) => setRewardNotesInput(e.target.value)}
              placeholder={
                (selectedClaimForReward.jenis_reward || '').toLowerCase().includes('sertifikat')
                  ? 'Catatan penyerahan / keterangan E-Sertifikat Gubernur...'
                  : (selectedClaimForReward.jenis_reward || '').toLowerCase().includes('voucher')
                    ? 'Kode voucher wisata & catatan penukaran (kosongkan untuk generate otomatis)...'
                    : 'Catatan konfirmasi hadiah lencana / XP...'
              }
              className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
            />
            <div className="flex justify-end gap-2">
              <button
                type="button"
                disabled={isApprovingClaim}
                onClick={() => setSelectedClaimForReward(null)}
                className="px-4 py-2 rounded-xl text-xs font-bold text-[#4A5248]"
              >
                Batal
              </button>
              <button
                type="button"
                disabled={isApprovingClaim}
                onClick={() => void handleConfirmSendReward()}
                className="px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold flex items-center gap-1.5 disabled:opacity-60"
              >
                {isApprovingClaim && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
                <span>{isApprovingClaim ? 'Menerbitkan...' : 'Konfirmasi & Terbitkan'}</span>
              </button>
            </div>
          </div>
        </div>
      )}

      {/* MODAL TUNGGAL ATUR KRITERIA 5 LEVEL (OTOMATIS DARI BEGINNER SAMPAI WANDERER) */}
      <ModalShell
        isOpen={isLevelEditorOpen}
        onClose={() => !isSavingLevel && setIsLevelEditorOpen(false)}
        headerTone="forest"
        maxWidthClass="max-w-xl"
        title="Atur Kriteria 5 Level Otomatis"
        subtitle="Atur batas Level 1 sekali — Level 2 hingga Level 5 otomatis menghitung kelipatannya dan tersimpan ke database."
        footer={
          <div className="w-full flex items-center justify-between gap-3">
            <span className="hidden sm:inline text-[11px] font-medium text-[#4A5248]">
              Berlaku serentak untuk Level 1 – Level 5
            </span>
            <div className="flex items-center justify-end gap-2 ml-auto">
              <button
                type="button"
                disabled={isSavingLevel}
                onClick={() => setIsLevelEditorOpen(false)}
                className="min-h-[38px] px-4 py-2 rounded-xl bg-[#F6F3EC] hover:bg-[#ECE6D8] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A] transition"
              >
                Batal
              </button>
              <button
                type="submit"
                form="unified-5-level-form"
                disabled={isSavingLevel}
                className="min-h-[38px] px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold flex items-center gap-1.5 disabled:opacity-60 shadow-xs transition"
              >
                {isSavingLevel && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
                <span>{isSavingLevel ? 'Menyimpan 5 Level...' : 'Simpan Semua 5 Level'}</span>
              </button>
            </div>
          </div>
        }
      >
        <form id="unified-5-level-form" onSubmit={handleSaveAllLevelsAuto} className="space-y-3 text-xs">
          {levelModalError && (
            <div
              role="alert"
              className="p-3 rounded-xl bg-[#FFF3EE] border border-[#F26B4B]/50 text-[#7F1D1D] text-xs font-semibold flex items-start gap-2"
            >
              <AlertCircle className="w-4 h-4 shrink-0 mt-0.5 text-[#C2410C]" />
              <span>{levelModalError}</span>
            </div>
          )}

          {/* Panel Input Kelipatan */}
          <div className="p-4 rounded-2xl bg-white border border-[#CFD8BE] space-y-3">
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3.5 items-end">
              <div className="space-y-1.5">
                <label
                  htmlFor="level-xp-step-input"
                  className="block text-[11px] font-extrabold text-[#1B1F1A]"
                >
                  Batas Atas XP Level 1
                </label>
                <div className="relative">
                  <input
                    id="level-xp-step-input"
                    type="number"
                    min={2}
                    required
                    value={levelXpStepInput}
                    onChange={(e) => setLevelXpStepInput(Number(e.target.value))}
                    className="w-full h-10 pl-3.5 pr-12 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] focus:border-[#234B24] focus:bg-white focus:outline-none font-mono text-sm font-bold text-[#234B24] transition"
                  />
                  <span className="pointer-events-none absolute right-3 top-1/2 -translate-y-1/2 text-[11px] font-bold text-[#4A5248]">
                    XP
                  </span>
                </div>
              </div>

              <div className="space-y-1.5">
                <label
                  htmlFor="level-trip-step-input"
                  className="block text-[11px] font-extrabold text-[#1B1F1A]"
                >
                  Kelipatan Min. Trip &amp; Kontribusi
                </label>
                <div className="relative">
                  <input
                    id="level-trip-step-input"
                    type="number"
                    min={1}
                    required
                    value={levelTripStepInput}
                    onChange={(e) => setLevelTripStepInput(Number(e.target.value))}
                    className="w-full h-10 pl-3.5 pr-16 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] focus:border-[#234B24] focus:bg-white focus:outline-none font-mono text-sm font-bold text-[#234B24] transition"
                  />
                  <span className="pointer-events-none absolute right-3 top-1/2 -translate-y-1/2 text-[11px] font-bold text-[#4A5248]">
                    / level
                  </span>
                </div>
              </div>
            </div>

            <div className="pt-2.5 border-t border-[#E4E9DA] flex flex-wrap items-center justify-between gap-2">
              <span className="text-[11px] font-semibold text-[#4A5248]">Preset cepat XP:</span>
              <div className="flex flex-wrap items-center gap-1.5">
                {[20, 50, 100, 300].map((preset) => (
                  <button
                    key={preset}
                    type="button"
                    onClick={() => setLevelXpStepInput(preset)}
                    className={`px-2.5 py-1 rounded-lg text-[11px] font-bold border transition ${
                      levelXpStepInput === preset
                        ? 'bg-[#234B24] text-white border-[#234B24] shadow-xs'
                        : 'bg-[#F6F3EC] text-[#234B24] border-[#CFD8BE] hover:border-[#234B24]/40'
                    }`}
                  >
                    0 – {preset} XP
                  </button>
                ))}
              </div>
            </div>
          </div>

          {/* Pratinjau Otomatis Semua 5 Level */}
          <div className="rounded-2xl bg-white border border-[#CFD8BE] overflow-hidden">
            <div className="px-4 py-2.5 bg-[#FAF9F5] border-b border-[#E4E9DA] flex items-center justify-between gap-2">
              <span className="text-[11px] font-extrabold uppercase tracking-wider text-[#234B24]">
                Pratinjau Otomatis (Level 1 – Level 5)
              </span>
              <span className="px-2 py-0.5 rounded-full bg-[#E4E9DA] text-[10px] font-bold text-[#234B24]">
                Otomatis tersinkron
              </span>
            </div>

            <div className="divide-y divide-[#E4E9DA]/80">
              {previewScaledLevels.map((lvl) => (
                <div
                  key={lvl.level}
                  className="px-4 py-2.5 grid grid-cols-[minmax(0,1fr)_auto] sm:grid-cols-[minmax(0,1.2fr)_minmax(0,1fr)_auto] items-center gap-x-3 gap-y-0.5 hover:bg-[#FAF9F5]/70 transition-colors"
                >
                  <div className="flex items-center gap-2.5 min-w-0">
                    <span
                      className="w-11 text-center py-0.5 rounded-full text-[10px] font-extrabold text-white shrink-0"
                      style={{ backgroundColor: lvl.badge_color }}
                    >
                      Lv.{lvl.level}
                    </span>
                    <span className="font-bold text-[#1B1F1A] truncate">{lvl.name}</span>
                  </div>

                  <div className="text-right sm:text-left">
                    <span className="inline-flex items-center px-2.5 py-0.5 rounded-md bg-[#F6F3EC] border border-[#E4E9DA] font-mono text-[11px] font-extrabold text-[#234B24] tabular-nums">
                      {lvl.level === 5 ? `${lvl.min_xp}+ XP` : `${lvl.min_xp} – ${lvl.max_xp} XP`}
                    </span>
                  </div>

                  <div className="col-span-2 sm:col-span-1 text-right font-mono text-[11px] font-medium text-[#4A5248] tabular-nums">
                    {lvl.min_trips} Trip · {lvl.min_contributions} Kontribusi
                  </div>
                </div>
              ))}
            </div>
          </div>
        </form>
      </ModalShell>

      {/* MODAL EDIT SPOT PASPOR IKONIK */}
      {editingSpot && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <form
            onSubmit={handleSaveSpot}
            className="bg-white rounded-[28px] w-full max-w-md p-6 shadow-2xl space-y-4"
          >
            <div className="flex items-center justify-between pb-2 border-b border-[#E4E9DA]">
              <h3 className="text-base font-extrabold">Edit Lencana &amp; Urutan Spot Paspor</h3>
              <button
                type="button"
                disabled={isSavingSpot}
                onClick={() => setEditingSpot(null)}
                className="p-1"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {spotModalError && (
              <div
                role="alert"
                className="p-3 rounded-xl bg-red-50 border border-red-200 text-red-700 text-xs font-semibold flex items-start gap-2"
              >
                <AlertCircle className="w-4 h-4 shrink-0 mt-0.5" />
                <span>{spotModalError}</span>
              </div>
            )}

            <div className="p-3 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs space-y-1">
              <div className="font-extrabold text-[#1B1F1A]">{getSpotName(editingSpot)}</div>
              <div className="text-[#4A5248]">
                {getSpotRegion(editingSpot)} · Kode QR:{' '}
                <span className="font-mono font-bold">
                  {editingSpot.qr_placard_code || getSpotCode(editingSpot)}
                </span>
              </div>
              <div className="text-[11px] font-mono text-[#767676]">
                Koordinat Master BE-1: {editingSpot.latitude}, {editingSpot.longitude}
              </div>
              <p className="text-[11px] text-[#234B24] pt-1 border-t border-[#CFD8BE]">
                Catatan: Nama lencana (<code>badge_name</code>) &amp; urutan stempel dapat diubah Admin Dispar; nama destinasi, kabupaten/kota, koordinat GPS, dan kode plakat QR mengikuti master data BE-1.
              </p>
            </div>

            <div className="space-y-3 text-xs">
              <div>
                <label className="block font-bold mb-1">Nama Lencana (badge_name) *</label>
                <input
                  type="text"
                  required
                  value={spotFormBadgeName}
                  onChange={(e) => setSpotFormBadgeName(e.target.value)}
                  className="w-full px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-bold"
                />
              </div>
              <div>
                <label className="block font-bold mb-1">
                  Urutan Stempel (1 – {passportSpots.length})
                </label>
                <input
                  type="number"
                  min={1}
                  max={Math.max(1, passportSpots.length)}
                  value={spotFormSortOrder}
                  onChange={(e) => setSpotFormSortOrder(Number(e.target.value))}
                  className="w-full px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] font-mono"
                />
              </div>
            </div>

            <div className="flex justify-end gap-2">
              <button
                type="button"
                disabled={isSavingSpot}
                onClick={() => setEditingSpot(null)}
                className="px-4 py-2 rounded-xl text-xs font-bold text-[#4A5248]"
              >
                Batal
              </button>
              <button
                type="submit"
                disabled={isSavingSpot}
                className="px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold flex items-center gap-1.5 disabled:opacity-60"
              >
                {isSavingSpot && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
                <span>{isSavingSpot ? 'Menyimpan...' : 'Simpan Spot Paspor'}</span>
              </button>
            </div>
          </form>
        </div>
      )}

      {/* MODAL DETAIL PROFIL, MATRIKS 10 SPOT & VERIFIKASI XP MANUAL */}
      {selectedUserForDetail && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm"
        >
          <div className="bg-white rounded-[28px] w-full max-w-2xl p-6 shadow-2xl space-y-5 max-h-[90vh] overflow-y-auto">
            <div className="flex items-center justify-between pb-3 border-b">
              <div>
                <h3 className="text-base font-extrabold">{selectedUserForDetail.full_name}</h3>
                <p className="text-xs text-[#4A5248]">
                  ID: <span className="font-mono">{selectedUserForDetail.user_id}</span> · Level{' '}
                  {selectedUserForDetail.current_level} {selectedUserForDetail.level_name} ·{' '}
                  {selectedUserForDetail.visited_count}/{passportSpots.length || destinations.length}{' '}
                  Destinasi · <strong>{selectedUserForDetail.total_xp} XP</strong>
                </p>
              </div>
              <button type="button" onClick={() => setSelectedUserForDetail(null)}>
                <X className="w-5 h-5" />
              </button>
            </div>

            {/* 10-Spot Passport Matrix */}
            <div className="space-y-2">
              <h4 className="text-xs font-extrabold text-[#1B1F1A] uppercase tracking-wide">
                Matriks Paspor 10 Spot GPS ({passportSpots.length} Spot)
              </h4>
              <div className="grid grid-cols-2 sm:grid-cols-5 gap-2">
                {passportSpots.map((spot) => {
                  const stamped = selectedUserForDetail.experience_history.some((item) =>
                    matchesGpsSpot(item, spot)
                  );
                  return (
                    <div
                      key={getSpotId(spot)}
                      className={`p-2 rounded-xl border text-[10px] ${
                        stamped
                          ? 'bg-[#DCFCE7]/60 border-[#1E9E5A] text-[#166534]'
                          : 'bg-[#F6F3EC] border-[#CFD8BE] text-[#767676]'
                      }`}
                    >
                      <div className="flex items-center justify-between font-mono font-bold">
                        <span>{getSpotCode(spot)}</span>
                        {stamped && <CheckCircle2 className="w-3 h-3 text-[#1E9E5A]" />}
                      </div>
                      <div className="font-bold truncate mt-0.5">{getSpotName(spot)}</div>
                    </div>
                  );
                })}
              </div>
            </div>

            {/* Verifikasi Jejak & Tambah XP Manual */}
            <form
              onSubmit={handleVerifyManualXP}
              className="p-4 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] space-y-3"
            >
              <h4 className="text-xs font-extrabold text-[#234B24] flex items-center gap-1.5">
                <Sparkles className="w-3.5 h-3.5 text-[#F26B4B]" />
                <span>Verifikasi Jejak &amp; Tambah XP Manual Admin</span>
              </h4>

              {verifyXpError && (
                <div
                  role="alert"
                  className="p-2.5 rounded-xl bg-red-50 border border-red-200 text-red-700 text-xs font-semibold flex items-start gap-2"
                >
                  <AlertCircle className="w-4 h-4 shrink-0 mt-0.5" />
                  <span>{verifyXpError}</span>
                </div>
              )}

              <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5 text-xs">
                <div className="sm:col-span-2">
                  <label className="block font-bold mb-1">Pilih Spot / Destinasi *</label>
                  <select
                    value={verifySpotChoice}
                    onChange={(e) => handleSpotChoiceChange(e.target.value)}
                    className="w-full px-3 py-2 rounded-xl bg-white border border-[#CFD8BE] font-semibold"
                  >
                    {passportSpots.map((spot) => (
                      <option key={getSpotId(spot)} value={getSpotId(spot)}>
                        {getSpotName(spot)} ({getSpotCode(spot)})
                      </option>
                    ))}
                    <option value="__custom__">+ Masukkan Nama Destinasi Manual</option>
                  </select>
                </div>

                <div>
                  <label className="block font-bold mb-1">Tambah XP (1–10.000) *</label>
                  <input
                    type="number"
                    min={1}
                    max={10000}
                    required
                    value={verifyXpDelta}
                    onChange={(e) => setVerifyXpDelta(Number(e.target.value))}
                    className="w-full px-3 py-2 rounded-xl bg-white border border-[#CFD8BE] font-mono font-bold"
                  />
                </div>
              </div>

              {verifySpotChoice === '__custom__' && (
                <div className="text-xs">
                  <label className="block font-bold mb-1">Nama Destinasi / Aktivitas *</label>
                  <input
                    type="text"
                    required
                    value={verifyCustomDestName}
                    onChange={(e) => setVerifyCustomDestName(e.target.value)}
                    placeholder="Contoh: Verifikasi Kegiatan Budaya Nagari"
                    className="w-full px-3 py-2 rounded-xl bg-white border border-[#CFD8BE]"
                  />
                </div>
              )}

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5 text-xs">
                <div>
                  <label className="block font-bold mb-1">Judul Lencana (Opsional)</label>
                  <input
                    type="text"
                    value={verifyBadgeTitle}
                    onChange={(e) => setVerifyBadgeTitle(e.target.value)}
                    placeholder="Contoh: Penjelajah Terverifikasi"
                    className="w-full px-3 py-2 rounded-xl bg-white border border-[#CFD8BE]"
                  />
                </div>
                <div>
                  <label className="block font-bold mb-1">Catatan Admin (Opsional)</label>
                  <input
                    type="text"
                    value={verifyNotes}
                    onChange={(e) => setVerifyNotes(e.target.value)}
                    placeholder="Contoh: Validasi foto & kehadiran di lokasi"
                    className="w-full px-3 py-2 rounded-xl bg-white border border-[#CFD8BE]"
                  />
                </div>
              </div>

              <div className="flex justify-end">
                <button
                  type="submit"
                  disabled={isVerifyingXp}
                  className="px-4 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold flex items-center gap-1.5 disabled:opacity-60"
                >
                  {isVerifyingXp && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
                  <span>{isVerifyingXp ? 'Memverifikasi...' : 'Verifikasi & Beri XP'}</span>
                </button>
              </div>
            </form>

            {/* Full Chronological History */}
            <div className="space-y-2.5">
              <h4 className="text-xs font-extrabold text-[#1B1F1A] uppercase tracking-wide">
                Riwayat Jejak WISGO ({selectedUserForDetail.experience_history.length})
              </h4>
              {selectedUserForDetail.experience_history.length === 0 ? (
                <div className="p-4 rounded-2xl bg-[#F6F3EC] text-xs text-[#767676] text-center">
                  Belum ada riwayat aktivitas untuk wisatawan ini.
                </div>
              ) : (
                selectedUserForDetail.experience_history.map((item, idx) => (
                  <div
                    key={item.id || idx}
                    className="p-3.5 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] flex items-start justify-between gap-3"
                  >
                    <div className="space-y-1 text-xs">
                      <div className="font-extrabold text-[#1B1F1A]">{item.destination_name}</div>
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span
                          className={`px-2 py-0.5 rounded text-[10px] font-bold ${
                            SOURCE_LABELS[item.source]?.color || 'bg-gray-100'
                          }`}
                        >
                          {SOURCE_LABELS[item.source]?.label || item.source}
                        </span>
                        <span className="text-[10px] font-mono font-bold text-[#234B24]">
                          Stempel #{item.stamp_number}
                        </span>
                        {item.badge_title && (
                          <span className="text-[10px] font-semibold text-[#C2410C]">
                            · {item.badge_title}
                          </span>
                        )}
                        <span className="text-[10px] text-[#767676]">{item.date}</span>
                      </div>
                      {item.notes && <p className="text-[11px] text-[#4A5248]">{item.notes}</p>}
                    </div>
                    <div className="shrink-0 text-right">
                      <div className="text-xs font-black text-[#234B24]">+{item.xp_earned} XP</div>
                      <span className="inline-flex items-center gap-1 text-[10px] font-bold text-[#166534] mt-1">
                        <CheckCircle2 className="w-3.5 h-3.5" />
                        {item.status === 'verified' ? 'Terverifikasi' : item.status}
                      </span>
                    </div>
                  </div>
                ))
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
