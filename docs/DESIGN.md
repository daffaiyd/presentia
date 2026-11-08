# Presentia — multi-company design

Presentia is a face-verified attendance app that any construction contractor can use. A contractor's
**admins** (HR or site administration) run the company in a **web panel**. **Employees** use the
**mobile app**: they check in and out with face verification and GPS, and send leave, sick, emergency
and overtime requests to their **supervisor**, who approves them in the app.

Only the contractor's own staff have accounts. Informal daily workers (tukang, kenek, laden) are hired
and paid by a **mandor**. They don't use the app; their mandor records their attendance in **Kru Saya**, a
private daily sheet in the mandor's own app that replaces the paper list (see *Mandor crews* below).

Two words that are easy to mix up:
- **Supervisor** (*atasan*): an employee other employees report to. Approves their requests.
- **Mandor**: an employee who runs a crew of informal workers. Ticked by an admin in the panel.

One person can be both.

Everything runs on Firebase's free Spark plan: Authentication, Cloud Firestore and Hosting. There are no
Cloud Functions and no Storage. Security is enforced by Firestore rules (`firestore.rules`), which are
covered by emulator tests (`tests/rules`).

## Roles

| Role | Where | Can |
|---|---|---|
| **Owner** | Web panel | Everything an admin can, plus add and remove admins. Whoever creates the company becomes its owner. |
| **Admin** | Web panel | Manage the company profile, projects, employees, invite codes, device and face resets, all requests and the attendance recap. |
| **Employee** | Mobile app | Check in and out, send requests, and see their own history, including history from past employers. |
| **Supervisor** | Mobile app | An employee who is another employee's `supervisorId`. Approves their requests and sees their team's attendance today. |
| **Mandor** | Mobile app | An employee with `isMandor: true`. Keeps their crew's daily attendance in Kru Saya. |

A person can be an admin of **several companies**, but an employee of **one company at a time**.

## Accounts and invites

1. Everybody signs up with **Google or email + password**: admins in the web panel, employees in the app.
   A new account is blank. An email account must open the link in its **verification email** first: until
   then the app and panel show only a verification screen (resend, check, sign out), and the rules refuse
   every read and write (`signedIn()` requires `email_verified`). Google accounts are always verified. The
   `users/{uid}` document is created only after verification.
2. The admin creates an **employee record** and an **invite code** for it, then sends the code to the
   employee directly (for example over WhatsApp).
3. The employee signs in to the app, enters the code, and their account is linked to that record
   immediately. Linking binds the current phone to the employment (**device binding**).
4. Face registration then runs automatically, if this phone has no face data for the account yet.

Admins are added the same way: the owner creates an **admin invite**, and the new admin redeems it in the
web panel.

Invite codes:
- 8 characters from `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (no 0/O/1/I/L);
- single use, expiring after 7 days (the admin can revoke them or make a new one);
- can be fetched only by their exact value, never listed by employees.

An employee record is **not permanently tied** to an account. The admin can **unlink** it (resignation,
or the wrong person linked). The person keeps their account and can still see the attendance history
from that employment.

## Data model (Firestore)

```
users/{uid}                                   the person (owner: uid)
  name, email, createdAt
  employment: { companyId, employeeId, companyName } | null      active employment
users/{uid}/employments/{companyId_employeeId}                    employment history for the person
  companyId, companyName, employeeId, employeeNo, position, linkedAt, endedAt | null
users/{uid}/crew/{workerId}                   a mandor's crew member (owner only; admins can't read it)
  name, role ('Tukang', 'Kenek', 'Laden', …), phone, active, createdAt, updatedAt
users/{uid}/crewDays/{yyyy-MM-dd}             a mandor's daily crew sheet (owner only)
  date, companyId, companyName, projectId, projectName, updatedAt
  entries: { workerId: { name, role, status: 'hadir' | 'setengah' | 'absen', overtimeHours, note } }

companies/{cid}
  name, address, phone, email, createdBy, createdAt
  overtimeThreshold        minutes after scheduleEnd that count as overtime (default 30)
companies/{cid}/admins/{uid}
  uid, role: 'owner' | 'admin', name, email, addedAt, invite (code used, for admins)
companies/{cid}/projects/{pid}
  name, type: 'proyek' | 'kantor', clientName, address, lat, lng, radius (20–1000 m),
  status: 'aktif' | 'selesai', startDate, endDate ('yyyy-MM-dd' or ''), createdAt, updatedAt
companies/{cid}/employees/{eid}
  employeeNo, name, phone, email, position
  supervisorId: eid | null       who approves this employee's requests
  supervisorName                 copied by the panel (employees can't read their supervisor's record)
  projectIds: [pid]              where they may check in
  policy: 'onsite' | 'flexible' | 'none'
  scheduleStart, scheduleEnd ('HH:mm'; end < start means an overnight shift), workDays [1..7] (Mon = 1)
  status: 'aktif' | 'nonaktif'
  isMandor                       runs a crew of informal workers (shows Kru Saya in the app)
  uid | null, linkedEmail, linkedAt, linkedVia (invite code)
  deviceId | null, deviceBoundAt, faceRegistered, faceRegisteredAt
  createdAt, updatedAt
companies/{cid}/attendance/{eventId}          immutable attendance events
  employeeId, uid, date ('yyyy-MM-dd' of the shift start), month ('yyyy-MM')
  kind: 'masuk' | 'pindah' | 'pulang', projectId | null, projectName
  time (device time), serverTime, lat, lng, accuracy, distance | null, inRadius
  source: 'normal' | 'offline' | 'darurat' | 'manual', deviceId, requestId | null
  lateMinutes (first masuk), earlyMinutes / overtimeMinutes (pulang)
companies/{cid}/requests/{rid}
  type: 'izin' | 'sakit' | 'darurat' | 'lembur', category ('keluarga' | 'tugas_luar' | 'lainnya' for izin)
  employeeId, uid, employeeName, employeeNo, position
  approverId: eid | null (null → company admins), approverName
  projectId, projectName, startDate, endDate ('yyyy-MM-dd'), reason, hasPhoto, photoName
  status: 'menunggu' | 'disetujui' | 'ditolak' | 'dibatalkan'
  createdAt, reviewedBy (uid), reviewedByName, reviewedAt, reviewNote
  darurat: attendanceKind, eventTime, eventDate, lat, lng, accuracy, distance, radius, projectLat, projectLng,
           lateMinutes, earlyMinutes, overtimeMinutes (computed by the app when sent)
  lembur: date, overtimeMinutes, scheduleEnd, checkoutTime
companies/{cid}/requestPhotos/{rid}           attachment, kept apart so request lists stay light
  uid, name, data (base64 JPEG, ≤ 350 KB)
invites/{code}
  companyId, companyName, type: 'employee' | 'admin', employeeId, employeeName
  createdBy, createdAt, expiresAt, usedBy | null, usedAt | null
```

Root collections from the first version (`loginIndex`, `projects`, `attendance`, `requests`) and its
user documents are no longer used; the rules deny access to them.

## Attendance

Attendance is a list of **events**, never edited. A day (or overnight shift) is rebuilt from its events:

```
masuk @ Proyek A ──► pindah @ Proyek B ──► pulang
```

- **Masuk** (first check-in of the shift) needs a face scan and, for `onsite` employees, being inside
  the radius of one of their assigned projects. The shift's `lateMinutes` is measured here.
- **Pindah** checks out of the current project and into another assigned project in one step, also
  with a face scan and the radius check.
- **Pulang** ends the shift. If it is more than `overtimeThreshold` minutes after `scheduleEnd`, the app
  offers to send an **overtime request** (`lembur`) to the supervisor. Only approved overtime appears in
  the recap.
- **Policies:**
  - `onsite` (the default): inside an assigned project's radius.
  - `flexible`: anywhere; GPS is still recorded.
  - `none`: attendance isn't required, but requests can still be sent.

  Head-office staff are `onsite` at a project of type `kantor`. Shift workers get an overnight
  schedule.
- **Offline**: an event that can't be saved is queued on the phone with `source: 'offline'` and
  uploaded later under the same event ID, so a retry never creates duplicates.
- **Emergency attendance** (outside every radius) is a `darurat` request. When the supervisor (or an
  admin) approves it, an event with `source: 'darurat'` is written at the time of the request.

## Requests and approvals

- Requests go to the employee's `supervisorId` at the time they are sent. With no supervisor (the top of
  the chain in the app, a new employee, or a supervisor who has left), `approverId` is null and the
  request goes to the company's admins in the web panel.
- One approval step. Admins see every request and can approve, reject or cancel any of them, for
  example to override a decision. Employees can cancel their own pending requests.
- Nobody approves their own request.
- Photo attachments are compressed on the phone (≤ 1280 px, JPEG) and stored in `requestPhotos`.

## Mandor crews (Kru Saya)

On Indonesian sites the mandor usually recruits and pays the tukang, kenek and laden, often weekly, and
keeps their attendance on a paper list. Kru Saya puts that list in the mandor's app:

- An admin ticks **Mandor** on the employee in the panel. Only those employees see Kru Saya: a card on
  Beranda and a link in Profil. The mandor still does their own face-verified attendance.
- **Crew list:** name, role and an optional phone number. Crew members have no account, no app and no
  face scan. A member who leaves is made inactive, so old recaps stay intact.
- **Daily sheet:** each member is marked Hadir, ½ hari or Tidak hadir, with optional overtime hours and a
  note. Earlier days can be corrected. The sheet records the project from the mandor's current check-in.
- **Weekly recap** (Monday–Sunday): days worked and overtime per member, which is what the mandor pays
  on. It can be copied as a text message for WhatsApp.
- **Private:** the data lives under the mandor's account (`users/{uid}/crew…`). Company admins can't read
  it (enforced by the rules), and it is not shown in the panel. It stays with the mandor if they move to
  another contractor.
- Works offline: writes go to Firestore's local cache and sync when there is a connection.

## Device binding and face data

- Linking an employment binds the phone (`deviceId`). Check-ins from another phone are refused by the
  rules. The app has no unbind; an admin resets the device in the web panel.
- Face vectors stay on the phone (encrypted secure storage), keyed by the account. The employee record
  only says whether a face is registered. If an admin resets the face, the employee records it again on
  their next sign-in.

## Web panel (`panel/`, Firebase Hosting)

A static single-page app using the Firebase JS SDK. There is no server and no service-account key.

- Sign in with Google or email (email accounts verify their address first); create a company or redeem an admin invite; switch between companies.
- **Ringkasan** (overview):
  - **Kehadiran hari ini:** a one-line summary, who is at each site right now, and one list each for
    "belum hadir" and "sudah pulang".
  - **Perlu tindakan:** requests waiting for an admin, then data gaps (not linked, no site, no
    supervisor) that link to the filtered employee list (`#/karyawan?tampil=…`).
  - The setup checklist shows only while the company has no projects or no employees.
- **Karyawan** (employees): create, edit, deactivate, mark as mandor; invite codes (copy or WhatsApp);
  unlink; reset device or face.
- **Proyek** (projects): create and edit with a map, radius and type; assign employees.
- **Pengajuan** (requests): every request, with approve, reject and cancel.
- **Rekap** (recap): for the chosen month and site,
  - **Scorecard:** attendance rate, on-time rate, average check-in time (and offset from schedule),
    average hours per shift, approved overtime and shifts without check-out, each compared with the
    previous month;
  - **Charts:** an employee × day heatmap, the daily attendance trend, the check-in time distribution
    around each person's start time, hours per site, and the five people most often late;
  - **Table (Rincian per karyawan):** one row per employee with an attendance meter (% and days),
    only the problems that exist as chips (absent, missing check-out, late, early leave), requests and
    approved overtime; sortable by any column. Clicking a name opens the per-day
    detail; the Excel export keeps every individual count.
  All of it is computed in the browser from the month's attendance events (plus the previous month for
  the comparison); nothing extra is stored.
- **Perusahaan** (company): the profile and settings; admins and admin invites (owner only).

## Testing

- **Rules:** `cd tests/rules && npm install && npm test` runs 29 emulator tests covering every path above.
- **App logic:** `flutter test` checks lateness, night shifts, early leave, overtime, the shift and visit
  builder, request date handling, and the Kru Saya weekly recap.
- **Panel against the emulators:** `firebase emulators:start --only auth,firestore,hosting --project demo-presentia`,
  then open http://localhost:5000. On localhost the panel connects to the emulators automatically.

## Mobile app

- Sign in or register (Google or email), with forgotten-password email. Entering `DEMO`,
  `DEMO-ATASAN` or `DEMO-MANDOR` as the email opens the local demo accounts.
- Without an active employment the app asks for an invite code.
- Beranda (home): assigned projects with distance; the attendance button switches between Masuk, Pindah
  and Pulang; Ajukan Izin and Absen Darurat.
- Riwayat (history): the month chart and summaries (Izin, Sakit, Telat, Absen Darurat, Lembur,
  Presensi Offline).
- Profil (profile): personal and employment details, **Persetujuan** (approvals) and **Tim saya** (my
  team) for supervisors, **Kru Saya** for mandors, past employments with their history, and sign out.
