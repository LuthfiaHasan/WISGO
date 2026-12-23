import React, { useEffect, useMemo, useState } from 'react';
import { TablePagination, usePagination } from './ui/TablePagination';
import {
  Compass,
  Footprints,
  MapPin,
  Mountain,
  Plus,
  RefreshCw,
  ShieldAlert,
  Trash2,
  Droplets,
  Edit3,
  Clock,
  Navigation,
} from 'lucide-react';
import {
  Destination,
  DestinationTrail,
  TrailCheckpoint,
  TrailCheckpointType,
} from '../types/contract';
import { DestinationTrailsRepo } from '../services/dbRepository';
import {
  fetchDestinationTrailsWithBridge,
  saveDestinationTrailWithBridge,
} from '../services/api';
import { ModalShell } from './ui/ModalShell';
import { SearchableSelect } from './ui/SearchableSelect';
import { StatusBadge } from './ui/StatusBadge';
import { formatDateIndo } from '../utils/formatters';

interface DestinationTrailsSubTabProps {
  destinations: Destination[];
  showToast?: (msg: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
  onTrailsChanged?: (trails: DestinationTrail[]) => void;
}

const DIFFICULTY_OPTIONS = [
  'Mudah',
  'Mudah - Sedang',
  'Sedang',
  'Sedang - Curam',
  'Curam / Ekstrem',
] as const;

const CHECKPOINT_TYPE_LABELS: Record<TrailCheckpointType, string> = {
  trailhead: 'Parkiran / Posko Awal',
  checkpoint: 'Pos / Titik Pantau',
  water: 'Sumber Air / Sungai',
  danger: 'Titik Waspada',
  destination: 'Titik Akhir Destinasi',
};

const EMPTY_CHECKPOINT: TrailCheckpoint = {
  name: '',
  type: 'checkpoint',
  lat: -0.3,
  lng: 100.37,
  km_from_start: 0,
  note: '',
};

export const DestinationTrailsSubTab: React.FC<DestinationTrailsSubTabProps> = ({
  destinations,
  showToast,
  onTrailsChanged,
}) => {
  const [trails, setTrails] = useState<DestinationTrail[]>(() =>
    DestinationTrailsRepo.getAll()
  );
  const [syncing, setSyncing] = useState(false);
  const [backendOnline, setBackendOnline] = useState<boolean | null>(null);
  const [searchQuery, setSearchQuery] = useState('');

  const [isModalOpen, setIsModalOpen] = useState(false);
  const [saving, setSaving] = useState(false);
  const [formDestId, setFormDestId] = useState('');
  const [formTrailName, setFormTrailName] = useState('');
  const [formTrailheadName, setFormTrailheadName] = useState('');
  const [formTrailheadLat, setFormTrailheadLat] = useState('-0.1095');
  const [formTrailheadLng, setFormTrailheadLng] = useState('100.6685');
  const [formDistanceKm, setFormDistanceKm] = useState('2.5');
  const [formWalkMinutes, setFormWalkMinutes] = useState('45');
  const [formElevationGainM, setFormElevationGainM] = useState('120');
  const [formDifficulty, setFormDifficulty] = useState<string>('Sedang');
  const [formGuideRequired, setFormGuideRequired] = useState(false);
  const [formWaterNote, setFormWaterNote] = useState('');
  const [formSafetyNote, setFormSafetyNote] = useState('');
  const [formCheckpoints, setFormCheckpoints] = useState<TrailCheckpoint[]>([]);

  const destMap = useMemo(() => {
    const map = new Map<string, Destination>();
    for (const d of destinations) {
      map.set(d.id, d);
    }
    return map;
  }, [destinations]);

  const syncFromBackend = async (silent = false) => {
    setSyncing(true);
    const res = await fetchDestinationTrailsWithBridge();
    setTrails(res.trails);
    setBackendOnline(res.online);
    onTrailsChanged?.(res.trails);
    setSyncing(false);
    if (!silent) {
      showToast?.(
        res.online
          ? `Jalur trekking disinkronkan dari server (${res.trails.length} jalur aktif).`
          : 'Menampilkan data jalur trekking tersimpan di cache lokal.',
        res.online ? 'success' : 'info'
      );
    }
  };

  useEffect(() => {
    void syncFromBackend(true);
  }, []);

  const openCreateModal = () => {
    const firstUnmapped =
      destinations.find((d) => !trails.some((t) => t.destination_id === d.id)) ||
      destinations[0];
    setFormDestId(firstUnmapped?.id || '');
    setFormTrailName(firstUnmapped ? `Jalur Trekking ${firstUnmapped.name}` : '');
    setFormTrailheadName(
      firstUnmapped ? `Posko Parkir ${firstUnmapped.name}` : ''
    );
    setFormTrailheadLat(String(firstUnmapped?.latitude ?? -0.1095));
    setFormTrailheadLng(String(firstUnmapped?.longitude ?? 100.6685));
    setFormDistanceKm('2.0');
    setFormWalkMinutes('45');
    setFormElevationGainM('120');
    setFormDifficulty('Sedang');
    setFormGuideRequired(false);
    setFormWaterNote('');
    setFormSafetyNote('');
    setFormCheckpoints([
      {
        name: firstUnmapped ? `Posko Parkir ${firstUnmapped.name}` : 'Posko Awal',
        type: 'trailhead',
        lat: firstUnmapped?.latitude ?? -0.1095,
        lng: firstUnmapped?.longitude ?? 100.6685,
        km_from_start: 0,
        note: 'Titik parkir terakhir & persiapan jalan kaki.',
      },
      {
        name: firstUnmapped?.name || 'Titik Utama Destinasi',
        type: 'destination',
        lat: Number(((firstUnmapped?.latitude ?? -0.1095) + 0.006).toFixed(5)),
        lng: Number(((firstUnmapped?.longitude ?? 100.6685) + 0.005).toFixed(5)),
        km_from_start: 2.0,
        note: 'Titik tujuan akhir jalur setapak.',
      },
    ]);
    setIsModalOpen(true);
  };

  const openEditModal = (trail: DestinationTrail) => {
    setFormDestId(trail.destination_id);
    setFormTrailName(trail.trail_name);
    setFormTrailheadName(trail.trailhead_name);
    setFormTrailheadLat(String(trail.trailhead_lat));
    setFormTrailheadLng(String(trail.trailhead_lng));
    setFormDistanceKm(String(trail.distance_km));
    setFormWalkMinutes(String(trail.estimated_walk_minutes));
    setFormElevationGainM(String(trail.elevation_gain_m));
    setFormDifficulty(trail.difficulty || 'Sedang');
    setFormGuideRequired(Boolean(trail.guide_required));
    setFormWaterNote(trail.water_sources_note || '');
    setFormSafetyNote(trail.safety_notes || '');
    setFormCheckpoints(
      trail.checkpoints?.length ? trail.checkpoints.map((c) => ({ ...c })) : []
    );
    setIsModalOpen(true);
  };

  const handleSaveTrail = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!formDestId.trim() || !formTrailName.trim() || !formTrailheadName.trim()) {
      showToast?.('Lengkapi destinasi, nama jalur, dan nama posko awal.', 'warning');
      return;
    }

    const trailheadLat = Number(formTrailheadLat);
    const trailheadLng = Number(formTrailheadLng);
    if (!Number.isFinite(trailheadLat) || !Number.isFinite(trailheadLng)) {
      showToast?.('Koordinat GPS posko awal harus berupa angka valid.', 'warning');
      return;
    }

    const cleanCheckpoints = formCheckpoints
      .filter((cp) => cp.name.trim())
      .map((cp) => ({
        ...cp,
        name: cp.name.trim(),
        lat: Number.isFinite(Number(cp.lat)) ? Number(cp.lat) : trailheadLat,
        lng: Number.isFinite(Number(cp.lng)) ? Number(cp.lng) : trailheadLng,
        km_from_start: Number.isFinite(Number(cp.km_from_start))
          ? Number(cp.km_from_start)
          : 0,
      }));

    const waypoints: [number, number][] =
      cleanCheckpoints.length >= 2
        ? cleanCheckpoints.map((cp) => [cp.lat, cp.lng])
        : [
            [trailheadLat, trailheadLng],
            [
              Number((trailheadLat + 0.005).toFixed(5)),
              Number((trailheadLng + 0.004).toFixed(5)),
            ],
          ];

    setSaving(true);
    const { trails: nextTrails, syncedRemote } = await saveDestinationTrailWithBridge(
      formDestId,
      {
        trail_name: formTrailName.trim(),
        trailhead_name: formTrailheadName.trim(),
        trailhead_lat: trailheadLat,
        trailhead_lng: trailheadLng,
        distance_km: Math.max(0.1, Number(formDistanceKm) || 1),
        estimated_walk_minutes: Math.max(5, Math.round(Number(formWalkMinutes) || 30)),
        elevation_gain_m: Math.max(0, Math.round(Number(formElevationGainM) || 0)),
        difficulty: formDifficulty,
        guide_required: formGuideRequired,
        water_sources_note: formWaterNote.trim(),
        safety_notes: formSafetyNote.trim(),
        waypoints,
        checkpoints: cleanCheckpoints,
      }
    );
    setSaving(false);
    setTrails(nextTrails);
    onTrailsChanged?.(nextTrails);
    setIsModalOpen(false);
    showToast?.(
      syncedRemote
        ? `Jalur "${formTrailName.trim()}" tersimpan dan tersinkron ke peta offline.`
        : `Jalur "${formTrailName.trim()}" disimpan di cache lokal (siap disinkronkan saat server aktif).`,
      syncedRemote ? 'success' : 'info'
    );
  };

  const handleDeleteTrail = (trail: DestinationTrail) => {
    const next = DestinationTrailsRepo.delete(trail.id);
    setTrails(next);
    onTrailsChanged?.(next);
    showToast?.(`Jalur "${trail.trail_name}" dihapus dari daftar lokal.`, 'info');
  };

  const filteredTrails = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    if (!q) return trails;
    return trails.filter((t) => {
      const destName = destMap.get(t.destination_id)?.name || '';
      return (
        t.trail_name.toLowerCase().includes(q) ||
        t.trailhead_name.toLowerCase().includes(q) ||
        destName.toLowerCase().includes(q) ||
        t.difficulty.toLowerCase().includes(q)
      );
    });
  }, [trails, searchQuery, destMap]);

  const trailsPagination = usePagination(filteredTrails, 8);

  return (
    <div className="space-y-4">
      <div className="bg-white rounded-3xl border border-[#234B24]/10 p-5 shadow-sm flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div className="space-y-1">
          <div className="flex items-center gap-2 flex-wrap">
            <h2 className="text-base font-extrabold text-[#1B1F1A]">
              Jalur Trekking Peta Offline
            </h2>
            <StatusBadge tone={backendOnline === true ? 'success' : 'neutral'}>
              {backendOnline === true
                ? 'Sinkron Server'
                : backendOnline === false
                  ? 'Cache Lokal'
                  : 'Memeriksa...'}
            </StatusBadge>
          </div>
          <p className="text-xs text-[#4A5248] max-w-2xl">
            Rute jalan kaki dari posko parkir terakhir hingga titik destinasi untuk navigasi
            peta offline beserta peringatan keluar jalur (&gt;60 m).
          </p>
        </div>

        <div className="flex items-center gap-2 shrink-0 flex-wrap">
          <button
            type="button"
            onClick={() => void syncFromBackend(false)}
            disabled={syncing}
            className="h-10 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-bold text-[#234B24] hover:bg-[#EAE4D8] inline-flex items-center gap-1.5 transition"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${syncing ? 'animate-spin' : ''}`} />
            <span>Segarkan</span>
          </button>
          <button
            type="button"
            onClick={openCreateModal}
            className="h-10 px-4 rounded-xl bg-[#234B24] text-white text-xs font-bold hover:bg-[#1B3A1C] inline-flex items-center gap-1.5 shadow-sm transition"
          >
            <Plus className="w-4 h-4" />
            <span>Tambah Jalur</span>
          </button>
        </div>
      </div>

      <div className="bg-white rounded-3xl border border-[#234B24]/10 p-4 shadow-sm flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <input
          type="search"
          value={searchQuery}
          onChange={(e) => setSearchQuery(e.target.value)}
          placeholder="Cari nama jalur, destinasi, atau posko parkir..."
          className="w-full sm:max-w-md h-10 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-medium text-[#1B1F1A] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#234B24]"
        />
        <span className="text-xs font-bold text-[#4A5248]">
          {filteredTrails.length} dari {trails.length} jalur trekking aktif
        </span>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
        {trailsPagination.paginatedItems.map((trail) => {
          const dest = destMap.get(trail.destination_id);
          return (
            <article
              key={trail.id}
              className="bg-white rounded-3xl border border-[#234B24]/10 p-5 shadow-sm flex flex-col justify-between gap-4"
            >
              <div className="space-y-3">
                <div className="flex items-start justify-between gap-3">
                  <div>
                    <div className="flex items-center gap-2 flex-wrap">
                      <span className="text-[11px] font-bold uppercase tracking-wider text-[#234B24]">
                        {dest?.name || trail.destination_id}
                      </span>
                      <StatusBadge
                        tone={
                          trail.difficulty.toLowerCase().includes('curam') ||
                          trail.difficulty.toLowerCase().includes('ekstrem')
                            ? 'warning'
                            : 'info'
                        }
                      >
                        {trail.difficulty}
                      </StatusBadge>
                      {trail.guide_required && (
                        <StatusBadge tone="danger">Wajib Pemandu</StatusBadge>
                      )}
                    </div>
                    <h3 className="text-sm font-extrabold text-[#1B1F1A] mt-1">
                      {trail.trail_name}
                    </h3>
                  </div>

                  <div className="flex items-center gap-1 shrink-0">
                    <button
                      type="button"
                      onClick={() => openEditModal(trail)}
                      aria-label={`Edit jalur ${trail.trail_name}`}
                      className="p-2 rounded-xl text-[#234B24] hover:bg-[#F6F3EC] transition"
                    >
                      <Edit3 className="w-4 h-4" />
                    </button>
                    <button
                      type="button"
                      onClick={() => handleDeleteTrail(trail)}
                      aria-label={`Hapus jalur ${trail.trail_name}`}
                      className="p-2 rounded-xl text-rose-600 hover:bg-rose-50 transition"
                    >
                      <Trash2 className="w-4 h-4" />
                    </button>
                  </div>
                </div>

                <div className="flex items-center gap-2 text-xs text-[#4A5248]">
                  <MapPin className="w-3.5 h-3.5 text-[#234B24] shrink-0" />
                  <span className="font-semibold text-[#1B1F1A]">
                    Posko Awal:
                  </span>
                  <span className="truncate">{trail.trailhead_name}</span>
                </div>

                <div className="grid grid-cols-3 gap-2 pt-1">
                  <div className="rounded-2xl bg-[#F6F3EC] px-3 py-2">
                    <div className="text-[10px] font-bold text-[#4A5248] flex items-center gap-1">
                      <Footprints className="w-3 h-3" /> Panjang Jalur
                    </div>
                    <div className="text-xs font-extrabold text-[#1B1F1A] mt-0.5">
                      {trail.distance_km} km
                    </div>
                  </div>
                  <div className="rounded-2xl bg-[#F6F3EC] px-3 py-2">
                    <div className="text-[10px] font-bold text-[#4A5248] flex items-center gap-1">
                      <Clock className="w-3 h-3" /> Jalan Kaki
                    </div>
                    <div className="text-xs font-extrabold text-[#1B1F1A] mt-0.5">
                      ±{trail.estimated_walk_minutes} mnt
                    </div>
                  </div>
                  <div className="rounded-2xl bg-[#F6F3EC] px-3 py-2">
                    <div className="text-[10px] font-bold text-[#4A5248] flex items-center gap-1">
                      <Mountain className="w-3 h-3" /> Elevasi
                    </div>
                    <div className="text-xs font-extrabold text-[#1B1F1A] mt-0.5">
                      +{trail.elevation_gain_m} m
                    </div>
                  </div>
                </div>

                {trail.checkpoints.length > 0 && (
                  <div className="space-y-1.5 pt-1">
                    <div className="text-[11px] font-bold text-[#4A5248] flex items-center gap-1.5">
                      <Navigation className="w-3 h-3 text-[#234B24]" />
                      <span>
                        Titik Pos Jalur ({trail.checkpoints.length} pos ·{' '}
                        {trail.waypoints.length} titik rute)
                      </span>
                    </div>
                    <div className="flex flex-wrap gap-1.5">
                      {trail.checkpoints.map((cp, i) => (
                        <span
                          key={`${trail.id}-cp-${i}`}
                          className="px-2.5 py-1 rounded-full bg-[#F6F3EC] border border-[#234B24]/10 text-[11px] font-semibold text-[#1B1F1A]"
                        >
                          {cp.name} ({cp.km_from_start} km)
                        </span>
                      ))}
                    </div>
                  </div>
                )}

                {(trail.water_sources_note || trail.safety_notes) && (
                  <div className="space-y-1 text-[11px] text-[#4A5248] border-t border-[#234B24]/10 pt-2.5">
                    {trail.water_sources_note && (
                      <p className="flex items-start gap-1.5">
                        <Droplets className="w-3.5 h-3.5 text-sky-600 shrink-0 mt-0.5" />
                        <span>{trail.water_sources_note}</span>
                      </p>
                    )}
                    {trail.safety_notes && (
                      <p className="flex items-start gap-1.5">
                        <ShieldAlert className="w-3.5 h-3.5 text-amber-600 shrink-0 mt-0.5" />
                        <span>{trail.safety_notes}</span>
                      </p>
                    )}
                  </div>
                )}
              </div>

              <div className="flex items-center justify-between text-[11px] text-[#5A6657] border-t border-[#234B24]/10 pt-2.5">
                <span className="inline-flex items-center gap-1">
                  <Compass className="w-3 h-3 text-[#234B24]" />
                  Siap peta offline &amp; Off-Trail Alert
                </span>
                <span>
                  Diperbarui {formatDateIndo(trail.updated_at)}
                </span>
              </div>
            </article>
          );
        })}

        {filteredTrails.length === 0 && (
          <div className="lg:col-span-2 bg-white rounded-3xl border border-[#234B24]/10 p-10 text-center text-sm text-[#4A5248]">
            Belum ada jalur trekking yang cocok dengan pencarian Anda.
          </div>
        )}
      </div>

      {filteredTrails.length > 0 && (
        <div className="bg-white rounded-2xl border border-[#234B24]/10 overflow-hidden shadow-sm">
          <TablePagination
            currentPage={trailsPagination.currentPage}
            pageSize={trailsPagination.pageSize}
            totalItems={trailsPagination.totalItems}
            totalPages={trailsPagination.totalPages}
            startIndex={trailsPagination.startIndex}
            endIndex={trailsPagination.endIndex}
            onPageChange={trailsPagination.setCurrentPage}
            onPageSizeChange={trailsPagination.setPageSize}
            itemLabel="jalur trekking"
            pageSizeOptions={[6, 8, 16, 30]}
            className="border-t-0"
          />
        </div>
      )}

      <ModalShell
        isOpen={isModalOpen}
        onClose={() => setIsModalOpen(false)}
        title="Kelola Jalur Trekking Offline"
        subtitle="Rute jalan kaki yang disinkronkan ke peta offline"
        maxWidthClass="max-w-2xl"
        footer={
          <div className="flex items-center justify-end gap-2">
            <button
              type="button"
              onClick={() => setIsModalOpen(false)}
              className="h-10 px-4 rounded-xl border border-[#234B24]/20 text-xs font-bold text-[#1B1F1A] hover:bg-[#F6F3EC]"
            >
              Batal
            </button>
            <button
              type="submit"
              form="trail-editor-form"
              disabled={saving}
              className="h-10 px-5 rounded-xl bg-[#234B24] text-white text-xs font-bold hover:bg-[#1B3A1C] disabled:opacity-60"
            >
              {saving ? 'Menyimpan...' : 'Simpan Jalur Trekking'}
            </button>
          </div>
        }
      >
        <form id="trail-editor-form" onSubmit={handleSaveTrail} className="space-y-4">
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Destinasi Tujuan *
              </label>
              <SearchableSelect
                ariaLabel="Pilih destinasi tujuan jalur trekking"
                value={formDestId}
                onChange={(val) => setFormDestId(val)}
                searchPlaceholder="Cari nama destinasi atau kab/kota…"
                emptyText="Destinasi tidak ditemukan."
                className="w-full"
                buttonClassName="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 hover:border-[#234B24]/40 text-xs font-semibold text-[#1B1F1A]"
                options={destinations.map((d) => ({
                  value: d.id,
                  label: `${d.name} (${d.city_regency})`,
                  description: d.category,
                  keywords: `${d.id} ${d.city_regency}`,
                }))}
              />
            </div>
            <div>
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Nama Jalur Trekking *
              </label>
              <input
                type="text"
                required
                value={formTrailName}
                onChange={(e) => setFormTrailName(e.target.value)}
                placeholder="Misal: Jalur Hutan Gamaran — Air Terjun Nyarai"
                className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-medium text-[#1B1F1A]"
              />
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
            <div className="sm:col-span-1">
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Posko / Parkiran Awal *
              </label>
              <input
                type="text"
                required
                value={formTrailheadName}
                onChange={(e) => setFormTrailheadName(e.target.value)}
                placeholder="Posko Pokdarwis / Parkiran"
                className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-medium text-[#1B1F1A]"
              />
            </div>
            <div>
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Lintang Posko (Lat) *
              </label>
              <input
                type="number"
                step="any"
                required
                value={formTrailheadLat}
                onChange={(e) => setFormTrailheadLat(e.target.value)}
                className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-mono text-[#1B1F1A]"
              />
            </div>
            <div>
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Bujur Posko (Lng) *
              </label>
              <input
                type="number"
                step="any"
                required
                value={formTrailheadLng}
                onChange={(e) => setFormTrailheadLng(e.target.value)}
                className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-mono text-[#1B1F1A]"
              />
            </div>
          </div>

          <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
            <div>
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Jarak Jalan (km)
              </label>
              <input
                type="number"
                step="0.1"
                min="0.1"
                value={formDistanceKm}
                onChange={(e) => setFormDistanceKm(e.target.value)}
                className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-bold text-[#1B1F1A]"
              />
            </div>
            <div>
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Durasi (menit)
              </label>
              <input
                type="number"
                min="5"
                value={formWalkMinutes}
                onChange={(e) => setFormWalkMinutes(e.target.value)}
                className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-bold text-[#1B1F1A]"
              />
            </div>
            <div>
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Elevasi (+m)
              </label>
              <input
                type="number"
                min="0"
                value={formElevationGainM}
                onChange={(e) => setFormElevationGainM(e.target.value)}
                className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-bold text-[#1B1F1A]"
              />
            </div>
            <div>
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Tingkat Medan
              </label>
              <select
                value={formDifficulty}
                onChange={(e) => setFormDifficulty(e.target.value)}
                className="w-full h-10 px-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-semibold text-[#1B1F1A]"
              >
                {DIFFICULTY_OPTIONS.map((opt) => (
                  <option key={opt} value={opt}>
                    {opt}
                  </option>
                ))}
              </select>
            </div>
          </div>

          <label className="flex items-center gap-2.5 px-3.5 py-2.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/10 cursor-pointer">
            <input
              type="checkbox"
              checked={formGuideRequired}
              onChange={(e) => setFormGuideRequired(e.target.checked)}
              className="w-4 h-4 accent-[#234B24]"
            />
            <span className="text-xs font-bold text-[#1B1F1A]">
              Wajib didampingi pemandu lokal / Pokdarwis
            </span>
          </label>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Catatan Sumber Air &amp; Logistik
              </label>
              <textarea
                rows={2}
                value={formWaterNote}
                onChange={(e) => setFormWaterNote(e.target.value)}
                placeholder="Info warung, mata air, atau rekomendasi bekal air..."
                className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs text-[#1B1F1A]"
              />
            </div>
            <div>
              <label className="block text-xs font-bold text-[#1B1F1A] mb-1">
                Catatan Keselamatan Jalur
              </label>
              <textarea
                rows={2}
                value={formSafetyNote}
                onChange={(e) => setFormSafetyNote(e.target.value)}
                placeholder="Peringatan jalur licin, penyeberangan sungai, blank spot..."
                className="w-full p-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs text-[#1B1F1A]"
              />
            </div>
          </div>

          <div className="space-y-2.5 pt-1">
            <div className="flex items-center justify-between">
              <span className="text-xs font-extrabold text-[#1B1F1A]">
                Daftar Pos / Titik Penting Jalur ({formCheckpoints.length})
              </span>
              <button
                type="button"
                onClick={() =>
                  setFormCheckpoints((prev) => [
                    ...prev,
                    {
                      ...EMPTY_CHECKPOINT,
                      lat: Number(formTrailheadLat) || -0.3,
                      lng: Number(formTrailheadLng) || 100.37,
                    },
                  ])
                }
                className="text-xs font-bold text-[#234B24] hover:underline inline-flex items-center gap-1"
              >
                <Plus className="w-3.5 h-3.5" /> Tambah Pos
              </button>
            </div>

            <div className="space-y-2 max-h-56 overflow-y-auto overscroll-contain pr-1">
              {formCheckpoints.map((cp, idx) => (
                <div
                  key={`edit-cp-${idx}`}
                  className="p-3 rounded-2xl bg-[#F6F3EC] border border-[#234B24]/10 grid grid-cols-1 sm:grid-cols-12 gap-2 items-center"
                >
                  <input
                    type="text"
                    value={cp.name}
                    onChange={(e) => {
                      const next = [...formCheckpoints];
                      next[idx] = { ...next[idx], name: e.target.value };
                      setFormCheckpoints(next);
                    }}
                    placeholder="Nama pos / jembatan / titik akhir"
                    className="sm:col-span-4 h-9 px-2.5 rounded-lg bg-white border border-[#234B24]/15 text-xs font-semibold"
                  />
                  <select
                    value={cp.type}
                    onChange={(e) => {
                      const next = [...formCheckpoints];
                      next[idx] = { ...next[idx], type: e.target.value };
                      setFormCheckpoints(next);
                    }}
                    className="sm:col-span-3 h-9 px-2 rounded-lg bg-white border border-[#234B24]/15 text-[11px] font-semibold"
                  >
                    {(Object.keys(CHECKPOINT_TYPE_LABELS) as TrailCheckpointType[]).map(
                      (k) => (
                        <option key={k} value={k}>
                          {CHECKPOINT_TYPE_LABELS[k]}
                        </option>
                      )
                    )}
                  </select>
                  <input
                    type="number"
                    step="0.1"
                    min="0"
                    value={cp.km_from_start}
                    onChange={(e) => {
                      const next = [...formCheckpoints];
                      next[idx] = {
                        ...next[idx],
                        km_from_start: Number(e.target.value) || 0,
                      };
                      setFormCheckpoints(next);
                    }}
                    placeholder="Km"
                    aria-label="Km dari awal"
                    className="sm:col-span-2 h-9 px-2 rounded-lg bg-white border border-[#234B24]/15 text-xs font-bold"
                  />
                  <div className="sm:col-span-2 flex gap-1">
                    <input
                      type="number"
                      step="any"
                      value={cp.lat}
                      onChange={(e) => {
                        const next = [...formCheckpoints];
                        next[idx] = { ...next[idx], lat: Number(e.target.value) };
                        setFormCheckpoints(next);
                      }}
                      aria-label="Lintang pos"
                      className="w-1/2 h-9 px-1.5 rounded-lg bg-white border border-[#234B24]/15 text-[10px] font-mono"
                    />
                    <input
                      type="number"
                      step="any"
                      value={cp.lng}
                      onChange={(e) => {
                        const next = [...formCheckpoints];
                        next[idx] = { ...next[idx], lng: Number(e.target.value) };
                        setFormCheckpoints(next);
                      }}
                      aria-label="Bujur pos"
                      className="w-1/2 h-9 px-1.5 rounded-lg bg-white border border-[#234B24]/15 text-[10px] font-mono"
                    />
                  </div>
                  <button
                    type="button"
                    onClick={() =>
                      setFormCheckpoints((prev) => prev.filter((_, i) => i !== idx))
                    }
                    aria-label="Hapus pos"
                    className="sm:col-span-1 p-1.5 text-rose-600 hover:bg-rose-50 rounded-lg justify-self-end"
                  >
                    <Trash2 className="w-3.5 h-3.5" />
                  </button>
                </div>
              ))}
            </div>
          </div>
        </form>
      </ModalShell>
    </div>
  );
};
