import React from 'react';

export type BadgeTone = 'success' | 'warning' | 'danger' | 'info' | 'neutral' | 'brand';

const TONE_CLASSES: Record<BadgeTone, string> = {
  success: 'bg-emerald-50 text-emerald-800 border-emerald-200',
  warning: 'bg-amber-50 text-amber-900 border-amber-300',
  danger: 'bg-red-50 text-red-800 border-red-200',
  info: 'bg-sky-50 text-sky-900 border-sky-200',
  neutral: 'bg-[#F6F3EC] text-[#4A5248] border-[#234B24]/15',
  brand: 'bg-[#234B24]/10 text-[#234B24] border-[#234B24]/20',
};

interface StatusBadgeProps {
  tone?: BadgeTone;
  children: React.ReactNode;
  className?: string;
}

export const StatusBadge: React.FC<StatusBadgeProps> = ({
  tone = 'neutral',
  children,
  className = '',
}) => (
  <span
    className={`inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-bold border whitespace-nowrap ${TONE_CLASSES[tone]} ${className}`}
  >
    {children}
  </span>
);

interface TabCountBadgeProps {
  count: number | string;
  active: boolean;
  highlight?: 'warning' | 'danger' | 'none';
}

/**
 * Badge angka di dalam tombol Tab yang DIJAMIN kontras tinggi
 * baik saat tab aktif (Forest Green) maupun tidak aktif (Putih/Krem).
 */
export const TabCountBadge: React.FC<TabCountBadgeProps> = ({
  count,
  active,
  highlight = 'none',
}) => {
  // Jangan tampilkan lencana angka saat kosong / 0
  if (
    count === 0 ||
    count === '0' ||
    (typeof count === 'string' && count.trim().length === 0)
  ) {
    return null;
  }

  if (highlight === 'danger') {
    return (
      <span className="tabular-nums px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-red-600 text-white shadow-xs whitespace-nowrap">
        {count}
      </span>
    );
  }
  if (highlight === 'warning') {
    return (
      <span className="tabular-nums px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-amber-500 text-white shadow-xs whitespace-nowrap">
        {count}
      </span>
    );
  }
  return (
    <span
      className={`tabular-nums px-2 py-0.5 rounded-full text-[10px] font-extrabold whitespace-nowrap ${
        active
          ? 'bg-white/20 text-white'
          : 'bg-[#234B24]/12 text-[#234B24]'
      }`}
    >
      {count}
    </span>
  );
};
