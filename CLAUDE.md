# Presentia — project notes for Claude

> **Branch `collab-face-recognition`:** this branch has the whole app WITH real ML Kit liveness detection
> (`lib/services/face_liveness.dart`) and WITHOUT the face matching/embedding engine, for the team that
> implements it. The face screens call the `FaceRecognition` interface
> (`lib/services/face_recognition.dart`); until a real matching implementation is plugged in,
> `PlaceholderFaceRecognition` runs real liveness checks and accepts every face during matching. Contract
> and rules: `docs/FACE_INTERFACE.md`. The full ML Kit + MobileFaceNet engine lives only on `main`.

Multi-company, face-verified attendance for construction contractors.
- **Mobile app (Flutter)** for the contractor's own employees.
- **Web panel** (`panel/`, static JS + Firebase JS SDK, Firebase Hosting) for each company's admins.
- **Landing page** (`landing/`, static HTML/CSS/JS, its own Hosting site, for `presentia.my.id`). Its copy must stay
  true to the product: no invented customers, numbers or pricing. Sample data is labelled "Contoh data"; sample people
  have one-word names and no employee codes, and the sample company is PT Presentia. "Unduh aplikasi" downloads the latest release
  of the public repo `daffaiyd/presentia-app` (Firebase Hosting refuses APKs on Spark; see README §2).
- **Firebase** (Auth + Firestore + Hosting) behind both, on the free Spark plan: no Cloud Functions, no Storage.

UI text is Indonesian. The owner prefers to talk in English. It's a class project: the owner wants the
workflow close to real practice but only essential security. The full design is in `docs/DESIGN.md`;
keep it in sync.

The UI follows the owner's design mockup (light background, teal `#0E6B63` primary, Inter font, rounded
white cards). Keep new app screens consistent with `lib/core/theme.dart` and `lib/widgets/common.dart`,
and panel pages with `panel/style.css`. The visual system is written up in the root `DESIGN.md` (with
`.impeccable/design.json`). Don't confuse it with `docs/DESIGN.md`, which is the architecture and data model.

## Status (2026-11-05)
- **Multi-company redesign is built:**
  - companies, owner/admin roles, invite codes, employee records linked to accounts;
  - multi-project check-in (masuk / pindah / pulang), attendance policies, supervisors, overtime requests;
  - the employee's own history across employers;
  - the web panel;
  - Kru Saya: the mandor's private crew attendance (panel: "Mandor" checkbox on the employee).
- **Verified:**
  - `flutter analyze` is clean (on `collab-face-recognition`; `main` has 2 old info hints in its face engine files);
  - `flutter test` passes (10 attendance-logic tests + 6 crew tests + 2 navigation tests);
  - `flutter build apk --debug` succeeds;
  - `tests/rules` passes (31 Firestore rules tests in the emulator);
  - the panel was driven end to end against the emulators, with a Node script playing the app side.
- **Not yet done** (needs the owner):
  - `firebase deploy --only firestore,hosting` — the permission check blocked Claude from deploying;
  - enable the **Google** sign-in provider in the console;
  - register the debug SHA-1 for Google sign-in on Android (command in README §2);
  - run the new app on a phone.
- Build setup: `powershell -ExecutionPolicy Bypass -File .\setup.ps1`. Keep these fixes if `android/` is
  regenerated:
  - NDK `28.2.13676358`;
  - JVM 17 for all plugins in `android/build.gradle.kts`;
  - `tflite_flutter: ^0.12.1`.
- Flutter warns that `android_id`, `camera_android_camerax` and `device_info_plus` apply KGP and will break
  in a future Flutter; upgrade them then.
- Firebase project `presentia-app-zpkqm` (Firestore in `asia-southeast2`). Web app ID
  `1:183681052738:web:b8bdc3734bf8483e2c3ddb` (config in `panel/config.js`). On this PC the `firebase` CLI is
  logged in as the owner, and `flutterfire` is in `%LOCALAPPDATA%\Pub\Cache\bin` (not on PATH).
- Data from the first version (`loginIndex`, root `projects` / `attendance` / `requests`, old-style
  `users` fields) was removed from the live database on 2026-11-05 after a backup
  (`backups/firestore-legacy-2026-11-05.json`, gitignored: it holds personal data). The rules still deny
  those paths. `tools/seed/` (seed.js + Node/Docker
  admin panel on the owner's mini PC) is **legacy** and only manages that old model.

## Owner's hard requirements — do not break these
1. **Face registration ("Kenali wajah Anda") is fully automatic.** It runs when an employment's face isn't
   registered (after linking, or after an admin face reset) and records with NO button. Liveness steps:
   look straight, blink, turn head, with one sample captured after each. Never add a "record", "capture"
   or "start" button. Previous agents kept doing this.
2. **Face vectors are strongly encrypted in Firestore (`companies/{cid}/faceVaults/{eid}`)** via AES-256-GCM
   with a random 256-bit DEK wrapped 3 times using PBKDF2-HMAC-SHA256 from 3 user-chosen secret questions
   (out of 10 premade questions), plus cached locally on-device in `flutter_secure_storage` (`lib/services/face_store.dart`).
   Plaintext vectors, question IDs, and answers are never stored in Firestore.
   - Secret questions are set up when linking to a company (and wiped/reset when moving companies or via admin face reset).
   - Challenges always display all 10 premade questions (never revealing the 3 chosen ones).
   - Triggers: moving to a new device, self-service face update in Profil, and colleague-phone attendance (**Presensi Rekan**).
3. **No device binding.** Employments are no longer locked to a single phone (`deviceId` / `deviceBoundAt`
   removed). Resets (face reset, unlink account) live only in the web panel (Karyawan → detail), done by
   the company's admins.
4. **No placeholder, hint or prefilled text in ANY text box**, in the app and the panel, especially
   "Alasan" in Pengajuan Izin. No `hintText`, `labelText` or initial values; labels go above the fields as
   separate Text widgets / `<label>`s. (Edit forms show the current values; that's fine.)
5. **The camera viewfinder shows only the live camera preview.** Never add a worker photo, illustration or
   2D vector of a person inside it.
6. **Supervisor and mandor features are visible only to them.** **Persetujuan** and **Tim saya** in Profil
   appear only for employees who have subordinates or pending approvals. **Kru Saya** appears only for
   employees an admin marked as mandor (`isMandor`). The old "Mode Mandor & Admin" screen was removed:
   project location and radius are set in the web panel.
   - In the owner's words, a **mandor** is specifically the person who manages informal workers (tukang,
     kenek, laden), not a supervisor of contractor staff. Keep "atasan" and "mandor" separate.
   - Kru Saya is the mandor's **private** crew attendance keeper, replacing the paper list. It is stored
     under the mandor's account (`users/{uid}/crew`, `users/{uid}/crewDays`), and it is **never** shown in
     the admin panel or readable by admins. Crew members have no accounts or face scans.
7. **No debugging, development or testing features, menus or buttons** in the app. (The panel's
   "emulator" badge only appears on localhost.)
8. **Maps use Google Maps** (`google_maps_flutter` in `lib/widgets/project_map.dart`, API key read from
   `android/local.properties` as `GOOGLE_MAPS_API_KEY` — gitignored; Google Maps JS API in `panel/lib/maps.js`
   with `GOOGLE_MAPS_API_KEY` in `panel/config.js`).
9. **Demo accounts**, all with password `demo123`, typed into the login screen's Email field; see
   `lib/data/demo_repository.dart`:
   - `DEMO`: employee;
   - `DEMO-ATASAN`: supervisor of `DEMO` and `DEMO-MANDOR`;
   - `DEMO-MANDOR`: mandor with a sample crew.

   They:
   - skip face registration (the attendance scan runs liveness only, no matching);
   - always have the project centre at the phone's current location;
   - keep all data strictly local (SharedPreferences), with no database connection. These rules apply to
     demo accounts only.
10. The login hero banner was intentionally redesigned slightly from the mockup (`_HeroBanner` in
    `login_screen.dart`).

## Architecture
- **Data model and flows:** `docs/DESIGN.md`. Security lives entirely in `firestore.rules`; every change
  there needs a test in `tests/rules/rules.test.js` (`npm test` runs it with the emulator; stop any other
  emulator on port 8080 first).
- **App:**
  - `lib/data/session.dart`: app state (ChangeNotifier via provider).
    - Stages: loading / signedOut / needsEmailVerification / needsInvite / blocked / needsFace / ready.
    - Handles device binding and face checks, the employee/projects/requests/approvals/team streams,
      location, connectivity and the offline event queue.
    - `nextAction` decides masuk / pindah / pulang.
  - `lib/data/repository.dart` defines the interface, with two implementations:
    - `firebase_repository.dart`: real accounts. Invite redemption is one batch; it also contains
      `emergencyEvent`.
    - `demo_repository.dart`: local-only.
  - `lib/models/models.dart` holds the documents. `lib/models/attendance.dart` holds the pure logic
    (lateness, night shifts, early leave / overtime, shifts and visits) and must match
    `panel/lib/attendance.js`.
  - Face:
    - `services/face_recognition.dart` & `services/face_liveness.dart` (`collab-face-recognition`): the
      `FaceRecognition` interface, real ML Kit liveness detection (`LivenessFaceRecognition`, `LivenessTracker`,
      `framingHint`), plus `PlaceholderFaceRecognition` (placeholder matching only). On `main` the full
      engine is `services/face_engine.dart` (ML Kit, MobileFaceNet TFLite, liveness tracker, threshold 0.62)
      and `services/face_camera.dart`.
  - Attendance events are immutable, with IDs made on the phone so an offline retry is safe.
  - Photos are compressed on the phone (`compressPhoto` in `leave_request_screen.dart`) into
    `requestPhotos`.
  - Screens (`lib/screens/`):
    - login (Google/email, register, forgotten password);
    - verify email (email accounts, before anything else; the rules require `email_verified`);
    - invite;
    - face enroll;
    - home;
    - face scan;
    - attendance success (offers overtime);
    - emergency;
    - leave request;
    - request status (cancel);
    - history + detail lists (Izin / Sakit / Telat / Lembur / Absen Darurat / Presensi Offline);
    - profile;
    - approvals;
    - review request;
    - team;
    - crew (Kru Saya: daily sheet, crew members, weekly recap; `models/crew.dart` holds the recap logic);
    - employment history.
- **Panel** (`panel/`): `app.js` handles auth, the company picker, live `onSnapshot` store and the hash
  router. Each view in `views/` has `mount` / `update` and gets its own container. Views:
  - overview, employees (with invite codes);
  - projects (Google Maps + Places/Geocoder search);
  - requests, recap (SheetJS export), company;
  - auth and onboarding.

  It talks to the emulators automatically on localhost.
- Employees can't read their supervisor's record, so the panel copies `supervisorName` onto the employee
  (and updates it when the supervisor is renamed).

## Known trade-offs agreed with the owner
- Reinstalling the app or changing phones loses the local face data. An admin must reset the face in the
  web panel before that employee can record again.
- A demo account can never be outside the radius, so Absen Darurat can't be tested with demo accounts.
- Only the contractor's own staff have accounts. Workers in mandor crews are only recorded by their mandor
  in Kru Saya, without accounts, face checks or admin visibility.
- Check-in times come from the phone clock (offline check-ins are allowed up to 14 days old); the server
  timestamp is stored alongside as `serverTime`.
