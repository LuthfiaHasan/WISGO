import React, { useMemo, useState } from 'react';
import { Check, ChevronDown, ChevronUp, Search, Sparkles } from 'lucide-react';
import {
  DESTINATION_ICON_GROUPS,
  DESTINATION_ICON_PACK,
  DestinationIconGroup,
  DestinationIconItem,
  resolveDestinationIconItem,
} from '../data/destinationIcons';

interface DestinationIconPickerProps {
  value?: string;
  categoryName?: string;
  destinationName?: string;
  onChange: (item: DestinationIconItem) => void;
}

export const DestinationIconPicker: React.FC<DestinationIconPickerProps> = ({
  value,
  categoryName,
  destinationName,
  onChange,
}) => {
  const [isOpen, setIsOpen] = useState(false);
  const [activeGroup, setActiveGroup] = useState<'Semua' | DestinationIconGroup>('Pin Destinasi');
  const [search, setSearch] = useState('');

  const selectedIcon = useMemo(
    () => resolveDestinationIconItem(value, categoryName, destinationName),
    [value, categoryName, destinationName]
  );

  const filteredIcons = useMemo(() => {
    const q = search.trim().toLowerCase();
    return DESTINATION_ICON_PACK.filter((item) => {
      const matchGroup = activeGroup === 'Semua' || item.group === activeGroup;
      if (!matchGroup) return false;
      if (!q) return true;
      return (
        item.label.toLowerCase().includes(q) ||
        item.key.toLowerCase().includes(q) ||
        item.keywords.some((kw) => kw.includes(q))
      );
    });
  }, [activeGroup, search]);

  return (
    <div className="sm:col-span-3 p-4 rounded-2xl bg-white border border-[#CFD8BE] space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-3 min-w-0">
          <div className="w-12 h-12 rounded-2xl bg-[#F6F3EC] border border-[#234B24]/20 p-1.5 flex items-center justify-center shrink-0">
            <img
              src={selectedIcon.webPath}
              alt={selectedIcon.label}
              className="w-full h-full object-contain"
            />
          </div>
          <div className="min-w-0">
            <div className="text-xs font-extrabold text-[#1B1F1A] flex items-center gap-1.5">
              <span>Ikon Destinasi (Icon Pack 3D Mobile)</span>
              <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-[#E4E9DA] text-[#234B24]">
                {DESTINATION_ICON_PACK.length} Ikon
              </span>
            </div>
            <div className="text-xs text-[#4A5248] mt-0.5 flex flex-wrap items-center gap-1.5">
              <strong className="text-[#234B24]">{selectedIcon.label}</strong>
              <span className="text-[#234B24]/30">·</span>
              <code className="text-[11px] font-mono bg-[#F6F3EC] px-1.5 py-0.5 rounded text-[#234B24]">
                {selectedIcon.key}
              </code>
            </div>
          </div>
        </div>

        <button
          type="button"
          onClick={() => setIsOpen((prev) => !prev)}
          className="h-9 px-3.5 rounded-xl bg-[#F6F3EC] hover:bg-[#E4E9DA] border border-[#234B24]/20 text-xs font-bold text-[#234B24] inline-flex items-center gap-1.5 transition shrink-0"
        >
          <Sparkles className="w-3.5 h-3.5" />
          <span>{isOpen ? 'Tutup Pilihan Ikon' : 'Ganti Ikon'}</span>
          {isOpen ? <ChevronUp className="w-3.5 h-3.5" /> : <ChevronDown className="w-3.5 h-3.5" />}
        </button>
      </div>

      {isOpen && (
        <div className="pt-3 border-t border-[#234B24]/10 space-y-3">
          {/* Pencarian & Filter Grup */}
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2.5">
            <div className="relative flex-1 max-w-xs">
              <Search className="w-3.5 h-3.5 text-[#767676] absolute left-3 top-1/2 -translate-y-1/2" />
              <input
                type="search"
                value={search}
                onChange={(e) => setSearch(e.target.value)}
                placeholder="Cari ikon (misal: pantai, air terjun, gadang)..."
                className="w-full h-9 pl-8 pr-3 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs text-[#1B1F1A] focus:outline-none focus:ring-2 focus:ring-[#234B24]"
              />
            </div>

            <div className="flex flex-wrap items-center gap-1.5">
              {DESTINATION_ICON_GROUPS.map((grp) => (
                <button
                  key={grp}
                  type="button"
                  onClick={() => setActiveGroup(grp)}
                  className={`px-2.5 py-1 rounded-lg text-[11px] font-bold transition ${
                    activeGroup === grp
                      ? 'bg-[#234B24] text-white'
                      : 'bg-[#F6F3EC] text-[#4A5248] hover:text-[#234B24]'
                  }`}
                >
                  {grp}
                </button>
              ))}
            </div>
          </div>

          {/* Grid Pilihan Ikon */}
          {filteredIcons.length === 0 ? (
            <div className="p-6 text-center rounded-xl bg-[#F6F3EC] text-xs text-[#767676]">
              Tidak ada ikon yang cocok dengan pencarian &ldquo;{search}&rdquo;.
            </div>
          ) : (
            <div className="grid grid-cols-3 sm:grid-cols-5 md:grid-cols-6 gap-2 max-h-60 overflow-y-auto pr-1">
              {filteredIcons.map((item) => {
                const isSelected = selectedIcon.key === item.key;
                return (
                  <button
                    key={item.key}
                    type="button"
                    onClick={() => {
                      onChange(item);
                      setIsOpen(false);
                    }}
                    title={`${item.label} (${item.key})`}
                    className={`relative p-2.5 rounded-xl border flex flex-col items-center justify-center gap-1.5 text-center transition ${
                      isSelected
                        ? 'bg-[#F6F3EC] border-[#234B24] ring-2 ring-[#234B24]/25 shadow-sm'
                        : 'bg-white border-[#234B24]/10 hover:border-[#234B24]/40 hover:bg-[#F6F3EC]/60'
                    }`}
                  >
                    {isSelected && (
                      <span className="absolute top-1.5 right-1.5 w-4 h-4 rounded-full bg-[#234B24] text-white flex items-center justify-center">
                        <Check className="w-2.5 h-2.5" />
                      </span>
                    )}
                    <img
                      src={item.webPath}
                      alt={item.label}
                      loading="lazy"
                      className="w-9 h-9 object-contain"
                    />
                    <span className="text-[10.5px] font-bold text-[#1B1F1A] leading-tight line-clamp-1 w-full">
                      {item.label}
                    </span>
                  </button>
                );
              })}
            </div>
          )}
        </div>
      )}
    </div>
  );
};
