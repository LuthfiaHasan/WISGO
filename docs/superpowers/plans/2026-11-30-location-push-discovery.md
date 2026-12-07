# Radius-Based Push Notifications (Android FCM) & Beranda New Destinations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver end-to-end radius-based Android OS push notifications (FCM HTTP v1) and a Beranda "Baru Disetujui di Sekitarmu" discovery showcase triggered whenever a destination is approved or newly published by Admin.

**Architecture:** A self-contained Go module `backend/internal/modules/push/` owns `device_tokens` persistence (PostgreSQL/PostGIS `ST_DWithin` + in-memory Haversine fallback) and a zero-dependency stdlib FCM HTTP v1 client. The `destination` module triggers asynchronous radius broadcasts idempotently on first verification (`notification_sent_at IS NULL`), `system_core` serves merged personal + radius-broadcast notifications, Web Admin wires `UgcSubmissionsSubTab` and `DestinationsPage` to live BE-1 endpoints, and Flutter wires Android-only FCM (`firebase_messaging` + `flutter_local_notifications`), `UsulDestinasiSheet`, live notification bell, deep-linking, and an extracted Beranda discovery widget (`new_destinations_showcase.dart`).

**Tech Stack:** Go 1.22 (Gin v1.10, `lib/pq`, stdlib `crypto/rsa` + `net/http` for FCM HTTP v1), PostgreSQL 16 + PostGIS, Flutter/Dart (`firebase_core`, `firebase_messaging`, `flutter_local_notifications`, `shared_preferences`, `geolocator`), React 18 + TypeScript + Vite (`web-admin`).

**Spec:** [2026-11-30-location-push-discovery-design.md](file:///d:/WISGO/docs/superpowers/specs/2026-11-30-location-push-discovery-design.md)

---

## Global Constraints

- **Default radius:** `200 km`, Admin-overridable via `notify_radius_km` clamped to `10..500 km`.
- **Recency window:** Beranda "Baru Disetujui di Sekitarmu" shows destinations with `verified_at` within the last `14` days.
- **Platform scope:** Real OS background push runs strictly on **Android** (`com.rancakin.rancakin_mobile`, `!kIsWeb && defaultTargetPlatform == TargetPlatform.android`); iOS, Web Chrome, and Windows Desktop must skip Firebase init safely and degrade to the **In-App Discovery Pop-Up** + Beranda showcase with zero crashes.
- **Guest eligibility:** Unauthenticated devices register via persistent `device_id` + `fcm_token` (`user_id` nullable and linked once logged in).
- **FCM payload budget:** Strictly `< 4 KB` JSON (`type`, `destination_id`, `city_regency`, `distance_km`, optional `cover_image` URL — **never** Base64 image data).
- **Idempotency:** A destination triggers broadcast push at most once (`destinations.notification_sent_at IS NULL`); subsequent edits or repeated `verify` calls never re-broadcast.
- **Zero-credential safety:** Missing `FCM_CREDENTIALS_JSON` / `FCM_CREDENTIALS_FILE` (backend) or missing `google-services.json` (Android dev/CI) must log a clean warning and skip push without failing builds, tests, or HTTP `200`/`201` responses.
- **Design constitution:** All Flutter widgets follow `docs/desain.md` (`AppColors`, `AppTypography` `>= 11px`, `AppRadius.lg = 20`, `WisgoBottomSheetShell`, `WisgoButton`, zero raw `Color(0xFF...)`, zero emoji stars/icons).
- **Team boundary notice (`GEMINI.md`):** This cross-stack plan touches BE-1 (`destination`, `system_core`), FS-1 (`web-admin/`), and FE-1/FE-2 (`mobile/`). Coordinate branch sync before merging back to `dev`.

---

## Review Focus

1. **Repeated Admin verify / edit on already-verified destination** — calling `PATCH /admin/destinations/:id/verify` twice or editing via `PUT /admin/destinations/:id` must not send a second FCM push or overwrite original `verified_at` (`Task 3`: `TestVerifyDestination_IdempotentNoDuplicatePush`).
2. **Dead/unregistered FCM tokens & unconfigured credentials** — FCM HTTP `404`/`400` (`UNREGISTERED`/`INVALID_ARGUMENT`) must disable `notifications_enabled = false` in `device_tokens`; empty credentials in dev/CI must skip push without failing the request (`Task 2`: `TestNotificationDispatcher_DisablesUnregisteredTokensAndSkipsWhenUnconfigured`).
3. **Devices with missing or `(0, 0)` GPS coordinates** — `POST /api/v1/devices/register` accepts null/zero coordinates without error and stores `geog = NULL` so PostGIS never matches Null Island `(0,0)`; Beranda still displays recent destinations when GPS is skipped (`Task 1`: `TestDeviceRegister_NullOrZeroCoordinatesExcludedFromRadius` & `Task 6`: `Beranda renders new destinations even without GPS`).
4. **Notification deep-link for a destination absent from local cache** — tapping a push notification when app launches cold/terminated with a brand-new `destination_id` not in `kAllSumbarDestinations` must fetch `GET /api/v1/destinations/:id` and open its detail modal rather than crashing or opening `kAllSumbarDestinations.first` (`Task 6`: `Deep-link fetches uncached destination detail`).
5. **Web Admin backend-offline during UGC approval** — when backend is unreachable or returns `401`/`403`, `UgcSubmissionsSubTab` must display an explicit offline/error warning rather than falsely claiming push notifications were sent (`Task 4`: verified in `verifyDestinationAdmin` return contract + UI toast logic + `npm run build`).

---

## File Structure

### Backend (`backend/`)
- Create: `backend/migrations/000013_device_tokens_and_discovery_push.sql` — DDL for `device_tokens`, `destinations.verified_at` & `notification_sent_at`, and `notifikasi` broadcast columns (`target_scope`, `target_lat`, `target_lng`, `radius_km`, nullable `user_id`).
- Create: `backend/internal/modules/push/dto.go` — `RegisterDeviceRequest`, `DeviceToken`, `NewDestinationEvent`, `BroadcastResult`.
- Create: `backend/internal/modules/push/repository.go` — `Repository` interface + thread-safe in-memory implementation with Haversine radius filtering & `notifikasi` broadcast recording.
- Create: `backend/internal/modules/push/postgres_repository.go` — PostgreSQL + PostGIS (`ST_DWithin`) implementation with idempotent DDL ensure.
- Create: `backend/internal/modules/push/fcm_client.go` — `PushSender` interface + zero-dependency stdlib FCM HTTP v1 client (RS256 service-account JWT → OAuth2 token cache → `messages:send`, `ErrUnregisteredToken` classification).
- Create: `backend/internal/modules/push/service.go` — `Service` interface (`RegisterDevice`, `NotifyNewDestination`, `ListRadiusBroadcasts`) clamping radius `10..500 km`, stripping Base64 cover URLs, disabling unregistered tokens.
- Create: `backend/internal/modules/push/handler.go` — Gin route `POST /api/v1/devices/register` (extracts optional `user_id` via `middleware.ResolveTokenRole`).
- Create: `backend/internal/modules/push/push_test.go` — Unit & HTTP tests covering Tasks 1 & 2.
- Modify: `backend/internal/config/config.go` — Load `FCM_CREDENTIALS_JSON`, `FCM_CREDENTIALS_FILE`, `DEFAULT_NOTIFY_RADIUS_KM` (default `200`).
- Modify: `backend/internal/models/models.go` — Add `VerifiedAt *time.Time`, `NotificationSentAt *time.Time`, `IsNew bool` to `Destination`.
- Modify: `backend/internal/modules/destination/{dto.go,repository.go,postgres_repository.go,service.go,handler.go,destination_test.go}` — Persist `verified_at`/`notification_sent_at`, support `newly_approved` & `recent_days` filters, add `NotifyRadiusKm` / `NotifyNearby`, and fire async `Notifier` hook on first verification/publish.
- Modify: `backend/internal/modules/system_core/{service.go,handler.go,system_core_test.go}` — Extend `GET /api/v1/notifications` with optional `lat`, `lng`, `radius_km` to merge `user` + `radius_broadcast` rows.
- Modify: `backend/cmd/api/main.go` — Instantiate `push` repo/client/service/handler and wire `pushService` into `destination.NewService` and `system_core.NewService`.

### Web Admin (`web-admin/`)
- Modify: `web-admin/src/types/contract.ts` — Add optional `verified_at`, `notify_nearby`, `notify_radius_km` fields on `Destination` / verify payloads.
- Modify: `web-admin/src/services/api.ts` — Add `fetchPendingDestinations()`, `verifyDestinationAdmin()`, and forward `notify_nearby` & `notify_radius_km` in `saveDestinationWithBridge()`.
- Modify: `web-admin/src/components/UgcSubmissionsSubTab.tsx` — Switch default queue to live `GET /admin/destinations/pending`, add radius selector (`200 km` default), call `verifyDestinationAdmin()`, show truthful synced vs offline toast.
- Modify: `web-admin/src/pages/DestinationsPage.tsx` — Add `"Kirim Push Notifikasi ke Wisatawan Sekitar"` checkbox (default `true`) + radius input (`200 km`) in Create Destination modal.

### Mobile (`mobile/`)
- Modify: `mobile/pubspec.yaml` — Add `firebase_core`, `firebase_messaging`, `flutter_local_notifications`, `shared_preferences`.
- Modify: `mobile/android/settings.gradle.kts`, `mobile/android/app/build.gradle.kts`, `mobile/android/app/src/main/AndroidManifest.xml` — Conditional Google Services Gradle plugin (only applied if `google-services.json` exists so CI/local never breaks), `POST_NOTIFICATIONS` permission, default high-priority notification channel metadata.
- Create: `mobile/lib/core/services/push_notification_service.dart` — Android-only Firebase init guard, `device_id` & `seen_new_destination_ids` persistence, foreground local notification, tap/deep-link stream.
- Create: `mobile/lib/features/saved/presentation/widgets/new_destinations_showcase.dart` — Horizontal **"Baru Disetujui di Sekitarmu"** cards (`desain.md` compliant) + `NewDestinationDiscoveryPopup` modal.
- Modify: `mobile/lib/core/services/api_service.dart` — Add `registerDevice()`, `submitHiddenGem()`, `getNotifications()`, and `newlyApproved`/`recentDays` params on `getDestinations()`.
- Modify: `mobile/lib/features/fair_price/data/models/fair_price_tariff_model.dart` — Add `verifiedAt` (`DateTime?`) & `isNew` (`bool`) to `SavedDestinationModel` and parse from backend JSON.
- Modify: `mobile/lib/features/proposal/presentation/widgets/usul_destinasi_sheet.dart` — Submit to `ApiService.submitHiddenGem(...)` with loading state & backend error handling.
- Modify: `mobile/lib/features/saved/presentation/screens/saved_places_screen.dart` — Initialize `PushNotificationService`, render `NewDestinationsShowcase`, show once-per-ID `NewDestinationDiscoveryPopup`, bind notification bell to `ApiService.getNotifications(...)`, handle deep-link by ID (fetching detail on cache miss).
- Create: `mobile/test/core/push_notification_service_test.dart` & `mobile/test/features/saved/new_destination_discovery_test.dart`.
- Modify: `docs/Fokus_Kerja_BE2.md` — Update Change Log after full verification.

---

### Task 1: Database Migration, Config, Models, & Device Registration Module

**Files:**
- Create: `backend/migrations/000013_device_tokens_and_discovery_push.sql`
- Create: `backend/internal/modules/push/dto.go`
- Create: `backend/internal/modules/push/repository.go`
- Create: `backend/internal/modules/push/postgres_repository.go`
- Create: `backend/internal/modules/push/handler.go`
- Modify: `backend/internal/config/config.go:9-76`
- Modify: `backend/internal/models/models.go:89-121`
- Test: `backend/internal/modules/push/push_test.go`

**Interfaces:**
- Consumes: `middleware.ResolveTokenRole(token string) (role, userID string, valid bool)`, `common.Success`, `common.Error`.
- Produces:
  - `push.DeviceToken`, `push.RegisterDeviceRequest`, `push.RadiusNotificationRecord`
  - `push.Repository`: `UpsertDevice(d DeviceToken) (DeviceToken, error)`, `FindActiveAndroidWithinRadius(lat, lng, radiusKm float64) ([]DeviceTarget, error)`, `DisableTokens(tokens []string) error`, `SaveRadiusBroadcast(rec RadiusNotificationRecord) error`, `ListRadiusBroadcasts(lat, lng float64, hasGPS bool) ([]RadiusNotificationRecord, error)`
  - `push.NewHandler(svc Service) *Handler` registering `POST /api/v1/devices/register`
  - `config.Config`: adds `FCMCredentialsJSON string`, `FCMCredentialsFile string`, `DefaultNotifyRadiusKm float64`
  - `models.Destination`: adds `VerifiedAt *time.Time`, `NotificationSentAt *time.Time`, `IsNew bool`

- [ ] **Step 1: Write failing tests in `backend/internal/modules/push/push_test.go`**

```go
func TestDeviceRegister_AndRadiusFiltering(t *testing.T) {
	// 1. POST /api/v1/devices/register with guest Android device in Padang (-0.9471, 100.4172) -> 200 OK
	// 2. POST /api/v1/devices/register with Android device in Banda Aceh (5.5483, 95.3238) -> 200 OK
	// 3. Upsert same Padang device_id with Bearer token -> links user_id without creating duplicate row
	// 4. FindActiveAndroidWithinRadius(-0.1023, 100.6728, 200) -> returns ONLY Padang device (distance < 200 km), excludes Banda Aceh
	// 5. POST /api/v1/devices/register missing device_id or fcm_token -> 400 Bad Request
}

func TestDeviceRegister_NullOrZeroCoordinatesExcludedFromRadius(t *testing.T) {
	// Review Focus #3:
	// 1. POST /api/v1/devices/register with latitude=0, longitude=0 (or omitted) -> 200 OK
	// 2. FindActiveAndroidWithinRadius(0, 0, 200) -> returns 0 targets (Null Island never matched)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd backend; go test ./internal/modules/push/... -v`
Expected: FAIL (`no Go files` / undefined symbols)

- [ ] **Step 3: Create SQL migration & update `config.go` and `models.go`**

- In `backend/migrations/000013_device_tokens_and_discovery_push.sql`:
  - `CREATE TABLE IF NOT EXISTS device_tokens (...)` with `UNIQUE(device_id)`, `geog GEOGRAPHY(Point, 4326)`, GIST index `idx_device_tokens_geog`, and partial index on `(platform, notifications_enabled)`.
  - `ALTER TABLE destinations ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ;` and `notification_sent_at TIMESTAMPTZ;`. Backfill `UPDATE destinations SET verified_at = COALESCE(updated_at, created_at) WHERE verification_status = 'verified' AND verified_at IS NULL;`.
  - `ALTER TABLE notifikasi ALTER COLUMN user_id DROP NOT NULL;` and add `target_scope VARCHAR(30) NOT NULL DEFAULT 'user'`, `target_lat DOUBLE PRECISION`, `target_lng DOUBLE PRECISION`, `radius_km DOUBLE PRECISION`.
- In `backend/internal/config/config.go`: load `FCM_CREDENTIALS_JSON`, `FCM_CREDENTIALS_FILE`, and `DEFAULT_NOTIFY_RADIUS_KM` (fallback `200.0`, clamped `10..500`).
- In `backend/internal/models/models.go`: add `VerifiedAt *time.Time \`json:"verified_at,omitempty"\``, `NotificationSentAt *time.Time \`json:"notification_sent_at,omitempty"\``, `IsNew bool \`json:"is_new,omitempty"\`` to `Destination`.

- [ ] **Step 4: Implement `push/dto.go`, `push/repository.go`, `push/postgres_repository.go`, and `push/handler.go`**

- `hasValidCoordinates(lat, lng float64) bool` returns `false` when `(lat == 0 && lng == 0)` or `lat < -90 || lat > 90 || lng < -180 || lng > 180`.
- `postgresRepository` runs idempotent `ensureTables()` on startup, uses `ST_DWithin(geog, ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography, $3 * 1000)` and `ST_Distance(...) / 1000.0` (only rows where `platform = 'android' AND notifications_enabled = TRUE AND geog IS NOT NULL`).
- `inMemoryRepository` computes straight-line Haversine distance in km (consistent with PostGIS `ST_DWithin`).
- `handler.go` registers `POST /devices/register`, validates non-empty `device_id` & `fcm_token`, extracts optional `user_id` from `Authorization: Bearer ...` via `middleware.ResolveTokenRole` (stripping trailing `-<digits>` timestamp for `jwt-wisgo-*`), and calls `service.RegisterDevice(...)`.

- [ ] **Step 5: Run tests to verify PASS**

Run: `cd backend; go test -count=1 ./internal/modules/push/... -v`
Expected: PASS (`TestDeviceRegister_AndRadiusFiltering`, `TestDeviceRegister_NullOrZeroCoordinatesExcludedFromRadius`)

- [ ] **Step 6: Commit**

```bash
git add backend/migrations/000013_device_tokens_and_discovery_push.sql backend/internal/config/config.go backend/internal/models/models.go backend/internal/modules/push/
git commit -m "feat(push): add device_tokens schema, radius repository, and registration endpoint"
```

---

### Task 2: Zero-Dependency Go FCM HTTP v1 Client & Radius Broadcast Dispatcher

**Files:**
- Create: `backend/internal/modules/push/fcm_client.go`
- Create: `backend/internal/modules/push/service.go`
- Test: `backend/internal/modules/push/push_test.go`

**Interfaces:**
- Consumes: `push.Repository` (Task 1).
- Produces:
  - `push.PushSender`: `Send(ctx context.Context, msg PushMessage) error`, `IsConfigured() bool`
  - `push.ErrUnregisteredToken` sentinel error
  - `push.NewFCMClient(credentialsJSON, credentialsFile string, httpClient *http.Client) *FCMClient` (supports overridable `tokenURL` & `endpointTemplate` for `httptest` verification)
  - `push.Service`: `RegisterDevice(req RegisterDeviceRequest, userID string) (DeviceToken, error)`, `NotifyNewDestination(ctx context.Context, ev NewDestinationEvent) BroadcastResult`, `ListRadiusBroadcasts(lat, lng float64, hasGPS bool) []RadiusNotificationRecord`

- [ ] **Step 1: Write failing tests in `backend/internal/modules/push/push_test.go`**

```go
func TestFCMClient_SignsJWTExchangesTokenAndSendsHTTPv1(t *testing.T) {
	// Generate ephemeral 2048-bit RSA keypair in test -> mock service account JSON
	// Point tokenURL & endpointTemplate at httptest.Server
	// Assert OAuth2 form POST receives grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer + valid RS256 assertion
	// Assert FCM endpoint receives Authorization: Bearer <access_token> and payload < 4096 bytes with data.type == "new_destination"
	// Assert second Send() reuses cached OAuth2 token (token endpoint called only 1 time)
}

func TestNotificationDispatcher_DisablesUnregisteredTokensAndSkipsWhenUnconfigured(t *testing.T) {
	// Review Focus #2:
	// 1. Unconfigured PushSender (IsConfigured() == false): NotifyNewDestination records radius_broadcast in repo, returns Skipped=true, SentCount=0, Err=nil
	// 2. Configured mock PushSender returning ErrUnregisteredToken for token-stale and nil for token-ok:
	//    Assert SentCount==1, DisabledCount==1, and subsequent FindActiveAndroidWithinRadius omits token-stale
	// 3. Base64 cover_image in NewDestinationEvent is stripped from FCM data payload (payload stays < 4096 bytes)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd backend; go test ./internal/modules/push/... -run "TestFCMClient|TestNotificationDispatcher" -v`
Expected: FAIL (`undefined: NewFCMClient` / `NotifyNewDestination`)

- [ ] **Step 3: Implement `backend/internal/modules/push/fcm_client.go` and `backend/internal/modules/push/service.go`**

- `fcm_client.go`:
  - Parse service account JSON (`project_id`, `client_email`, `private_key`, `token_uri`). If empty/missing, `IsConfigured()` returns `false`.
  - Sign RS256 JWT (`scope: "https://www.googleapis.com/auth/firebase.messaging"`, `exp: now + 1h`) using stdlib `crypto/rsa` + `crypto/sha256` + `encoding/base64.RawURLEncoding`; cache access token behind `sync.Mutex` until 5 minutes before expiry.
  - POST to `https://fcm.googleapis.com/v1/projects/{project_id}/messages:send` with Android `priority: "HIGH"` and `channel_id: "wisgo_new_destinations"`. Map HTTP `404` or response body containing `UNREGISTERED` / `registration-token-not-registered` to `ErrUnregisteredToken`.
- `service.go`:
  - `NotifyNewDestination`: clamp `RadiusKm` (`default 200`, min `10`, max `500`); always save 1 `radius_broadcast` record via `repo.SaveRadiusBroadcast(...)`; strip `cover_image` if it starts with `data:` or exceeds `512` chars; fan out sends with bounded concurrency (max 10 goroutines) and 15s timeout; call `repo.DisableTokens(staleTokens)` for any `ErrUnregisteredToken`.

- [ ] **Step 4: Run tests to verify PASS**

Run: `cd backend; go test -count=1 ./internal/modules/push/... -v`
Expected: PASS (all tests in `push_test.go`)

- [ ] **Step 5: Commit**

```bash
git add backend/internal/modules/push/
git commit -m "feat(push): add stdlib FCM HTTP v1 client and radius broadcast dispatcher"
```

---

### Task 3: Wire Destination Verification/Publish Hook, `newly_approved` Filter, & Radius Notifications

**Files:**
- Modify: `backend/internal/modules/destination/dto.go:10-89`
- Modify: `backend/internal/modules/destination/repository.go:15-281`
- Modify: `backend/internal/modules/destination/postgres_repository.go:61-145,220-260,465-478`
- Modify: `backend/internal/modules/destination/service.go:14-45,170-252`
- Modify: `backend/internal/modules/destination/handler.go:79-117,266-326`
- Modify: `backend/internal/modules/system_core/service.go:11-66,151-205`
- Modify: `backend/internal/modules/system_core/handler.go:64-74`
- Modify: `backend/cmd/api/main.go:64-179`
- Test: `backend/internal/modules/destination/destination_test.go`
- Test: `backend/internal/modules/system_core/system_core_test.go`

**Interfaces:**
- Consumes: `push.Service` (Task 2) via narrow interface `DestinationNotifier`: `NotifyNewDestination(ctx context.Context, ev push.NewDestinationEvent) push.BroadcastResult` and `RadiusBroadcastReader` in `system_core`.
- Produces:
  - `GET /api/v1/destinations?newly_approved=true&recent_days=14&lat=...&lng=...&radius_km=200` (returns `verified_at`, `is_new`, sorted newest `verified_at` desc)
  - `PATCH /api/v1/admin/destinations/:id/verify` accepts optional `notify_radius_km` (default `200`) and triggers push once
  - `POST /api/v1/admin/destinations` accepts optional `notify_nearby` (`*bool`, default `true`) and `notify_radius_km`
  - `GET /api/v1/notifications?user_id=...&lat=...&lng=...&radius_km=200` merges personal + radius-broadcast notifications

- [ ] **Step 1: Write failing tests in `destination_test.go` and `system_core_test.go`**

```go
// In backend/internal/modules/destination/destination_test.go:
func TestVerifyDestination_IdempotentNoDuplicatePush(t *testing.T) {
	// Review Focus #1:
	// 1. POST /api/v1/destinations/hidden-gem -> pending destination
	// 2. PATCH /api/v1/admin/destinations/:id/verify {"status":"verified","notify_radius_km":150}
	//    -> Assert 200, verified_at != nil, notifier spy called EXACTLY 1 time with RadiusKm == 150
	// 3. Call PATCH verify a second time & PUT /admin/destinations/:id edit
	//    -> Assert notifier spy call count remains 1 and verified_at is unchanged
}

func TestGetDestinations_NewlyApprovedAndRadiusFilter(t *testing.T) {
	// Verify GET /api/v1/destinations?newly_approved=true&recent_days=14&lat=-0.9471&lng=100.4172&radius_km=200
	// returns recently verified Sumbar destination with is_new==true and excludes destinations older than 14 days or > 200 km away
}

// In backend/internal/modules/system_core/system_core_test.go:
func TestGetNotifications_MergesRadiusBroadcastsByLocation(t *testing.T) {
	// Seed 1 radius_broadcast centered at Harau (-0.1023, 100.6728, radius 200 km)
	// GET /api/v1/notifications?lat=-0.9471&lng=100.4172 -> includes NEW_DESTINATION notice
	// GET /api/v1/notifications?lat=5.5483&lng=95.3238 -> excludes Harau notice (Banda Aceh > 200 km)
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `cd backend; go test ./internal/modules/destination/... ./internal/modules/system_core/... -run "TestVerifyDestination_Idempotent|TestGetDestinations_NewlyApproved|TestGetNotifications_MergesRadius" -v`
Expected: FAIL

- [ ] **Step 3: Implement `destination` persistence, filters, and idempotent push trigger**

- Add `NewlyApproved bool`, `RecentDays int`, `RadiusKm float64` to `SpatialFilterParams`; add `NotifyRadiusKm float64` to `VerifyDestinationRequest`; add `NotifyNearby *bool` and `NotifyRadiusKm float64` wrapper support in `CreateDestination` handler.
- Add `MarkNotificationSent(id string)` to `destination.Repository` (both `inMemoryRepository` and `postgresRepository`), and update `VerifyDestination` / `CreateCMS` / `FindAllWithSpatial` to read & write `verified_at` and `notification_sent_at` (preserving `verified_at` with `COALESCE(verified_at, NOW())`).
- Compute `d.IsNew = d.VerifiedAt != nil && time.Since(*d.VerifiedAt) <= 14*24*time.Hour`. When `NewlyApproved` is true, filter `d.VerifiedAt != nil && time.Since(*d.VerifiedAt) <= recentDays` (and `distance <= RadiusKm` when `HasUserGPS && RadiusKm > 0`) and sort by `VerifiedAt` descending.
- Keep `NewService(repo Repository)` backward-compatible; add `NewServiceWithNotifier(repo Repository, notifier DestinationNotifier, defaultRadiusKm float64) Service`. Dispatch `NotifyNewDestination` inside a non-blocking goroutine (or synchronous option in tests via `WaitNotifier` / channel spy) ONLY when `dest.NotificationSentAt == nil`, marking `NotificationSentAt` atomically before dispatch.

- [ ] **Step 4: Extend `system_core` notifications and wire `backend/cmd/api/main.go`**

- Update `system_core.Service.ListNotifications(userID string, hasGPS bool, lat, lng float64)` to query personal `notifikasi` rows (`user_id = $1`) plus `target_scope = 'radius_broadcast'` rows within `radius_km` (via PostGIS `ST_DWithin` or Haversine fallback), sorted `created_at DESC`.
- In `backend/cmd/api/main.go`: instantiate `pushRepo`, `fcmClient := push.NewFCMClient(cfg.FCMCredentialsJSON, cfg.FCMCredentialsFile, nil)`, `pushService`, register `pushHandler.RegisterRoutes(v1)`, and pass `pushService` to `destination.NewServiceWithNotifier` and `system_core`.

- [ ] **Step 5: Run full backend test suite & build**

Run: `cd backend; go test -count=1 ./...; if ($LASTEXITCODE -eq 0) { go build ./... }`
Expected: ALL packages PASS, `go build ./...` exit code `0`.

- [ ] **Step 6: Commit**

```bash
git add backend/internal/modules/destination/ backend/internal/modules/system_core/ backend/cmd/api/main.go
git commit -m "feat(backend): trigger idempotent radius push on destination approval and expose newly_approved filter"
```

---

### Task 4: Web Admin Live UGC Verification & Push Notification Controls

**Files:**
- Modify: `web-admin/src/types/contract.ts`
- Modify: `web-admin/src/services/api.ts:349-410`
- Modify: `web-admin/src/components/UgcSubmissionsSubTab.tsx`
- Modify: `web-admin/src/pages/DestinationsPage.tsx`

**Interfaces:**
- Consumes: `GET /api/v1/admin/destinations/pending`, `PATCH /api/v1/admin/destinations/:id/verify`, `POST /api/v1/admin/destinations` (Task 3).
- Produces:
  - `fetchPendingDestinations(): Promise<{ items: Destination[]; syncedRemote: boolean }>`
  - `verifyDestinationAdmin(id: string, status: 'verified' | 'rejected', opts?: { adminNotes?: string; notifyRadiusKm?: number }): Promise<{ ok: boolean; syncedRemote: boolean; destination?: Destination; message: string }>`
  - `saveDestinationWithBridge(dest, currentList, opts?: { notifyNearby?: boolean; notifyRadiusKm?: number })`

- [ ] **Step 1: Update `web-admin/src/types/contract.ts` and `web-admin/src/services/api.ts`**

- Add optional `verified_at?: string`, `notification_sent_at?: string`, `is_new?: boolean` to `Destination`.
- Implement `fetchPendingDestinations()` calling `GET /admin/destinations/pending` and `verifyDestinationAdmin()` calling `PATCH /admin/destinations/${id}/verify` with `{ status, admin_notes, notify_radius_km }` (explicitly returning `{ ok: false, syncedRemote: false, message }` on network/auth error — Review Focus #5).
- Extend `saveDestinationWithBridge` to include `notify_nearby` and `notify_radius_km` in `POST /admin/destinations` payload for newly created destinations.

- [ ] **Step 2: Wire `UgcSubmissionsSubTab.tsx` to Option 1A live pending queue**

- Load pending destinations on mount via `fetchPendingDestinations()`; display a clear banner if backend is offline (`Mode Luring — persetujuan push membutuhkan server backend aktif`).
- Add a numeric radius selector (`100 km`, `150 km`, `200 km` default, `250 km`) on the Approve action.
- On **"Setujui & Terbitkan"**: call `verifyDestinationAdmin(id, 'verified', { notifyRadiusKm })`. Only show `"Destinasi disetujui & notifikasi radius X km diproses"` when `syncedRemote === true`; if `syncedRemote === false`, show error toast explaining push was NOT dispatched (Review Focus #5).
- On **"Tolak"**: call `verifyDestinationAdmin(id, 'rejected', { adminNotes })`.

- [ ] **Step 3: Add push notification toggle to Create Destination modal in `DestinationsPage.tsx`**

- Add state `notifyNearby` (default `true`, shown only when creating a new destination) and `notifyRadiusKm` (default `200`, range `10..500`).
- Pass `{ notifyNearby, notifyRadiusKm }` through `onSaveDestination` → `saveDestinationWithBridge(...)`.

- [ ] **Step 4: Verify TypeScript compilation and production bundle**

Run: `cd web-admin; npm run build`
Expected: `tsc` and `vite build` exit code `0` with zero TypeScript errors.

- [ ] **Step 5: Commit**

```bash
git add web-admin/src/types/contract.ts web-admin/src/services/api.ts web-admin/src/components/UgcSubmissionsSubTab.tsx web-admin/src/pages/DestinationsPage.tsx
git commit -m "feat(web-admin): connect UGC verification and new destination push controls to backend"
```

---

### Task 5: Flutter Android FCM Setup, `PushNotificationService`, & `UsulDestinasiSheet` Backend Wiring

**Files:**
- Modify: `mobile/pubspec.yaml`
- Modify: `mobile/android/settings.gradle.kts`
- Modify: `mobile/android/app/build.gradle.kts`
- Modify: `mobile/android/app/src/main/AndroidManifest.xml`
- Modify: `mobile/lib/core/services/api_service.dart:115-160`
- Modify: `mobile/lib/features/fair_price/data/models/fair_price_tariff_model.dart:152-335`
- Create: `mobile/lib/core/services/push_notification_service.dart`
- Modify: `mobile/lib/features/proposal/presentation/widgets/usul_destinasi_sheet.dart:160-245`
- Test: `mobile/test/core/push_notification_service_test.dart`

**Interfaces:**
- Consumes: `POST /api/v1/devices/register`, `POST /api/v1/destinations/hidden-gem`, `GET /api/v1/destinations?newly_approved=true`, `GET /api/v1/notifications?lat=&lng=` (Tasks 1–3).
- Produces:
  - `ApiService.registerDevice({required String deviceId, required String fcmToken, String platform = 'android', double? latitude, double? longitude, bool notificationsEnabled = true})`
  - `ApiService.submitHiddenGem({required String name, required String cityRegency, required String description, required double latitude, required double longitude, String? facilities, String? tipsMenjaga, String? coverImage, String? contributor})`
  - `ApiService.getNotifications({String? userId, double? lat, double? lng, double radiusKm = 200})`
  - `SavedDestinationModel.verifiedAt` (`DateTime?`) & `SavedDestinationModel.isNew` (`bool`)
  - `PushNotificationService`: `initialize({required void Function(String destinationId) onOpenDestination, Future<void> Function()? onForegroundNewDestination})`, `syncDeviceLocation({double? lat, double? lng})`, `hasSeenNewDestination(String id)`, `markNewDestinationSeen(String id)`

- [ ] **Step 1: Add Flutter packages & Android native configuration**

- Add `firebase_core`, `firebase_messaging`, `flutter_local_notifications`, `shared_preferences` to `mobile/pubspec.yaml` and run `cd mobile; flutter pub get`.
- In `mobile/android/settings.gradle.kts`: declare `id("com.google.gms.google-services") version "4.4.2" apply false`.
- In `mobile/android/app/build.gradle.kts`: apply `com.google.gms.google-services` **conditionally** (`if (file("google-services.json").exists()) { apply(plugin = "com.google.gms.google-services") }`) so Android/CI builds never fail before the owner drops in `google-services.json`, and enable core library desugaring if required by `flutter_local_notifications`.
- In `mobile/android/app/src/main/AndroidManifest.xml`: add `<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />` and `<meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="wisgo_new_destinations" />`.

- [ ] **Step 2: Write failing tests in `mobile/test/core/push_notification_service_test.dart`**

```dart
void main() {
  test('Non-Android platforms skip Firebase initialization cleanly without throwing', () async {
    // Pass isAndroidOverride: false -> initialize() completes cleanly, isPushActive == false
  });

  test('markNewDestinationSeen persists seen IDs and suppresses duplicate In-App popups', () async {
    // SharedPreferences.setMockInitialValues({})
    // Assert hasSeenNewDestination('dest-999') == false -> markNewDestinationSeen -> true
  });

  test('ApiService.registerDevice and submitHiddenGem serialize expected backend payloads', () async {
    // Use ApiClient.testHttpClient MockClient -> assert POST /api/v1/devices/register and POST /api/v1/destinations/hidden-gem
  });
}
```

- [ ] **Step 3: Run test to verify it fails**

Run: `cd mobile; flutter test test/core/push_notification_service_test.dart`
Expected: FAIL (`push_notification_service.dart` missing / methods undefined)

- [ ] **Step 4: Implement `ApiService` extensions, `SavedDestinationModel` fields, `PushNotificationService`, and `UsulDestinasiSheet` wiring**

- Extend `ApiService.getDestinations` with optional `bool newlyApproved = false`, `int recentDays = 14`, `double? lat`, `double? lng`, `double? radiusKm`; add `registerDevice`, `submitHiddenGem`, `getNotifications`.
- Update `SavedDestinationModel` to hold `final DateTime? verifiedAt;` and `final bool isNew;` (parsed from `verified_at` and `is_new` in `fromBackendJson`, defaulting to `null` and `false` for static catalog entries).
- Implement `PushNotificationService` with injectable `isAndroidOverride`, `firebaseInitOverride`, and `tokenProviderOverride` for deterministic testing. When running on Android with Firebase initialized: request notification permission, create Android channel `wisgo_new_destinations` (`Importance.high`), obtain FCM token, call `ApiService.registerDevice`, subscribe `onTokenRefresh`, handle `getInitialMessage()` / `onMessageOpenedApp` → `onOpenDestination(destinationId)`, and `onMessage` → show local notification + invoke `onForegroundNewDestination`.
- Update `UsulDestinasiSheet._handleSubmitProposal()` to parse `_gpsController` (`lat, lng`) and call `await ApiService.submitHiddenGem(...)` with loading spinner and truthful backend error SnackBar (removing static-only success illusion when API returns `4xx`/`5xx`).

- [ ] **Step 5: Run tests to verify PASS**

Run: `cd mobile; flutter test test/core/push_notification_service_test.dart`
Expected: PASS

- [ ] **Step 6: Commit**

```bash
git add mobile/pubspec.yaml mobile/pubspec.lock mobile/android/ mobile/lib/core/services/ mobile/lib/features/fair_price/data/models/fair_price_tariff_model.dart mobile/lib/features/proposal/presentation/widgets/usul_destinasi_sheet.dart mobile/test/core/push_notification_service_test.dart
git commit -m "feat(mobile): add Android FCM PushNotificationService and wire UsulDestinasiSheet to backend"
```

---

### Task 6: Beranda "Baru Disetujui di Sekitarmu" Showcase, In-App Pop-Up, Live Bell, Deep-Link & Final Verification

**Files:**
- Create: `mobile/lib/features/saved/presentation/widgets/new_destinations_showcase.dart`
- Modify: `mobile/lib/features/saved/presentation/screens/saved_places_screen.dart:240-275,425-545,3143-3165,5260-5425`
- Modify: `docs/Fokus_Kerja_BE2.md`
- Test: `mobile/test/features/saved/new_destination_discovery_test.dart`

**Interfaces:**
- Consumes: `PushNotificationService`, `ApiService.getDestinations(newlyApproved: true, ...)`, `ApiService.getDestinationDetail(id)`, `ApiService.getNotifications(...)`, `SavedDestinationModel.isNew` (Task 5).
- Produces:
  - `NewDestinationsShowcase(destinations, onTapDestination, onSeeAll)` widget
  - `NewDestinationDiscoveryPopup.show(context, destination, onExplore)` modal (`WisgoBottomSheetShell` / `WisgoButton`, `desain.md` compliant)

- [ ] **Step 1: Write failing widget tests in `mobile/test/features/saved/new_destination_discovery_test.dart`**

```dart
void main() {
  testWidgets('Beranda displays "Baru Disetujui di Sekitarmu" showcase and shows In-App Pop-Up only once per destination ID', (tester) async {
    // Mock GET /api/v1/destinations returning a destination with is_new: true, verified_at: now
    // Pump SavedPlacesScreen(initialOfflineMode: false, initialLoading: false)
    // Assert "Baru Disetujui di Sekitarmu" & badge "BARU" appear
    // Assert In-App Pop-Up appears once with CTA "Jelajahi Lokasi" -> dismiss -> rebuild -> pop-up does NOT reappear
  });

  testWidgets('Beranda renders new destinations gracefully when GPS is unavailable (Review Focus #3)', (tester) async {
    // No GPS coordinates provided -> showcase still renders backend newly_approved destination without error
  });

  testWidgets('Notification deep-link fetches uncached destination detail by ID (Review Focus #4)', (tester) async {
    // Mock GET /api/v1/destinations/dest-fresh-999 returning "Air Terjun Baru Nagari"
    // Trigger deep-link handler with destinationId: 'dest-fresh-999' (absent from kAllSumbarDestinations)
    // Assert GET /api/v1/destinations/dest-fresh-999 was called and modal opens showing "Air Terjun Baru Nagari"
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd mobile; flutter test test/features/saved/new_destination_discovery_test.dart`
Expected: FAIL (`new_destinations_showcase.dart` missing)

- [ ] **Step 3: Build `new_destinations_showcase.dart` and integrate into `saved_places_screen.dart`**

- Create `NewDestinationsShowcase` (horizontal `ListView.separated`, card radius `AppRadius.lg` (`20`), surface `AppColors.bgCard`, badge **`BARU`** in `AppColors.terracotta` / white `11px w800`, distance label `~XX km`, zero emoji) and `NewDestinationDiscoveryPopup` (uses `WisgoBottomSheetShell` / `WisgoButton`, CTA `"Jelajahi Lokasi"` + `"Tutup"`).
- In `saved_places_screen.dart`:
  - Call `PushNotificationService.instance.initialize(onOpenDestination: _handleDestinationDeepLink, onForegroundNewDestination: _fetchDestinationsFromBackend)` in `initState()`.
  - Implement `_handleDestinationDeepLink(String destinationId)`: search `_destinations` first; on cache miss, call `ApiService.getDestinationDetail(destinationId)` and construct `SavedDestinationModel.fromBackendJson(...)` before calling `_openDestinationDetailModal(...)` (Review Focus #4).
  - Fetch newly approved destinations (with user GPS when available, or fallback default Padang/unfiltered when GPS skipped — Review Focus #3) and render `NewDestinationsShowcase` right above `_buildNearestRecommendationPair()` when non-empty.
  - Check unseen newest destination via `PushNotificationService.instance.hasSeenNewDestination(id)`; if unseen, schedule `NewDestinationDiscoveryPopup.show(...)` once and immediately call `markNewDestinationSeen(id)`.
  - Fetch live `ApiService.getNotifications(...)` into `_appNotifications` (retaining graceful offline fallback), supporting `NEW_DESTINATION` tap → `_handleDestinationDeepLink(referenceId)`.

- [ ] **Step 4: Update `docs/Fokus_Kerja_BE2.md` and run full cross-stack verification**

- Add Change Log entry in `docs/Fokus_Kerja_BE2.md`.
- Run Backend: `cd backend; go test -count=1 ./...; if ($LASTEXITCODE -eq 0) { go build ./... }`
- Run Web Admin: `cd web-admin; npm run build`
- Run Mobile: `cd mobile; flutter analyze --no-fatal-infos; if ($LASTEXITCODE -eq 0) { flutter test }`
- Expected: **ALL** Go tests PASS + `go build` exit `0`, `web-admin` build exit `0`, `flutter analyze` `0` issues, **ALL** Flutter tests PASS.

- [ ] **Step 5: Commit**

```bash
git add mobile/lib/features/saved/ mobile/test/features/saved/new_destination_discovery_test.dart docs/Fokus_Kerja_BE2.md
git commit -m "feat(mobile): add Beranda new destinations showcase, discovery popup, live bell, and push deep-link"
```
