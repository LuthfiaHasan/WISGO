import React, { useEffect, useId } from 'react';
import { createPortal } from 'react-dom';
import { X } from 'lucide-react';

interface ModalShellProps {
  isOpen: boolean;
  onClose: () => void;
  title: string;
  subtitle?: string;
  badge?: React.ReactNode;
  headerTone?: 'forest' | 'cream';
  maxWidthClass?: string;
  footer?: React.ReactNode;
  children: React.ReactNode;
}

/**
 * Kerangka Modal Seragam WISGO (Review-First Design):
 * - Backdrop blur konsisten (`bg-black/60 backdrop-blur-sm`)
 * - Sticky Header (Judul + Badge Status + Tombol Tutup)
 * - Body Scrollable
 * - Sticky Footer (Tombol Keputusan Utama)
 */
export const ModalShell: React.FC<ModalShellProps> = ({
  isOpen,
  onClose,
  title,
  subtitle,
  badge,
  headerTone = 'forest',
  maxWidthClass = 'max-w-2xl',
  footer,
  children,
}) => {
  const titleId = useId();

  useEffect(() => {
    if (!isOpen) return;
    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        onClose();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => {
      document.body.style.overflow = prevOverflow;
      window.removeEventListener('keydown', handleKeyDown);
    };
  }, [isOpen, onClose]);

  if (!isOpen) return null;

  const isForest = headerTone === 'forest';

  const modalContent = (
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby={titleId}
      className="wisgo-modal-backdrop fixed inset-0 z-50 flex items-center justify-center p-3 sm:p-4 bg-black/60 backdrop-blur-sm overscroll-contain"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        className={`wisgo-modal-panel bg-white rounded-3xl border border-[#234B24]/15 shadow-2xl w-full ${maxWidthClass} max-h-[92vh] flex flex-col overflow-hidden`}
      >
        {/* Sticky Header */}
        <div
          className={`shrink-0 px-5 sm:px-6 py-4 border-b flex items-start justify-between gap-3 ${
            isForest
              ? 'bg-[#234B24] text-white border-white/10'
              : 'bg-[#F6F3EC] text-[#1B1F1A] border-[#234B24]/10'
          }`}
        >
          <div className="min-w-0 space-y-1">
            {badge && <div className="flex items-center gap-2 flex-wrap">{badge}</div>}
            <h2
              id={titleId}
              className={`text-base sm:text-lg font-extrabold leading-snug text-balance ${
                isForest ? 'text-white' : 'text-[#1B1F1A]'
              }`}
            >
              {title}
            </h2>
            {subtitle && (
              <p
                className={`text-xs leading-relaxed ${
                  isForest ? 'text-white/80' : 'text-[#4A5248]'
                }`}
              >
                {subtitle}
              </p>
            )}
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Tutup modal"
            className={`w-8 h-8 rounded-full flex items-center justify-center shrink-0 transition-[background-color,color,transform] duration-200 hover:rotate-90 active:scale-95 ${
              isForest
                ? 'bg-white/15 hover:bg-white/25 text-white'
                : 'bg-white hover:bg-[#234B24]/10 text-[#4A5248] border border-[#234B24]/10'
            }`}
          >
            <X className="w-4 h-4" aria-hidden="true" />
          </button>
        </div>

        {/* Scrollable Body */}
        <div className="flex-1 min-h-0 overflow-y-auto overscroll-contain p-5 sm:p-6 bg-[#F6F3EC]/50">
          {children}
        </div>

        {/* Sticky Footer */}
        {footer && (
          <div className="shrink-0 px-5 sm:px-6 py-3.5 bg-white border-t border-[#234B24]/10 flex flex-wrap items-center justify-between gap-3">
            {footer}
          </div>
        )}
      </div>
    </div>
  );

  if (typeof document === 'undefined') return modalContent;
  return createPortal(modalContent, document.body);
};
