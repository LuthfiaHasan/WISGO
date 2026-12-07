import React, { useMemo, useState } from 'react';
import {
  Award,
  CheckCircle2,
  Edit3,
  FileCheck,
  MapPin,
  Plus,
  Radar,
  Search,
  Shield,
  Sparkles,
  Stamp,
  Star,
  Trash2,
  Trophy,
  Users,
  X,
} from 'lucide-react';
import {
  AdventurerLevelConfig,
  Category,
  Challenge,
  Destination,
  JejakWisgoSource,
  UserChallengeReward,
  UserProfileExperience,
} from '../types/contract';
import { TabCountBadge } from '../components/ui/StatusBadge';
import {
  AdventurerLevelsRepo,
  CategoriesRepo,
  ChallengesRepo,
  PassportSpotsRepo,
  StempVisitsRepo,
  UserChallengeRewardsRepo,
  UserProfilesRepo,
} from '../services/dbRepository';
import {
  DEFAULT_CHECKIN_RADIUS_M,
  calculateContributorStarGrade,
} from '../data/mockDestinations';

interface ChallengePageProps {
  destinations: Destination[];
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
}

const SOURCE_LABELS: Record<JejakWisgoSource, { label: string; color: string }> = {
  GPS_CHECKIN: { label: 'Check-in GPS Radius', color: 'bg-emerald-100 text-emerald-800' },
  TRIP_GO: { label: 'Trip Go', color: 'bg-blue-100 text-blue-800' },
};

const renderStarGrade = (stars: number, sizeClass = 'w-3.5 h-3.5') => {
  const clamped = Math.max(1, Math.min(5, Math.round(stars || 1)));
  return (
    <span
      className="inline-flex items-center gap-0.5"
      aria-label={`Grading ${clamped} dari 5 bintang`}
    >
      {[1, 2, 3, 4, 5].map((i) => (
        <Star
          key={i}
          className={`${sizeClass} ${
            i <= clamped
              ? 'fill-amber-400 text-amber-500'
              : 'fill-slate-200 text-slate-300'
          }`}
        />
      ))}
    </span>
  );
};

export const ChallengePage: React.FC<ChallengePageProps> = ({
  destinations,
  showToast,
}) => {
  const [activeTab, setActiveTab] = useState<'checkin' | 'levels' | 'profiles'>(
    'checkin'
  );
  const [checkinSubView, setCheckinSubView] = useState<'challenges' | 'claims'>('challenges');

  // Master Kategori dinamis dari repo
  const [destCategories] = useState<Category[]>(() =>
    CategoriesRepo.getByModule('destination')
  );

  // Tab 1: Challenges & Claims (Unified V3 Repos)
  const [challenges, setChallenges] = useState<Challenge[]>(() => ChallengesRepo.getAll());
  const [claims, setClaims] = useState<UserChallengeReward[]>(() =>
    UserChallengeRewardsRepo.getAll()
  );

  // Tab 2: 5 Grading Kontributor (Bintang 1–5) & 10-Spot Digital Passport
  const [adventurerLevels] = useState<AdventurerLevelConfig[]>(() =>
    AdventurerLevelsRepo.getAll()
  );
  const passportSpots = useMemo(() => PassportSpotsRepo.getAll(), []);
  const stempVisits = useMemo(() => StempVisitsRepo.getAll(), []);

  // Tab 3: Jejak Kontributor WISGO Profiles
  const [userProfiles, setUserProfiles] = useState<UserProfileExperience[]>(() =>
    UserProfilesRepo.getAll()
  );
  const [selectedPassportUserId, setSelectedPassportUserId] = useState<string>(
    () => UserProfilesRepo.getAll()[0]?.user_id || 'usr-tourist-01'
  );
  const [profileSearchTerm, setProfileSearchTerm] = useState('');
  const [sourceFilter, setSourceFilter] = useState<'ALL' | JejakWisgoSource>('ALL');
  const [selectedUserForDetail, setSelectedUserForDetail] =
    useState<UserProfileExperience | null>(null);

  // Challenge Modal Form
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [editingChallenge, setEditingChallenge] = useState<Challenge | null>(null);
  const [formTitle, setFormTitle] = useState('');
  const [formTagline, setFormTagline] = useState('Check-in GPS di lokasi terdekat & kumpulkan stempel!');
  const [formDescription, setFormDescription] = useState('');
  const [formCategory, setFormCategory] = useState<string>(
    () => CategoriesRepo.getByModule('destination')[0]?.name || 'Alam & Geopark'
  );
  const [formRewardType, setFormRewardType] = useState<string>('Sertifikat & Lencana');
  const [formReward, setFormReward] = useState('');
  const [formRewardPoints, setFormRewardPoints] = useState<number>(300);
  const [formTargetCount, setFormTargetCount] = useState<number>(5);
  const [formGpsRadiusM, setFormGpsRadiusM] = useState<number>(DEFAULT_CHECKIN_RADIUS_M);
  const [formDuration, setFormDuration] = useState<number>(60);
  const [formSelectedDests, setFormSelectedDests] = useState<string[]>([]);

  // Claim Filters & Reward Modal
  const [searchTerm, setSearchTerm] = useState('');
  const [claimStatusFilter, setClaimStatusFilter] = useState<
    'ALL' | 'DALAM_PROGRES' | 'SIAP_KLAIM' | 'HADIAH_TERKIRIM'
  >('ALL');
  const [selectedClaimForReward, setSelectedClaimForReward] =
    useState<UserChallengeReward | null>(null);
  const [rewardNotesInput, setRewardNotesInput] = useState('');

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

  const handleOpenCreateModal = () => {
    setEditingChallenge(null);
    setFormTitle('');
    setFormTagline('Check-in GPS di lokasi terdekat & kumpulkan stempel!');
    setFormDescription('');
    setFormCategory(destCategories[0]?.name || 'Alam & Geopark');
    setFormRewardType('Sertifikat & Lencana');
    setFormReward('');
    setFormRewardPoints(350);
    setFormTargetCount(5);
    setFormGpsRadiusM(DEFAULT_CHECKIN_RADIUS_M);
    setFormDuration(60);
    setFormSelectedDests([]);
    setIsModalOpen(true);
  };

  const handleOpenEditModal = (ch: Challenge) => {
    setEditingChallenge(ch);
    setFormTitle(ch.title);
    setFormTagline(ch.checkin_tagline || '');
    setFormDescription(ch.description);
    setFormCategory(ch.category || destCategories[0]?.name || 'Alam & Geopark');
    setFormRewardType(ch.reward_type || 'Sertifikat & Lencana');
    setFormReward(ch.reward_title);
    setFormRewardPoints(ch.reward_points || 300);
    setFormTargetCount(ch.target_destination_count);
    setFormGpsRadiusM(ch.gps_radius_m || DEFAULT_CHECKIN_RADIUS_M);
    setFormDuration(ch.duration_days || 60);
    setFormSelectedDests(ch.target_destinations || []);
    setIsModalOpen(true);
  };

  const handleSaveChallenge = (e: React.FormEvent) => {
    e.preventDefault();
    if (!formTitle.trim() || !formReward.trim()) {
      showToast('Judul tantangan dan deskripsi reward wajib diisi.', 'warning');
      return;
    }

    const nextChallenge: Challenge = {
      id: editingChallenge ? editingChallenge.id : `chl-${Date.now().toString(36)}`,
      created_by_admin_id: 'usr-admin-01',
      title: formTitle.trim(),
      checkin_tagline: formTagline.trim(),
      category: formCategory,
      description: formDescription.trim(),
      target_destination_count: Number(formTargetCount),
      gps_radius_m: Math.min(1000, Math.max(50, Number(formGpsRadiusM) || DEFAULT_CHECKIN_RADIUS_M)),
      reward_title: formReward.trim(),
      reward_type: formRewardType,
      reward_points: Number(formRewardPoints),
      duration_days: Number(formDuration),
      target_destinations: formSelectedDests,
      participant_count: editingChallenge?.participant_count ?? 0,
      completed_count: editingChallenge?.completed_count ?? 0,
      is_active: editingChallenge ? editingChallenge.is_active : true,
      created_at: editingChallenge?.created_at || new Date().toISOString(),
    };

    const updated = ChallengesRepo.save(nextChallenge);
    setChallenges(updated);
    setIsModalOpen(false);
    showToast(
      editingChallenge ? 'Tantangan berhasil diperbarui.' : 'Tantangan baru berhasil ditambahkan.',
      'success'
    );
  };

  const handleToggleActive = (ch: Challenge) => {
    const updated = ChallengesRepo.save({ ...ch, is_active: !ch.is_active });
    setChallenges(updated);
    showToast(`Status tantangan "${ch.title}" diperbarui.`, 'info');
  };

  const handleDeleteChallenge = (id: string) => {
    if (!window.confirm('Hapus tantangan ini?')) return;
    setChallenges(ChallengesRepo.delete(id));
    showToast('Tantangan berhasil dihapus.', 'info');
  };

  const handleConfirmSendReward = () => {
    if (!selectedClaimForReward) return;
    const isCert = (selectedClaimForReward.jenis_reward || '').toLowerCase().includes('sertifikat');
    const isVoucher = (selectedClaimForReward.jenis_reward || '').toLowerCase().includes('voucher');
    const updated = UserChallengeRewardsRepo.validateAndSendReward(
      selectedClaimForReward.id,
      rewardNotesInput.trim() || undefined
    );
    setClaims(updated);
    showToast(
      isCert
        ? `E-Sertifikat & Hadiah untuk ${selectedClaimForReward.tourist_name} berhasil diterbitkan!`
        : isVoucher
          ? `Kode Voucher & Hadiah untuk ${selectedClaimForReward.tourist_name} berhasil dikirim!`
          : `Hadiah Lencana & XP untuk ${selectedClaimForReward.tourist_name} berhasil dikonfirmasi!`,
      'success'
    );
    setSelectedClaimForReward(null);
    setRewardNotesInput('');
  };

  const handleIssuePassportCertificate = (user: UserProfileExperience) => {
    const userStampSet = new Set(
      stempVisits
        .filter((v) => v.user_id === user.user_id && v.is_gps_valid)
        .flatMap((v) => [v.passport_code, v.destination_id].filter(Boolean))
    );
    const matchedCount = passportSpots.filter(
      (spot) => userStampSet.has(spot.code) || userStampSet.has(spot.destination_id)
    ).length;

    if (matchedCount < passportSpots.length) {
      showToast(
        `Sertifikat Gubernur belum dapat diterbitkan. ${user.full_name} baru mengumpulkan ${matchedCount}/${passportSpots.length} stempel resmi.`,
        'warning'
      );
      return;
    }

    const certCode = `WISGO-GUB-SB-${Date.now().toString().slice(-5)}`;
    const newReward: UserChallengeReward = {
      id: `ucr-${Date.now().toString(36)}`,
      challenge_id: 'chl-10-destinasi',
      challenge_title: 'Tantangan 10 Destinasi Nagari (Paspor Digital)',
      user_id: user.user_id,
      tourist_name: user.full_name,
      tourist_phone: user.phone_number,
      progress_count: matchedCount,
      target_destination_count: passportSpots.length,
      status: 'HADIAH_TERKIRIM',
      jenis_reward: 'E-Sertifikat Gubernur',
      reward: 'E-Sertifikat Resmi Gubernur Sumatera Barat + 500 XP',
      certificate_code: certCode,
      certificate_url: `https://wisgo.sumbarprov.go.id/certs/${certCode}.pdf`,
      completed_at: new Date().toISOString(),
      reward_notes: 'Diterbitkan langsung melalui Panel Paspor Digital Minang.',
    };
    setClaims(UserChallengeRewardsRepo.save(newReward));
    showToast(`E-Sertifikat Gubernur (${certCode}) diterbitkan untuk ${user.full_name}!`, 'success');
  };

  const handleVerifyJejakItem = (profileId: string, itemIdx: number) => {
    const user = userProfiles.find((u) => u.id === profileId);
    if (!user) return;
    const history = user.experience_history.map((item, idx) =>
      idx === itemIdx ? { ...item, status: 'verified' as const } : item
    );
    const target = user.experience_history[itemIdx];
    const nextXp = user.total_xp + (target?.xp_earned || 100);
    const nextVisited = user.visited_count + 1;
    const nextGrade = calculateContributorStarGrade(
      nextVisited + (user.approved_proposals ?? 0)
    );

    const updatedUser: UserProfileExperience = {
      ...user,
      total_xp: nextXp,
      visited_count: nextVisited,
      star_grade: nextGrade.stars,
      current_level: nextGrade.stars,
      level_name: nextGrade.name,
      experience_history: history,
    };

    const all = UserProfilesRepo.save(updatedUser);
    setUserProfiles(all);
    setSelectedUserForDetail(all.find((u) => u.id === profileId) || updatedUser);
    showToast(
      `Kunjungan GPS "${target?.destination_name}" terverifikasi (${nextGrade.stars}★ ${nextGrade.name}).`,
      'success'
    );
  };

  const totalActiveChallenges = challenges.filter((c) => c.is_active).length;
  const totalParticipants = challenges.reduce((sum, c) => sum + (c.participant_count || 0), 0);
  const totalReadyToClaim = claims.filter((c) => c.status === 'SIAP_KLAIM').length;

  const filteredClaims = claims.filter((clm) => {
    const q = searchTerm.trim().toLowerCase();
    const matchesSearch =
      !q ||
      clm.tourist_name.toLowerCase().includes(q) ||
      clm.tourist_phone.includes(q) ||
      (clm.challenge_title || clm.reward).toLowerCase().includes(q);
    const matchesStatus = claimStatusFilter === 'ALL' || clm.status === claimStatusFilter;
    return matchesSearch && matchesStatus;
  });

  const filteredProfiles = userProfiles.filter((u) => {
    const q = profileSearchTerm.trim().toLowerCase();
    const matchesQuery =
      !q ||
      u.full_name.toLowerCase().includes(q) ||
      u.email.toLowerCase().includes(q) ||
      u.level_name.toLowerCase().includes(q);
    const matchesSource =
      sourceFilter === 'ALL' || u.experience_history.some((h) => h.source === sourceFilter);
    return matchesQuery && matchesSource;
  });

  const inspectedPassportUser =
    userProfiles.find((u) => u.user_id === selectedPassportUserId) || userProfiles[0];
  const inspectedUserStamps = useMemo(
    () =>
      new Set(
        stempVisits
          .filter((v) => v.user_id === selectedPassportUserId && v.is_gps_valid)
          .map((v) => v.passport_code || v.destination_id)
      ),
    [stempVisits, selectedPassportUserId]
  );

  return (
    <div className="space-y-6 overflow-x-hidden">
      <header className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-xl lg:text-2xl font-extrabold text-[#1B1F1A]">
            Tantangan Lokasi Terdekat, Grading Kontributor &amp; Paspor
          </h1>
          <p className="text-xs text-[#4A5248] mt-0.5">
            Tantangan check-in GPS berbasis radius lokasi terdekat, Grading Bintang Kontributor (1–5 ★), Paspor Digital 10 Spot Minang, dan riwayat Jejak WISGO.
          </p>
        </div>

        {activeTab === 'checkin' && (
          <button
            type="button"
            onClick={handleOpenCreateModal}
            className="min-h-[40px] px-4 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] font-bold text-xs flex items-center gap-2 shadow-sm shrink-0"
          >
            <Plus className="w-4 h-4 text-[#F26B4B]" />
            <span>Buat Tantangan</span>
          </button>
        )}
      </header>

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
          <p className="text-xs text-slate-500">{stempVisits.length} stempel GPS terverifikasi</p>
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
          <p className="text-xs text-slate-500">CHL-BKT-01 s.d. CHL-LBH-10</p>
        </div>
      </section>

      {/* 3 Sub-Tab Bar */}
      <nav
        aria-label="Tab Gamifikasi"
        className="flex overflow-x-auto no-scrollbar whitespace-nowrap shrink-0 gap-2 p-1.5 bg-white rounded-xl border border-[#234B24]/10 shadow-sm"
      >
        {(
          [
            {
              key: 'checkin',
              label: 'Tantangan & Radius GPS',
              icon: <img src="/assets/icons/ikon-kategori/cat_checkin.png" alt="" className="w-4 h-4 object-contain shrink-0" />,
              count: totalReadyToClaim > 0 ? `${totalReadyToClaim} Klaim` : challenges.length,
              highlight: totalReadyToClaim > 0 ? ('warning' as const) : ('none' as const),
            },
            { key: 'levels', label: 'Grading Bintang (1–5 ★) & Paspor', icon: <img src="/assets/icons/ikon-kategori/cat_paspor.png" alt="" className="w-4 h-4 object-contain shrink-0" /> },
            { key: 'profiles', label: 'Jejak Kontributor & Riwayat', icon: <img src="/assets/icons/ikon-kategori/cat_peta.png" alt="" className="w-4 h-4 object-contain shrink-0" /> },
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

      {/* ==================================================================== */}
      {/* TAB 1: CHECK-IN & TANTANGAN                                          */}
      {/* ==================================================================== */}
      {activeTab === 'checkin' && (
        <section className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-sm space-y-6">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-[#234B24]/10">
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => setCheckinSubView('challenges')}
                className={`px-4 py-1.5 rounded-lg text-xs font-extrabold ${checkinSubView === 'challenges'
                    ? 'bg-[#234B24] text-white'
                    : 'bg-[#F6F3EC] text-[#4A5248]'
                  }`}
              >
                Program Tantangan ({challenges.length})
              </button>
              <button
                type="button"
                onClick={() => setCheckinSubView('claims')}
                className={`px-4 py-1.5 rounded-lg text-xs font-extrabold flex items-center gap-1.5 ${checkinSubView === 'claims'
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
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {challenges.map((ch) => (
                <div
                  key={ch.id}
                  className="p-5 rounded-2xl bg-[#F6F3EC]/70 border border-[#CFD8BE] flex flex-col justify-between space-y-4"
                >
                  <div className="space-y-2.5">
                    <div className="flex items-start justify-between gap-2 flex-wrap">
                      <span className="px-2.5 py-1 rounded-md bg-[#234B24]/10 text-[#234B24] font-extrabold text-[10px] uppercase">
                        {ch.category || 'Alam & Geopark'}
                      </span>
                      <div className="flex items-center gap-1.5 flex-wrap">
                        <span className="px-2 py-0.5 rounded-md bg-emerald-50 text-emerald-800 border border-emerald-200 font-bold text-[10px] inline-flex items-center gap-1">
                          <Radar className="w-3 h-3" />
                          Radius GPS ≤ {ch.gps_radius_m || DEFAULT_CHECKIN_RADIUS_M} m
                        </span>
                        <span className="px-2 py-0.5 rounded-md bg-blue-50 text-blue-700 font-bold text-[10px]">
                          {ch.reward_type || 'Sertifikat & Lencana'}
                        </span>
                      </div>
                    </div>

                    {ch.checkin_tagline && (
                      <div className="p-2.5 rounded-xl bg-white border border-[#CFD8BE]/80 text-[11px] font-bold text-[#234B24] flex items-center gap-2">
                        <Sparkles className="w-3.5 h-3.5 text-[#F26B4B] shrink-0" />
                        <span>{ch.checkin_tagline}</span>
                      </div>
                    )}

                    <h3 className="text-base font-extrabold text-[#1B1F1A]">{ch.title}</h3>
                    <p className="text-xs text-[#4A5248]">{ch.description}</p>

                    <div className="p-3 rounded-xl bg-[#FFEDD5]/60 border border-[#FDBA74] text-xs">
                      <span className="font-extrabold text-[#9A3412] block">
                        Hadiah: {ch.reward_title}
                      </span>
                      <span className="text-[11px] text-[#C2410C] mt-0.5 block">
                        Target: {ch.target_destination_count} Destinasi · Durasi: {ch.duration_days ?? 60} Hari
                      </span>
                    </div>
                  </div>

                  <div className="pt-3 border-t border-[#CFD8BE] flex items-center justify-between">
                    <button
                      type="button"
                      onClick={() => handleToggleActive(ch)}
                      className={`px-3 py-1 rounded-full text-xs font-bold ${ch.is_active ? 'bg-[#1E9E5A]/15 text-[#166534]' : 'bg-gray-200 text-[#767676]'
                        }`}
                    >
                      {ch.is_active ? 'Tantangan Aktif' : 'Non-Aktif'}
                    </button>

                    <div className="flex items-center gap-1.5">
                      <button
                        type="button"
                        onClick={() => handleOpenEditModal(ch)}
                        className="p-2 rounded-xl text-[#234B24] hover:bg-[#234B24]/10"
                      >
                        <Edit3 className="w-4 h-4" />
                      </button>
                      <button
                        type="button"
                        onClick={() => handleDeleteChallenge(ch.id)}
                        className="p-2 rounded-xl text-red-600 hover:bg-red-50"
                      >
                        <Trash2 className="w-4 h-4" />
                      </button>
                    </div>
                  </div>
                </div>
              ))}
            </div>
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
                      e.target.value as 'ALL' | 'DALAM_PROGRES' | 'SIAP_KLAIM' | 'HADIAH_TERKIRIM'
                    )
                  }
                  className="px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                >
                  <option value="ALL">Semua Status Klaim</option>
                  <option value="SIAP_KLAIM">Siap Klaim</option>
                  <option value="HADIAH_TERKIRIM">Hadiah Terkirim</option>
                  <option value="DALAM_PROGRES">Dalam Progres</option>
                </select>
              </div>

              <div className="overflow-x-auto rounded-2xl border border-[#CFD8BE]">
                <table className="w-full text-left text-xs">
                  <thead className="bg-[#234B24] text-[#F6F3EC] font-bold">
                    <tr>
                      <th className="py-3 px-4">Wisatawan</th>
                      <th className="py-3 px-4">Tantangan</th>
                      <th className="py-3 px-4">Progress</th>
                      <th className="py-3 px-4">Hadiah &amp; Jenis Apresiasi</th>
                      <th className="py-3 px-4">Status</th>
                      <th className="py-3 px-4 text-right">Tindakan</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-[#E4E9DA]">
                    {filteredClaims.map((clm) => {
                      const rewardKind = (clm.jenis_reward || '').toLowerCase();
                      const isCert = rewardKind.includes('sertifikat');
                      const isVoucher = rewardKind.includes('voucher');
                      return (
                      <tr key={clm.id} className="hover:bg-[#F6F3EC]/50">
                        <td className="py-3 px-4">
                          <span className="font-extrabold block">{clm.tourist_name}</span>
                          <span className="text-[10px] font-mono text-[#767676]">
                            {clm.tourist_phone}
                          </span>
                        </td>
                        <td className="py-3 px-4 font-semibold">{clm.challenge_title}</td>
                        <td className="py-3 px-4 font-bold text-[#234B24]">
                          {clm.progress_count} / {clm.target_destination_count} Destinasi
                        </td>
                        <td className="py-3 px-4 space-y-0.5">
                          <div className="flex flex-wrap items-center gap-1.5">
                            <span className="px-2 py-0.5 rounded-md text-[10px] font-bold bg-[#E4E9DA] text-[#234B24]">
                              {clm.jenis_reward || 'Lencana & XP'}
                            </span>
                            <span className="font-bold text-[#C2410C]">{clm.reward}</span>
                          </div>
                          {isCert && clm.certificate_code && (
                            <span className="block text-[10px] font-mono text-[#234B24] font-bold">
                              No. Sertifikat: {clm.certificate_code}
                            </span>
                          )}
                          {!isCert && isVoucher && clm.status === 'HADIAH_TERKIRIM' && (
                            <span className="block text-[10px] text-[#0D9488] font-semibold">
                              {clm.reward_notes || 'Kode voucher wisata telah dikirim ke akun wisatawan'}
                            </span>
                          )}
                          {!isCert && !isVoucher && clm.status === 'HADIAH_TERKIRIM' && (
                            <span className="block text-[10px] text-[#4A5248] font-medium">
                              Lencana &amp; XP otomatis terbuka di aplikasi Mobile
                            </span>
                          )}
                        </td>
                        <td className="py-3 px-4">
                          <span
                            className={`px-2.5 py-1 rounded-full text-[10px] font-bold ${clm.status === 'SIAP_KLAIM'
                                ? 'bg-[#FFEDD5] text-[#C2410C]'
                                : clm.status === 'HADIAH_TERKIRIM'
                                  ? 'bg-[#CCFBF1] text-[#0D9488]'
                                  : 'bg-gray-100 text-[#4A5248]'
                              }`}
                          >
                            {clm.status === 'SIAP_KLAIM'
                              ? 'Siap Klaim'
                              : clm.status === 'HADIAH_TERKIRIM'
                                ? 'Hadiah Terkirim'
                                : 'Dalam Progres'}
                          </span>
                        </td>
                        <td className="py-3 px-4 text-right whitespace-nowrap">
                          {clm.status === 'SIAP_KLAIM' && (
                            <button
                              type="button"
                              onClick={() => {
                                setSelectedClaimForReward(clm);
                                setRewardNotesInput('');
                              }}
                              className="px-3 py-1.5 rounded-xl bg-[#F26B4B] hover:bg-[#D95637] text-white font-bold text-[11px] whitespace-nowrap"
                            >
                              {isCert ? 'Terbitkan Sertifikat' : isVoucher ? 'Kirim Voucher' : 'Kirim Hadiah'}
                            </button>
                          )}
                        </td>
                      </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            </div>
          )}
        </section>
      )}

      {/* ==================================================================== */}
      {/* TAB 2: GRADING KONTRIBUTOR BERBASIS BINTANG (1–5 ★) & PASPOR DIGITAL */}
      {/* ==================================================================== */}
      {activeTab === 'levels' && (
        <div className="space-y-6">
          <section className="bg-white rounded-2xl p-5 sm:p-6 border border-[#234B24]/10 shadow-sm space-y-5">
            <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4 pb-4 border-b border-[#234B24]/10">
              <div>
                <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
                  <Star className="w-5 h-5 fill-amber-400 text-amber-500" />
                  <span>Sistem Grading Kontributor Berbasis Bintang (1–5 ★)</span>
                </h2>
                <p className="text-xs text-[#4A5248] mt-0.5">
                  Penilaian kontributor tampil secara visual menggunakan 1 hingga 5 bintang sesuai total kontribusi terverifikasi (Check-In GPS lokasi terdekat &amp; Usulan Destinasi disetujui), selaras dengan profil kontributor di aplikasi Mobile.
                </p>
              </div>
              <span className="px-3 py-1.5 rounded-xl bg-amber-50 border border-amber-200 text-amber-900 text-xs font-bold inline-flex items-center gap-1.5 shrink-0">
                <Sparkles className="w-3.5 h-3.5 text-amber-500" />
                <span>Sinkron Profil Mobile</span>
              </span>
            </div>

            {/* 5 Tier Grading Bintang Kontributor */}
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-3.5">
              {adventurerLevels.map((lvl) => {
                const stars = lvl.star_grade || lvl.level;
                const minContrib =
                  lvl.min_contributions ??
                  (stars === 1 ? 0 : stars === 2 ? 3 : stars === 3 ? 6 : stars === 4 ? 10 : 15);
                const rangeLabel =
                  stars === 1
                    ? '0 – 2 kontribusi'
                    : stars === 2
                      ? '3 – 5 kontribusi'
                      : stars === 3
                        ? '6 – 9 kontribusi'
                        : stars === 4
                          ? '10 – 14 kontribusi'
                          : '≥ 15 kontribusi';
                return (
                  <div
                    key={lvl.level}
                    className="p-4 rounded-2xl border border-[#234B24]/15 bg-[#F6F3EC]/60 flex flex-col justify-between gap-3"
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span
                        className="px-2.5 py-0.5 rounded-full text-[10px] font-black text-white"
                        style={{ backgroundColor: lvl.badge_color }}
                      >
                        {stars} BINTANG
                      </span>
                      <img
                        src={getLevelBadgeSvg(lvl.level)}
                        alt={lvl.name}
                        className="w-9 h-10 object-contain"
                      />
                    </div>

                    <div className="space-y-1">
                      <div>{renderStarGrade(stars, 'w-4 h-4')}</div>
                      <h3 className="text-sm font-extrabold text-[#1B1F1A]">{lvl.name}</h3>
                      <div className="text-[11px] font-semibold text-[#5A655A]">{lvl.title}</div>
                    </div>

                    <div className="pt-2.5 border-t border-[#234B24]/10 space-y-1 text-xs">
                      <div className="flex items-center justify-between">
                        <span className="text-[#5A655A]">Ambang</span>
                        <strong className="font-extrabold text-[#234B24]">
                          Min. {minContrib}
                        </strong>
                      </div>
                      <div className="flex items-center justify-between text-[11px]">
                        <span className="text-[#767676]">Rentang</span>
                        <span className="font-bold text-[#4A5248]">{rangeLabel}</span>
                      </div>
                      <p className="text-[10px] text-[#767676] pt-1 leading-snug">
                        {lvl.perk_description}
                      </p>
                    </div>
                  </div>
                );
              })}
            </div>
          </section>

          {/* PANEL PASPOR DIGITAL MINANG (10 SPOT RESMI) */}
          <section className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-sm space-y-5">
            <div className="flex flex-col md:flex-row md:items-center justify-between gap-3 pb-3 border-b border-[#234B24]/10">
              <div>
                <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
                  <Stamp className="w-5 h-5 text-[#234B24]" />
                  <span>Paspor Digital Minang (10 Spot Stempel Resmi Gubernur)</span>
                </h2>
                <p className="text-xs text-[#4A5248] mt-0.5">
                  Pantau capaian stempel GPS (≤ 200 m) tiap wisatawan &amp; audit klaim E-Sertifikat Gubernur.
                  Desain sertifikat dirender otomatis di aplikasi Mobile &amp; nomor resmi diterbitkan saat 10/10 stempel.
                </p>
              </div>

              <div className="flex flex-wrap items-center gap-2">
                <select
                  value={selectedPassportUserId}
                  onChange={(e) => setSelectedPassportUserId(e.target.value)}
                  className="min-h-[38px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                >
                  {userProfiles.map((u) => (
                    <option key={u.user_id} value={u.user_id}>
                      Inspeksi: {u.full_name} ({u.level_name})
                    </option>
                  ))}
                </select>
                {inspectedPassportUser && (() => {
                  const matchedCount = passportSpots.filter(
                    (spot) =>
                      inspectedUserStamps.has(spot.code) ||
                      inspectedUserStamps.has(spot.destination_id)
                  ).length;
                  const isEligible = matchedCount >= passportSpots.length;
                  return (
                    <button
                      type="button"
                      disabled={!isEligible}
                      onClick={() => handleIssuePassportCertificate(inspectedPassportUser)}
                      title={
                        isEligible
                          ? 'Terbitkan E-Sertifikat Resmi Gubernur Sumatera Barat'
                          : `Wajib menyelesaikan ${passportSpots.length}/${passportSpots.length} stempel GPS terlebih dahulu`
                      }
                      className={`min-h-[38px] px-3.5 py-1.5 rounded-xl text-xs font-bold inline-flex items-center gap-1.5 transition ${
                        isEligible
                          ? 'bg-[#234B24] hover:bg-[#1B3B1C] text-white'
                          : 'bg-[#E4E9DA] text-[#4A5248] cursor-not-allowed opacity-80'
                      }`}
                    >
                      <Award className={`w-3.5 h-3.5 ${isEligible ? 'text-[#F59E0B]' : 'text-[#767676]'}`} />
                      <span>
                        {isEligible
                          ? 'Terbitkan E-Sertifikat Gubernur'
                          : `Butuh ${passportSpots.length}/${passportSpots.length} Stempel (${matchedCount}/${passportSpots.length})`}
                      </span>
                    </button>
                  );
                })()}
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-3">
              {passportSpots.map((spot) => {
                const totalSpotVisits = stempVisits.filter(
                  (v) =>
                    v.is_gps_valid &&
                    (v.passport_code === spot.code || v.destination_id === spot.destination_id)
                ).length;
                const hasStamp =
                  inspectedUserStamps.has(spot.code) ||
                  inspectedUserStamps.has(spot.destination_id);

                return (
                  <div
                    key={spot.code}
                    className={`p-4 rounded-2xl border-2 transition ${hasStamp
                        ? 'bg-[#DCFCE7]/50 border-[#1E9E5A]'
                        : 'bg-[#F6F3EC]/60 border-[#CFD8BE]'
                      }`}
                  >
                    <div className="flex items-center justify-between gap-1">
                      <span className="font-mono text-[10px] font-black px-2 py-0.5 rounded bg-[#234B24] text-white">
                        {spot.code}
                      </span>
                      {hasStamp ? (
                        <CheckCircle2 className="w-4 h-4 text-[#1E9E5A]" />
                      ) : (
                        <span className="text-[10px] text-[#767676] font-bold">Belum</span>
                      )}
                    </div>
                    <h4 className="text-xs font-extrabold text-[#1B1F1A] mt-2 leading-snug">
                      {spot.destination_title}
                    </h4>
                    <div className="text-[10px] text-[#4A5248] flex items-center gap-1 mt-1">
                      <MapPin className="w-3 h-3 text-[#F26B4B]" /> {spot.region}
                    </div>
                    <p className="text-[10px] italic text-[#4A5248] mt-1.5 line-clamp-2">
                      &ldquo;{spot.cultural_quote}&rdquo;
                    </p>
                    <div className="mt-2 pt-2 border-t border-black/5 text-[10px] font-bold text-[#234B24]">
                      Total Check-in Valid: {totalSpotVisits} wisatawan
                    </div>
                  </div>
                );
              })}
            </div>
          </section>
        </div>
      )}

      {/* ==================================================================== */}
      {/* TAB 3: JEJAK KONTRIBUTOR & RIWAYAT AKTIVITAS (BERBASIS BINTANG 1-5)  */}
      {/* ==================================================================== */}
      {activeTab === 'profiles' && (
        <section className="bg-white rounded-2xl p-6 border border-[#234B24]/8 shadow-sm space-y-6">
          <div className="flex flex-col md:flex-row md:items-center justify-between gap-3 pb-3 border-b border-[#234B24]/10">
            <div>
              <h2 className="text-base font-extrabold text-[#1B1F1A] flex items-center gap-2">
                <Users className="w-5 h-5 text-[#3B82F6]" />
                <span>Direktori Kontributor &amp; Riwayat Jejak WISGO</span>
              </h2>
              <p className="text-xs text-[#4A5248] mt-0.5">
                Peringkat kontributor berbasis Grading Bintang (1–5 ★) dari kunjungan Check-in GPS radius lokasi terdekat, usulan destinasi disetujui, dan partisipasi Trip Go.
              </p>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <div className="relative">
                <Search className="w-4 h-4 absolute left-3 top-2.5 text-[#767676]" />
                <input
                  type="text"
                  value={profileSearchTerm}
                  onChange={(e) => setProfileSearchTerm(e.target.value)}
                  placeholder="Cari nama atau email..."
                  className="pl-9 pr-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                />
              </div>
              <select
                value={sourceFilter}
                onChange={(e) => setSourceFilter(e.target.value as 'ALL' | JejakWisgoSource)}
                className="px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
              >
                <option value="ALL">Semua Sumber Aktivitas</option>
                <option value="GPS_CHECKIN">Check-in GPS Radius</option>
                <option value="TRIP_GO">Trip Go</option>
              </select>
            </div>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-5">
            {filteredProfiles.map((user) => {
              const computedGrade = calculateContributorStarGrade(
                user.visited_count + (user.approved_proposals ?? 0)
              );
              const starCount = user.star_grade || computedGrade.stars;
              const tierLabel = user.level_name || computedGrade.name;
              return (
                <div
                  key={user.id}
                  className="p-5 rounded-3xl border border-[#CFD8BE] bg-[#F6F3EC]/50 flex flex-col justify-between space-y-4"
                >
                  <div className="space-y-3.5">
                    <div className="flex items-start gap-3">
                      <img
                        src={user.google_avatar}
                        alt={user.full_name}
                        className="w-12 h-12 rounded-2xl object-cover border-2 border-[#234B24]"
                      />
                      <div className="flex-1 min-w-0">
                        <div className="flex items-center gap-1.5 flex-wrap">
                          <h3 className="text-sm font-black truncate">{user.full_name}</h3>
                          {user.is_google_auth && (
                            <span className="px-1.5 py-0.5 rounded text-[9px] font-black bg-blue-100 text-blue-700 inline-flex items-center gap-0.5">
                              <Shield className="w-2.5 h-2.5" /> Google Verified
                            </span>
                          )}
                        </div>
                        <span className="text-[11px] text-[#767676] block truncate">{user.email}</span>
                        <div className="flex items-center gap-2 mt-1.5 flex-wrap">
                          <img src={getLevelBadgeSvg(starCount)} alt="" className="w-5 h-6" />
                          {renderStarGrade(starCount)}
                          <span className="px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-[#234B24]/10 text-[#234B24]">
                            {tierLabel}
                          </span>
                        </div>
                      </div>
                    </div>

                    {/* 3 Metrik Kontribusi Nyata + Grading Bintang */}
                    <div className="grid grid-cols-3 gap-2 text-center">
                      <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                        <span className="text-[10px] text-[#767676] block">Dikunjungi</span>
                        <strong className="text-sm font-black text-[#234B24]">
                          {user.visited_count} / {destinations.length}
                        </strong>
                      </div>
                      <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                        <span className="text-[10px] text-[#767676] block">Usulan Disetujui</span>
                        <strong className="text-sm font-black text-[#1B1F1A]">
                          {user.approved_proposals ?? 0}
                        </strong>
                      </div>
                      <div className="p-2 rounded-xl bg-white border border-[#234B24]/10">
                        <span className="text-[10px] text-[#767676] block">Trip Go</span>
                        <strong className="text-sm font-black text-[#1B1F1A]">{user.total_trips}</strong>
                      </div>
                    </div>

                    <div className="space-y-1.5">
                      <span className="text-[10px] font-black uppercase text-[#4A5248] block">
                        Jejak GPS Terakhir:
                      </span>
                      {user.experience_history.slice(0, 2).map((exp, idx) => (
                        <div
                          key={idx}
                          className="p-2.5 rounded-xl bg-white border border-[#234B24]/10 text-xs flex items-center justify-between gap-2"
                        >
                          <div className="min-w-0">
                            <strong className="block truncate">{exp.destination_name}</strong>
                            <div className="flex items-center gap-1.5 mt-0.5">
                              <span
                                className={`px-1.5 py-0.5 rounded text-[9px] font-bold ${SOURCE_LABELS[exp.source]?.color || 'bg-gray-100'
                                  }`}
                              >
                                {SOURCE_LABELS[exp.source]?.label || exp.source}
                              </span>
                              <span className="text-[10px] text-[#767676]">
                                Stempel #{exp.stamp_number}
                              </span>
                            </div>
                          </div>
                          <span className="text-[10px] font-bold text-[#234B24] shrink-0">
                            {exp.status === 'verified' ? 'Terverifikasi' : 'Menunggu'}
                          </span>
                        </div>
                      ))}
                    </div>
                  </div>

                  <button
                    type="button"
                    onClick={() => setSelectedUserForDetail(user)}
                    className="w-full min-h-[40px] px-3 py-2 rounded-xl bg-[#234B24] text-white text-xs font-bold flex items-center justify-center gap-1.5"
                  >
                    <FileCheck className="w-3.5 h-3.5" />
                    <span>Lihat &amp; Validasi Jejak ({user.experience_history.length})</span>
                  </button>
                </div>
              );
            })}
          </div>
        </section>
      )}

      {/* MODAL BUAT/EDIT TANTANGAN */}
      {isModalOpen && (
        <div role="dialog" aria-modal="true" className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm">
          <div className="bg-white rounded-[28px] w-full max-w-xl p-6 shadow-2xl max-h-[90vh] flex flex-col overflow-hidden">
            <div className="flex items-center justify-between pb-3 border-b border-[#E4E9DA]">
              <h3 className="text-base font-extrabold">
                {editingChallenge ? 'Edit Tantangan' : 'Buat Tantangan GPS Lokasi Terdekat'}
              </h3>
              <button type="button" onClick={() => setIsModalOpen(false)} className="p-1.5">
                <X className="w-5 h-5" />
              </button>
            </div>

            <form onSubmit={handleSaveChallenge} className="mt-4 space-y-4 overflow-y-auto pr-1">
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
                <label className="block text-xs font-bold mb-1">Tagline Check-In GPS</label>
                <input
                  type="text"
                  value={formTagline}
                  onChange={(e) => setFormTagline(e.target.value)}
                  className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs"
                />
              </div>
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block text-xs font-bold mb-1">Master Kategori</label>
                  <select
                    value={formCategory}
                    onChange={(e) => setFormCategory(e.target.value)}
                    className="w-full min-h-[42px] px-3 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold"
                  >
                    {destCategories.map((c) => (
                      <option key={c.id} value={c.name}>
                        {c.name}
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
                    <option value="Sertifikat & Lencana">E-Sertifikat Gubernur &amp; Lencana</option>
                    <option value="Badge Khusus">Lencana Khusus</option>
                    <option value="Voucher">Voucher Wisata Nagari</option>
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
                    value={formTargetCount}
                    onChange={(e) => setFormTargetCount(Number(e.target.value))}
                    className="w-full min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold mb-1">Radius GPS (meter)</label>
                  <input
                    type="number"
                    min={50}
                    max={1000}
                    step={25}
                    value={formGpsRadiusM}
                    onChange={(e) => setFormGpsRadiusM(Number(e.target.value))}
                    className="w-full min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono font-bold text-[#234B24]"
                  />
                </div>
                <div>
                  <label className="block text-xs font-bold mb-1">Durasi (Hari)</label>
                  <input
                    type="number"
                    min={7}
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
                <label className="block text-xs font-bold mb-1">Destinasi Sasaran</label>
                <div className="max-h-32 overflow-y-auto p-2.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] space-y-1">
                  {destinations.map((d) => (
                    <label key={d.id} className="flex items-center gap-2 text-xs cursor-pointer">
                      <input
                        type="checkbox"
                        checked={formSelectedDests.includes(d.name)}
                        onChange={(e) =>
                          setFormSelectedDests((prev) =>
                            e.target.checked ? [...prev, d.name] : prev.filter((n) => n !== d.name)
                          )
                        }
                      />
                      <span>{d.name}</span>
                    </label>
                  ))}
                </div>
              </div>
              <div className="pt-3 border-t flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setIsModalOpen(false)}
                  className="px-4 py-2 rounded-xl text-xs font-bold text-[#4A5248]"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="px-5 py-2 rounded-xl bg-[#234B24] text-white text-xs font-bold"
                >
                  Simpan Tantangan
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* MODAL TERBITKAN HADIAH */}
      {selectedClaimForReward && (
        <div role="dialog" aria-modal="true" className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm">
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
                onClick={() => setSelectedClaimForReward(null)}
                className="px-4 py-2 rounded-xl text-xs font-bold text-[#4A5248]"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={handleConfirmSendReward}
                className="px-5 py-2 rounded-xl bg-[#234B24] text-white text-xs font-bold"
              >
                Konfirmasi &amp; Terbitkan
              </button>
            </div>
          </div>
        </div>
      )}

      {/* MODAL VALIDASI JEJAK WISGO */}
      {selectedUserForDetail && (
        <div role="dialog" aria-modal="true" className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm">
          <div className="bg-white rounded-[28px] w-full max-w-lg p-6 shadow-2xl space-y-4 max-h-[85vh] overflow-y-auto">
            <div className="flex items-center justify-between pb-3 border-b">
              <div>
                <h3 className="text-base font-extrabold">{selectedUserForDetail.full_name}</h3>
                <div className="flex items-center gap-2 mt-1 flex-wrap text-xs text-[#4A5248]">
                  {renderStarGrade(selectedUserForDetail.star_grade || selectedUserForDetail.current_level)}
                  <span className="font-bold text-[#234B24]">{selectedUserForDetail.level_name}</span>
                  <span>
                    · {selectedUserForDetail.visited_count}/{destinations.length} Destinasi ·{' '}
                    {selectedUserForDetail.approved_proposals ?? 0} Usulan Disetujui
                  </span>
                </div>
              </div>
              <button type="button" onClick={() => setSelectedUserForDetail(null)}>
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="space-y-2.5">
              {selectedUserForDetail.experience_history.map((item, idx) => (
                <div
                  key={item.id || idx}
                  className="p-3.5 rounded-2xl bg-[#F6F3EC] border border-[#CFD8BE] flex items-start justify-between gap-3"
                >
                  <div className="space-y-1 text-xs">
                    <div className="font-extrabold text-[#1B1F1A]">{item.destination_name}</div>
                    <div className="flex flex-wrap items-center gap-1.5">
                      <span
                        className={`px-2 py-0.5 rounded text-[10px] font-bold ${SOURCE_LABELS[item.source]?.color || 'bg-gray-100'
                          }`}
                      >
                        {SOURCE_LABELS[item.source]?.label || item.source}
                      </span>
                      <span className="text-[10px] font-mono font-bold text-[#234B24]">
                        Stempel #{item.stamp_number}
                      </span>
                      <span className="text-[10px] text-[#767676]">{item.date}</span>
                    </div>
                    {item.notes && <p className="text-[11px] text-[#4A5248]">{item.notes}</p>}
                  </div>
                  <div className="shrink-0 text-right">
                    {item.status === 'verified' ? (
                      <span className="inline-flex items-center gap-1 text-[10px] font-bold text-[#166534] mt-1">
                        <CheckCircle2 className="w-3.5 h-3.5" /> Terverifikasi GPS
                      </span>
                    ) : (
                      <button
                        type="button"
                        onClick={() => handleVerifyJejakItem(selectedUserForDetail.id, idx)}
                        className="mt-1 px-2.5 py-1 rounded-lg bg-[#234B24] text-white text-[10px] font-bold"
                      >
                        Verifikasi Kunjungan
                      </button>
                    )}
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
