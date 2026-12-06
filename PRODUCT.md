# Product

<!-- impeccable:product-schema 1 -->

> Written from the repository and `CLAUDE.md` without an interview round. Lines marked *(inferred)* have
> not been confirmed by the owner.

## Platform

web

The product also ships a Flutter Android app; this record covers the web surfaces and the shared product truth.

## Users

- **Company admins / HRD at construction contractors:** run attendance, requests and monthly recaps from the web panel at a desk.
- **Contractor employees on site:** check in on the phone, often outdoors and away from an office.
- **Atasan (supervisors):** approve requests in the app.
- **Mandor:** manage informal workers (tukang, kenek, laden) and keep their crew attendance privately in Kru Saya.
- The landing page speaks equally to company admins and to employees who need the app (confirmed by the owner). Class reviewers also read it.

## Product Purpose

Multi-company, face-verified attendance for construction contractors. It replaces paper lists and unverifiable check-ins with records an admin can trust: who was on which site, when, and why not. It is a class project; the owner wants the workflow close to real practice.

## Positioning

Attendance built for people who move between sites: one check-in proves the face and the location, the same day can span several projects (masuk, pindah, pulang), it works with no signal, and it respects the difference between contractor staff and a mandor's informal crew.

## Operating Context

- Workers check in at project sites with patchy connectivity; offline check-ins queue on the phone (up to 14 days) and sync later.
- Project location and radius are set in the web panel; the app checks the geofence.
- Requests (izin, sakit, lembur, absen darurat) go to the atasan in the app; admins see them in the panel.
- Monthly recap exports to a spreadsheet.

## Capabilities and Constraints

- Anyone can create a company in the panel and becomes its owner; admins join by code; employees link by invite code.
- Face vectors are strongly encrypted (AES-256-GCM + secret-question PBKDF2 key wrapping) in Firestore and cached locally on-device, enabling seamless device switching, self-service face updates, and colleague-phone attendance (**Presensi Rekan**). Admin face reset and unlinking remain available in the panel.
- Kru Saya data is private to the mandor and is never visible to admins. Crew members have no accounts or face scans.
- Android app exists; iOS is not shipped. The landing page's "Unduh aplikasi" button downloads the release APK (arm64) from the public GitHub repo `daffaiyd/presentia-app`; it is not on the Play Store.
- Firebase Spark plan: no Cloud Functions or Storage.
- Pricing is undecided: make no pricing claim.

## Brand Commitments

- Name: Presentia (wordmark lowercase `presentia`). Mark: white scanner-frame corners and a centre dot on a teal rounded tile (`assets/branding/`).
- UI text is Indonesian. Plain, short, sentence case, no exclamation-mark marketing.
- The visual system is in `DESIGN.md`.
- The camera viewfinder shows only the live preview: no photo or illustration of a person inside it, even in depictions.
- Maps use Google Maps Platform (Maps SDK for Android in the app, Maps JavaScript API in the web panel).

## Evidence on Hand

- Real panel screenshots with sample data: `docs/screenshots/` (15 PNGs, 1440 wide at 2x). Sample people have one-word names and no employee codes; the sample company is PT Presentia.
- Live product: panel at `admin.presentia.my.id`. Landing domain `presentia.my.id`.
- No customers, testimonials, benchmarks, adoption numbers or certifications exist. Never invent them.

## Product Principles

1. Trust comes from clarity: every record says who, where, when and why.
2. Privacy is structural: face data stays on the phone, crew data stays with the mandor.
3. Field first: it has to work on a site, with gloves and bad signal.
4. Admin work happens at a desk, the worker's day does not change for the software.
