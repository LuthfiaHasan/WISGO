import React, { useEffect, useRef, useState } from 'react';
import {
  Eye,
  EyeOff,
  Lock,
  AlertCircle,
  Building2,
  ArrowLeft,
  MapPin,
  KeyRound,
  CheckCircle2,
} from 'lucide-react';
import { AdminAuthResponse } from '../types/contract';
import {
  confirmAdminPasswordReset,
  loginAdminJWT,
  requestAdminPasswordReset,
} from '../services/api';
import {
  isValidEmail,
  sanitizePlainText,
  validateStrongPassword,
} from '../utils/inputSecurity';

interface LoginPageProps {
  onLoginSuccess: (session: AdminAuthResponse) => void;
  onBackToLanding?: () => void;
  backendOnline: boolean;
}

const SUMBAR_SLIDES = [
  {
    src: '/assets/scenery/harau.jpg',
    title: 'Lembah Harau',
    location: 'Kab. Lima Puluh Kota',
  },
  {
    src: '/assets/scenery/pagaruyung.jpg',
    title: 'Istano Basa Pagaruyung',
    location: 'Kab. Tanah Datar',
  },
  {
    src: '/assets/scenery/mandeh.jpg',
    title: 'Kawasan Bahari Mandeh',
    location: 'Kab. Pesisir Selatan',
  },
  {
    src: '/assets/scenery/jam_gadang.jpg',
    title: 'Jam Gadang',
    location: 'Kota Bukittinggi',
  },
  {
    src: '/assets/scenery/maninjau.jpg',
    title: 'Danau Maninjau',
    location: 'Kab. Agam',
  },
  {
    src: '/assets/scenery/pariangan.jpg',
    title: 'Nagari Tuo Pariangan',
    location: 'Kab. Tanah Datar',
  },
] as const;

export const LoginPage: React.FC<LoginPageProps> = ({
  onLoginSuccess,
  onBackToLanding,
  backendOnline,
}) => {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [activeSlide, setActiveSlide] = useState(0);

  const [authView, setAuthView] = useState<'login' | 'forgot' | 'reset'>('login');
  const [resetEmail, setResetEmail] = useState('');
  const [resetToken, setResetToken] = useState('');
  const [devResetTokenHint, setDevResetTokenHint] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmNewPassword, setConfirmNewPassword] = useState('');
  const [showNewPassword, setShowNewPassword] = useState(false);
  const [resetInfoMessage, setResetInfoMessage] = useState('');
  const [resetErrorMessage, setResetErrorMessage] = useState('');
  const [resetSubmitting, setResetSubmitting] = useState(false);

  const [emailTouched, setEmailTouched] = useState(false);
  const [passwordTouched, setPasswordTouched] = useState(false);
  const [emailError, setEmailError] = useState('');
  const [passwordError, setPasswordError] = useState('');
  const [formError, setFormError] = useState('');
  const [formSuccess, setFormSuccess] = useState('');
  const [submitting, setSubmitting] = useState(false);

  const emailRef = useRef<HTMLInputElement>(null);
  const passwordRef = useRef<HTMLInputElement>(null);

  // Auto-rotating crossfade slideshow every 4.5 seconds
  useEffect(() => {
    const timer = window.setInterval(() => {
      setActiveSlide((prev) => (prev + 1) % SUMBAR_SLIDES.length);
    }, 4500);
    return () => window.clearInterval(timer);
  }, []);

  const validateEmailField = (val: string): string => {
    const clean = sanitizePlainText(val, 160);
    if (!clean) return 'Alamat email kedinasan wajib diisi.';
    if (!isValidEmail(clean)) {
      return 'Masukkan format email kedinasan yang valid (contoh: admin@wisgo.id).';
    }
    return '';
  };

  const validatePasswordField = (val: string): string => {
    if (!val) return 'Kata sandi wajib diisi.';
    if (val.length < 8) return 'Kata sandi minimal terdiri dari 8 karakter.';
    return '';
  };

  const handleSubmit = async (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    setFormError('');
    setFormSuccess('');

    const cleanEmail = sanitizePlainText(email, 160).toLowerCase();
    const eErr = validateEmailField(cleanEmail);
    const pErr = validatePasswordField(password);
    setEmailError(eErr);
    setPasswordError(pErr);

    if (eErr) {
      emailRef.current?.focus();
      return;
    }
    if (pErr) {
      passwordRef.current?.focus();
      return;
    }

    setSubmitting(true);
    try {
      const session = await loginAdminJWT({
        email: cleanEmail,
        password,
        role: 'admin_dispar',
      });
      onLoginSuccess(session);
    } catch (err) {
      setFormError(
        err instanceof Error ? err.message : 'Gagal masuk ke Pusat Komando Terpadu.'
      );
    } finally {
      setSubmitting(false);
    }
  };

  const handleRequestPasswordReset = async (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    setResetErrorMessage('');
    setResetInfoMessage('');
    setDevResetTokenHint('');

    const cleanEmail = sanitizePlainText(resetEmail || email, 160).toLowerCase();
    const eErr = validateEmailField(cleanEmail);
    if (eErr) {
      setResetErrorMessage(eErr);
      return;
    }

    setResetSubmitting(true);
    try {
      const res = await requestAdminPasswordReset(cleanEmail);
      setResetEmail(cleanEmail);
      setResetInfoMessage(res.message);
      if (import.meta.env.DEV && res.reset_token_dev) {
        setDevResetTokenHint(res.reset_token_dev);
        setResetToken(res.reset_token_dev);
      }
      setAuthView('reset');
    } catch (err) {
      setResetErrorMessage(
        err instanceof Error ? err.message : 'Gagal mengirim permintaan reset kata sandi.'
      );
    } finally {
      setResetSubmitting(false);
    }
  };

  const handleConfirmPasswordReset = async (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    setResetErrorMessage('');

    const cleanToken = sanitizePlainText(resetToken, 200);
    if (!cleanToken) {
      setResetErrorMessage('Token reset kata sandi wajib diisi.');
      return;
    }
    const pwdErr = validateStrongPassword(newPassword);
    if (pwdErr) {
      setResetErrorMessage(pwdErr);
      return;
    }
    if (newPassword !== confirmNewPassword) {
      setResetErrorMessage('Konfirmasi kata sandi baru tidak cocok.');
      return;
    }

    setResetSubmitting(true);
    try {
      const res = await confirmAdminPasswordReset(cleanToken, newPassword);
      setAuthView('login');
      setEmail(resetEmail || email);
      setPassword('');
      setResetToken('');
      setDevResetTokenHint('');
      setNewPassword('');
      setConfirmNewPassword('');
      setResetInfoMessage('');
      setFormError('');
      setFormSuccess(res.message);
    } catch (err) {
      setResetErrorMessage(
        err instanceof Error ? err.message : 'Gagal mengatur ulang kata sandi.'
      );
    } finally {
      setResetSubmitting(false);
    }
  };

  const currentSlide = SUMBAR_SLIDES[activeSlide];

  return (
    <div className="min-h-[100dvh] bg-[#F6F3EC] text-[#1B1F1A] flex flex-col lg:flex-row font-sans">
      {/* Panel Kiri: Galeri Pemandangan Sumatera Barat + Crossfade Slideshow + Logo Resmi WISGO */}
      <section className="relative lg:w-[52%] min-h-[270px] sm:min-h-[320px] lg:min-h-[100dvh] bg-[#234B24] text-[#F6F3EC] overflow-hidden flex flex-col justify-between p-6 sm:p-8 lg:p-10 shrink-0">
        {/* Auto-Rotating Crossfade Background Slides */}
        <div className="absolute inset-0 z-0" aria-hidden="true">
          {SUMBAR_SLIDES.map((slide, idx) => {
            const isActive = idx === activeSlide;
            return (
              <img
                key={slide.src}
                src={slide.src}
                alt={slide.title}
                loading={idx === 0 ? 'eager' : 'lazy'}
                className={`absolute inset-0 w-full h-full object-cover transition-all duration-1000 ease-in-out ${
                  isActive ? 'opacity-100 scale-100' : 'opacity-0 scale-105'
                }`}
              />
            );
          })}
          {/* Subtle Forest Green Gradient Overlay for High-Contrast Typography */}
          <div className="absolute inset-0 bg-gradient-to-t from-[#163017]/95 via-[#234B24]/50 to-[#163017]/55" />
        </div>

        {/* Top Brand Identity */}
        <div className="relative z-10 flex items-center justify-between gap-3">
          <div className="flex items-center gap-3">
            <div className="h-11 w-11 rounded-2xl bg-white/95 p-1.5 flex items-center justify-center shadow-md border border-white/40 shrink-0">
              <img
                src="/assets/synced/logo_icon.png"
                alt="Logo Resmi WISGO"
                onError={(e) => {
                  (e.target as HTMLImageElement).src = '/logo_icon.png';
                }}
                className="w-full h-full object-contain"
              />
            </div>
            <div>
              <span className="font-extrabold text-lg sm:text-xl tracking-tight text-white block leading-none">
                WISGO
              </span>
              <span className="text-[10px] font-semibold text-white/80 tracking-wider uppercase block mt-1">
                Portal Otoritas Pariwisata
              </span>
            </div>
          </div>

          <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-black/30 backdrop-blur-sm border border-white/15 text-[11px] font-semibold text-white/95">
            <span
              className={`w-2 h-2 rounded-full ${
                backendOnline ? 'bg-[#1E9E5A] animate-pulse' : 'bg-[#F59E0B]'
              }`}
            />
            <span>{backendOnline ? 'Server Terhubung' : 'Mode Offline'}</span>
          </span>
        </div>

        {/* Bottom Caption, Headline & Slide Indicators */}
        <div className="relative z-10 mt-10 lg:mt-auto space-y-5">
          <div className="space-y-2.5 max-w-lg">
            <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-white/15 backdrop-blur-sm border border-white/15 text-[#E4F7EC] text-[11px] font-semibold tracking-wide">
              <Building2 className="w-3.5 h-3.5 text-[#A7F3D0]" aria-hidden="true" />
              <span>PORTAL EKOSISTEM PARIWISATA CERDAS</span>
            </div>

            <h1 className="text-2xl sm:text-3xl lg:text-4xl font-extrabold leading-tight tracking-tight text-white drop-shadow-sm">
              Pusat Komando Wisata Cerdas
            </h1>
            <p className="text-xs sm:text-sm text-white/85 leading-relaxed max-w-md hidden sm:block">
              Kelola direktori destinasi lintas daerah, Panorama 360°, Challenge GPS, verifikasi Trip Go, dan Komando SOS Direct Call dalam satu ekosistem terpadu.
            </p>
          </div>

          <div className="pt-4 border-t border-white/15 flex flex-wrap items-center justify-between gap-3">
            <div className="inline-flex items-center gap-2 text-xs text-white/90 font-medium">
              <MapPin className="w-3.5 h-3.5 text-[#A7F3D0] shrink-0" aria-hidden="true" />
              <span className="font-bold">{currentSlide.title}</span>
              <span className="text-white/60">·</span>
              <span className="text-white/80">{currentSlide.location}</span>
            </div>

            <div className="flex items-center gap-1.5" role="tablist" aria-label="Pilih pemandangan destinasi WISGO">
              {SUMBAR_SLIDES.map((slide, idx) => (
                <button
                  key={slide.src}
                  type="button"
                  role="tab"
                  aria-selected={idx === activeSlide}
                  aria-label={`Tampilkan ${slide.title}`}
                  onClick={() => setActiveSlide(idx)}
                  className={`h-1.5 rounded-full transition-all duration-300 ${
                    idx === activeSlide
                      ? 'w-6 bg-white'
                      : 'w-1.5 bg-white/40 hover:bg-white/70'
                  }`}
                />
              ))}
            </div>
          </div>
        </div>
      </section>

      {/* Panel Kanan: Form Otentikasi Ultra-Clean & Proporsional */}
      <main className="flex-1 flex items-center justify-center p-5 sm:p-8 lg:p-10">
        <div className="w-full max-w-[420px] bg-white rounded-3xl p-6 sm:p-8 shadow-[0_8px_30px_rgba(35,75,36,0.06)] border border-[#234B24]/10">
          {onBackToLanding && (
            <button
              type="button"
              onClick={onBackToLanding}
              className="mb-4 text-xs font-semibold text-[#234B24] hover:text-[#1B3B1C] inline-flex items-center gap-1.5 transition group"
            >
              <ArrowLeft className="w-3.5 h-3.5 group-hover:-translate-x-0.5 transition-transform" />
              <span>Kembali ke Beranda Publik</span>
            </button>
          )}

          <div className="mb-5">
            <div className="flex items-center justify-between gap-2">
              <h2
                id="login-heading"
                className="text-xl font-extrabold text-[#1B1F1A] tracking-tight"
              >
                {authView === 'login'
                  ? 'Masuk Portal Admin'
                  : authView === 'forgot'
                    ? 'Lupa Kata Sandi'
                    : 'Atur Kata Sandi Baru'}
              </h2>
              <span
                className={`px-2.5 py-1 rounded-full text-[10px] font-bold border ${
                  backendOnline
                    ? 'bg-emerald-50 text-emerald-800 border-emerald-200'
                    : 'bg-amber-50 text-amber-800 border-amber-200'
                }`}
              >
                {backendOnline ? 'Server Aktif' : 'Sesi Lokal'}
              </span>
            </div>
            <p className="text-xs text-[#5A655A] mt-1">
              {authView === 'login'
                ? 'Otentikasi akun resmi operator & pengelola pariwisata WISGO'
                : authView === 'forgot'
                  ? 'Masukkan email kedinasan untuk meminta token reset satu kali pakai (berlaku 15 menit).'
                  : 'Masukkan token reset dan buat kata sandi kuat (min. 10 karakter, huruf besar, huruf kecil, & angka).'}
            </p>
          </div>

          {authView === 'login' && (
          <form
            method="post"
            action="/api/v1/auth/admin/login"
            aria-labelledby="login-heading"
            onSubmit={handleSubmit}
            noValidate
            className="space-y-4"
          >
            {/* Input Email Dinas */}
            <div className="flex flex-col items-start gap-1.5">
              <label
                htmlFor="admin-email"
                className="text-xs font-bold text-[#1B1F1A]"
              >
                Alamat Email Kedinasan
              </label>
              <input
                ref={emailRef}
                id="admin-email"
                name="email"
                type="email"
                value={email}
                onChange={(e) => {
                  setEmail(e.target.value);
                  if (emailError) setEmailError('');
                }}
                onBlur={() => {
                  if (emailTouched) {
                    setEmailError(validateEmailField(email));
                  }
                }}
                onInput={() => setEmailTouched(true)}
                autoComplete="username"
                autoCorrect="off"
                autoCapitalize="none"
                spellCheck={false}
                enterKeyHint="next"
                required
                aria-invalid={emailError ? 'true' : 'false'}
                className="w-full h-11 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-sm text-[#1B1F1A] font-medium focus:outline-none focus:ring-2 focus:ring-[#234B24]"
              />
              {emailError && (
                <p
                  role="status"
                  aria-live="polite"
                  className="text-xs font-semibold text-[#D95637] flex items-center gap-1 mt-0.5"
                >
                  <AlertCircle className="w-3.5 h-3.5 shrink-0" aria-hidden="true" />
                  <span>{emailError}</span>
                </p>
              )}
            </div>

            {/* Input Kata Sandi */}
            <div className="flex flex-col items-start gap-1.5">
              <div className="w-full flex items-center justify-between">
                <label
                  htmlFor="admin-password"
                  className="text-xs font-bold text-[#1B1F1A]"
                >
                  Kata Sandi Otoritas
                </label>
                <button
                  id="toggle-password"
                  type="button"
                  aria-pressed={showPassword}
                  onClick={() => setShowPassword((prev) => !prev)}
                  className="inline-flex items-center gap-1 text-[11px] font-bold text-[#234B24] hover:underline"
                >
                  {showPassword ? (
                    <>
                      <EyeOff className="w-3.5 h-3.5" aria-hidden="true" />
                      <span>Sembunyikan</span>
                    </>
                  ) : (
                    <>
                      <Eye className="w-3.5 h-3.5" aria-hidden="true" />
                      <span>Tampilkan</span>
                    </>
                  )}
                </button>
              </div>

              <input
                ref={passwordRef}
                id="admin-password"
                name="password"
                type={showPassword ? 'text' : 'password'}
                value={password}
                onChange={(e) => {
                  setPassword(e.target.value);
                  if (passwordError) setPasswordError('');
                }}
                onBlur={() => {
                  if (passwordTouched) {
                    setPasswordError(validatePasswordField(password));
                  }
                }}
                onInput={() => setPasswordTouched(true)}
                autoComplete="current-password"
                minLength={8}
                enterKeyHint="done"
                required
                aria-invalid={passwordError ? 'true' : 'false'}
                className="w-full h-11 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-sm text-[#1B1F1A] font-medium focus:outline-none focus:ring-2 focus:ring-[#234B24]"
              />
              {passwordError && (
                <p
                  role="status"
                  aria-live="polite"
                  className="text-xs font-semibold text-[#D95637] flex items-center gap-1 mt-0.5"
                >
                  <AlertCircle className="w-3.5 h-3.5 shrink-0" aria-hidden="true" />
                  <span>{passwordError}</span>
                </p>
              )}
            </div>

            {formSuccess && (
              <div
                role="status"
                aria-live="polite"
                className="p-3 rounded-xl bg-emerald-50 border border-emerald-300 text-xs font-bold text-emerald-900 flex items-center gap-2"
              >
                <CheckCircle2 className="w-4 h-4 text-emerald-700 shrink-0" aria-hidden="true" />
                <span>{formSuccess}</span>
              </div>
            )}

            {formError && (
              <div
                role="status"
                aria-live="polite"
                className="p-3 rounded-xl bg-[#F26B4B]/15 border border-[#F26B4B] text-xs font-bold text-[#1B1F1A] flex items-center gap-2"
              >
                <AlertCircle className="w-4 h-4 text-[#F26B4B] shrink-0" aria-hidden="true" />
                <span>{formError}</span>
              </div>
            )}

            {/* Tombol Masuk Utama */}
            <button
              type="submit"
              disabled={submitting}
              className="w-full h-11 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-[#F6F3EC] font-bold text-xs flex items-center justify-center gap-2 shadow-sm transition"
            >
              <Lock className="w-3.5 h-3.5" aria-hidden="true" />
              <span>
                {submitting ? 'Mengotentikasi...' : 'Masuk sebagai Administrator'}
              </span>
            </button>

            <div className="flex items-center justify-between pt-1">
              <button
                type="button"
                onClick={() => {
                  setResetEmail(email);
                  setResetErrorMessage('');
                  setResetInfoMessage('');
                  setDevResetTokenHint('');
                  setAuthView('forgot');
                }}
                className="text-xs font-bold text-[#234B24] hover:underline inline-flex items-center gap-1"
              >
                <KeyRound className="w-3.5 h-3.5" aria-hidden="true" />
                <span>Lupa Kata Sandi?</span>
              </button>
              <button
                type="button"
                onClick={() => {
                  setResetErrorMessage('');
                  setAuthView('reset');
                }}
                className="text-[11px] font-semibold text-[#5A655A] hover:text-[#234B24] hover:underline"
              >
                Sudah punya token reset?
              </button>
            </div>
          </form>
          )}

          {authView === 'forgot' && (
            <form onSubmit={handleRequestPasswordReset} noValidate className="space-y-4">
              <div className="flex flex-col items-start gap-1.5">
                <label htmlFor="reset-email" className="text-xs font-bold text-[#1B1F1A]">
                  Alamat Email Kedinasan
                </label>
                <input
                  id="reset-email"
                  type="email"
                  value={resetEmail}
                  onChange={(e) => setResetEmail(e.target.value)}
                  placeholder="admin@wisgo.sumbarprov.go.id"
                  autoComplete="email"
                  required
                  className="w-full h-11 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-sm text-[#1B1F1A] font-medium focus:outline-none focus:ring-2 focus:ring-[#234B24]"
                />
              </div>

              {resetErrorMessage && (
                <div className="p-3 rounded-xl bg-[#F26B4B]/15 border border-[#F26B4B] text-xs font-bold text-[#1B1F1A] flex items-center gap-2">
                  <AlertCircle className="w-4 h-4 text-[#F26B4B] shrink-0" aria-hidden="true" />
                  <span>{resetErrorMessage}</span>
                </div>
              )}

              <button
                type="submit"
                disabled={resetSubmitting}
                className="w-full h-11 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-[#F6F3EC] font-bold text-xs flex items-center justify-center gap-2 shadow-sm transition"
              >
                <KeyRound className="w-3.5 h-3.5" aria-hidden="true" />
                <span>{resetSubmitting ? 'Memproses...' : 'Kirim Permintaan Reset Sandi'}</span>
              </button>

              <button
                type="button"
                onClick={() => {
                  setResetErrorMessage('');
                  setAuthView('login');
                }}
                className="w-full text-center text-xs font-bold text-[#234B24] hover:underline pt-1"
              >
                Kembali ke Halaman Masuk
              </button>
            </form>
          )}

          {authView === 'reset' && (
            <form onSubmit={handleConfirmPasswordReset} noValidate className="space-y-3.5">
              {resetInfoMessage && (
                <div className="p-3 rounded-xl bg-emerald-50 border border-emerald-300 text-xs font-semibold text-emerald-900 space-y-1">
                  <p>{resetInfoMessage}</p>
                  {import.meta.env.DEV && devResetTokenHint && (
                    <p className="text-[11px] font-mono break-all text-[#234B24]">
                      Token uji lokal (DEV): {devResetTokenHint}
                    </p>
                  )}
                </div>
              )}

              <div className="flex flex-col items-start gap-1.5">
                <label htmlFor="reset-token" className="text-xs font-bold text-[#1B1F1A]">
                  Token Reset Kata Sandi
                </label>
                <input
                  id="reset-token"
                  type="text"
                  value={resetToken}
                  onChange={(e) => setResetToken(e.target.value)}
                  placeholder="Tempel token reset satu kali pakai"
                  autoComplete="off"
                  required
                  className="w-full h-11 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-xs font-mono text-[#1B1F1A] focus:outline-none focus:ring-2 focus:ring-[#234B24]"
                />
              </div>

              <div className="flex flex-col items-start gap-1.5">
                <div className="w-full flex items-center justify-between">
                  <label htmlFor="reset-new-password" className="text-xs font-bold text-[#1B1F1A]">
                    Kata Sandi Baru (Min. 10 Karakter Kuat)
                  </label>
                  <button
                    type="button"
                    onClick={() => setShowNewPassword((prev) => !prev)}
                    className="inline-flex items-center gap-1 text-[11px] font-bold text-[#234B24] hover:underline"
                  >
                    {showNewPassword ? <EyeOff className="w-3.5 h-3.5" /> : <Eye className="w-3.5 h-3.5" />}
                    <span>{showNewPassword ? 'Sembunyikan' : 'Tampilkan'}</span>
                  </button>
                </div>
                <input
                  id="reset-new-password"
                  type={showNewPassword ? 'text' : 'password'}
                  value={newPassword}
                  onChange={(e) => setNewPassword(e.target.value)}
                  autoComplete="new-password"
                  minLength={10}
                  required
                  className="w-full h-11 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-sm text-[#1B1F1A] font-medium focus:outline-none focus:ring-2 focus:ring-[#234B24]"
                />
              </div>

              <div className="flex flex-col items-start gap-1.5">
                <label htmlFor="reset-confirm-password" className="text-xs font-bold text-[#1B1F1A]">
                  Konfirmasi Kata Sandi Baru
                </label>
                <input
                  id="reset-confirm-password"
                  type={showNewPassword ? 'text' : 'password'}
                  value={confirmNewPassword}
                  onChange={(e) => setConfirmNewPassword(e.target.value)}
                  autoComplete="new-password"
                  minLength={10}
                  required
                  className="w-full h-11 px-3.5 rounded-xl bg-[#F6F3EC] border border-[#234B24]/15 text-sm text-[#1B1F1A] font-medium focus:outline-none focus:ring-2 focus:ring-[#234B24]"
                />
              </div>

              {resetErrorMessage && (
                <div className="p-3 rounded-xl bg-[#F26B4B]/15 border border-[#F26B4B] text-xs font-bold text-[#1B1F1A] flex items-center gap-2">
                  <AlertCircle className="w-4 h-4 text-[#F26B4B] shrink-0" aria-hidden="true" />
                  <span>{resetErrorMessage}</span>
                </div>
              )}

              <button
                type="submit"
                disabled={resetSubmitting}
                className="w-full h-11 rounded-xl bg-[#234B24] hover:bg-[#1B3B1C] disabled:opacity-60 text-[#F6F3EC] font-bold text-xs flex items-center justify-center gap-2 shadow-sm transition"
              >
                <Lock className="w-3.5 h-3.5" aria-hidden="true" />
                <span>{resetSubmitting ? 'Menyimpan Sandi Baru...' : 'Simpan Kata Sandi Baru'}</span>
              </button>

              <button
                type="button"
                onClick={() => {
                  setResetErrorMessage('');
                  setAuthView('login');
                }}
                className="w-full text-center text-xs font-bold text-[#234B24] hover:underline pt-1"
              >
                Kembali ke Halaman Masuk
              </button>
            </form>
          )}

          <p className="mt-5 text-center text-[11px] text-[#767676]">
            &copy; 2026 WISGO &mdash; Ekosistem Pariwisata Cerdas Nusantara
          </p>
        </div>
      </main>
    </div>
  );
};
