# Presentia — project notes for Claude

Flutter smart-attendance app for construction workers. Firebase backend, on-device face recognition with liveness detection, GPS geofence on OpenStreetMap. UI text is Indonesian. The owner prefers to talk in English.

The UI follows the owner's design mockup (light background, teal `#0E6B63` primary, Inter font, rounded white cards). Keep new screens consistent with `lib/core/theme.dart` and `lib/widgets/common.dart`.

## Status
- `flutter build apk --debug` succeeds (Flutter 3.47.8, 2026-10-28). It has **not yet been run on a phone**, and `flutter analyze` has not been run. Run it on a real Android phone; there is no emulator, and Windows/web can't run the camera/ML Kit/TFLite plugins.
- Setup: `powershell -ExecutionPolicy Bypass -File .\setup.ps1`. It runs `flutter create` for android/ios, copies `platform/android/AndroidManifest.xml`, sets minSdk 26 and NDK 28.2, adds the JVM 17 block to `android/build.gradle.kts`, and runs pub get.
- Build fixes that were needed (keep them if `android/` is regenerated):
  - NDK `28.2.13676358`, because every plugin requires it.
  - `android/build.gradle.kts` pins Java and Kotlin to JVM 17 in all plugins. `tflite_flutter` otherwise compiles Java for 1.8 and Kotlin for 21, and the build fails.
  - `tflite_flutter: ^0.12.1`. 0.11 pulls in TFLite 2.11, whose libraries share the `org.tensorflow.lite` namespace, and current AGP rejects that.
- Flutter warns that `android_id`, `camera_android_camerax` and `device_info_plus` apply the Kotlin Gradle Plugin and will break in a future Flutter. Upgrade them when that happens.
- Firebase is connected to project `presentia-app-zpkqm` (2026-10-29), with Firestore in `asia-southeast2` (Jakarta), `firestore.rules` deployed, Email/Password auth, and seeded accounts `PKJ-0248` and `MDR-0012` from `tools/seed/seed-data.json`. **Storage is not set up**: it needs the Blaze plan, which the owner skipped for now, so request attachments won't upload and `storage.rules` isn't deployed.
- Firebase admin tooling on this PC: `firebase` CLI logged in as the owner; `flutterfire` lives in `%LOCALAPPDATA%\Pub\Cache\bin`, which is not on PATH; the service-account key is at `tools/seed/service-account.json` (gitignored).

## Owner's hard requirements — do not break these
1. **Face registration ("Kenali wajah Anda") is fully automatic.** It runs only on an account's first login and records with NO button. Liveness steps: look straight, blink, turn head, with one sample captured after each. Never add a "record", "capture" or "start" button. Previous agents kept doing this.
2. **Face vectors are stored only on the device** (flutter_secure_storage, `lib/services/face_store.dart`). Never upload them.
3. **The account is bound to the first device it logs in on.** The app must have no unbind or rebind feature. Admin-only resets live in `tools/seed/seed.js` (`reset-device`, `reset-face`, `set-password`) and in the web admin panel `tools/seed/admin.js` + `admin.html` (`npm run admin`, or Docker over Tailscale). Both run on admin machines, not in the app.
4. **No placeholder, hint or prefilled text in ANY text box**, especially "Alasan" in Pengajuan Izin. No `hintText`, `labelText` or initial values. Labels go above the fields as separate Text widgets.
5. **The camera viewfinder shows only the live camera preview.** Never add a worker photo, illustration or 2D vector of a person inside it.
6. **"Mode Mandor & Admin" is visible only to role `mandor` or `admin`.** Pekerja accounts (e.g. Andi Pratama, Pekerja Struktur) must not see it.
7. **No debugging, development or testing features, menus or buttons** in the app.
8. **The map uses CARTO Voyager raster tiles with the owner's CARTO API key** (`_cartoKey` in `lib/widgets/project_map.dart`, via `flutter_map`). This replaced the earlier "no API key / OSM tiles" rule on 2026-10-29 at the owner's request. Keep the CARTO + OpenStreetMap attribution.
9. **Demo accounts** (`DEMO` / `demo123` pekerja, `DEMO-MANDOR` / `demo123` mandor; see `lib/data/demo_repository.dart`):
   - skip face registration (the attendance scan runs liveness only, no matching),
   - have the geofence centre always at the phone's current location,
   - keep all data strictly local (SharedPreferences), with no database connection. These rules apply to demo accounts only.
10. The login hero banner was intentionally redesigned slightly from the mockup (`_HeroBanner` in `login_screen.dart`).

## Architecture
- `lib/data/session.dart`: the app state (ChangeNotifier via provider). Handles auth stage, location stream, connectivity, today's attendance, the offline queue and requests.
- `lib/data/repository.dart`: the data interface, with two implementations:
  - `firebase_repository.dart`: real accounts. Login resolves ID Pekerja / phone through `loginIndex/{key}` to an email, then Firebase Auth. Device binding happens in a transaction.
  - `demo_repository.dart`: local-only.
- Face:
  - `services/face_engine.dart`: ML Kit detection, MobileFaceNet TFLite embedding (`assets/models/mobilefacenet.tflite`), liveness tracker. Match threshold `kFaceMatchThreshold = 0.62` (cosine).
  - `services/face_camera.dart`: camera stream plus still capture.
- Offline: attendance taken without a connection is queued on the device and synced automatically or from Riwayat → Presensi Offline.
- Firestore collections: `loginIndex`, `users`, `projects`, `attendance/{uid_yyyyMMdd}`, `requests`. Rules are in `firestore.rules` and `storage.rules`.
- Admin tools (`tools/seed/`, Node + firebase-admin with `service-account.json`):
  - `common.js` holds `normalizeIdentifier` / `emailFor`, which must stay in sync with `lib/data/firebase_repository.dart`.
  - `seed.js` is the CLI.
  - `admin.js` is the web admin panel. It requires a per-start random token (embedded in the served page) on every `/api` call, and has two modes:
    - **Local** (default): binds to `127.0.0.1:8787` and rejects non-localhost `Host` headers.
    - **Password** (`ADMIN_PASSWORD` set): used for the Docker setup.
      - Sign-in is at `/login` (`login.html`), and creates an in-memory 12 h session cookie (`pa_session`, HttpOnly, SameSite=Strict).
      - After 5 failed logins, that IP is locked out for 15 minutes.
      - Logins and every change are logged to stdout with the client IP.
      - It refuses to start on a non-loopback `HOST` without a password of at least 10 characters.
  - Docker: `tools/seed/Dockerfile`, built from the repo root, with `tools/seed/docker-compose.yml`.
    - The owner runs it on an old HP t520 thin client (Ubuntu Server, also running Tailscale as a subnet router and Pi-hole). Only the owner uses the panel, reaching it at the mini PC's Tailscale IP, port 8787.
    - The owner wants essential security only (class project).
    - The service-account key is never in the image: the root `.dockerignore` is an allowlist, and the key is mounted as a Compose secret at `/run/secrets/service-account.json` via `SERVICE_ACCOUNT_FILE`.
    - An earlier Tailscale-identity-header design was dropped: with a subnet router there is no `tailscale serve`, and the header could be spoofed from the LAN.
  - The panel's UI text is Indonesian and has no placeholders, like the app.
  - Deleting an account keeps `attendance` and `requests`.
  - Deactivating sets `status: 'nonaktif'` and disables the Firebase Auth user.
  - Worker IDs can't be changed after creation (the login email is derived from them), and `DEMO` / `DEMO-MANDOR` are reserved.
- Screens are in `lib/screens/`: login, face enroll, home, face scan, attendance success, emergency (Absen Darurat), leave request (Pengajuan Izin), request status, history + detail lists (Izin / Sakit / Telat / Absen Darurat / Presensi Offline), profile, manager (Mode Mandor & Admin), review request.

## Known trade-offs agreed with the owner
- Reinstalling the app or changing phones loses the local face data. The admin must run `reset-face` (and `reset-device` for a new phone) before that worker can record again.
- A demo account can never be outside the radius, so Absen Darurat can't be tested with demo accounts.
