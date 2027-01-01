import React, { useEffect, useId, useMemo, useRef, useState } from 'react';
import {
  Camera,
  Compass,
  Edit3,
  Layers,
  Maximize2,
  Minimize2,
  Plus,
  RotateCcw,
  Save,
  Trash2,
  X,
  ZoomIn,
  ZoomOut,
} from 'lucide-react';
import { Destination, PanoramaScene } from '../types/contract';
import {
  deleteDestinationScene,
  fetchDestinationScenes360,
  saveDestinationScene,
} from '../services/api';
import { ImageDropzone } from '../components/ImageDropzone';
import { wisgoConfirm } from '../components/ui/WisgoDialogHost';
import { SearchableSelect } from '../components/ui/SearchableSelect';
import { sanitizePlainText } from '../utils/inputSecurity';

interface Studio360PageProps {
  destinations: Destination[];
  onUpdateDestinations: (updated: Destination[]) => void;
  showToast: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
  initialDestId?: string;
  initialTab?: 'panorama';
}

const FALLBACK_PANORAMA = '/assets/synced/panorama_sumbar_default.jpg';
const MIN_ZOOM = 1.0;
const MAX_ZOOM = 2.2;
const ZOOM_STEP = 0.2;
const MIN_PITCH = -22;
const MAX_PITCH = 22;

const normalizeYaw = (yaw: number): number =>
  ((((yaw + 180) % 360) + 360) % 360) - 180;

const clampPitch = (pitch: number): number =>
  Math.max(MIN_PITCH, Math.min(MAX_PITCH, pitch));

const clampZoom = (zoom: number): number =>
  Math.max(MIN_ZOOM, Math.min(MAX_ZOOM, Number(zoom.toFixed(1))));

const getSceneTypeLabel = (sceneType?: 'aerial' | 'ground'): string =>
  sceneType === 'ground' ? 'Ground' : 'Aerial';

const destinationNameCollator = new Intl.Collator('id', {
  numeric: true,
  sensitivity: 'base',
});

export const Studio360Page: React.FC<Studio360PageProps> = ({
  destinations,
  onUpdateDestinations,
  showToast,
  initialDestId,
}) => {
  const destSelectId = useId();
  const modalTitleId = useId();
  const sceneTitleInputId = useId();
  const sceneTypeSelectId = useId();
  const sceneYawInputId = useId();
  const scenePitchInputId = useId();
  const [selectedDestId, setSelectedDestId] = useState<string>(
    initialDestId || destinations[0]?.id || 'dest-001'
  );

  useEffect(() => {
    if (initialDestId) setSelectedDestId(initialDestId);
  }, [initialDestId]);

  const sortedDestinationGroups = useMemo(() => {
    const sorted = [...destinations].sort((a, b) =>
      destinationNameCollator.compare(a.name, b.name)
    );
    const withScenes = sorted.filter((d) => (d.scenes_360?.length || 0) > 0);
    const withoutScenes = sorted.filter((d) => (d.scenes_360?.length || 0) === 0);
    return { withScenes, withoutScenes, totalWithScenes: withScenes.length };
  }, [destinations]);

  // Tarik daftar scene 360° terbaru dari server setiap kali destinasi aktif diganti
  const onUpdateDestinationsRef = useRef(onUpdateDestinations);
  onUpdateDestinationsRef.current = onUpdateDestinations;

  const selectedDestination = useMemo(
    () =>
      destinations.find((d) => d.id === selectedDestId) ||
      sortedDestinationGroups.withScenes[0] ||
      destinations[0],
    [destinations, selectedDestId, sortedDestinationGroups.withScenes]
  );

  // Pastikan selectedDestId selalu sinkron ke UUID destinasi live setelah data server dimuat
  useEffect(() => {
    if (selectedDestination && selectedDestination.id !== selectedDestId) {
      setSelectedDestId(selectedDestination.id);
    }
  }, [selectedDestination, selectedDestId]);

  const effectiveFetchDestId = selectedDestination?.id || selectedDestId;

  useEffect(() => {
    if (!effectiveFetchDestId) return;
    let cancelled = false;
    void fetchDestinationScenes360(effectiveFetchDestId).then((res) => {
      if (!cancelled && res.syncedRemote) {
        onUpdateDestinationsRef.current(res.destinations);
      }
    });
    return () => {
      cancelled = true;
    };
  }, [effectiveFetchDestId]);

  const currentScenes: PanoramaScene[] = selectedDestination?.scenes_360 || [];

  const [selectedSceneId, setSelectedSceneId] = useState<string>(currentScenes[0]?.id || '');

  useEffect(() => {
    if (!currentScenes.some((s) => s.id === selectedSceneId)) {
      setSelectedSceneId(currentScenes[0]?.id || '');
    }
  }, [selectedDestId, currentScenes, selectedSceneId]);

  const activeScene =
    currentScenes.find((s) => s.id === selectedSceneId) || currentScenes[0];

  // ============================================================================
  // STATE TAB 1: PURE PANORAMA 360° VIEWER
  // ============================================================================
  const [cameraYaw, setCameraYaw] = useState<number>(activeScene?.initial_yaw || 0);
  const [cameraPitch, setCameraPitch] = useState<number>(activeScene?.initial_pitch || 0);
  const [zoomLevel, setZoomLevel] = useState<number>(MIN_ZOOM);
  const [isFullscreen, setIsFullscreen] = useState<boolean>(false);
  const [isPanoramaLoading, setIsPanoramaLoading] = useState<boolean>(false);
  const [imageVersion, setImageVersion] = useState<number>(0);
  const [isSavingCamera, setIsSavingCamera] = useState<boolean>(false);

  const canvasContainerRef = useRef<HTMLDivElement>(null);
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const loadedImageRef = useRef<HTMLImageElement | null>(null);
  const isDraggingRef = useRef(false);
  const activePointerIdRef = useRef<number | null>(null);
  const lastPointerPosRef = useRef({ x: 0, y: 0 });

  // Scene CRUD Modal (native <dialog>)
  const sceneDialogRef = useRef<HTMLDialogElement>(null);
  const [isSceneModalOpen, setIsSceneModalOpen] = useState(false);
  const [isSavingScene, setIsSavingScene] = useState(false);
  const [editingScene, setEditingScene] = useState<PanoramaScene | null>(null);
  const [sceneTitle, setSceneTitle] = useState('');
  const [sceneType, setSceneType] = useState<'aerial' | 'ground'>('aerial');
  const [sceneUrl, setSceneUrl] = useState('');
  const [scenePitch, setScenePitch] = useState(0);
  const [sceneYaw, setSceneYaw] = useState(0);

  useEffect(() => {
    const dialog = sceneDialogRef.current;
    if (!dialog) return;
    if (isSceneModalOpen && !dialog.open) {
      dialog.showModal();
    } else if (!isSceneModalOpen && dialog.open) {
      dialog.close();
    }
  }, [isSceneModalOpen]);

  useEffect(() => {
    if (activeScene) {
      setCameraYaw(activeScene.initial_yaw || 0);
      setCameraPitch(activeScene.initial_pitch || 0);
      setZoomLevel(1.0);
    }
  }, [activeScene?.id, activeScene?.initial_yaw, activeScene?.initial_pitch]);

  useEffect(() => {
    if (!isFullscreen) return;
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setIsFullscreen(false);
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [isFullscreen]);

  // 1) Muat & cache Image hanya saat URL panorama berubah (bukan setiap frame drag)
  useEffect(() => {
    let cancelled = false;
    const targetUrl = activeScene?.panorama_url || FALLBACK_PANORAMA;
    setIsPanoramaLoading(true);

    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onload = () => {
      if (cancelled) return;
      loadedImageRef.current = img;
      setIsPanoramaLoading(false);
      setImageVersion((v) => v + 1);
    };
    img.onerror = () => {
      if (cancelled) return;
      if (!img.src.endsWith(FALLBACK_PANORAMA)) {
        img.src = FALLBACK_PANORAMA;
      } else {
        setIsPanoramaLoading(false);
      }
    };
    img.src = targetUrl;

    return () => {
      cancelled = true;
    };
  }, [activeScene?.panorama_url]);

  // 2) Gambar ulang canvas secara ringan via requestAnimationFrame saat kamera berubah
  useEffect(() => {
    const canvas = canvasRef.current;
    const img = loadedImageRef.current;
    if (!canvas || !img || !img.complete || img.naturalWidth <= 0) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const rafId = window.requestAnimationFrame(() => {
      const width = canvas.width;
      const height = canvas.height;
      ctx.clearRect(0, 0, width, height);

      // Seamless mirrored 360° tiling (selaras Mobile virtual_tour_360_screen.dart)
      const zoom = clampZoom(zoomLevel);
      const tileH = Math.round(height * 1.18 * zoom);
      const imgAspect = img.naturalWidth / Math.max(1, img.naturalHeight);
      const tileW = Math.max(width, Math.round(tileH * imgAspect));
      const cycleW = tileW * 2;

      const normYaw = ((cameraYaw % 360) + 360) % 360;
      const offsetX = (normYaw / 360) * cycleW;

      const clampedPitchVal = clampPitch(cameraPitch);
      const maxShiftY = Math.max(0, (tileH - height) / 2);
      const drawY = -maxShiftY + (clampedPitchVal / MAX_PITCH) * maxShiftY;

      const startIdx = Math.floor(offsetX / tileW) - 1;
      for (let i = startIdx; i <= startIdx + 3; i++) {
        const drawX = i * tileW - offsetX;
        if (drawX + tileW < 0 || drawX > width) continue;
        const isMirrored = Math.abs(i) % 2 === 1;
        ctx.save();
        if (isMirrored) {
          ctx.translate(drawX + tileW, drawY);
          ctx.scale(-1, 1);
          ctx.drawImage(img, 0, 0, tileW, tileH);
        } else {
          ctx.drawImage(img, drawX, drawY, tileW, tileH);
        }
        ctx.restore();
      }
    });

    return () => window.cancelAnimationFrame(rafId);
  }, [cameraYaw, cameraPitch, zoomLevel, imageVersion]);

  const handlePointerDown = (e: React.PointerEvent<HTMLCanvasElement>) => {
    if (e.button !== 0 && e.pointerType === 'mouse') return;
    isDraggingRef.current = true;
    activePointerIdRef.current = e.pointerId;
    lastPointerPosRef.current = { x: e.clientX, y: e.clientY };
    try {
      e.currentTarget.setPointerCapture(e.pointerId);
    } catch {
      // ignore if capture is unsupported
    }
  };

  const handlePointerMove = (e: React.PointerEvent<HTMLCanvasElement>) => {
    if (!isDraggingRef.current || activePointerIdRef.current !== e.pointerId) return;
    const dx = e.clientX - lastPointerPosRef.current.x;
    const dy = e.clientY - lastPointerPosRef.current.y;
    lastPointerPosRef.current = { x: e.clientX, y: e.clientY };
    const sensitivity = 0.25 / zoomLevel;

    setCameraYaw((prev) => normalizeYaw(prev - dx * sensitivity));
    setCameraPitch((prev) => clampPitch(prev + dy * sensitivity));
  };

  const handlePointerEnd = (e: React.PointerEvent<HTMLCanvasElement>) => {
    if (activePointerIdRef.current === e.pointerId) {
      try {
        if (e.currentTarget.hasPointerCapture(e.pointerId)) {
          e.currentTarget.releasePointerCapture(e.pointerId);
        }
      } catch {
        // ignore
      }
      isDraggingRef.current = false;
      activePointerIdRef.current = null;
    }
  };

  const handleCanvasKeyDown = (e: React.KeyboardEvent<HTMLCanvasElement>) => {
    const stepYaw = 8;
    const stepPitch = 4;
    if (e.key === 'ArrowLeft') {
      e.preventDefault();
      setCameraYaw((prev) => normalizeYaw(prev - stepYaw));
    } else if (e.key === 'ArrowRight') {
      e.preventDefault();
      setCameraYaw((prev) => normalizeYaw(prev + stepYaw));
    } else if (e.key === 'ArrowUp') {
      e.preventDefault();
      setCameraPitch((prev) => clampPitch(prev + stepPitch));
    } else if (e.key === 'ArrowDown') {
      e.preventDefault();
      setCameraPitch((prev) => clampPitch(prev - stepPitch));
    } else if (e.key === '+' || e.key === '=') {
      e.preventDefault();
      setZoomLevel((z) => clampZoom(z + ZOOM_STEP));
    } else if (e.key === '-' || e.key === '_') {
      e.preventDefault();
      setZoomLevel((z) => clampZoom(z - ZOOM_STEP));
    } else if (e.key === '0') {
      e.preventDefault();
      setCameraYaw(activeScene?.initial_yaw || 0);
      setCameraPitch(activeScene?.initial_pitch || 0);
      setZoomLevel(MIN_ZOOM);
    }
  };

  const savedYaw = Math.round(activeScene?.initial_yaw || 0);
  const savedPitch = Math.round(activeScene?.initial_pitch || 0);
  const currentYawRounded = Math.round(cameraYaw);
  const currentPitchRounded = Math.round(cameraPitch);
  const hasUnsavedCameraAngle = Boolean(
    activeScene &&
      (currentYawRounded !== savedYaw || currentPitchRounded !== savedPitch)
  );
  const isAtDefaultView =
    currentYawRounded === savedYaw &&
    currentPitchRounded === savedPitch &&
    zoomLevel === MIN_ZOOM;

  const handleSaveDefaultCamera = async () => {
    if (!selectedDestination || !activeScene || isSavingCamera) return;
    setIsSavingCamera(true);
    try {
      const result = await saveDestinationScene(selectedDestination.id, {
        ...activeScene,
        initial_yaw: currentYawRounded,
        initial_pitch: currentPitchRounded,
      });
      if (result.errorMessage) {
        showToast(result.errorMessage, 'error');
        return;
      }
      onUpdateDestinations(result.destinations);
      showToast(
        result.syncedRemote
          ? `Sudut pandang awal tersimpan ke server: Yaw ${currentYawRounded}°, Pitch ${currentPitchRounded}°.`
          : `Sudut pandang awal disimpan sementara di perangkat (server luring): Yaw ${currentYawRounded}°, Pitch ${currentPitchRounded}°.`,
        result.syncedRemote ? 'success' : 'warning'
      );
    } finally {
      setIsSavingCamera(false);
    }
  };

  const handleSaveSceneSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedDestination || isSavingScene) return;
    const cleanTitle = sanitizePlainText(sceneTitle, 160);
    if (!cleanTitle) {
      showToast('Judul scene panorama wajib diisi.', 'warning');
      return;
    }
    const cleanPanoramaUrl = sceneUrl.trim();
    if (!cleanPanoramaUrl) {
      showToast('Foto panorama 360° wajib diunggah terlebih dahulu.', 'warning');
      return;
    }

    const nextScene: PanoramaScene = {
      id: editingScene ? editingScene.id : `scn-${Date.now().toString(36)}`,
      destination_id: selectedDestination.id,
      title: cleanTitle,
      scene_type: sceneType,
      view_mode: 'photo_panorama',
      image_resolution: '4K Equirectangular Panorama',
      panorama_url: cleanPanoramaUrl,
      upload_format: 'equirectangular',
      initial_pitch: Math.round(clampPitch(Number(scenePitch) || 0)),
      initial_yaw: Math.round(normalizeYaw(Number(sceneYaw) || 0)),
      is_default_scene: editingScene ? editingScene.is_default_scene : currentScenes.length === 0,
      created_at: editingScene?.created_at || new Date().toISOString(),
    };

    setIsSavingScene(true);
    try {
      const result = await saveDestinationScene(selectedDestination.id, nextScene);
      if (result.errorMessage) {
        showToast(result.errorMessage, 'error');
        return;
      }
      onUpdateDestinations(result.destinations);
      setSelectedSceneId(result.savedScene.id);
      setIsSceneModalOpen(false);
      if (result.syncedRemote) {
        showToast(
          editingScene
            ? `Scene "${result.savedScene.title}" berhasil diperbarui di server.`
            : `Scene Panorama 360° "${result.savedScene.title}" berhasil disimpan ke server.`,
          'success'
        );
      } else {
        showToast(
          `Scene "${result.savedScene.title}" disimpan sementara di perangkat (server sedang luring).`,
          'warning'
        );
      }
    } finally {
      setIsSavingScene(false);
    }
  };

  const handleDeleteScene = async (scene: PanoramaScene) => {
    if (!selectedDestination) return;
    const confirmed = await wisgoConfirm({
      title: 'Hapus Scene Panorama 360°',
      message: `Hapus scene panorama "${scene.title}" dari destinasi ${selectedDestination.name}?`,
      confirmLabel: 'Ya, Hapus',
      tone: 'danger',
    });
    if (!confirmed) return;
    const result = await deleteDestinationScene(selectedDestination.id, scene.id);
    if (result.errorMessage) {
      showToast(result.errorMessage, 'error');
      return;
    }
    onUpdateDestinations(result.destinations);
    showToast(
      result.syncedRemote
        ? `Scene "${scene.title}" berhasil dihapus dari server.`
        : `Scene "${scene.title}" dihapus dari cache lokal (server sedang luring).`,
      result.syncedRemote ? 'info' : 'warning'
    );
  };

  const openAddSceneModal = () => {
    setEditingScene(null);
    setSceneTitle('');
    setSceneType('aerial');
    setSceneUrl('');
    setScenePitch(Math.round(cameraPitch));
    setSceneYaw(Math.round(cameraYaw));
    setIsSceneModalOpen(true);
  };

  const openEditSceneModal = (scene: PanoramaScene) => {
    setEditingScene(scene);
    setSceneTitle(scene.title);
    setSceneType(scene.scene_type);
    setSceneUrl(scene.panorama_url);
    setScenePitch(scene.initial_pitch);
    setSceneYaw(scene.initial_yaw);
    setIsSceneModalOpen(true);
  };

  return (
    <div className="space-y-4">
      <header className="flex flex-col lg:flex-row lg:items-center lg:justify-between gap-3">
        <div className="min-w-0 space-y-1">
          <div className="flex flex-wrap items-center gap-2">
            <h1 className="text-xl lg:text-2xl font-extrabold text-[#1B1F1A] tracking-tight leading-tight">
              Studio Panorama 360°
            </h1>
            <span className="tabular-nums text-[11px] font-bold px-2.5 py-0.5 rounded-full bg-[#E4E9DA] text-[#234B24]">
              {sortedDestinationGroups.totalWithScenes} / {destinations.length} destinasi punya 360°
            </span>
          </div>
          <p className="text-xs text-[#4A5248] leading-relaxed">
            Kelola foto panorama equirectangular 360° (Aerial &amp; Ground) dan atur sudut pandang awal tiap destinasi.
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2 shrink-0 w-full sm:w-auto">
          <label htmlFor={destSelectId} className="text-xs font-bold text-[#1B1F1A] hidden sm:inline">
            Destinasi:
          </label>
          <SearchableSelect
            id={destSelectId}
            ariaLabel="Pilih destinasi untuk Studio Panorama 360"
            value={selectedDestination?.id || selectedDestId}
            onChange={(val) => setSelectedDestId(val)}
            searchPlaceholder="Cari nama destinasi atau kab/kota…"
            emptyText="Destinasi tidak ditemukan."
            align="right"
            className="w-full sm:w-[340px]"
            buttonClassName="h-10 px-3 py-1.5 rounded-xl bg-white border border-[#234B24]/15 hover:border-[#234B24]/35 text-xs font-bold text-[#1B1F1A] shadow-sm"
            options={[
              ...sortedDestinationGroups.withScenes.map((d) => ({
                value: d.id,
                label: `${d.name} (${d.scenes_360?.length || 0} Scene)`,
                description: d.city_regency,
                group: `Sudah Ada Panorama 360° (${sortedDestinationGroups.withScenes.length})`,
                keywords: `${d.id} ${d.category || ''}`,
              })),
              ...sortedDestinationGroups.withoutScenes.map((d) => ({
                value: d.id,
                label: `${d.name} (Bawaan)`,
                description: d.city_regency,
                group: `Belum Ada Scene Kustom (${sortedDestinationGroups.withoutScenes.length})`,
                keywords: `${d.id} ${d.category || ''}`,
              })),
            ]}
          />
        </div>
      </header>

      {/* ==================================================================== */}
      {/* LAYOUT STUDIO 2-KOLOM: VIEWER UTAMA KIRI + PANEL SCENE/KAMERA KANAN  */}
      {/* ==================================================================== */}
      <div className="grid grid-cols-1 xl:grid-cols-[minmax(0,1fr)_320px] gap-4 items-start">
        {/* KIRI: Pure Panorama Canvas — Pas 1 Layar Laptop */}
        <div
          ref={canvasContainerRef}
          className={`relative bg-[#1B1F1A] rounded-3xl overflow-hidden border border-[#234B24]/15 shadow-lg ${
            isFullscreen
              ? 'fixed inset-0 z-50 rounded-none border-0'
              : 'h-[440px] lg:h-[calc(100vh-195px)] min-h-[420px] max-h-[600px]'
          }`}
        >
          <canvas
            ref={canvasRef}
            width={1280}
            height={640}
            tabIndex={0}
            role="application"
            aria-label={`Viewer panorama 360 derajat ${
              activeScene?.title || selectedDestination?.name || ''
            }. Gunakan geser atau tombol panah untuk melihat sekeliling, tambah dan kurang untuk zoom, nol untuk reset.`}
            onPointerDown={handlePointerDown}
            onPointerMove={handlePointerMove}
            onPointerUp={handlePointerEnd}
            onPointerCancel={handlePointerEnd}
            onKeyDown={handleCanvasKeyDown}
            className="w-full h-full object-cover cursor-grab active:cursor-grabbing select-none touch-none"
          />

          {isPanoramaLoading && (
            <div
              role="status"
              aria-live="polite"
              className="absolute inset-0 flex items-center justify-center bg-black/35 backdrop-blur-[2px] pointer-events-none"
            >
              <span className="px-3.5 py-1.5 rounded-full bg-black/70 text-white text-xs font-bold border border-white/15">
                Memuat panorama…
              </span>
            </div>
          )}

          {/* Soft bottom vignette for clean contrast */}
          <div className="absolute inset-x-0 bottom-0 h-24 bg-gradient-to-t from-black/50 via-black/15 to-transparent pointer-events-none" />

          {/* Minimal Top HUD */}
          <div className="absolute top-4 left-4 right-4 flex items-center justify-between gap-2 pointer-events-none">
            <div className="bg-black/40 backdrop-blur-md text-white px-3.5 py-1.5 rounded-full border border-white/15 inline-flex items-center gap-2 pointer-events-auto max-w-[70%]">
              <span className="px-2 py-0.5 rounded-full bg-white/15 text-[10px] font-extrabold uppercase tracking-wider text-[#A7F3D0] shrink-0">
                360° {getSceneTypeLabel(activeScene?.scene_type)}
              </span>
              <span className="text-xs font-bold truncate">
                {activeScene?.title ||
                  `${selectedDestination?.name || 'Destinasi'} — Panorama Bawaan`}
              </span>
            </div>

            <div className="tabular-nums bg-black/35 backdrop-blur-md text-white/95 px-3 py-1.5 rounded-full border border-white/15 text-[11px] font-mono pointer-events-auto shrink-0">
              {Math.round(cameraYaw)}° · {Math.round(cameraPitch)}° · {zoomLevel.toFixed(1)}x
            </div>
          </div>

          {/* Minimal Bottom Controls */}
          <div className="absolute bottom-4 left-4 right-4 flex items-center justify-between gap-2 pointer-events-none">
            <div className="bg-black/40 backdrop-blur-md text-white/90 px-3.5 py-1.5 rounded-full border border-white/10 text-[11px] font-medium pointer-events-auto inline-flex items-center gap-1.5">
              <Compass className="w-3.5 h-3.5 text-[#A7F3D0]" aria-hidden="true" />
              <span>
                {isFullscreen
                  ? 'Geser atau pakai tombol panah · Tekan Esc untuk keluar'
                  : 'Geser atau pakai tombol panah untuk jelajah 360°'}
              </span>
            </div>

            <div className="flex items-center gap-1 bg-black/40 backdrop-blur-md p-1 rounded-full border border-white/15 pointer-events-auto">
              <button
                type="button"
                disabled={zoomLevel <= MIN_ZOOM}
                onClick={() => setZoomLevel((z) => clampZoom(z - ZOOM_STEP))}
                aria-label="Perkecil zoom"
                className="wisgo-press p-2 rounded-full text-white hover:bg-white/15 disabled:opacity-40 disabled:cursor-not-allowed"
              >
                <ZoomOut className="w-4 h-4" aria-hidden="true" />
              </button>
              <button
                type="button"
                disabled={zoomLevel >= MAX_ZOOM}
                onClick={() => setZoomLevel((z) => clampZoom(z + ZOOM_STEP))}
                aria-label="Perbesar zoom"
                className="wisgo-press p-2 rounded-full text-white hover:bg-white/15 disabled:opacity-40 disabled:cursor-not-allowed"
              >
                <ZoomIn className="w-4 h-4" aria-hidden="true" />
              </button>
              <button
                type="button"
                onClick={() => {
                  setCameraYaw(activeScene?.initial_yaw || 0);
                  setCameraPitch(activeScene?.initial_pitch || 0);
                  setZoomLevel(MIN_ZOOM);
                }}
                aria-label="Reset sudut pandang"
                className="wisgo-press p-2 rounded-full text-white hover:bg-white/15"
              >
                <RotateCcw className="w-4 h-4" aria-hidden="true" />
              </button>
              <button
                type="button"
                onClick={() => setIsFullscreen((f) => !f)}
                aria-label={isFullscreen ? 'Keluar layar penuh' : 'Layar penuh'}
                className="wisgo-press p-2 rounded-full text-white hover:bg-white/15"
              >
                {isFullscreen ? (
                  <Minimize2 className="w-4 h-4" aria-hidden="true" />
                ) : (
                  <Maximize2 className="w-4 h-4" aria-hidden="true" />
                )}
              </button>
            </div>
          </div>
        </div>

        {/* KANAN: Panel Daftar Scene Ber-Thumbnail & Inspektor Sudut Kamera */}
        <aside className="space-y-3.5 min-w-0">
          <section
            aria-label="Daftar Scene 360"
            className="bg-white rounded-2xl border border-[#234B24]/10 shadow-sm overflow-hidden"
          >
            <div className="px-4 py-3 bg-[#FAF8F3] border-b border-[#234B24]/10 flex items-center justify-between gap-2">
              <div className="flex items-center gap-2 min-w-0">
                <Layers className="w-4 h-4 text-[#234B24] shrink-0" aria-hidden="true" />
                <h2 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24] truncate">
                  Daftar Scene
                </h2>
                <span className="tabular-nums text-[10.5px] font-bold px-2 py-0.5 rounded-full bg-[#E4E9DA] text-[#234B24]">
                  {currentScenes.length}
                </span>
              </div>

              <button
                type="button"
                onClick={openAddSceneModal}
                className="wisgo-btn-shine wisgo-press h-8 px-2.5 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-[#F6F3EC] font-bold text-[11px] inline-flex items-center gap-1 shrink-0 shadow-xs"
              >
                <Plus className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
                <span>Tambah</span>
              </button>
            </div>

            <div className="p-3 space-y-2 max-h-[300px] overflow-y-auto overscroll-contain">
              {currentScenes.length === 0 ? (
                <div className="py-6 px-3 text-center rounded-xl bg-[#FAF8F3] border border-dashed border-[#CFD8BE] space-y-2.5">
                  <div className="w-9 h-9 rounded-full bg-[#E4E9DA] text-[#234B24] flex items-center justify-center mx-auto">
                    <Camera className="w-4 h-4" aria-hidden="true" />
                  </div>
                  <div className="space-y-0.5">
                    <p className="text-xs font-bold text-[#1B1F1A]">
                      Belum ada scene 360° kustom
                    </p>
                    <p className="text-[11px] text-[#5A655A] leading-snug">
                      Viewer menampilkan panorama bawaan Sumbar sampai Anda menambahkan scene.
                    </p>
                  </div>
                  <button
                    type="button"
                    onClick={openAddSceneModal}
                    className="h-8 px-3 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white font-bold text-[11px] inline-flex items-center gap-1.5 transition-colors"
                  >
                    <Plus className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
                    <span>Tambah Scene Pertama</span>
                  </button>
                </div>
              ) : (
                currentScenes.map((scene) => {
                  const isActive = activeScene?.id === scene.id;
                  return (
                    <div
                      key={scene.id}
                      className={`group rounded-xl border p-2 transition-colors flex items-start gap-2.5 ${
                        isActive
                          ? 'bg-[#234B24]/5 border-[#234B24] shadow-xs'
                          : 'bg-white border-[#E4E9DA] hover:bg-[#FAF8F3] hover:border-[#CFD8BE]'
                      }`}
                    >
                      <button
                        type="button"
                        onClick={() => setSelectedSceneId(scene.id)}
                        aria-current={isActive ? 'true' : undefined}
                        className="flex items-start gap-2.5 min-w-0 flex-1 text-left"
                      >
                        <img
                          src={scene.panorama_url || FALLBACK_PANORAMA}
                          alt=""
                          width={64}
                          height={44}
                          loading="lazy"
                          onError={(e) => {
                            const target = e.target as HTMLImageElement;
                            if (!target.src.endsWith(FALLBACK_PANORAMA)) {
                              target.src = FALLBACK_PANORAMA;
                            }
                          }}
                          className="w-16 h-11 rounded-lg object-cover bg-[#E4E9DA] shrink-0"
                        />
                        <div className="min-w-0 flex-1 space-y-1">
                          <div className="flex flex-wrap items-center gap-1">
                            <span
                              className={`px-1.5 py-0.5 rounded text-[9.5px] font-extrabold uppercase leading-none ${
                                isActive
                                  ? 'bg-[#234B24] text-white'
                                  : 'bg-[#E4E9DA] text-[#234B24]'
                              }`}
                            >
                              {getSceneTypeLabel(scene.scene_type)}
                            </span>
                            {scene.is_default_scene && (
                              <span className="px-1.5 py-0.5 rounded text-[9.5px] font-bold bg-[#F26B4B]/15 text-[#D95637] leading-none">
                                Utama
                              </span>
                            )}
                          </div>
                          <p className="text-xs font-bold text-[#1B1F1A] leading-snug line-clamp-2">
                            {scene.title}
                          </p>
                        </div>
                      </button>

                      <div className="flex flex-col gap-1 shrink-0">
                        <button
                          type="button"
                          onClick={() => openEditSceneModal(scene)}
                          aria-label={`Edit scene ${scene.title}`}
                          title="Edit Scene"
                          className="p-1.5 rounded-lg bg-[#F6F3EC] hover:bg-[#E4E9DA] text-[#234B24] transition-colors"
                        >
                          <Edit3 className="w-3.5 h-3.5" aria-hidden="true" />
                        </button>
                        <button
                          type="button"
                          onClick={() => handleDeleteScene(scene)}
                          aria-label={`Hapus scene ${scene.title}`}
                          title="Hapus Scene"
                          className="p-1.5 rounded-lg bg-red-50 hover:bg-red-100 text-red-700 transition-colors"
                        >
                          <Trash2 className="w-3.5 h-3.5" aria-hidden="true" />
                        </button>
                      </div>
                    </div>
                  );
                })
              )}
            </div>
          </section>

          <section
            aria-label="Inspektor Sudut Awal Kamera"
            className="bg-white rounded-2xl border border-[#234B24]/10 shadow-sm p-4 space-y-3"
          >
            <div className="flex items-center justify-between gap-2">
              <h2 className="text-xs font-extrabold uppercase tracking-wider text-[#234B24]">
                Sudut Awal Kamera
              </h2>
              {activeScene ? (
                <span
                  className={`text-[10px] font-extrabold px-2 py-0.5 rounded-full ${
                    hasUnsavedCameraAngle
                      ? 'bg-[#F26B4B]/15 text-[#D95637]'
                      : 'bg-[#E4E9DA] text-[#234B24]'
                  }`}
                >
                  {hasUnsavedCameraAngle ? 'Belum disimpan' : 'Tersimpan'}
                </span>
              ) : (
                <span className="text-[10.5px] font-semibold text-[#5A655A]">
                  Bawaan
                </span>
              )}
            </div>

            <div className="grid grid-cols-3 gap-2 text-center tabular-nums">
              <div className="rounded-xl bg-[#FAF8F3] border border-[#E4E9DA] py-2 px-1.5">
                <p className="text-[10px] font-semibold text-[#5A655A]">Yaw</p>
                <p className="text-xs font-extrabold font-mono text-[#1B1F1A] mt-0.5">
                  {currentYawRounded}°
                </p>
              </div>
              <div className="rounded-xl bg-[#FAF8F3] border border-[#E4E9DA] py-2 px-1.5">
                <p className="text-[10px] font-semibold text-[#5A655A]">Pitch</p>
                <p className="text-xs font-extrabold font-mono text-[#1B1F1A] mt-0.5">
                  {currentPitchRounded}°
                </p>
              </div>
              <div className="rounded-xl bg-[#FAF8F3] border border-[#E4E9DA] py-2 px-1.5">
                <p className="text-[10px] font-semibold text-[#5A655A]">Zoom</p>
                <p className="text-xs font-extrabold font-mono text-[#1B1F1A] mt-0.5">
                  {zoomLevel.toFixed(1)}x
                </p>
              </div>
            </div>

            {activeScene ? (
              <>
                <p className="tabular-nums text-[11px] text-[#5A655A]">
                  Tersimpan saat ini:{' '}
                  <strong className="font-mono text-[#1B1F1A]">
                    Yaw {savedYaw}° · Pitch {savedPitch}°
                  </strong>
                </p>
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    disabled={isSavingCamera || !hasUnsavedCameraAngle}
                    onClick={handleSaveDefaultCamera}
                    className={`flex-1 h-9 px-3 rounded-xl font-bold text-xs inline-flex items-center justify-center gap-1.5 transition-colors disabled:cursor-not-allowed ${
                      hasUnsavedCameraAngle
                        ? 'bg-[#234B24] hover:bg-[#1B3B1C] text-white shadow-xs disabled:opacity-60'
                        : 'bg-[#F6F3EC] text-[#5A655A] border border-[#E4E9DA]'
                    }`}
                  >
                    <Save className="w-3.5 h-3.5" aria-hidden="true" />
                    <span>
                      {isSavingCamera
                        ? 'Menyimpan…'
                        : hasUnsavedCameraAngle
                          ? 'Simpan Sudut Awal'
                          : 'Sudut Sudah Sesuai'}
                    </span>
                  </button>
                  <button
                    type="button"
                    disabled={isAtDefaultView}
                    onClick={() => {
                      setCameraYaw(activeScene.initial_yaw || 0);
                      setCameraPitch(activeScene.initial_pitch || 0);
                      setZoomLevel(MIN_ZOOM);
                    }}
                    title="Kembalikan ke sudut tersimpan"
                    aria-label="Kembalikan ke sudut tersimpan"
                    className="h-9 px-2.5 rounded-xl bg-[#F6F3EC] hover:bg-[#E4E9DA] border border-[#234B24]/15 text-[#234B24] disabled:opacity-40 disabled:cursor-not-allowed transition-colors inline-flex items-center justify-center"
                  >
                    <RotateCcw className="w-3.5 h-3.5" aria-hidden="true" />
                  </button>
                </div>
              </>
            ) : (
              <p className="text-[11px] text-[#5A655A] leading-snug">
                Tambahkan scene kustom terlebih dahulu untuk menyimpan sudut pandang awal destinasi ini.
              </p>
            )}
          </section>
        </aside>
      </div>

      {/* MODAL TAMBAH/EDIT SCENE 360° (Native <dialog>) */}
      <dialog
        ref={sceneDialogRef}
        aria-labelledby={modalTitleId}
        onClose={() => setIsSceneModalOpen(false)}
        className="m-auto p-0 bg-transparent w-[calc(100%-2rem)] max-w-lg overflow-visible"
      >
        {isSceneModalOpen && (
          <form
            onSubmit={handleSaveSceneSubmit}
            className="bg-white rounded-[28px] w-full p-6 shadow-2xl border border-[#234B24]/15 space-y-4 max-h-[90vh] overflow-y-auto overscroll-contain text-left"
          >
            <div className="flex items-center justify-between pb-3 border-b border-[#E4E9DA]">
              <h1 id={modalTitleId} className="text-base font-extrabold text-[#1B1F1A]">
                {editingScene ? 'Edit Scene Panorama 360°' : 'Tambah Scene Panorama 360°'}
              </h1>
              <button
                type="button"
                aria-label="Tutup modal scene"
                onClick={() => setIsSceneModalOpen(false)}
                className="p-1.5 rounded-full text-[#4A5248] hover:text-[#1B1F1A] hover:bg-[#F6F3EC] transition-colors"
              >
                <X className="w-5 h-5" aria-hidden="true" />
              </button>
            </div>

            <div>
              <label
                htmlFor={sceneTitleInputId}
                className="block text-xs font-bold text-[#1B1F1A] mb-1"
              >
                Judul Scene Panorama *
              </label>
              <input
                id={sceneTitleInputId}
                name="scene_title"
                type="text"
                autoComplete="off"
                autoFocus
                required
                value={sceneTitle}
                onChange={(e) => setSceneTitle(e.target.value)}
                placeholder="Contoh: Tebing Granit Lembah Harau…"
                className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
              />
            </div>

            <div>
              <label
                htmlFor={sceneTypeSelectId}
                className="block text-xs font-bold text-[#1B1F1A] mb-1"
              >
                Sudut Pengambilan
              </label>
              <select
                id={sceneTypeSelectId}
                name="scene_type"
                value={sceneType}
                onChange={(e) => setSceneType(e.target.value as 'aerial' | 'ground')}
                className="w-full min-h-[42px] px-3.5 py-2 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A]"
              >
                <option value="aerial">Aerial (Panorama Luas / Drone)</option>
                <option value="ground">Ground (Sudut Dekat / Permukaan)</option>
              </select>
            </div>

            <ImageDropzone
              label="Foto Panorama Equirectangular 360°"
              value={sceneUrl}
              onChange={setSceneUrl}
              onClear={() => setSceneUrl('')}
              isPanorama
              required
              helperText="Wajib unggah foto panorama equirectangular 360° (rasio 2:1, maks. 15 MB)."
            />

            <div className="space-y-2">
              <div className="flex items-center justify-between gap-2">
                <span className="text-xs font-bold text-[#1B1F1A]">
                  Sudut Pandang Awal
                </span>
                <button
                  type="button"
                  onClick={() => {
                    setSceneYaw(currentYawRounded);
                    setScenePitch(currentPitchRounded);
                  }}
                  className="text-[11px] font-bold text-[#234B24] hover:underline"
                >
                  Ambil dari sudut kamera aktif ({currentYawRounded}° / {currentPitchRounded}°)
                </button>
              </div>
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label
                    htmlFor={sceneYawInputId}
                    className="block text-[11px] font-bold text-[#4A5248] mb-1"
                  >
                    Initial Yaw (-180° s.d. 180°)
                  </label>
                  <input
                    id={sceneYawInputId}
                    name="initial_yaw"
                    type="number"
                    min={-180}
                    max={180}
                    step={1}
                    value={sceneYaw}
                    onChange={(e) => setSceneYaw(Number(e.target.value))}
                    className="w-full min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono tabular-nums text-[#1B1F1A]"
                  />
                </div>
                <div>
                  <label
                    htmlFor={scenePitchInputId}
                    className="block text-[11px] font-bold text-[#4A5248] mb-1"
                  >
                    Initial Pitch ({MIN_PITCH}° s.d. {MAX_PITCH}°)
                  </label>
                  <input
                    id={scenePitchInputId}
                    name="initial_pitch"
                    type="number"
                    min={MIN_PITCH}
                    max={MAX_PITCH}
                    step={1}
                    value={scenePitch}
                    onChange={(e) => setScenePitch(Number(e.target.value))}
                    className="w-full min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-mono tabular-nums text-[#1B1F1A]"
                  />
                </div>
              </div>
            </div>

            <div className="pt-3 border-t border-[#E4E9DA] flex justify-end gap-2">
              <button
                type="button"
                disabled={isSavingScene}
                onClick={() => setIsSceneModalOpen(false)}
                className="px-4 py-2 rounded-xl text-xs font-bold text-[#4A5248] hover:bg-[#F6F3EC] transition-colors"
              >
                Batal
              </button>
              <button
                type="submit"
                disabled={isSavingScene}
                className="px-5 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-white text-xs font-bold transition-colors"
              >
                {isSavingScene ? 'Menyimpan…' : 'Simpan Scene 360°'}
              </button>
            </div>
          </form>
        )}
      </dialog>

    </div>
  );
};
