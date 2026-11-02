# Presentia

Smart attendance app for construction workers — Flutter + Firebase, on-device face recognition with liveness detection, GPS geofence on OpenStreetMap.

## 1. First-time setup (Windows)

Requirements: Flutter SDK (3.24 or newer), Android Studio / Android SDK, a real Android phone with a front camera (face recognition does not work on emulators without a camera).

```powershell
cd C:\Projects\presentia
powershell -ExecutionPolicy Bypass -File .\setup.ps1
flutter run
```

`setup.ps1` generates the `android/` and `ios/` folders, installs the manifest (camera + location permissions, portrait lock), sets `minSdk 26`, and runs `flutter pub get`.

iOS (needs a Mac): after setup, set `platform :ios, '15.5'` in `ios/Podfile` (required by ML Kit), then `cd ios && pod install`.

## 2. Demo accounts (work without Firebase)

| ID Pekerja    | Password  | Role    |
|---------------|-----------|---------|
| `DEMO`        | `demo123` | Pekerja |
| `DEMO-MANDOR` | `demo123` | Mandor  |

Demo accounts:
- skip face registration on first login (the attendance scan still runs liveness, without face matching),
- have the geofence centre always at the phone's current location,
- store everything **only on the phone** (no database). Both demo accounts share the same local data, so a `DEMO` emergency request can be reviewed by logging in as `DEMO-MANDOR` on the same phone.

## 3. Connecting Firebase (real accounts)

1. Create a Firebase project. Enable **Authentication → Email/Password**, **Cloud Firestore**, and **Storage**.
2. In the project folder:
   ```powershell
   dart pub global activate flutterfire_cli
   flutterfire configure --platforms=android,ios
   ```
   This overwrites `lib/firebase_options.dart`.
3. Deploy the security rules:
   ```powershell
   npm install -g firebase-tools
   firebase login
   firebase use --add
   firebase deploy --only firestore:rules,storage
   ```
4. Create projects and worker accounts (admin tool, runs on your PC, not in the app):
   - Firebase Console → Project settings → Service accounts → *Generate new private key* → save as `tools/seed/service-account.json`
   - Edit `tools/seed/seed-data.json` (projects, workers, passwords, roles `pekerja` / `mandor` / `admin`)
   ```powershell
   cd tools\seed
   npm install
   node seed.js
   ```
   Workers log in with their **ID Pekerja** or **Nomor HP** and password.

### Admin-only operations (not available in the app, by design)

**Admin panel (web):** add, edit, deactivate and delete accounts, change passwords, release a device binding and reset a face. It runs only on the admin's PC, uses the same `service-account.json`, and listens on `127.0.0.1` only.
```powershell
cd tools\seed
npm run admin          # opens http://127.0.0.1:8787 (Ctrl+C to stop)
```
Deleting an account removes its login and profile but keeps its attendance and request history. Use **Nonaktifkan** to block an account temporarily. New projects are still added through `seed-data.json` + `node seed.js`.

**Admin panel in Docker** (`tools/seed/Dockerfile`, `tools/seed/docker-compose.yml`), e.g. on a home server reached over Tailscale:

1. Clone the repo on the server. Put a service-account key in `tools/seed/service-account.json` (Firebase Console → Service accounts → *Generate new private key*). On Linux, make it readable by uid 1000, the container's `node` user:
   ```bash
   sudo chown 1000 service-account.json && chmod 600 service-account.json
   ```
2. Copy `tools/seed/.env.example` to `tools/seed/.env` and set `ADMIN_PASSWORD` (at least 10 characters; `openssl rand -base64 18` makes a good one).
3. Start it:
   ```bash
   cd tools/seed
   docker compose up -d --build
   ```
4. Open `http://<server's Tailscale IP>:8787` and sign in with that password. Logins and every change are in `docker compose logs admin`.

How the credentials and access are handled:
- **Service-account key:** it is **never in the image**. `.dockerignore` only lets the panel's own files into the build, and the key is mounted read-only at runtime as a Compose secret. If the key leaks, delete it in the console under *Service accounts → Manage service account permissions → Keys* and generate a new one.
- **Admin password:** it lives only in `tools/seed/.env` on the server, which is gitignored.
  - A session lasts 12 hours.
  - After 5 wrong passwords, logins are blocked for 15 minutes.
  - The panel refuses to start on a network address without a password.
- **Port 8787:** it is open on every interface of the server, so devices on the same LAN can reach the login page too. Use the Tailscale IP when you're away from home: plain HTTP over the LAN isn't encrypted, but traffic through Tailscale is.

The same operations from the command line:
```powershell
node seed.js reset-device PKJ-0248     # release device binding (lost / broken phone)
node seed.js reset-face PKJ-0248       # allow face re-registration (new phone or reinstall)
node seed.js set-password PKJ-0248 NewPass123
```

## How it works

**Login & device binding** — the first phone an account logs in on is bound to it (`users/{uid}.deviceId`). Logging in from another phone is refused. The app has no unbind/rebind option; Firestore rules also block workers from changing it.

**Face registration ("Kenali wajah Anda")** — runs automatically right after the first login, no buttons. The camera watches for three natural movements (look straight → blink → turn head) and captures a face sample after each one. The 3 samples are turned into 192-dim MobileFaceNet vectors and stored **only on the phone** (encrypted secure storage). Nothing about the face is uploaded.

**Attendance ("Scan Wajah")** — a random liveness challenge (blink + turn or smile) defeats photos/video replays, then the face is matched against the stored vectors (cosine ≥ 0.62, `kFaceMatchThreshold` in `lib/services/face_engine.dart`). Location must be inside the project radius and not a mock location. Late minutes are calculated from the worker's schedule.

**Offline** — if there is no connection, attendance is saved on the phone (Riwayat → Presensi Offline) and synced automatically when the connection returns, or with *Sinkronkan*.

**Absen Darurat** — when outside the radius, the worker sends a reason + GPS position (face verified first). The mandor reviews it on a map; approving records the attendance at the submission time.

**Mode Mandor & Admin** — only shown to accounts with role `mandor` or `admin`: drag the map to set the project centre, adjust radius (50–300 m), review emergency and leave requests.

## Data model (Firestore)

| Collection | Contents |
|---|---|
| `loginIndex/{ID or phone}` | `{email}` used to resolve the login identifier |
| `users/{uid}` | name, workerId, phone, role, position, company, projectId, mandorName, schedule, deviceId, faceRegistered |
| `projects/{id}` | name, address, lat, lng, radius |
| `attendance/{uid_yyyyMMdd}` | checkIn / checkOut (time, lat, lng, distance, accuracy, lateMinutes, source) |
| `requests/{id}` | izin / sakit / darurat requests and their review status |

## Credits
- Face embedding model: MobileFaceNet TFLite from [FaceRecognitionAuth](https://github.com/MCarlomagno/FaceRecognitionAuth) (BSD-3-Clause, see `assets/models/MOBILEFACENET_LICENSE.txt`).
- Font: Inter (SIL OFL, see `assets/fonts/OFL.txt`).
- Map tiles: © OpenStreetMap contributors, © CARTO.
