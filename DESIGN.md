---
name: Presentia
description: Face-verified site attendance for construction contractors — a calm field tool on the phone, a precise records desk in the browser.
colors:
  site-teal: "#0E6B63"
  site-teal-deep: "#0A524C"
  teal-wash: "#E2F0EE"
  teal-mist: "#F1F8F7"
  teal-rule: "#BFDCD8"
  teal-mid: "#4F978F"
  sage-paper: "#F6F8F7"
  surface: "#FFFFFF"
  border: "#E3E9E7"
  divider: "#EDF1F0"
  ink: "#13201E"
  ink-muted: "#66756F"
  ink-faint: "#9AA6A2"
  ochre: "#B26A12"
  ochre-wash: "#FEF4E4"
  ochre-rule: "#F4D8A6"
  ochre-bar: "#E2A93B"
  ochre-deep: "#6D4309"
  brick: "#C2412D"
  brick-deep: "#A33423"
  brick-wash: "#FDECEA"
  brick-rule: "#F5C6BF"
  gps-blue: "#2F6BE0"
  leave-blue: "#7DA2EA"
  disabled: "#E6EBE9"
  disabled-ink: "#A2ADA9"
typography:
  hero:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "30px"
    fontWeight: 700
    lineHeight: 1.2
    letterSpacing: "-0.6px"
  display:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "24px"
    fontWeight: 700
    lineHeight: 1.2
    letterSpacing: "-0.4px"
  headline:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "20px"
    fontWeight: 700
    lineHeight: 1.2
    letterSpacing: "-0.3px"
  title:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "16px"
    fontWeight: 700
    letterSpacing: "-0.2px"
  title-sm:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "14px"
    fontWeight: 600
  body:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "13.5px"
    fontWeight: 400
    lineHeight: 1.4
  label:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "12.5px"
    fontWeight: 600
  caption:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: 1.35
  micro:
    fontFamily: "Inter, system-ui, sans-serif"
    fontSize: "11px"
    fontWeight: 400
    lineHeight: 1.3
  code:
    fontFamily: "ui-monospace, SFMono-Regular, Menlo, Consolas, monospace"
    fontSize: "26px"
    fontWeight: 700
    lineHeight: 1
    letterSpacing: "3px"
rounded:
  data: "4px"
  tag: "6px"
  control: "9px"
  button: "10px"
  card: "12px"
  sheet: "18px"
  dialog: "16px"
  full: "999px"
spacing:
  xxs: "4px"
  xs: "6px"
  sm: "8px"
  md: "10px"
  lg: "12px"
  xl: "14px"
  2xl: "16px"
  3xl: "20px"
components:
  button-primary:
    backgroundColor: "{colors.site-teal}"
    textColor: "{colors.surface}"
    typography: "{typography.title-sm}"
    rounded: "{rounded.button}"
    height: "50px"
  button-primary-hover:
    backgroundColor: "{colors.site-teal-deep}"
  button-primary-disabled:
    backgroundColor: "{colors.disabled}"
    textColor: "{colors.disabled-ink}"
  button-secondary:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.site-teal}"
    rounded: "{rounded.button}"
    height: "50px"
  button-danger:
    backgroundColor: "{colors.brick-wash}"
    textColor: "{colors.brick}"
    rounded: "{rounded.button}"
    height: "50px"
  button-panel:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.control}"
    height: "36px"
    padding: "0 14px"
  button-panel-primary:
    backgroundColor: "{colors.site-teal}"
    textColor: "{colors.surface}"
    rounded: "{rounded.control}"
    height: "36px"
    padding: "0 14px"
  card:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.card}"
    padding: "14px"
  card-highlight:
    backgroundColor: "{colors.teal-mist}"
    rounded: "{rounded.card}"
    padding: "12px"
  input:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    typography: "{typography.body}"
    rounded: "{rounded.button}"
    padding: "14px 12px"
  pill-success:
    backgroundColor: "{colors.teal-wash}"
    textColor: "{colors.site-teal}"
    rounded: "{rounded.tag}"
    padding: "3.5px 8px"
  pill-warning:
    backgroundColor: "{colors.ochre-wash}"
    textColor: "{colors.ochre}"
    rounded: "{rounded.tag}"
    padding: "3.5px 8px"
  pill-danger:
    backgroundColor: "{colors.brick-wash}"
    textColor: "{colors.brick}"
    rounded: "{rounded.tag}"
    padding: "3.5px 8px"
  pill-neutral:
    backgroundColor: "{colors.divider}"
    textColor: "{colors.ink-muted}"
    rounded: "{rounded.tag}"
    padding: "3.5px 8px"
  banner-info:
    backgroundColor: "{colors.teal-mist}"
    textColor: "{colors.ink}"
    rounded: "{rounded.button}"
    padding: "12px"
  nav-item-active:
    backgroundColor: "{colors.teal-wash}"
    textColor: "{colors.site-teal}"
    rounded: "{rounded.control}"
    padding: "9px 10px"
---

# Design System: Presentia

## Overview

**Creative North Star: "The Site Clipboard"**

Presentia is the tool a site worker reaches for twice a day and an HR admin keeps open all morning. Like a good clipboard on a construction site, it is tidy, dependable and plain on purpose: one sheet, one pen colour, clear ticks and crosses. The mood is **calm, practical and trustworthy**. Trust comes from clarity, not from decoration: a worker should know in one glance whether they are inside the radius, whether today's attendance is complete and whether their request is still waiting.

The system has two densities sharing one palette and one typeface. The **mobile app** (Flutter) is sturdy and glove-friendly: full-width 50px buttons, cards with generous padding, one primary action pinned to the bottom of the screen. The **web panel** (`panel/`) is the records desk: the same teal, ink and status colours at a compact scale, with 36px controls, tables and dialogs for people working at a desk. Everything sits on a pale sage paper background with white cards and hairline borders. Depth is almost absent.

The user-facing language is Indonesian, and the interface reads like a well-run site office: short labels, sentence case, no exclamation-mark marketing. The camera viewfinder is the one place where the screen turns dark, because it shows the live camera and nothing else.

**Key Characteristics:**
- One accent (Site Teal) on a pale sage background; status colours (ochre, brick) only for state.
- Flat white cards with a 1px border; shadows only on overlays.
- Inter throughout, in a tight scale from 11px to 24px.
- Sturdy full-width buttons in the app; compact 36px controls in the panel.
- Labels sit above fields; text boxes are never prefilled with hints.

## Colors

A single dependable teal carries the brand; everything else is quiet sage-tinted neutrals plus two status colours borrowed from site signage: ochre for "attention" and brick for "stop".

### Primary
- **Site Teal** (#0E6B63): the brand and the only action colour. Primary buttons, the selected tab in the app's bottom bar, the active panel nav item, links, focused field borders, the "Hadir" and "Tepat waktu" states. Its presence means "this is what you do next" or "this is fine".
- **Deep Teal** (#0A524C): hover/pressed state of Site Teal in the panel. Never used as a fill on its own.
- **Teal Wash** (#E2F0EE): soft fill behind teal icons and avatars, success pills, selected chips, the active nav item.
- **Teal Mist** (#F1F8F7): the faintest teal: highlighted cards (e.g. a pending action), info banners, table header rows, hover rows in the panel.
- **Teal Rule** (#BFDCD8): borders that belong to a teal surface (highlighted cards, info banners, success badges, the dashed invite-code box).
- **Teal Mid** (#4F978F): a data shade only. The secondary teal segment in charts (e.g. "sudah pulang" in the Ringkasan attendance bar), dark enough for 3:1 against white.

### Secondary
- **Ochre** (#B26A12): warnings and waiting states. "Menunggu", "Telat", "Di luar radius", the approvals count badge. Text and icons only.
- **Ochre Wash** (#FEF4E4) / **Ochre Rule** (#F4D8A6): fill and border of warning pills and banners.
- **Ochre Bar** (#E2A93B): chart bars for warning quantities in the history chart and the "izin/sakit" segment of the Ringkasan bar.
- **Deep Ochre** (#6D4309): ochre text that must pass 4.5:1 on Ochre Wash, such as small counts and warning notice text.

### Tertiary
- **Brick** (#C2412D): errors, rejections, destructive actions (Keluar, Nonaktifkan, Tidak hadir). Text, icons and solid destructive buttons.
- **Deep Brick** (#A33423): small brick text on Brick Wash (alert strip labels), where Brick alone falls just under 4.5:1.
- **Brick Wash** (#FDECEA) / **Brick Rule** (#F5C6BF): fill and border of error banners, alert strips, danger pills and soft destructive buttons.
- **GPS Blue** (#2F6BE0): reserved for the worker's own position dot on the map and the "Kode terkirim" badge. It never marks an action.
- **Leave Blue** (#7DA2EA): a data shade only, for approved izin/sakit days in charts (Rekap heatmap and daily trend). It matches the blue izin/sakit badges.

### Neutral
- **Sage Paper** (#F6F8F7): the app and panel background, and the bottom action area in the app.
- **Surface** (#FFFFFF): cards, sheets, dialogs, inputs, the panel sidebar.
- **Border** (#E3E9E7): the 1px outline of cards, inputs, secondary buttons and the bottom bar.
- **Divider** (#EDF1F0): lines inside a card, neutral pill fill, empty-state icon fill.
- **Ink** (#13201E): primary text, snackbars and toasts (inverted).
- **Muted Ink** (#66756F): secondary text, captions, inactive nav items.
- **Faint Ink** (#9AA6A2): tertiary text, help text under fields, inactive icons.
- **Disabled** (#E6EBE9) / **Disabled Ink** (#A2ADA9): disabled buttons.

### Named Rules
**The One Pen Rule.** Site Teal is the only colour that means "act". Ochre and brick describe state; they never become a primary button colour, except the solid brick button for a confirmed destructive action in a panel dialog.

**The Wash-Rule-Ink Triad.** Every status colour comes as a set: a wash for the fill, a rule for the border and the full colour for text and icon. Never put full-strength status colour behind text. Small text on a wash uses the deep variant (Deep Ochre, Deep Brick) so it passes 4.5:1.

**The Severity Ladder.** On operational screens, brick means "this blocks attendance", ochre means "this needs someone to act", and a neutral Muted Ink icon means "worth knowing". Every coloured cue also carries a word or a number, so colour is never the only signal.

## Typography

**Display Font:** Inter (with system-ui, sans-serif)
**Body Font:** Inter (with system-ui, sans-serif)
**Label/Mono Font:** ui-monospace (invite codes only)

**Character:** One workmanlike grotesque at four weights (400, 500, 600, 700), bundled with both the app and the panel so the two always match. Headings tighten their letter-spacing slightly; everything else is set plainly.

### Hierarchy
- **Hero** (700, 30px, 1.2, −0.6px): only the panel sign-in hero headline on desktop (Display size on phones). Nowhere else.
- **Display** (700, 24px, 1.2, −0.4px): the screen greeting on Beranda and top-level titles in the app ("Profil", "Riwayat").
- **Headline** (700, 20px, 1.2, −0.3px): section heroes in the app, page titles in the panel (h1 at 20px).
- **Title** (700, 16px, −0.2px): sheet and dialog titles, the app's screen header (17px).
- **Title Small** (600, 14px): card titles, list item names, button labels (14.5px in the app).
- **Body** (400, 13.5px, 1.4–1.45): running text in both surfaces.
- **Label** (600, 12.5px): field labels above inputs, key–value values, panel form labels.
- **Caption** (400, 12px, 1.35, Muted Ink): supporting lines under titles, metadata.
- **Micro** (400, 11px, 1.3, Faint Ink): timestamps, footnotes, legends. Section kickers use it at 700 with +0.6px tracking in uppercase ("SEBAGAI ATASAN"); panel table headers use 11px 600 uppercase with +0.4px.
- **Code** (700, 26px monospace, +3px tracking): the invite code box only.

### Named Rules
**The Label-Above Rule.** Every text field has its label as separate text above it. No hint text, placeholder, floating label or prefilled example inside any text box, in the app or the panel. Edit forms may show the current saved value.

**The Tabular Count Rule.** Numbers in panel tables are right-aligned with tabular figures, so columns of hours and days line up.

## Layout

**App (portrait phone, locked):** a single column with 16px side gutters (20px on sign-in and invite screens). Screens are vertical stacks of cards separated by 8–12px; content inside cards uses a 4/6/8/10/12/14px rhythm. Each screen has a header row (back or close icon, title, optional subtitle) and, for task screens, a **bottom action area** on Sage Paper holding one or two full-width buttons, 10px apart. The main shell has a 62px white bottom bar with four items (Beranda, Scan, Riwayat, Profil); the active item gets a 48×34 Teal Wash capsule.

**Panel (desktop first):** a 236px white sidebar beside a content column capped at 1240px with 22–28px padding. Page heads put the title left and actions right. Grids use `minmax(0, 1fr)` columns (4-up stats, 2-up cards) with 14px gaps. Forms use a two-column grid, with full-width rows for checklists.

**Responsive (panel):** at ≤1000px the 4-up stats become 2-up; at ≤820px the sidebar becomes a top bar with a horizontally scrolling menu and the sign-in hero stacks above the form; at ≤560px every grid and form becomes one column and key–value lists stack.

## Elevation & Depth

The system is **flat by default**. Surfaces are separated by tone (Sage Paper behind white) and a 1px Border, not by shadow. App buttons and cards have zero elevation. The panel gives cards a barely-there 1px ambient shadow, which reads as paper resting on a desk rather than as lift. Real shadows appear only on things that float above the page: dialogs, toasts and map controls.

### Shadow Vocabulary
- **Paper rest** (`box-shadow: 0 1px 2px rgba(19, 32, 30, .04)`): panel cards and the active segmented tab.
- **Dialog** (`box-shadow: 0 20px 60px rgba(0, 0, 0, .18)`, backdrop `rgba(19, 32, 30, .45)`): panel dialogs.
- **Toast** (`box-shadow: 0 8px 24px rgba(0, 0, 0, .2)`): panel toasts.
- **Marker lift** (`box-shadow: 0 2px 6px rgba(0, 0, 0, .2)`): the project marker and map buttons on the map.

### Named Rules
**The Flat-Clipboard Rule.** If it sits on the page, it gets a border, not a shadow. Only overlays that cover the page may cast one.

## Shapes

Soft, consistent rectangles, never pills for containers and never sharp corners. Radii step up with size: 4px for data marks (chart bar ends, heatmap cells), 6px for tags and pills, 9px for panel controls and nav items, 10px for app buttons, inputs and banners, 12px for cards, 16px for panel dialogs and 18px for the top corners of app bottom sheets. Avatars and icon boxes use a proportional radius (about 30% of their size), so they read as rounded squares, matching the brand mark. Full circles are reserved for the GPS position dot, status dots and the faint geofence rings in the sign-in hero.

Borders are always 1px solid, except the dashed Teal Rule around the invite code, which signals "something to copy".

## Components

### Buttons
Sturdy and glove-friendly in the app, compact and quiet in the panel.
- **Shape:** gently rounded rectangles (10px in the app, 9px in the panel).
- **Primary (app):** full width, 50px tall, Site Teal fill, white 14.5px semibold label with an optional 18px leading icon. While loading, the label is replaced by a white 20px spinner.
- **Secondary (app):** same size, white fill, 1px Border, Site Teal label. Destructive variant: Brick Wash fill, Brick Rule border, Brick label (used for Keluar).
- **Disabled:** Disabled fill with Disabled Ink label, never a faded teal.
- **Panel:** 36px tall, 0 14px padding, white with Border by default; primary is Site Teal fill and turns Deep Teal on hover; default buttons turn Teal Mist on hover; small is 30px; danger is Brick text on Brick Rule.

### Chips
- **Style (Pill):** 6px radius, 3.5px × 8px padding, 11px semibold text, optional 12px icon, no border in the app. Tones: success (Teal Wash/Site Teal), warning (Ochre Wash/Ochre), danger (Brick Wash/Brick), neutral (Divider/Muted Ink), info (Teal Mist/Site Teal).
- **Panel badges:** the same tones with a 1px rule border in the matching colour.
- **Choice chips (app):** white with Border when off; Teal Wash fill, Teal Rule border and Site Teal label when selected; no checkmark. Panel check-pills follow the same pattern.

### Cards / Containers
- **Corner Style:** 12px.
- **Background:** Surface; highlighted cards (a pending action or a primary link) use Teal Mist with a Teal Rule border.
- **Shadow Strategy:** none in the app; Paper rest in the panel (see Elevation & Depth).
- **Border:** 1px Border.
- **Internal Padding:** 14px by default, 12px for list-like cards.

### Inputs / Fields
- **Style:** white fill, 1px Border, 10px radius in the app (14px vertical × 12px horizontal padding); 38px tall with 9px radius in the panel.
- **Focus:** the border turns Site Teal (1.4px in the app); the panel adds a 3px Teal Wash focus ring.
- **Error:** Brick border with the error text below the field; form-level errors appear as a Brick Wash banner.
- **Labels:** always above (see The Label-Above Rule); help text sits below in Micro, Faint Ink.

### Navigation
- **App:** 62px white bottom bar with a top Border; four equal items; the active item is a filled icon in Site Teal on a 48×34 Teal Wash capsule; inactive icons are Faint Ink. The middle "Scan" item starts attendance instead of switching tabs. An Ochre count badge marks pending approvals on Profil.
- **Panel:** vertical list in the white sidebar; items are 9px-radius rows, Muted Ink at rest, Teal Mist on hover, Teal Wash with Site Teal semibold text when active; counts are Ochre pills pushed to the right.

### Info Banner
A 10px-radius strip with a 17px icon on the left and a caption-size message: info uses Teal Mist/Teal Rule with Ink text; warning and danger use the status triad with coloured text. It can carry one underlined text action below the message. It is the standard way to explain a blocked state (no GPS, outside the radius, offline).

### Viewfinder (signature)
The face-scan frame is the only dark surface: a 3:3.6 rounded rectangle (14px) showing **only the live camera preview**, with white corner brackets and a faint guide oval drawn on top, a "Kamera depan" chip top-left and the current liveness instruction in a white chip at the bottom. On success the brackets turn mint (#39D3B4). Nothing else, no photo, illustration or silhouette of a person, ever appears inside it.

### Charts (Rekap)
Hand-drawn HTML charts, no chart library. One status palette everywhere: Site Teal = on time, Ochre Bar = late, Leave Blue = izin/sakit, Brick = absent, Divider = day off, an outlined empty cell = not yet happened.
- **Scorecard tiles:** label, a 24px semibold value in proportional figures, a context line only when it adds something the value can't say (e.g. "256/270 hari"), and, pinned to the tile's bottom so tiles align, a change versus the named previous month (arrow plus words; teal when the change is good, Deep Brick when bad, muted when equal or with no data).
- **Heatmap:** employee × day squares with 4px corners and a 3px gap; names stick to the left when it scrolls; hovering shows times and sites, and clicking a name opens the daily detail.
- **Bars and columns:** at most 24px thick (18px for stacked daily columns), 4px rounded data end and square at the baseline, 2px surface gaps between stacked segments, value printed at the tip of horizontal bars.
- **Axes and grid:** hairline, solid, Divider or Border colour; one y-axis only.
- **Every chart has a legend for two or more series, a hover tooltip, and the per-employee table below as its table view.**
- **Ledger table (Rincian per karyawan):** names are sticky row headers; attendance is a 6px meter (teal ≥ 95%, ochre ≥ 85%, brick below) with the % and days always written; problems appear as wash-rule-ink chips only when they exist, so a clean row reads "Tanpa catatan"; empty values are a faint dash; sortable headers show an arrow and set `aria-sort`. There is no totals row; the scorecard above carries the month's totals.
- **Motion:** one moment only. Cards cross-fade and morph with the View Transitions API when the month or site changes; nothing animates under reduced motion.

### Project Map (signature)
Maps use CARTO Voyager raster tiles with the OpenStreetMap and CARTO attribution always visible. The project is a Site Teal rounded-square marker with a white "Radius N m" tag, inside a translucent teal geofence circle; the worker is a GPS Blue dot with a white ring. Map controls are 32px white rounded squares with a small lift.

### Landing page (`landing/`)
The public page is the third density: same palette, Inter and component shapes, at persuasion scale. The type ramp above covers the app and panel; the landing page adds a display tier.
- **Display tier:** h1 34–76px, section h2 30–46px, the privacy statement 34–72px, all 700 with −.03 to −.035em tracking. Body is 17px at 1.55.
- **Hero:** a classic left-right layout. The pitch, two equal doors ("Buka panel admin", "Unduh aplikasi"), a "Cara mulai pakai Presentia" disclosure with three steps each for admins and employees sit left; a 330px HTML phone showing the app's real Beranda cards sits right. The phone steps through Masuk, Pindah and Pulang by itself while it is on screen; before each step it opens the Scan Wajah screen (blink, head turn, corners turning mint on "Wajah cocok"). Its viewfinder stays an empty dark frame with the guide oval, never a person.
- **Feature rows:** copy beside one visual, alternating sides: a flat 2D site illustration (inline SVG, nothing inside the phone's scan frame but the brand mark), a ledger card, Kru Saya. Panel screenshots run off the right edge.
- **Teal field:** the privacy section is the only drenched Site Teal region. The brand's scanner corners frame the statement, with the mark's heavy stroke and round caps.
- **Sample data:** anything synthetic carries "Contoh data". Sample people use one-word names with no employee codes, the sample company is PT Presentia, and the page makes no customer, number or pricing claims.

## Do's and Don'ts

### Do:
- **Do** use Site Teal (#0E6B63) as the only action colour, and keep one primary button per screen, pinned to the bottom action area in the app.
- **Do** separate surfaces with Sage Paper behind white cards and a 1px Border (#E3E9E7).
- **Do** express every state with its wash, rule and ink triad (e.g. Ochre Wash #FEF4E4, Ochre Rule #F4D8A6, Ochre #B26A12).
- **Do** put field labels above inputs as separate text, and keep text boxes empty until the user types.
- **Do** keep app tap targets at least 48px, with full-width 50px buttons for primary actions.
- **Do** use Inter for everything except the monospace invite code.
- **Do** keep the CARTO + OpenStreetMap attribution visible on every map.

### Don't:
- **Don't** add hint text, placeholders, floating labels or prefilled examples to any text box, in the app or the panel.
- **Don't** put anything inside the camera viewfinder except the live preview and its frame: no worker photo, illustration or vector of a person.
- **Don't** add record, capture or start buttons to face registration; it runs automatically.
- **Don't** add shadows to cards or buttons that sit on the page; only dialogs, toasts and map controls cast shadows.
- **Don't** use ochre or brick as a primary button fill, or GPS Blue for anything except the worker's position.
- **Don't** introduce a second typeface, a dark theme, gradients on controls or decorative illustration on working screens.
- **Don't** show supervisor or mandor features (Persetujuan, Tim saya, Kru Saya) to employees who aren't supervisors or mandors.
- **Don't** add debug, test or developer controls to the app; the panel's "emulator" badge appears only on localhost.
