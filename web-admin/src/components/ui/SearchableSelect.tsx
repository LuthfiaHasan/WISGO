import React, { useEffect, useId, useMemo, useRef, useState } from 'react';
import { Check, ChevronDown, Search, X } from 'lucide-react';

export interface SearchableSelectOption {
  value: string;
  label: string;
  description?: string;
  group?: string;
  keywords?: string;
}

interface SearchableSelectProps {
  id?: string;
  ariaLabel?: string;
  value: string;
  onChange: (value: string) => void;
  options: SearchableSelectOption[];
  placeholder?: string;
  searchPlaceholder?: string;
  emptyText?: string;
  disabled?: boolean;
  className?: string;
  buttonClassName?: string;
  panelClassName?: string;
  align?: 'left' | 'right';
}

export const SearchableSelect: React.FC<SearchableSelectProps> = ({
  id,
  ariaLabel,
  value,
  onChange,
  options,
  placeholder = 'Pilih opsi…',
  searchPlaceholder = 'Cari…',
  emptyText = 'Tidak ada opsi yang cocok.',
  disabled = false,
  className = '',
  buttonClassName = '',
  panelClassName = '',
  align = 'left',
}) => {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState('');
  const [activeIndex, setActiveIndex] = useState(0);

  const containerRef = useRef<HTMLDivElement>(null);
  const triggerRef = useRef<HTMLButtonElement>(null);
  const searchInputRef = useRef<HTMLInputElement>(null);
  const listRef = useRef<HTMLDivElement>(null);
  const listboxId = useId();

  const selectedOption = useMemo(
    () => options.find((opt) => opt.value === value) || null,
    [options, value]
  );

  const filteredOptions = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return options;
    return options.filter((opt) => {
      const hay = `${opt.label} ${opt.description || ''} ${opt.group || ''} ${opt.keywords || ''}`.toLowerCase();
      return hay.includes(q);
    });
  }, [options, query]);

  const groupedSections = useMemo(() => {
    const sections: Array<{ group: string | null; items: Array<{ option: SearchableSelectOption; flatIndex: number }> }> = [];
    const groupMap = new Map<string | null, number>();

    filteredOptions.forEach((option, flatIndex) => {
      const key = option.group || null;
      const existingIdx = groupMap.get(key);
      if (existingIdx !== undefined) {
        sections[existingIdx].items.push({ option, flatIndex });
      } else {
        groupMap.set(key, sections.length);
        sections.push({ group: key, items: [{ option, flatIndex }] });
      }
    });

    return sections;
  }, [filteredOptions]);

  useEffect(() => {
    if (!open) return;
    const selectedIdx = filteredOptions.findIndex((o) => o.value === value);
    setActiveIndex(selectedIdx >= 0 ? selectedIdx : 0);
    const timer = window.setTimeout(() => {
      searchInputRef.current?.focus();
    }, 0);
    return () => window.clearTimeout(timer);
  }, [open, value, filteredOptions.length]);

  useEffect(() => {
    if (!open) return;
    setActiveIndex(0);
  }, [query, open]);

  useEffect(() => {
    if (!open) return;
    const handlePointerDown = (event: MouseEvent) => {
      if (containerRef.current && !containerRef.current.contains(event.target as Node)) {
        setOpen(false);
        setQuery('');
      }
    };
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        event.stopPropagation();
        setOpen(false);
        setQuery('');
        triggerRef.current?.focus();
      }
    };
    document.addEventListener('mousedown', handlePointerDown);
    document.addEventListener('keydown', handleKeyDown);
    return () => {
      document.removeEventListener('mousedown', handlePointerDown);
      document.removeEventListener('keydown', handleKeyDown);
    };
  }, [open]);

  const handleSelect = (nextVal: string) => {
    onChange(nextVal);
    setOpen(false);
    setQuery('');
    triggerRef.current?.focus();
  };

  const handleSearchKeyDown = (event: React.KeyboardEvent<HTMLInputElement>) => {
    if (event.key === 'ArrowDown') {
      event.preventDefault();
      if (filteredOptions.length > 0) {
        setActiveIndex((prev) => (prev + 1) % filteredOptions.length);
      }
    } else if (event.key === 'ArrowUp') {
      event.preventDefault();
      if (filteredOptions.length > 0) {
        setActiveIndex((prev) => (prev - 1 + filteredOptions.length) % filteredOptions.length);
      }
    } else if (event.key === 'Enter') {
      event.preventDefault();
      const chosen = filteredOptions[activeIndex] || filteredOptions[0];
      if (chosen) {
        handleSelect(chosen.value);
      }
    }
  };

  useEffect(() => {
    if (!open || !listRef.current) return;
    const activeEl = listRef.current.querySelector<HTMLElement>(`[data-opt-index="${activeIndex}"]`);
    activeEl?.scrollIntoView({ block: 'nearest' });
  }, [activeIndex, open]);

  return (
    <div ref={containerRef} className={`relative ${className}`}>
      <button
        ref={triggerRef}
        id={id}
        type="button"
        disabled={disabled}
        role="combobox"
        aria-label={ariaLabel}
        aria-expanded={open}
        aria-haspopup="listbox"
        aria-controls={listboxId}
        onClick={() => {
          if (disabled) return;
          setOpen((prev) => {
            if (prev) setQuery('');
            return !prev;
          });
        }}
        className={`w-full flex items-center justify-between gap-2 text-left transition-colors disabled:opacity-55 disabled:cursor-not-allowed ${
          buttonClassName ||
          'min-h-[40px] px-3 py-1.5 rounded-xl bg-[#F6F3EC] border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A] hover:border-[#234B24]/40'
        }`}
      >
        <span className="truncate min-w-0 flex-1">
          {selectedOption ? selectedOption.label : placeholder}
        </span>
        <ChevronDown
          className={`w-3.5 h-3.5 text-[#5A655A] shrink-0 transition-transform duration-200 ${
            open ? 'rotate-180 text-[#234B24]' : ''
          }`}
          aria-hidden="true"
        />
      </button>

      {open && (
        <div
          className={`wisgo-popover-enter absolute z-50 mt-1.5 min-w-[240px] w-full rounded-2xl bg-white border border-[#234B24]/15 shadow-[0_14px_38px_rgba(35,75,36,0.16)] overflow-hidden ${
            align === 'right' ? 'right-0' : 'left-0'
          } ${panelClassName}`}
        >
          {/* Sticky Search Input */}
          <div className="p-2 border-b border-[#E4E9DA] bg-[#FAF8F3]">
            <div className="relative flex items-center">
              <Search
                className="w-3.5 h-3.5 text-[#5A655A] absolute left-2.5 pointer-events-none"
                aria-hidden="true"
              />
              <input
                ref={searchInputRef}
                type="text"
                autoComplete="off"
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                onKeyDown={handleSearchKeyDown}
                placeholder={searchPlaceholder}
                aria-label={searchPlaceholder}
                className="w-full h-8 pl-8 pr-7 rounded-lg bg-white border border-[#CFD8BE] text-xs font-medium text-[#1B1F1A] placeholder:text-[#767676] focus:border-[#234B24] focus:outline-none"
              />
              {query && (
                <button
                  type="button"
                  onClick={() => {
                    setQuery('');
                    searchInputRef.current?.focus();
                  }}
                  aria-label="Hapus pencarian"
                  className="absolute right-1.5 p-1 rounded-md text-[#767676] hover:text-[#1B1F1A] hover:bg-[#E4E9DA]/60"
                >
                  <X className="w-3 h-3" aria-hidden="true" />
                </button>
              )}
            </div>
            {query.trim() && (
              <div className="mt-1 px-1 flex items-center justify-between text-[10px] text-[#5A655A] tabular-nums">
                <span>{filteredOptions.length} hasil ditemukan</span>
                <span>Enter untuk pilih</span>
              </div>
            )}
          </div>

          {/* Options List */}
          <div
            ref={listRef}
            id={listboxId}
            role="listbox"
            className="max-h-60 overflow-y-auto overscroll-contain p-1.5 space-y-1"
          >
            {filteredOptions.length === 0 ? (
              <div className="py-5 px-3 text-center text-xs text-[#767676]">
                {emptyText}
              </div>
            ) : (
              groupedSections.map((section, sectionIdx) => (
                <div key={section.group || `sec-${sectionIdx}`} className="space-y-0.5">
                  {section.group && (
                    <div className="px-2.5 pt-1.5 pb-1 text-[10px] font-extrabold uppercase tracking-wider text-[#5A655A]">
                      {section.group}
                    </div>
                  )}
                  {section.items.map(({ option, flatIndex }) => {
                    const isSelected = option.value === value;
                    const isHighlighted = flatIndex === activeIndex;
                    return (
                      <button
                        key={`${option.value}-${flatIndex}`}
                        type="button"
                        role="option"
                        aria-selected={isSelected}
                        data-opt-index={flatIndex}
                        onMouseEnter={() => setActiveIndex(flatIndex)}
                        onClick={() => handleSelect(option.value)}
                        className={`w-full px-2.5 py-2 rounded-xl text-left text-xs flex items-center justify-between gap-2 transition-colors ${
                          isSelected
                            ? 'bg-[#E4E9DA] text-[#234B24] font-extrabold'
                            : isHighlighted
                              ? 'bg-[#F6F3EC] text-[#1B1F1A] font-semibold'
                              : 'text-[#1B1F1A] hover:bg-[#F6F3EC] font-medium'
                        }`}
                      >
                        <div className="min-w-0 flex-1">
                          <div className="truncate">{option.label}</div>
                          {option.description && (
                            <div className="text-[10px] text-[#5A655A] truncate mt-0.5">
                              {option.description}
                            </div>
                          )}
                        </div>
                        {isSelected && (
                          <Check className="w-3.5 h-3.5 text-[#234B24] shrink-0" aria-hidden="true" />
                        )}
                      </button>
                    );
                  })}
                </div>
              ))
            )}
          </div>
        </div>
      )}
    </div>
  );
};
