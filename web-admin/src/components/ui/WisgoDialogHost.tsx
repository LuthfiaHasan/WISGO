import React, { useEffect, useId, useRef, useState } from 'react';
import { AlertTriangle, HelpCircle, MessageSquare, X } from 'lucide-react';

export interface WisgoConfirmOptions {
  title?: string;
  message: string;
  confirmLabel?: string;
  cancelLabel?: string;
  tone?: 'forest' | 'danger';
}

export interface WisgoPromptOptions {
  title?: string;
  message: string;
  placeholder?: string;
  defaultValue?: string;
  confirmLabel?: string;
  cancelLabel?: string;
  required?: boolean;
  tone?: 'forest' | 'danger';
}

type ActiveDialogRequest =
  | {
      kind: 'confirm';
      options: WisgoConfirmOptions;
      resolve: (value: boolean) => void;
    }
  | {
      kind: 'prompt';
      options: WisgoPromptOptions;
      resolve: (value: string | null) => void;
    };

type DialogListener = (req: ActiveDialogRequest) => void;
let activeListener: DialogListener | null = null;

/**
 * Pengganti window.confirm() bertema resmi WISGO menggunakan native <dialog>.
 */
export function wisgoConfirm(
  input: string | WisgoConfirmOptions
): Promise<boolean> {
  const options: WisgoConfirmOptions =
    typeof input === 'string' ? { message: input } : input;

  return new Promise<boolean>((resolve) => {
    if (!activeListener) {
      resolve(window.confirm(options.message));
      return;
    }
    activeListener({ kind: 'confirm', options, resolve });
  });
}

/**
 * Pengganti window.prompt() bertema resmi WISGO menggunakan native <dialog>.
 */
export function wisgoPrompt(
  input: string | WisgoPromptOptions,
  defaultValue?: string
): Promise<string | null> {
  const options: WisgoPromptOptions =
    typeof input === 'string' ? { message: input, defaultValue } : input;

  return new Promise<string | null>((resolve) => {
    if (!activeListener) {
      resolve(window.prompt(options.message, options.defaultValue ?? ''));
      return;
    }
    activeListener({ kind: 'prompt', options, resolve });
  });
}

export const WisgoDialogHost: React.FC = () => {
  const [request, setRequest] = useState<ActiveDialogRequest | null>(null);
  const [promptValue, setPromptValue] = useState('');
  const [validationError, setValidationError] = useState('');
  const dialogRef = useRef<HTMLDialogElement | null>(null);
  const promptInputRef = useRef<HTMLTextAreaElement | null>(null);
  const cancelBtnRef = useRef<HTMLButtonElement | null>(null);
  const latestPromptValueRef = useRef('');
  const activeRequestRef = useRef<ActiveDialogRequest | null>(null);
  const titleId = useId();

  latestPromptValueRef.current = promptValue;
  activeRequestRef.current = request;

  useEffect(() => {
    const listener: DialogListener = (req) => {
      setValidationError('');
      setPromptValue(req.kind === 'prompt' ? req.options.defaultValue || '' : '');
      setRequest(req);
    };
    activeListener = listener;
    return () => {
      if (activeListener === listener) activeListener = null;
    };
  }, []);

  useEffect(() => {
    const dialog = dialogRef.current;
    if (!dialog || !request) return;

    if (!dialog.open) {
      dialog.showModal();
    }

    // Focus management: safe Cancel button for destructive confirm; input field for prompt
    if (request.kind === 'prompt') {
      promptInputRef.current?.focus();
      promptInputRef.current?.select();
    } else {
      cancelBtnRef.current?.focus();
    }
  }, [request]);

  // Fallback light-dismiss for browsers without native <dialog closedby="any">
  useEffect(() => {
    const dialog = dialogRef.current;
    if (!dialog) return;

    const handleClose = () => {
      const current = activeRequestRef.current;
      const ret = dialog.returnValue;
      dialog.returnValue = '';

      if (!current) return;
      setRequest(null);

      if (current.kind === 'confirm') {
        current.resolve(ret === 'confirm');
      } else {
        current.resolve(ret === 'confirm' ? latestPromptValueRef.current : null);
      }
    };

    dialog.addEventListener('close', handleClose);

    let cleanupOutside: (() => void) | undefined;
    if (!('closedBy' in HTMLDialogElement.prototype)) {
      const isOutside = (e: PointerEvent) => {
        const r = dialog.getBoundingClientRect();
        return (
          e.clientX < r.left ||
          e.clientX > r.right ||
          e.clientY < r.top ||
          e.clientY > r.bottom
        );
      };
      let pressedOutside = false;
      const onDown = (e: PointerEvent) => {
        pressedOutside = isOutside(e);
      };
      const onUp = (e: PointerEvent) => {
        if (pressedOutside && isOutside(e) && dialog.open) {
          dialog.close('');
        }
      };
      dialog.addEventListener('pointerdown', onDown);
      dialog.addEventListener('pointerup', onUp);
      cleanupOutside = () => {
        dialog.removeEventListener('pointerdown', onDown);
        dialog.removeEventListener('pointerup', onUp);
      };
    }

    return () => {
      dialog.removeEventListener('close', handleClose);
      cleanupOutside?.();
    };
  }, []);

  const isDanger = request?.options.tone === 'danger';
  const defaultTitle =
    request?.kind === 'prompt'
      ? 'Catatan Administrator WISGO'
      : isDanger
        ? 'Konfirmasi Penghapusan Data'
        : 'Konfirmasi Tindakan WISGO';
  const headingTitle = request?.options.title || defaultTitle;
  const confirmLabel =
    request?.options.confirmLabel ||
    (request?.kind === 'prompt' ? 'Simpan & Lanjutkan' : isDanger ? 'Ya, Hapus' : 'Ya, Lanjutkan');
  const cancelLabel = request?.options.cancelLabel || 'Batal';

  const handleSubmit = (e: React.FormEvent<HTMLFormElement>) => {
    if (!request) return;
    if (request.kind === 'prompt' && request.options.required && !promptValue.trim()) {
      e.preventDefault();
      setValidationError('Isian wajib dilengkapi sebelum melanjutkan.');
      promptInputRef.current?.focus();
      return;
    }
    e.preventDefault();
    dialogRef.current?.close('confirm');
  };

  return (
    <dialog
      ref={dialogRef}
      aria-labelledby={titleId}
      {...({ closedby: 'any' } as Record<string, string>)}
      className="p-0 bg-transparent border-0 max-w-md w-[calc(100%-1.5rem)] rounded-3xl shadow-2xl overflow-visible open:block"
    >
      {request && (
        <div className="bg-white rounded-3xl border border-[#234B24]/20 overflow-hidden shadow-[0_24px_64px_rgba(22,48,23,0.28)]">
          {/* Header Bertema Forest Green WISGO */}
          <div className="px-5 py-4 bg-[#234B24] text-[#F6F3EC] flex items-start justify-between gap-3">
            <div className="flex items-start gap-3 min-w-0">
              <div
                className={`w-9 h-9 rounded-2xl flex items-center justify-center shrink-0 border ${
                  isDanger
                    ? 'bg-[#F26B4B]/20 border-[#F26B4B]/40 text-[#FDBA74]'
                    : 'bg-white/12 border-white/20 text-[#A7F3D0]'
                }`}
              >
                {request.kind === 'prompt' ? (
                  <MessageSquare className="w-4 h-4" aria-hidden="true" />
                ) : isDanger ? (
                  <AlertTriangle className="w-4 h-4" aria-hidden="true" />
                ) : (
                  <HelpCircle className="w-4 h-4" aria-hidden="true" />
                )}
              </div>
              <div className="min-w-0">
                <span className="text-[10px] font-extrabold uppercase tracking-wider text-[#A7F3D0] block">
                  Portal Otoritas WISGO
                </span>
                <h2 id={titleId} className="text-sm sm:text-base font-extrabold text-white leading-snug text-balance">
                  {headingTitle}
                </h2>
              </div>
            </div>

            <button
              type="button"
              aria-label="Tutup dialog"
              onClick={() => dialogRef.current?.close('cancel')}
              className="w-8 h-8 rounded-full bg-white/15 hover:bg-white/25 text-white flex items-center justify-center shrink-0 transition-[background-color,transform] duration-200 hover:rotate-90 active:scale-95"
            >
              <X className="w-4 h-4" aria-hidden="true" />
            </button>
          </div>

          {/* Body Warm Cream WISGO */}
          <form method="dialog" onSubmit={handleSubmit}>
            <div className="p-5 bg-[#F6F3EC] space-y-3">
              <div className="p-3.5 rounded-2xl bg-white border border-[#CFD8BE] text-xs text-[#1B1F1A] leading-relaxed font-medium">
                {request.options.message}
              </div>

              {request.kind === 'prompt' && (
                <div className="space-y-1.5">
                  <label htmlFor="wisgo-dialog-prompt-input" className="visually-hidden">
                    {headingTitle}
                  </label>
                  <textarea
                    id="wisgo-dialog-prompt-input"
                    name="dialog_note"
                    ref={promptInputRef}
                    rows={3}
                    value={promptValue}
                    onChange={(e) => {
                      setPromptValue(e.target.value);
                      if (validationError) setValidationError('');
                    }}
                    placeholder={
                      request.options.placeholder || 'Tuliskan catatan atau alasan di sini…'
                    }
                    className="w-full p-3 rounded-2xl bg-white border border-[#CFD8BE] text-xs text-[#1B1F1A] placeholder:text-[#767676] focus-visible:border-[#234B24]"
                  />
                  {validationError && (
                    <p role="alert" className="text-[11px] font-bold text-[#C2410C]">
                      {validationError}
                    </p>
                  )}
                </div>
              )}
            </div>

            {/* Footer Aksi */}
            <div className="px-5 py-3.5 bg-white border-t border-[#234B24]/10 flex items-center justify-end gap-2">
              <button
                ref={cancelBtnRef}
                type="button"
                onClick={() => dialogRef.current?.close('cancel')}
                className="min-h-[40px] px-4 py-2 rounded-xl bg-[#F6F3EC] hover:bg-[#ECE6D8] border border-[#CFD8BE] text-[#1B1F1A] text-xs font-bold transition"
              >
                {cancelLabel}
              </button>
              <button
                type="submit"
                value="confirm"
                className={`min-h-[40px] px-4 py-2 rounded-xl text-white text-xs font-bold shadow-xs transition ${
                  isDanger
                    ? 'bg-[#D94A2B] hover:bg-[#B83B20]'
                    : 'bg-[#234B24] hover:bg-[#1B3B1C]'
                }`}
              >
                {confirmLabel}
              </button>
            </div>
          </form>
        </div>
      )}
    </dialog>
  );
};
