import React, { useEffect, useId, useMemo, useRef, useState } from 'react';
import { ChevronLeft, ChevronRight } from 'lucide-react';

export interface PaginationState<T> {
  paginatedItems: T[];
  currentPage: number;
  pageSize: number;
  totalItems: number;
  totalPages: number;
  startIndex: number;
  endIndex: number;
  setCurrentPage: (page: number) => void;
  setPageSize: (size: number) => void;
}

/**
 * Hook pagination generik yang aman terhadap perubahan filter/pencarian/penghapusan data.
 * Otomatis reset ke halaman 1 setiap kali anggota daftar (`items`) berubah karena filter/cari.
 * `pageSize === 0` berarti tampilkan semua baris.
 */
export function usePagination<T>(
  items: T[],
  defaultPageSize: number = 10
): PaginationState<T> {
  const [currentPage, setCurrentPageRaw] = useState<number>(1);
  const [pageSize, setPageSizeRaw] = useState<number>(defaultPageSize);

  // Deteksi perubahan keanggotaan/urutan data (hasil pencarian, filter, atau pengurutan)
  // tanpa mereset halaman saat properti di dalam item yang sama diperbarui.
  const membershipKey = useMemo(() => {
    if (items.length === 0) return '0';
    return `${items.length}|${items
      .map((item, idx) => {
        if (item && typeof item === 'object') {
          if ('id' in item && (item as { id?: unknown }).id != null) {
            return String((item as { id: unknown }).id);
          }
          if ('name' in item && (item as { name?: unknown }).name != null) {
            return String((item as { name: unknown }).name);
          }
        }
        return String(idx);
      })
      .join(',')}`;
  }, [items]);

  const prevMembershipKeyRef = useRef<string>(membershipKey);
  useEffect(() => {
    if (prevMembershipKeyRef.current !== membershipKey) {
      prevMembershipKeyRef.current = membershipKey;
      setCurrentPageRaw(1);
    }
  }, [membershipKey]);

  const totalItems = items.length;
  const effectivePageSize = pageSize <= 0 ? Math.max(totalItems, 1) : pageSize;
  const totalPages = Math.max(1, Math.ceil(totalItems / effectivePageSize));
  const safeCurrentPage = Math.min(Math.max(1, currentPage), totalPages);

  useEffect(() => {
    if (currentPage > totalPages) {
      setCurrentPageRaw(totalPages);
    }
  }, [currentPage, totalPages]);

  const setCurrentPage = (page: number) => {
    setCurrentPageRaw(Math.min(Math.max(1, page), totalPages));
  };

  const setPageSize = (size: number) => {
    setPageSizeRaw(size);
    setCurrentPageRaw(1);
  };

  const paginatedItems = useMemo(() => {
    if (pageSize <= 0) return items;
    const start = (safeCurrentPage - 1) * pageSize;
    return items.slice(start, start + pageSize);
  }, [items, pageSize, safeCurrentPage]);

  const startIndex =
    totalItems === 0 ? 0 : pageSize <= 0 ? 1 : (safeCurrentPage - 1) * pageSize + 1;
  const endIndex =
    totalItems === 0
      ? 0
      : pageSize <= 0
        ? totalItems
        : Math.min(safeCurrentPage * pageSize, totalItems);

  return {
    paginatedItems,
    currentPage: safeCurrentPage,
    pageSize,
    totalItems,
    totalPages,
    startIndex,
    endIndex,
    setCurrentPage,
    setPageSize,
  };
}

interface TablePaginationProps {
  currentPage: number;
  pageSize: number;
  totalItems: number;
  totalPages: number;
  startIndex: number;
  endIndex: number;
  onPageChange: (page: number) => void;
  onPageSizeChange: (size: number) => void;
  itemLabel?: string;
  pageSizeOptions?: number[];
  showAllOption?: boolean;
  className?: string;
}

export function buildPageNumbers(current: number, total: number): Array<number | 'ellipsis'> {
  if (total <= 5) {
    return Array.from({ length: total }, (_, idx) => idx + 1);
  }
  const pages: Array<number | 'ellipsis'> = [1];
  if (current > 3) pages.push('ellipsis');
  const start = Math.max(2, current - 1);
  const end = Math.min(total - 1, current + 1);
  for (let p = start; p <= end; p += 1) {
    pages.push(p);
  }
  if (current < total - 2) pages.push('ellipsis');
  pages.push(total);
  return pages;
}

export const TablePagination: React.FC<TablePaginationProps> = ({
  currentPage,
  pageSize,
  totalItems,
  totalPages,
  startIndex,
  endIndex,
  onPageChange,
  onPageSizeChange,
  itemLabel = 'data',
  pageSizeOptions = [10, 25, 50],
  showAllOption = true,
  className = '',
}) => {
  const selectId = useId();

  if (totalItems === 0) return null;

  const pageNumbers = buildPageNumbers(currentPage, totalPages);

  return (
    <div
      className={`px-4 py-3 border-t border-[#234B24]/10 bg-[#F6F3EC]/50 flex flex-col sm:flex-row sm:items-center justify-between gap-3 text-xs text-[#4A5248] ${className}`}
    >
      <span className="tabular-nums">
        Menampilkan{' '}
        <strong className="text-[#1B1F1A]">
          {startIndex.toLocaleString('id-ID')}–{endIndex.toLocaleString('id-ID')}
        </strong>{' '}
        dari <strong className="text-[#1B1F1A]">{totalItems.toLocaleString('id-ID')}</strong>{' '}
        {itemLabel}
      </span>

      <div className="flex flex-wrap items-center gap-2.5">
        <div className="flex items-center gap-1.5">
          <label htmlFor={selectId} className="text-[11px] font-semibold text-[#4A5248]">
            Tampil:
          </label>
          <select
            id={selectId}
            value={pageSize}
            onChange={(e) => onPageSizeChange(Number(e.target.value))}
            className="min-h-[32px] px-2 py-1 rounded-lg bg-white border border-[#CFD8BE] text-xs font-bold text-[#1B1F1A] tabular-nums"
          >
            {pageSizeOptions.map((opt) => (
              <option key={opt} value={opt}>
                {opt}
              </option>
            ))}
            {showAllOption && <option value={0}>Semua</option>}
          </select>
        </div>

        {pageSize > 0 && totalPages > 1 && (
          <nav aria-label={`Navigasi halaman ${itemLabel}`} className="inline-flex items-center gap-1">
            <button
              type="button"
              disabled={currentPage <= 1}
              onClick={() => onPageChange(currentPage - 1)}
              aria-label="Halaman sebelumnya"
              className="wisgo-press min-h-[32px] px-2.5 py-1 rounded-lg bg-white border border-[#CFD8BE] hover:border-[#234B24]/30 text-[#1B1F1A] font-bold hover:bg-[#F6F3EC] disabled:opacity-40 disabled:cursor-not-allowed inline-flex items-center gap-1"
            >
              <ChevronLeft className="w-3.5 h-3.5" aria-hidden="true" />
              <span className="hidden sm:inline">Sebelumnya</span>
            </button>

            <div className="inline-flex items-center gap-1">
              {pageNumbers.map((p, idx) =>
                p === 'ellipsis' ? (
                  <span
                    key={`ellipsis-${idx}`}
                    aria-hidden="true"
                    className="px-1.5 text-[#5A655A] font-bold select-none"
                  >
                    …
                  </span>
                ) : (
                  <button
                    key={p}
                    type="button"
                    onClick={() => onPageChange(p)}
                    aria-current={p === currentPage ? 'page' : undefined}
                    className={`wisgo-press min-w-[30px] h-8 px-2 rounded-lg text-xs font-bold tabular-nums ${
                      p === currentPage
                        ? 'bg-[#234B24] text-white shadow-[0_3px_10px_rgba(35,75,36,0.22)]'
                        : 'bg-white border border-[#CFD8BE] hover:border-[#234B24]/30 text-[#1B1F1A] hover:bg-[#F6F3EC]'
                    }`}
                  >
                    {p}
                  </button>
                )
              )}
            </div>

            <button
              type="button"
              disabled={currentPage >= totalPages}
              onClick={() => onPageChange(currentPage + 1)}
              aria-label="Halaman berikutnya"
              className="wisgo-press min-h-[32px] px-2.5 py-1 rounded-lg bg-white border border-[#CFD8BE] hover:border-[#234B24]/30 text-[#1B1F1A] font-bold hover:bg-[#F6F3EC] disabled:opacity-40 disabled:cursor-not-allowed inline-flex items-center gap-1"
            >
              <span className="hidden sm:inline">Berikutnya</span>
              <ChevronRight className="w-3.5 h-3.5" aria-hidden="true" />
            </button>
          </nav>
        )}
      </div>
    </div>
  );
};
