import React from 'react';
import { AlertTriangle, RefreshCw } from 'lucide-react';

interface ErrorBoundaryProps {
  children: React.ReactNode;
  fallbackTitle?: string;
  onReset?: () => void;
}

interface ErrorBoundaryState {
  hasError: boolean;
  errorMessage: string;
}

/**
 * ErrorBoundary resmi WISGO agar gangguan render pada satu modul tidak membuat seluruh halaman putih.
 */
export class ErrorBoundary extends React.Component<ErrorBoundaryProps, ErrorBoundaryState> {
  constructor(props: ErrorBoundaryProps) {
    super(props);
    this.state = {
      hasError: false,
      errorMessage: '',
    };
  }

  static getDerivedStateFromError(error: unknown): ErrorBoundaryState {
    const message =
      error instanceof Error
        ? error.message
        : 'Terjadi kesalahan tak terduga saat menampilkan halaman.';
    return {
      hasError: true,
      errorMessage: message,
    };
  }

  override componentDidCatch(error: unknown, info: React.ErrorInfo): void {
    console.error('[WISGO ErrorBoundary]', error, info.componentStack);
  }

  private handleRetry = (): void => {
    this.setState({ hasError: false, errorMessage: '' });
    this.props.onReset?.();
  };

  override render(): React.ReactNode {
    if (!this.state.hasError) {
      return this.props.children;
    }

    return (
      <div
        role="alert"
        className="min-h-[320px] flex items-center justify-center p-6"
      >
        <div className="wisgo-modal-panel max-w-md w-full rounded-3xl bg-white border border-[#F26B4B]/30 shadow-[0_16px_42px_rgba(35,75,36,0.12)] p-6 text-center space-y-4">
          <div className="w-12 h-12 rounded-2xl bg-[#F26B4B]/15 text-[#D95637] flex items-center justify-center mx-auto">
            <AlertTriangle className="w-6 h-6" aria-hidden="true" />
          </div>
          <div className="space-y-1.5">
            <h2 className="text-base font-extrabold text-[#1B1F1A]">
              {this.props.fallbackTitle || 'Terjadi Kendala Tampilan'}
            </h2>
            <p className="text-xs text-[#4A5248] leading-relaxed">
              Modul mengalami gangguan sementara. Data yang sudah tersimpan tetap aman.
            </p>
            {this.state.errorMessage && (
              <p className="text-[11px] font-mono text-[#767676] bg-[#F6F3EC] px-3 py-2 rounded-xl break-words">
                {this.state.errorMessage}
              </p>
            )}
          </div>
          <div className="flex flex-wrap items-center justify-center gap-2 pt-1">
            <button
              type="button"
              onClick={this.handleRetry}
              className="wisgo-press px-4 py-2 rounded-xl bg-white border border-[#234B24]/20 hover:bg-[#F6F3EC] text-[#234B24] text-xs font-bold inline-flex items-center gap-1.5"
            >
              <RefreshCw className="w-3.5 h-3.5" aria-hidden="true" />
              <span>Coba Lagi</span>
            </button>
            <button
              type="button"
              onClick={() => window.location.reload()}
              className="wisgo-btn-shine wisgo-press px-4 py-2 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] text-white text-xs font-bold"
            >
              Muat Ulang Halaman
            </button>
          </div>
        </div>
      </div>
    );
  }
}
