// Ringkasan hari ini: siapa yang ada di lokasi sekarang, siapa yang belum hadir, dan apa yang perlu ditindaklanjuti admin.
import { db, collection, query, where, onSnapshot } from '../lib/firebase.js';
import { $, esc, initials, dateKey, fmtDateLong, fmtTime, isoWeekday, toDate } from '../lib/ui.js';
import { shiftsByEmployee, covers } from '../lib/attendance.js';
import { store, employeeById } from '../app.js';
import { openRequest, typeLabel, requestWhen } from './requests.js';
import { openDetail } from './employees.js';

let root;
let unsub = null;
let today = [];
let todayKey = '';

const CHECK = '<svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 6 9 17l-5-5"/></svg>';
const MAX_REQS = 5;

// Ikon garis (24px, stroke 1.8) sejalan dengan ikon menu samping.
const svg = (d) => `<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const ICON = {
  proyek: svg('<path d="M3 21h18M5 21V9l7-5 7 5v12M9 21v-6h6v6"/>'),
  kantor: svg('<rect x="4" y="3" width="16" height="18" rx="2"/><path d="M9 7h1M14 7h1M9 11h1M14 11h1M9 15h1M14 15h1"/>'),
  link: svg('<path d="M10 14a4 4 0 0 0 5.66 0l3-3a4 4 0 0 0-5.66-5.66l-1 1"/><path d="M14 10a4 4 0 0 0-5.66 0l-3 3a4 4 0 0 0 5.66 5.66l1-1"/>'),
  pin: svg('<path d="M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/>'),
  user: svg('<circle cx="12" cy="8" r="4"/><path d="M4 21c1.5-4 4.5-6 8-6s6.5 2 8 6"/>'),
  flag: svg('<path d="M12 3 4 7v6c0 5 3.5 7.5 8 9 4.5-1.5 8-4 8-9V7l-8-4Z"/><path d="M12 8v4M12 16h.01"/>'),
  clear: svg('<circle cx="12" cy="12" r="9"/><path d="m8 12 3 3 5-6"/>'),
};

/** Batang komposisi kehadiran; setiap segmen juga tertulis di legendanya, jadi warna bukan satu-satunya penanda. */
const mixBar = (segs) => {
  const total = segs.reduce((a, s) => a + s.n, 0);
  if (!total) return '';
  return `<div class="ov-bar" role="img" aria-label="${esc(segs.filter((s) => s.n).map((s) => `${s.n} ${s.label}`).join(', '))}">${segs
    .filter((s) => s.n).map((s) => `<span class="ov-seg ${s.cls}" style="flex-grow:${s.n}"></span>`).join('')}</div>
    <ul class="ov-legend">${segs.filter((s) => s.n).map((s) => `<li><span class="ov-key ${s.cls}"></span><b class="num">${s.n}</b> ${esc(s.label)}</li>`).join('')}</ul>`;
};

/** Nama-nama yang bisa diklik untuk membuka detail karyawan, dipisah koma. */
const names = (list, extra = () => '') => list
  .map((e) => `<button type="button" class="ov-name" data-emp="${esc(e.id)}">${esc(e.name)}</button>${extra(e)}`)
  .join(', ');

const view = {
  mount(el) {
    root = el;
    todayKey = dateKey(new Date());
    el.innerHTML = `
      <div class="page-head"><div class="titles"><h1>Ringkasan</h1><div class="sub">${esc(fmtDateLong(new Date()))}</div></div></div>
      <div id="setup"></div>
      <div class="ov-grid">
        <section class="card" aria-labelledby="ovAtt">
          <div class="card-head"><h3 id="ovAtt">Kehadiran hari ini</h3><span class="ov-live tiny">diperbarui langsung</span></div>
          <div id="summary"></div>
          <div id="byProject"></div>
          <div id="away"></div>
        </section>
        <section class="card" aria-labelledby="ovTodo">
          <div class="card-head"><h3 id="ovTodo">Perlu tindakan</h3><span id="todoCount"></span></div>
          <div id="todo"></div>
        </section>
      </div>`;
    el.addEventListener('click', (e) => {
      const r = e.target.closest('[data-req]');
      if (r) return openRequest(r.dataset.req);
      const emp = e.target.closest('[data-emp]');
      if (emp) openDetail(emp.dataset.emp);
    });
    if (unsub) unsub();
    unsub = onSnapshot(query(collection(db, `companies/${store.cid}/attendance`), where('date', '==', todayKey)), (s) => {
      if (!root.isConnected) { unsub(); unsub = null; return; }
      today = s.docs.map((d) => ({ id: d.id, ...d.data() }));
      view.update();
    });
  },

  update() {
    if (!root || !root.isConnected) return;
    const active = store.employees.filter((e) => e.status === 'aktif');
    const shifts = shiftsByEmployee(today);
    const shiftOf = (e) => (shifts.get(e.id) || [])[0];
    const now = new Date();
    const onLeave = (e) => store.requests.some((r) => r.employeeId === e.id && r.status === 'disetujui' && (r.type === 'izin' || r.type === 'sakit') && covers(r, todayKey));
    const scheduled = active.filter((e) => e.policy !== 'none' && (e.workDays || []).includes(isoWeekday(now)));
    const leave = scheduled.filter(onLeave);
    const expected = scheduled.filter((e) => !onLeave(e));
    const here = active.filter((e) => { const s = shiftOf(e); return s && !s.pulang; });
    const gone = active.filter((e) => shiftOf(e)?.pulang);
    const absent = expected.filter((e) => !shiftOf(e));
    const presentCount = here.length + gone.length;

    // Panduan hanya untuk perusahaan yang benar-benar baru; sesudahnya kekurangan data muncul di "Perlu tindakan".
    const fresh = !store.projects.length || !store.employees.length;
    const steps = [
      [store.projects.length > 0, 'Tambahkan proyek atau kantor beserta titik dan radiusnya', '#/proyek'],
      [store.employees.length > 0, 'Tambahkan karyawan dan tugaskan ke lokasinya', '#/karyawan'],
      [store.employees.some((e) => e.uid), 'Kirim kode undangan agar karyawan menautkan aplikasinya', '#/karyawan'],
    ];
    $('#setup').innerHTML = !fresh ? '' : `<div class="card pad ov-setup">
      <h3>Mulai memakai Presentia</h3>
      <ol class="ov-steps">${steps.map(([done, text, href], i) => `
        <li class="${done ? 'done' : ''}"><span class="ov-step">${done ? CHECK : i + 1}</span><a href="${href}">${esc(text)}</a></li>`).join('')}</ol>
    </div>`;

    // Ringkasan: satu kalimat dan satu batang komposisi, bukan deretan kartu angka.
    $('#summary').innerHTML = !expected.length && !presentCount
      ? '<div class="ov-summary muted">Tidak ada karyawan yang dijadwalkan hari ini.</div>'
      : `<div class="ov-summary">
          <p><b class="num">${presentCount}</b> dari <b class="num">${expected.length}</b> karyawan terjadwal sudah hadir${absent.length ? `, <b class="num ov-absent">${absent.length}</b> belum` : ''}.</p>
          ${mixBar([
            { n: here.length, label: 'di lokasi', cls: 'is-here' },
            { n: gone.length, label: 'sudah pulang', cls: 'is-gone' },
            { n: leave.length, label: 'izin/sakit', cls: 'is-leave' },
            { n: absent.length, label: 'belum hadir', cls: 'is-absent' },
          ])}
        </div>`;

    const projects = store.projects.filter((p) => p.status === 'aktif');
    $('#byProject').innerHTML = !projects.length
      ? '<div class="empty">Belum ada lokasi aktif. <a href="#/proyek">Tambah lokasi</a></div>'
      : `<div class="list">${projects.map((p) => {
        const assigned = active.filter((e) => (e.projectIds || []).includes(p.id));
        const there = here.filter((e) => { const v = shiftOf(e).visits.at(-1); return v && v.projectId === p.id; });
        return `<div class="list-item ov-site">
          <span class="ov-ico ${there.length ? 'tone-ok' : 'tone-quiet'}">${ICON[p.type === 'kantor' ? 'kantor' : 'proyek']}</span>
          <div class="grow">
            <div><b>${esc(p.name)}</b> <span class="tiny muted">${p.type === 'kantor' ? 'Kantor' : 'Proyek'} · ${assigned.length} ditugaskan</span></div>
            <div class="small ov-names">${there.length ? names(there) : '<span class="faint">Belum ada yang di lokasi</span>'}</div>
          </div>
          <div class="ov-count ${there.length ? '' : 'is-zero'}"><b class="num">${there.length}</b><span class="tiny muted">di lokasi</span></div>
        </div>`;
      }).join('')}</div>`;

    const rows = [
      absent.length ? `<div class="ov-away is-alert"><span class="ov-away-label">Belum hadir</span><span class="small ov-names">${names(absent)}</span></div>` : '',
      gone.length ? `<div class="ov-away"><span class="ov-away-label muted">Sudah pulang</span><span class="small ov-names">${names(gone, (e) => ` <span class="faint">${fmtTime(toDate(shiftOf(e).pulang.time))}</span>`)}</span></div>` : '',
    ].join('');
    $('#away').innerHTML = rows ? `<div class="ov-away-wrap">${rows}</div>` : '';

    // Perlu tindakan: keputusan yang menunggu admin dulu, lalu data karyawan yang belum lengkap.
    const pending = store.requests.filter((r) => r.status === 'menunggu');
    const toAdmin = pending.filter((r) => !r.approverId).sort((a, b) => toDate(a.createdAt) - toDate(b.createdAt));
    const withSup = pending.length - toAdmin.length;
    const unlinked = active.filter((e) => !e.uid);
    const noSup = active.filter((e) => !e.supervisorId);
    const noProject = active.filter((e) => e.policy === 'onsite' && !(e.projectIds || []).length);
    const flagged = active.filter((e) => e.livenessFlagged);
    // Nada mengikuti dampak: brick = perlu ditinjau / tidak bisa absen, ochre = belum bisa memakai aplikasi, netral = hanya informasi.
    const gaps = [
      [flagged, 'ditandai indikasi liveness', 'Terdeteksi percobaan gerakan tidak sesuai saat presensi.', '#/karyawan?tampil=flagged', 'flag', 'tone-bad'],
      [noProject, 'tanpa lokasi presensi', 'Belum bisa absen di lokasi mana pun.', '#/karyawan', 'pin', 'tone-bad'],
      [unlinked, 'belum menautkan aplikasi', 'Kirim kode undangan dari detail karyawan.', '#/karyawan?tampil=unlinked', 'link', 'tone-warn'],
      [noSup, 'tanpa atasan', 'Pengajuan mereka diputuskan admin.', '#/karyawan?tampil=nosup', 'user', 'tone-quiet'],
    ].filter(([l]) => l.length);

    const reqRows = toAdmin.slice(0, MAX_REQS).map((r) => `
      <div class="list-item click" data-req="${esc(r.id)}" role="button" tabindex="0">
        <div class="avatar">${esc(initials(r.employeeName))}</div>
        <div class="grow"><b>${esc(r.employeeName)}</b><div class="tiny muted">${esc(typeLabel(r))} · ${esc(requestWhen(r))}</div></div>
        <span class="badge warn">Tinjau</span>
      </div>`).join('');
    const gapRows = gaps.map(([list, label, hint, href, icon, tone]) => `
      <a class="list-item click ov-gap" href="${href}">
        <span class="ov-ico ${tone}">${ICON[icon]}</span>
        <div class="grow"><b>${list.length} karyawan ${esc(label)}</b><div class="tiny muted">${esc(hint)}</div></div>
        <span class="small ov-link">Lihat</span>
      </a>`).join('');
    const more = toAdmin.length > MAX_REQS ? `<a class="list-item ov-more small" href="#/pengajuan">${toAdmin.length - MAX_REQS} pengajuan lain menunggu admin</a>` : '';
    const supNote = withSup ? `<div class="ov-note tiny muted">${withSup} pengajuan lain menunggu keputusan atasan di aplikasi.</div>` : '';

    const open = toAdmin.length + gaps.length;
    $('#todoCount').innerHTML = open ? `<span class="badge warn num">${open}</span>` : '';
    $('#todo').innerHTML = !reqRows && !gapRows
      ? `<div class="ov-clear"><span class="ov-ico tone-ok">${ICON.clear}</span><span>Tidak ada yang perlu ditindaklanjuti.</span></div>${supNote}`
      : `<div class="list">${reqRows}${more}${gapRows}</div>${supNote}`;
    root.querySelectorAll('#todo [data-req]').forEach((n) => { n.onkeydown = (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); openRequest(n.dataset.req); } }; });
  },
};
export default view;
export { employeeById };
