import React, { useEffect, useState } from 'react';
import { Bell, Check } from 'lucide-react';
import {
  DEFAULT_NOTIFY_RADIUS_KM,
  DISCOVERY_RADIUS_PRESETS,
  MAX_NOTIFY_RADIUS_KM,
  MIN_NOTIFY_RADIUS_KM,
  clampNotifyRadiusKm,
  updateDiscoveryRadiusSetting,
} from '../services/api';

interface DiscoveryRadiusControlProps {
  radiusKm: number;
  onChange: (km: number) => void;
  showToast?: (message: string, type?: 'success' | 'info' | 'warning' | 'error') => void;
  compact?: boolean;
  label?: string;
}

export const DiscoveryRadiusControl: React.FC<DiscoveryRadiusControlProps> = ({
  radiusKm,
  onChange,
  showToast,
  compact = false,
  label = 'Radius Global:',
}) => {
  const [draftInput, setDraftInput] = useState<string>(String(clampNotifyRadiusKm(radiusKm)));
  const [saving, setSaving] = useState<boolean>(false);

  useEffect(() => {
    setDraftInput(String(clampNotifyRadiusKm(radiusKm)));
  }, [radiusKm]);

  const applyAndSave = async (nextKm: number, forceSave = false) => {
    const clamped = clampNotifyRadiusKm(nextKm);
    setDraftInput(String(clamped));
    if (!forceSave && clamped === radiusKm && nextKm === clamped) return;

    onChange(clamped);
    setSaving(true);
    try {
      const res = await updateDiscoveryRadiusSetting(clamped);
      onChange(res.radiusKm);
      setDraftInput(String(res.radiusKm));
      if (showToast) {
        showToast(
          res.ok
            ? `Radius global disetel ke ${res.radiusKm} km (Push, Lonceng & Beranda).`
            : `Radius gagal disimpan ke server: ${res.message}`,
          res.ok ? 'success' : 'warning'
        );
      }
    } finally {
      setSaving(false);
    }
  };

  const commitDraftInput = (forceSave = false) => {
    const parsed = draftInput.trim() === '' ? DEFAULT_NOTIFY_RADIUS_KM : Number(draftInput);
    void applyAndSave(parsed, forceSave);
  };

  return (
    <div
      className={
        compact
          ? 'flex items-center gap-2 flex-wrap bg-[#F6F3EC] px-3 py-1.5 rounded-xl border border-[#CFD8BE]'
          : 'pt-2 border-t border-[#CFD8BE]/60 space-y-2.5'
      }
    >
      <div className="flex items-center gap-2 flex-wrap">
        <label
          htmlFor={compact ? 'ugc-notify-radius-input' : 'dest-notify-radius-input'}
          className="text-xs font-extrabold text-[#234B24] inline-flex items-center gap-1.5 whitespace-nowrap"
        >
          <Bell className="w-3.5 h-3.5 text-[#F26B4B]" aria-hidden="true" />
          <span>{label}</span>
        </label>
        <input
          id={compact ? 'ugc-notify-radius-input' : 'dest-notify-radius-input'}
          type="number"
          min={MIN_NOTIFY_RADIUS_KM}
          max={MAX_NOTIFY_RADIUS_KM}
          step={1}
          disabled={saving}
          value={draftInput}
          onChange={(e) => {
            const raw = e.target.value;
            setDraftInput(raw);
            const parsed = Number(raw);
            if (
              raw.trim() !== '' &&
              Number.isFinite(parsed) &&
              parsed >= MIN_NOTIFY_RADIUS_KM &&
              parsed <= MAX_NOTIFY_RADIUS_KM
            ) {
              onChange(Math.round(parsed));
            }
          }}
          onKeyDown={(e) => {
            if (e.key === 'Enter') {
              e.preventDefault();
              commitDraftInput(true);
            }
          }}
          onBlur={() => commitDraftInput(false)}
          className="w-20 min-h-[34px] px-2.5 py-1 rounded-lg bg-white border border-[#CFD8BE] text-xs font-extrabold text-[#1B1F1A] font-mono"
        />
        <span className="text-[11px] font-medium text-[#4A5248]">
          km ({MIN_NOTIFY_RADIUS_KM}–{MAX_NOTIFY_RADIUS_KM})
        </span>
        <button
          type="button"
          disabled={saving}
          onClick={() => commitDraftInput(true)}
          title="Simpan radius global"
          className="min-h-[34px] px-2.5 py-1 rounded-lg bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-white text-[11px] font-bold inline-flex items-center gap-1 transition"
        >
          <Check className="w-3 h-3" aria-hidden="true" />
          <span>{saving ? 'Menyimpan...' : 'Simpan'}</span>
        </button>
      </div>

      <div className="flex items-center gap-1.5 flex-wrap">
        {DISCOVERY_RADIUS_PRESETS.map((km) => {
          const isActive = radiusKm === km;
          return (
            <button
              key={km}
              type="button"
              disabled={saving}
              onClick={() => void applyAndSave(km, true)}
              className={`px-2.5 py-1 rounded-lg text-[11px] font-bold border transition ${
                isActive
                  ? 'bg-[#234B24] text-white border-[#234B24]'
                  : 'bg-white text-[#4A5248] border-[#CFD8BE] hover:border-[#234B24]/40'
              }`}
            >
              {km} km{km === DEFAULT_NOTIFY_RADIUS_KM ? ' (Default)' : ''}
            </button>
          );
        })}
      </div>
    </div>
  );
};
