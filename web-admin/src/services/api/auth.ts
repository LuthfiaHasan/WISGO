// ============================================================================
// HEALTH CHECK & OTENTIKASI ADMINISTRATOR (JWT HS256 + HttpOnly Cookie)
// ============================================================================

import axios from 'axios';
import type { AdminAuthCredentials, AdminAuthResponse } from '../../types/contract';
import { isAllowedAdminRole } from '../../utils/rbac';
import {
  sanitizePlainText,
  validateEmailInput,
  validatePasswordInput,
} from '../../utils/inputSecurity';
import { logSafeError } from '../../utils/safeErrorLogger';
import {
  apiClient,
  clearLocalAdminSession,
  extractApiErrorMessage,
  getStoredAdminSession,
  getStoredAdminToken,
  isRealSignedJWT,
  RetryableAxiosRequestConfig,
  saveAdminSession,
} from './client';

export function resolveBackendHealthUrl(apiBaseUrl?: string): string {
  const raw = (apiBaseUrl ?? apiClient.defaults.baseURL ?? '/api/v1').trim();
  if (!raw) return '/health';
  const rootBase = raw
    .replace(/\/+$/, '')
    .replace(/\/api\/v\d+$/i, '');
  return rootBase ? `${rootBase}/health` : '/health';
}

export async function checkBackendHealth(): Promise<{ online: boolean; env?: string; database?: string }> {
  const healthUrl = resolveBackendHealthUrl();
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const res = await axios.get(healthUrl, { timeout: 8000, withCredentials: false });
      if (res.data?.status === 'ok') {
        const rawEnv = typeof res.data?.env === 'string' ? res.data.env.trim() : '';
        return {
          online: true,
          env: rawEnv || undefined,
          database: typeof res.data?.database === 'string' ? res.data.database : undefined,
        };
      }
    } catch {
      if (attempt === 0) {
        await new Promise((resolve) => setTimeout(resolve, 500));
      }
    }
  }
  return { online: false };
}

export async function loginAdminJWT(
  credentials: AdminAuthCredentials
): Promise<AdminAuthResponse> {
  const emailLower = credentials.email.trim().toLowerCase();
  if (!emailLower.includes('@') || credentials.password.length < 8) {
    throw new Error('Alamat email dinas tidak valid atau kata sandi kurang dari 8 karakter.');
  }

  try {
    const res = await apiClient.post(
      '/auth/admin/login',
      {
        email: emailLower,
        password: credentials.password,
      },
      { timeout: 6000 }
    );

    const payload = res.data?.data;
    const token: string = payload?.token || '';
    const rawUser = payload?.user;
    if (!token || !rawUser || !isRealSignedJWT(token)) {
      throw new Error('Respons autentikasi dari server tidak valid.');
    }

    const expiresInSec = Number(payload?.expires_in || 1800);
    if (!isAllowedAdminRole(rawUser.role)) {
      throw new Error('Akun ini tidak memiliki hak akses portal administrator.');
    }
    const backendRole = rawUser.role;

    const authResponse: AdminAuthResponse = {
      token,
      expires_at: new Date(Date.now() + expiresInSec * 1000).toISOString(),
      user: {
        id: rawUser.id,
        phone_number: rawUser.phone_number || '',
        full_name: rawUser.full_name || 'Administrator Portal WISGO',
        role: backendRole,
        jenis_input: 'web_admin',
        email: rawUser.email || emailLower,
        agency:
          backendRole === 'pokdarwis'
            ? 'Operator Pokdarwis WISGO'
            : 'Pusat Komando Terpadu WISGO',
        created_at: rawUser.created_at || new Date().toISOString(),
      },
    };

    saveAdminSession(authResponse);
    return authResponse;
  } catch (err: unknown) {
    if (axios.isAxiosError(err)) {
      const serverMsg =
        (err.response?.data as { message?: string } | undefined)?.message;
      if (serverMsg) {
        throw new Error(serverMsg);
      }
      if (!err.response) {
        throw new Error(
          'Tidak dapat terhubung ke server autentikasi WISGO. Pastikan backend aktif.'
        );
      }
    }
    throw err instanceof Error
      ? err
      : new Error('Gagal melakukan autentikasi administrator.');
  }
}

export async function loginAdminGoogle(): Promise<AdminAuthResponse> {
  throw new Error(
    'Login Google SSO Admin wajib diverifikasi melalui OAuth server-side yang telah dikonfigurasi.'
  );
}


export async function verifyActiveAdminSession(): Promise<{
  valid: boolean;
  offline?: boolean;
  session?: AdminAuthResponse;
  reason?: string;
}> {
  const current = getStoredAdminSession();
  if (!current) {
    return { valid: false, reason: 'Sesi lokal tidak ditemukan atau sudah kedaluwarsa.' };
  }

  try {
    const res = await apiClient.get('/auth/me', { timeout: 5000 });
    const rawUser = res.data?.data;
    if (!rawUser || !isAllowedAdminRole(rawUser.role)) {
      clearLocalAdminSession();
      return {
        valid: false,
        reason: 'Akun Anda tidak lagi memiliki hak akses portal administrator.',
      };
    }

    const latestToken = getStoredAdminToken() || current.token;
    const updatedSession: AdminAuthResponse = {
      ...current,
      token: latestToken,
      user: {
        ...current.user,
        id: rawUser.id || current.user.id,
        full_name: rawUser.full_name || current.user.full_name,
        email: rawUser.email || current.user.email,
        phone_number: rawUser.phone_number ?? current.user.phone_number,
        role: rawUser.role,
      },
    };
    saveAdminSession(updatedSession);
    return { valid: true, session: updatedSession };
  } catch (err: unknown) {
    if (axios.isAxiosError(err)) {
      const status = err.response?.status;
      if (status === 401 || status === 403) {
        clearLocalAdminSession();
        return {
          valid: false,
          reason: 'Sesi telah berakhir atau dicabut di server. Silakan masuk kembali.',
        };
      }
      if (!err.response) {
        return { valid: true, offline: true, session: current };
      }
    }
    return { valid: true, offline: true, session: current };
  }
}

export async function logoutAdminJWT(): Promise<{ revokedRemote: boolean }> {
  const token = getStoredAdminToken();
  let revokedRemote = false;
  try {
    const res = await apiClient.post(
      '/auth/logout',
      {},
      {
        headers: token ? { Authorization: `Bearer ${token}` } : undefined,
        timeout: 3000,
        _skipAuthRefresh: true,
      } as RetryableAxiosRequestConfig
    );
    revokedRemote = res.status >= 200 && res.status < 300;
  } catch {
    revokedRemote = false;
  } finally {
    clearLocalAdminSession();
  }
  return { revokedRemote };
}

export async function requestAdminPasswordReset(rawEmail: string): Promise<{
  ok: boolean;
  message: string;
  devResetToken?: string;
}> {
  const emailCheck = validateEmailInput(rawEmail);
  if (!emailCheck.valid) {
    return { ok: false, message: emailCheck.error || 'Alamat email tidak valid.' };
  }
  try {
    const res = await apiClient.post(
      '/auth/forgot-password',
      { email: emailCheck.normalized },
      { timeout: 6000, _skipAuthRefresh: true } as RetryableAxiosRequestConfig
    );
    const data = res.data?.data as { reset_token_dev?: string } | undefined;
    return {
      ok: true,
      message:
        res.data?.message ||
        'Jika email terdaftar, instruksi reset kata sandi telah dikirimkan dan berlaku 15 menit.',
      devResetToken: data?.reset_token_dev,
    };
  } catch (err: unknown) {
    logSafeError('api.requestAdminPasswordReset', err);
    return {
      ok: false,
      message: extractApiErrorMessage(
        err,
        'Gagal memproses permintaan reset kata sandi. Pastikan server backend aktif.'
      ),
    };
  }
}

export async function confirmAdminPasswordReset(
  rawToken: string,
  newPassword: string
): Promise<{ ok: boolean; message: string }> {
  const cleanToken = sanitizePlainText(rawToken, 256);
  if (!cleanToken) {
    return { ok: false, message: 'Token reset kata sandi wajib diisi.' };
  }
  const passCheck = validatePasswordInput(newPassword, { requireComplexity: true });
  if (!passCheck.valid) {
    return { ok: false, message: passCheck.error || 'Kata sandi baru belum memenuhi syarat.' };
  }
  try {
    const res = await apiClient.post(
      '/auth/reset-password',
      { token: cleanToken, new_password: newPassword },
      { timeout: 6000, _skipAuthRefresh: true } as RetryableAxiosRequestConfig
    );
    clearLocalAdminSession();
    return {
      ok: true,
      message:
        res.data?.message ||
        'Kata sandi berhasil diperbarui dan seluruh sesi lama telah dicabut. Silakan masuk kembali.',
    };
  } catch (err: unknown) {
    logSafeError('api.confirmAdminPasswordReset', err);
    return {
      ok: false,
      message: extractApiErrorMessage(
        err,
        'Token reset tidak valid, sudah digunakan, atau telah kedaluwarsa.'
      ),
    };
  }
}

export async function logoutAllAdminDevices(): Promise<{
  revokedRemote: boolean;
  message: string;
}> {
  const token = getStoredAdminToken();
  let revokedRemote = false;
  let message = 'Sesi lokal dibersihkan. Server tidak terjangkau saat mencabut perangkat lain.';
  try {
    const res = await apiClient.post(
      '/auth/logout-all',
      {},
      {
        headers: token ? { Authorization: `Bearer ${token}` } : undefined,
        timeout: 5000,
        _skipAuthRefresh: true,
      } as RetryableAxiosRequestConfig
    );
    revokedRemote = res.status >= 200 && res.status < 300;
    if (revokedRemote) {
      message =
        (res.data as { message?: string } | undefined)?.message ||
        'Seluruh sesi aktif pada semua perangkat berhasil diakhiri.';
    }
  } catch (err: unknown) {
    revokedRemote = false;
    message = extractApiErrorMessage(
      err,
      'Sesi perangkat ini ditutup, namun server tidak merespons pencabutan perangkat lain.'
    );
  } finally {
    clearLocalAdminSession();
  }
  return { revokedRemote, message };
}

