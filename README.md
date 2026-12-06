# Presentia

Face-verified attendance for construction contractors. Flutter app for employees, a web panel for
company admins, and Firebase (Auth + Firestore + Hosting, free Spark plan) behind both.

- Any contractor can sign up in the web panel, create its company, add projects and employees, and invite
  them with a code.
- Employees register in the app with Google or email, enter the code, and check in with face
  verification (liveness + on-device matching) and GPS geofencing.
- Supervisors approve their team's requests in the app.

The full design (roles, data model, flows, rules) is in [docs/DESIGN.md](docs/DESIGN.md).

## 1. Mobile app — first-time setup (Windows)

Requirements: Flutter SDK (3.24 or newer), Android Studio / Android SDK, and a real Android phone with a
front camera (face recognition does not work on emulators without a camera).

```powershell
cd C:\Projects\presentia
powershell -ExecutionPolicy Bypass -File .\setup.ps1
flutter run
```

`setup.ps1` does the following:
- generates the `android/` and `ios/` folders;
- installs the manifest (camera and location permissions, portrait lock);
- sets `minSdk 26` and NDK 28.2, and pins JVM 17;
- runs `flutter pub get`.

`android/app/google-services.json` isn't in Git. Download it from Firebase Console → Project settings →
Your apps → Android, or run `flutterfire configure --project=presentia-app-zpkqm`.

**Google Maps API key:**
- Mobile app (Android): add `GOOGLE_MAPS_API_KEY=your_key` to `android/local.properties` (gitignored, read by
  `android/app/build.gradle.kts` into `AndroidManifest.xml`). Enable **Maps SDK for Android** in Google Cloud Console.
- Web panel: set `GOOGLE_MAPS_API_KEY` in `panel/config.js` and restrict the key by HTTP referrer. Enable
  **Maps JavaScript API** (plus **Places API** or **Geocoding API** for address search).

iOS (needs a Mac): after setup, set `platform :ios, '15.5'` in `ios/Podfile` (required by ML Kit), then
run `cd ios && pod install`.

### Demo accounts (work without Firebase)

Type these into the **Email** field on the login screen:

| Email         | Password  | Role                       |
|---------------|-----------|----------------------------|
| `DEMO`        | `demo123` | Employee (supervisor: Atasan Demo) |
| `DEMO-ATASAN` | `demo123` | Supervisor of `DEMO` and `DEMO-MANDOR` |
| `DEMO-MANDOR` | `demo123` | Mandor with a sample crew of four (Kru Saya); supervisor: Atasan Demo |

Demo accounts:
- skip face registration (the attendance scan still runs liveness, without face matching);
- always have the project centre at the phone's current location;
- store everything **only on the phone**. The demo accounts share the same local data, so a `DEMO` request
  can be approved by logging in as `DEMO-ATASAN` on the same phone.

## 2. Firebase project

The project is `presentia-app-zpkqm` (Firestore in `asia-southeast2`, Jakarta). Setup steps that are done
once:

1. **Sign-in methods:** in Firebase Console → Authentication → Sign-in method, enable **Email/Password** and
   **Google**.
2. **Google sign-in on Android:** register the signing key's SHA-1 for the Android app
   `id.presentia.presentia`. For the debug key on this PC:
   ```bash
   firebase apps:android:sha:create 1:183681052738:android:3633d0d4afd64a112c3ddb 6F:E8:CC:AD:69:25:5B:55:4B:1A:66:3A:EB:D3:45:98:A1:78:80:A1 --project presentia-app-zpkqm
   ```
   Release builds need their own key's SHA-1 too. Afterwards, download `google-services.json` again.
3. **Deploy the security rules, the admins index and the web panel:**
   ```bash
   firebase deploy --only firestore,hosting:panel --project presentia-app-zpkqm
   ```
   The panel is then live at https://presentia-app-zpkqm.web.app and https://admin.presentia.my.id.
4. **Deploy the landing page** ([`landing/`](landing/), a second Hosting site). Create the site once:
   ```bash
   firebase hosting:sites:create presentia-landing-aebb5 --project presentia-app-zpkqm
   ```
   The site ID must match `.firebaserc` under `targets`. Then deploy:
   ```bash
   firebase deploy --only hosting:landing --project presentia-app-zpkqm
   ```
   In the Firebase console, open that site under Hosting and add `presentia.my.id` as a custom domain.
5. **Publish the Android app** behind the landing page's "Unduh aplikasi" button. Firebase Hosting refuses APK
   files on the Spark plan, so the APK is a release asset in the public repo
   [`daffaiyd/presentia-app`](https://github.com/daffaiyd/presentia-app). The button links to
   `https://github.com/daffaiyd/presentia-app/releases/latest/download/presentia.apk`, which always serves the
   newest release. For a new version, bump `version:` in `pubspec.yaml`, then:
   ```bash
   flutter build apk --release --split-per-abi
   ```
   ```powershell
   Copy-Item build\app\outputs\flutter-apk\app-arm64-v8a-release.apk $env:TEMP\presentia.apk
   gh release create v1.0.1 $env:TEMP\presentia.apk --repo daffaiyd/presentia-app --title "Presentia 1.0.1" --notes "Perubahan di versi ini."
   ```
   The asset must be named `presentia.apk`. Release builds are still signed with the debug key (`android/app/build.gradle.kts`),
   so build them on this PC, or installed apps cannot update.

## 3. Web panel (company admins)

The panel is a static single-page app in [`panel/`](panel/) that uses the Firebase JS SDK. It has no server
and no service-account key: every action is checked by `firestore.rules`.

- **Masuk / Daftar:** sign in with Google or email + password, with a forgotten-password email. Email accounts must open the link in a verification email before they can use the panel (the app does the same).
- **Getting started:** create a company (you become its **owner**), or join one with an **admin code**
  from its owner. One account can manage several companies.
- **Ringkasan:** who is on site now, per project; requests waiting for an admin; employees without a
  supervisor, without a project, or not yet using the app.
- **Karyawan:**
  - add and edit employees (job title, supervisor, projects, attendance policy, schedule, work days);
  - **invite codes**, which you can copy or send over WhatsApp;
  - reset device, reset face, unlink account, deactivate.
- **Proyek:** projects and offices with a map, address search, radius, period and the employees assigned
  to each.
- **Pengajuan:** every request in the company. Admins can approve, reject or cancel any of them;
  approving emergency attendance records it.
- **Rekap:** the monthly recap per employee (present, absent, late, early leave, approved overtime,
  leave, sick, emergency, no check-out), a per-day breakdown, and an **Excel export**.
- **Perusahaan:** the company profile and overtime threshold; admins and admin codes (owner only).

To run the panel locally against the emulators (it detects `localhost` automatically):

```bash
firebase emulators:start --only auth,firestore,hosting --project demo-presentia
```

Then open http://localhost:5000.

The landing page in [`landing/`](landing/) is plain HTML, CSS and JS with no build step. Preview it with:

```bash
npx --yes http-server landing -p 5050 -c-1
```

## 4. How it works

- **Accounts and invites.** An account belongs to the person, and an employee record belongs to the
  company. The admin creates the record and an 8-character invite code that expires after 7 days and works
  once. The employee enters the code in the app, which links the account and **binds the phone** in one
  write. An admin can unlink the account later; the person keeps their account and their past attendance
  history.
- **Face registration ("Kenali wajah Anda").** This runs automatically after linking, with no buttons. The
  camera watches for three natural movements (look straight → blink → turn head) and captures a face sample
  after each one. The samples become 192-dim MobileFaceNet vectors, stored **only on the phone** (encrypted
  secure storage). Nothing about the face is uploaded.
- **Attendance.**
  - A random liveness challenge (blink + turn or smile) is followed by face matching (on `main`: cosine ≥ 0.62 in
    `lib/services/face_engine.dart`; on `collab-face-recognition`: the `FaceRecognition` implementation, see `docs/FACE_INTERFACE.md`).
  - **Masuk** (check in) requires being inside the radius of one of your assigned projects, unless your
    policy is *flexible*.
  - **Pindah** (switch site) checks you out of one site and into another in a single step.
  - **Pulang** (check out) ends the shift. If it's more than the company's threshold after your scheduled
    end, the app offers to send an **overtime request** to your supervisor.
  - Mock locations are refused, night shifts are supported, and lateness is measured at the first check-in.
- **Offline.** Check-ins without a connection are saved on the phone (Riwayat → Presensi Offline) and
  uploaded later under the same ID, so they are never duplicated.
- **Requests.** Izin, Sakit, Absen Darurat (outside every radius) and Lembur go to the employee's
  supervisor, who approves them in **Profil → Persetujuan** and sees the team in **Tim saya**. Without a
  supervisor, requests go to the admins in the web panel. Photo attachments are compressed on the phone
  and stored in Firestore, so Firebase Storage isn't needed.

## 5. Tests

```bash
flutter test
cd tests/rules && npm install && npm test
```

`flutter test` covers the attendance logic. `npm test` runs 25 Firestore rules tests in the emulator.

## Legacy tools (first, single-company version)

[`tools/seed/`](tools/seed/) holds the first version's admin tools: `seed.js` and the Node/Docker admin
panel that uses a service-account key. They manage the old data model (`loginIndex`, root `projects`,
`attendance`, `requests`), which the new app and rules no longer use. They're kept for reference only;
manage companies through the web panel instead.

## Credits
- Face embedding model (`main` only; the `collab-face-recognition` branch ships no model): MobileFaceNet TFLite from [FaceRecognitionAuth](https://github.com/MCarlomagno/FaceRecognitionAuth) (BSD-3-Clause).
- Font: Inter (SIL OFL, see `assets/fonts/OFL.txt`).
- Maps: Google Maps Platform.
