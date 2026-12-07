# Design Document: Notifikasi Push Berbasis Radius (Android FCM) & Etalase Lokasi Baru Beranda WISGO

- **Tanggal:** 2026-11-30
- **Status:** Final Draft — Menunggu Persetujuan User
- **Skala Pekerjaan:** Project (Lintas-Layer: PostgreSQL/PostGIS, Backend Go, Flutter Mobile Android, Web Admin React)

---

## 1. Tujuan & Alasan (*Intent & The Why*)

Saat wisatawan mengusulkan destinasi baru (atau Admin menerbitkan destinasi baru) dan disetujui oleh Admin Dispar, pengguna aplikasi yang sudah menginstal WISGO sering tidak mengetahui adanya lokasi wisata baru tersebut.

Fitur ini membangun **loop penemuan lokasi baru (*discovery loop*)**:
1. Mengirim **Notifikasi Sistem Android (walaupun aplikasi sedang ditutup)** segera setelah destinasi baru berstatus `verified`.
2. Menyaring perangkat penerima berdasarkan **jarak radius (km) antara koordinat destinasi baru dan posisi GPS terakhir HP pengguna**, sehingga pengguna di Sumatera Barat mendapat notifikasi lokasi baru Sumbar, sementara pengguna di Aceh tidak terganggu notifikasi dari luar radiusnya.
3. Menampilkan seksi **"Baru Disetujui di Sekitarmu"** di **Beranda** agar pengguna terdorong mengeksplorasi dan membuka halaman detail destinasi baru.

---

## 2. Goals, Non-Goals, & Anti-Goals

### Goals
- Mengirim *system push notification* **Android** (via FCM HTTP v1 API) saat app *foreground*, *background*, maupun *terminated* ketika destinasi baru pertama kali berstatus `verified`.
- Menyaring penerima notifikasi menggunakan jarak geografis berbasis koordinat GPS terakhir perangkat (`ST_DWithin` PostGIS / Haversine fallback).
- Menyatukan jalur usulan & persetujuan wisata pada **Opsi 1A**: `UsulDestinasiSheet` (Flutter) → `POST /api/v1/destinations/hidden-gem` → `UgcSubmissionsSubTab` (Web Admin) → `PATCH /api/v1/admin/destinations/:id/verify` (`destinations` sebagai satu tabel sumber kebenaran).
- Menambahkan seksi **"Baru Disetujui di Sekitarmu"** di Beranda Flutter, lengkap dengan badge **`BARU`**, jarak `km`, dan deep link ke modal detail destinasi.
- Pada platform non-Android (Web Chrome / Desktop / iOS tanpa APNs), melakukan *graceful degradation* ke **In-App Discovery Pop-Up** & seksi Beranda tanpa error atau crash.

### Non-Goals
- Push OS *background* untuk **iOS (APNs)** maupun **Web PWA Service Worker (`firebase-messaging-sw.js` + VAPID)** pada rilis ini.
- Memindahkan database/otentikasi WISGO ke Firebase Firestore / Firebase Auth (seluruh data tetap di Backend Go + Supabase PostgreSQL).
- Backend persistence untuk fitur *Gabung Usulan Duplikat* (`contributors[]`) & masking GPS `is_sensitive` pada tabel `new_tour` (ditunda ke fase berikutnya sesuai keputusan **1A**; alur langsung memakai tabel `destinations`).
- Pelacakan GPS latar belakang 24/7 (posisi terakhir perangkat cukup diperbarui saat aplikasi dibuka/digunakan).

### Anti-Goals
- **Spam notifikasi:** Tidak mengirim push ulang saat Admin menyunting destinasi yang sudah berstatus `verified` (`notification_sent_at` wajib idempoten).
- **Beranda kosong tanpa izin GPS:** User yang memilih *"Lewati"* izin GPS saat onboarding tetap melihat lokasi baru di Beranda dengan koordinat fallback Padang (hanya push berbasis radius ketat yang membutuhkan posisi terakhir valid atau kota fallback yang disepakati).
- **Payload melebihi batas FCM 4 KB:** Tidak mengirim foto Base64 mentah dalam push notification.

---

## 3. Kendala & Batasan (*Constraints*)

1. **Prasyarat Eksternal Firebase (Wajib disiapkan oleh Owner/Tim):**
   - Membuat 1 Firebase Project (Spark Plan gratis, Rp 0 tanpa kartu kredit).
   - Mendaftarkan Android App ID `com.rancakin.rancakin_mobile` (`mobile/android/app/build.gradle.kts`) lalu menempatkan `mobile/android/app/google-services.json` + plugin Gradle `com.google.gms.google-services`.
   - Menempatkan kredensial **Firebase Service Account JSON** (via env `FCM_CREDENTIALS_JSON` atau path file) di environment backend Go. Jika kredensial belum diset (mis. lokal/CI), backend tetap sukses memverifikasi destinasi dan mencatat log *skip push* tanpa menggagalkan API `/verify`.
2. **Kompatibilitas Android Modern (Android 13+):**
   - Memerlukan deklarasi permission `POST_NOTIFICATIONS` dan Notification Channel Android berprioritas tinggi agar banner muncul saat app ditutup.
3. **Batas Kepemilikan Tim (`GEMINI.md` — Zero Merge Conflict):**
   - Backend modul `destination` & `system_core` berada di lingkup **BE-1**, React UI di **FS-1**, dan Beranda / Usul Destinasi di **FE-1 / FE-2**. Implementasi lintas-tim perlu koordinasi sebelum menyentuh folder masing-masing.

---

## 4. Pendekatan yang Dipilih (*Approaches*)

| Opsi | Ringkasan | Keputusan |
| :--- | :--- | :--- |
| **A. FCM Langsung (Android) + PostGIS Radius + Penyatuan 1A (`destinations`)** | `firebase_messaging` + `flutter_local_notifications` khusus Android (`Platform.isAndroid`), PostGIS `ST_DWithin` pada `device_tokens`, kirim via FCM HTTP v1 API saat `PATCH /admin/destinations/:id/verify` / `POST /admin/destinations`. Web/iOS pakai fallback In-App Pop-Up. | **DIPILIH.** Gratis tak terbatas (Spark), paling andal saat Android ditutup total, langsung memakai tabel & endpoint `destinations` yang sudah ada. |
| **B. OneSignal SDK + REST API** | Membungkus push lewat OneSignal. | Ditolak: di Android tetap wajib setup Firebase (`google-services.json`), menambah vendor pihak ke-3. |
| **C. WorkManager Polling / Foreground Service (Tanpa Firebase)** | Worker tiap 15–30 menit atau notifikasi persisten status bar. | Ditolak: sering dibunuh OS Android (Doze Mode OEM) atau memaksa ikon notif permanen. |
| **Alternatif 1B (`new_tour` -> `destinations` + merge)** | Menambah endpoint approve/merge/masking pada `new_tour`. | Ditolak untuk rilis ini: cakupan jauh lebih besar; ditunda agar cepat terhubung lewat `destinations` (1A). |

---

## 5. Keputusan Desain Eksplisit (*Our Calls* — Silakan Cek)

1. **Radius Default Penyiaran = `200 km`** (dengan parameter opsional `notify_radius_km` pada request verify/create Admin, dibatasi `10..500 km`).
2. **Mode Tamu (Belum Login) Ikut Menerima Push Android:** Identitas perangkat memakai `device_id` (UUID lokal) + `fcm_token`; `user_id` bersifat opsional (diisi otomatis setelah user login OTP).
3. **Pemicu Push Notification (2 Pintu):**
   - Pintu 1: Persetujuan usulan wisatawan (`PATCH/PUT /api/v1/admin/destinations/:id/verify` dengan `status: "verified"` / `"approved"`).
   - Pintu 2: Admin membuat destinasi baru langsung (`POST /api/v1/admin/destinations`) bila flag `notify_nearby` bernilai `true` (default `true` dari checkbox Web Admin).
4. **Masa Tayang *"Baru"* di Beranda = `14 Hari`** (`verified_at >= NOW() - 14 days`).
5. **Anti-Spam Pop-Up In-App:** Jika app dibuka biasa (atau lewat Web/Desktop Chrome), tampilkan maksimal **1 Pop-Up Modal** untuk destinasi terbaru yang belum ada di `seen_new_destination_ids` lokal perangkat.
6. **Skema `notifikasi` untuk Broadcast Lonceng:** Kolom `notifikasi.user_id` dilonggarkan menjadi `NULL`-able khusus baris `target_scope = 'radius_broadcast'` (menyimpan `target_lat`, `target_lng`, `radius_km`), sehingga `GET /api/v1/notifications?lat=...&lng=...&user_id=...` dapat menampilkan notifikasi personal sekaligus riwayat destinasi baru dalam radius tanpa harus menggandakan ribuan baris saat broadcast.

---

## 6. Rancangan Teknis Lintas-Layer

### A. Migrasi Database (PostgreSQL + PostGIS)
1. **Tabel Baru `device_tokens`:**
   - `id VARCHAR(64) PRIMARY KEY`
   - `device_id VARCHAR(128) NOT NULL UNIQUE`
   - `user_id VARCHAR(64) NULL REFERENCES users(id) ON DELETE SET NULL`
   - `fcm_token TEXT NOT NULL`
   - `platform VARCHAR(20) NOT NULL DEFAULT 'android'`
   - `last_lat DOUBLE PRECISION NULL`, `last_lng DOUBLE PRECISION NULL`
   - `geog GEOGRAPHY(Point, 4326) NULL` (diisi via `ST_SetSRID(ST_MakePoint(last_lng, last_lat), 4326)::geography` saat lat/lng valid + index GIST `idx_device_tokens_geog`)
   - `notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE`
   - `last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`, `updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`
2. **Kolom Baru pada `destinations`:**
   - `verified_at TIMESTAMPTZ NULL`
   - `notification_sent_at TIMESTAMPTZ NULL`
3. **Kolom Baru pada `notifikasi`:**
   - Ubah `user_id` menjadi `NULL`-able; tambah `target_scope VARCHAR(30) NOT NULL DEFAULT 'user'`, `target_lat DOUBLE PRECISION NULL`, `target_lng DOUBLE PRECISION NULL`, `radius_km DOUBLE PRECISION NULL`.

### B. Backend Go (`destination` & `system_core`)
1. **`POST /api/v1/devices/register`**: Upsert `device_tokens` berdasarkan `device_id`; tautkan `user_id` bila Bearer token valid.
2. **`POST /api/v1/destinations/hidden-gem`** (`CreateHiddenGemInput`): Sudah ada; tetap menyimpan `verification_status = 'pending'`.
3. **`PATCH /api/v1/admin/destinations/:id/verify`** & **`POST /api/v1/admin/destinations`**:
   - Saat transisi menjadi `'verified'` (atau create publik dengan `notify_nearby = true`), set `verified_at = NOW()`.
   - Jika `notification_sent_at IS NULL`, jalankan goroutine broadcast asinkron (tidak memblokir response Admin):
     - Ambil semua `device_tokens` aktif dengan `platform = 'android' AND notifications_enabled = TRUE AND geog IS NOT NULL AND ST_DWithin(geog, dest_geog, radius_km * 1000)`.
     - Kirim ke **FCM HTTP v1 API** (`type: "new_destination"`, `destination_id`, `city_regency`, `distance_km`). Token invalid/unregistered ditandai `notifications_enabled = FALSE`.
     - Simpan 1 record broadcast ke tabel `notifikasi` (`notification_type = 'NEW_DESTINATION'`, `target_scope = 'radius_broadcast'`) dan isi `notification_sent_at = NOW()`.
4. **`GET /api/v1/destinations`**: Tambah filter opsional `newly_approved=true`, `recent_days=14` dan kembalikan `verified_at` di model `Destination`.
5. **`GET /api/v1/notifications`**: Terima query opsional `lat`, `lng`, `radius_km` agar mengembalikan notifikasi personal `user_id` + broadcast `NEW_DESTINATION` dalam radius.

### C. Web Admin React (`web-admin/`)
1. **`UgcSubmissionsSubTab.tsx` + `services/api.ts`**:
   - Muat antrean pending dari `GET /api/v1/admin/destinations/pending` (fallback graceful bila backend offline).
   - Tombol **"Setujui & Terbitkan"** memanggil `PATCH /api/v1/admin/destinations/:id/verify` (`status: 'verified'`, opsi radius default `200 km`); tombol **"Tolak"** mengirim `status: 'rejected'` + `admin_notes`.
2. **`DestinationsPage.tsx`**:
   - Form Tambah Destinasi Baru dilengkapi toggle *"Kirim Push Notifikasi ke Wisatawan Sekitar (Radius 200 km)"* (default centang).

### D. Mobile Flutter (`mobile/`)
1. **Paket Baru (`pubspec.yaml`):** `firebase_core`, `firebase_messaging`, `flutter_local_notifications`, `shared_preferences` (untuk `device_id` & `seen_new_destination_ids`).
2. **Android Native (`mobile/android/`):** Tambah plugin Google Services di Gradle, `google-services.json`, channel notif high-importance, dan request izin `POST_NOTIFICATIONS` pada Android 13+.
3. **`PushNotificationService` (`lib/core/services/push_notification_service.dart`):**
   - Guard platform: aktifkan Firebase hanya pada Android ketika konfigurasi tersedia (`!kIsWeb && Platform.isAndroid`); di iOS/Web/Desktop tidak crash dan langsung menggunakan fallback In-App Pop-Up.
   - Kirim `POST /api/v1/devices/register` setiap `onTokenRefresh` atau saat posisi GPS terbaru didapat dari `LocationService`.
   - Tangani `getInitialMessage()` (*terminated*), `onMessageOpenedApp` (*background*), dan `onMessage` (*foreground* via `flutter_local_notifications` + refresh Beranda) agar tap notifikasi langsung memanggil `_openDestinationDetailModal(...)` / fetch detail destinasi.
4. **Beranda & Lonceng (`saved_places_screen.dart`):**
   - Tambahkan seksi horizontal **"Baru Disetujui di Sekitarmu"** (badge **`BARU`**, jarak `km`, patuh `desain.md`).
   - Tampilkan maksimal **1 In-App Discovery Pop-Up** per ID destinasi baru yang belum pernah dilihat (`seen_new_destination_ids`), khususnya membantu pengguna Web/Desktop atau yang membuka app langsung tanpa tap notifikasi.
   - Sambungkan lonceng notifikasi ke `GET /api/v1/notifications?lat=...&lng=...` menggantikan 4 item statis dummy.
5. **Usul Destinasi (`usul_destinasi_sheet.dart`):**
   - Saat submit, petakan field form (`name`, `city_regency`, `latitude`, `longitude`, `description`, `facilities`, catatan tips/adat, serta `cover_image` bila ada) ke `POST /api/v1/destinations/hidden-gem` melalui `ApiService`, sehingga langsung masuk ke antrean Web Admin (`UgcSubmissionsSubTab`).

---

## 7. Yang Diserahkan ke Implementor (*Left to Builder*)

- Pemilihan penggunaan SDK resmi `firebase.google.com/go/v4/messaging` vs HTTP v1 client + OAuth2 JWT standar di Go.
- Penomoran pasti file migrasi SQL (`000013_...`) dan DDL idempotent saat start DB.
- Tata letak detail kartu *"Baru Disetujui di Sekitarmu"* dan modal Pop-Up mengikuti `AppColors`, `AppTokens`, dan `WisgoBottomSheetShell` di `docs/desain.md`.
- Interface mock (`PushSender` di Go, wrapper di Flutter) agar semua unit & widget test CI tetap hijau tanpa koneksi Firebase sungguhan.
