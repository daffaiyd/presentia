// Karyawan: daftar, tambah/ubah, kode undangan, lepas akun, reset perangkat/wajah, nonaktif, hapus.
import {
  db, doc, setDoc, updateDoc, deleteDoc, collection, writeBatch, serverTimestamp, Timestamp, errorText,
} from '../lib/firebase.js';
import {
  $, esc, initials, toast, openDialog, confirmDialog, showError, busy, newInviteCode, formatCode, toDate, fmtDate,
  fmtDateTime, DAYS_SHORT,
} from '../lib/ui.js';
import { POLICY_LABEL } from '../lib/attendance.js';
import { store, employeeById, projectById } from '../app.js';

export const POSITIONS = [
  'Project Manager', 'Site Manager', 'Pelaksana', 'Site Engineer', 'Drafter', 'Quantity Surveyor', 'Quality Control',
  'Surveyor', 'Ahli K3 / HSE Officer', 'Logistik', 'Administrasi Proyek', 'Keuangan Proyek', 'Operator Alat Berat',
  'Mekanik', 'Sopir', 'Satpam', 'Mandor', 'Staf Kantor',
];

const filters = { q: '', project: '', status: 'aktif' };
let root;

export default {
  mount(el) {
    root = el;
    // Tautan dari Ringkasan, mis. #/karyawan?tampil=unlinked, langsung membuka daftar yang tersaring.
    const preset = new URLSearchParams(location.hash.split('?')[1] || '').get('tampil');
    if (['aktif', 'flagged', 'unlinked', 'nosup', 'nonaktif', ''].includes(preset)) filters.status = preset;
    el.innerHTML = `
      <div class="page-head">
        <div class="titles"><h1>Karyawan</h1><div class="sub" id="empSub"></div></div>
        <button class="btn primary" id="addEmp">+ Tambah karyawan</button>
      </div>
      <div class="toolbar">
        <div class="field grow"><label for="fq">Cari nama, nomor karyawan atau jabatan</label><input id="fq" type="search" autocomplete="off" value="${esc(filters.q)}"></div>
        <div class="field"><label for="fp">Proyek / lokasi</label><select id="fp"></select></div>
        <div class="field"><label for="fs">Tampilkan</label>
          <select id="fs">
            <option value="aktif">Karyawan aktif</option>
            <option value="flagged">Ditandai liveness</option>
            <option value="unlinked">Belum tertaut akun</option>
            <option value="nosup">Tanpa atasan</option>
            <option value="nonaktif">Nonaktif</option>
            <option value="">Semua</option>
          </select>
        </div>
      </div>
      <div class="card"><div class="table-wrap"><table class="data">
        <thead><tr><th>Karyawan</th><th>Proyek / lokasi</th><th>Atasan</th><th>Presensi</th><th>Akun</th></tr></thead>
        <tbody id="empRows"></tbody>
      </table></div></div>`;
    $('#fs').value = filters.status;
    $('#addEmp').onclick = () => openForm(null);
    $('#fq').oninput = (e) => { filters.q = e.target.value; this.update(); };
    $('#fp').onchange = (e) => { filters.project = e.target.value; this.update(); };
    $('#fs').onchange = (e) => { filters.status = e.target.value; this.update(); };
    $('#empRows').onclick = (e) => {
      const tr = e.target.closest('tr[data-id]');
      if (tr) openDetail(tr.dataset.id);
    };
  },

  update() {
    if (!root || !root.isConnected) return;
    const sel = $('#fp');
    const keep = filters.project;
    sel.innerHTML = '<option value="">Semua</option>' + store.projects.map((p) => `<option value="${esc(p.id)}">${esc(p.name)}</option>`).join('');
    sel.value = store.projects.some((p) => p.id === keep) ? keep : '';

    const q = filters.q.trim().toLowerCase();
    const list = store.employees.filter((e) => {
      if (filters.status === 'aktif' && e.status !== 'aktif') return false;
      if (filters.status === 'flagged' && (!e.livenessFlagged || e.status !== 'aktif')) return false;
      if (filters.status === 'nonaktif' && e.status !== 'nonaktif') return false;
      if (filters.status === 'unlinked' && (e.uid || e.status !== 'aktif')) return false;
      if (filters.status === 'nosup' && (e.supervisorId || e.status !== 'aktif')) return false;
      if (filters.project && !(e.projectIds || []).includes(filters.project)) return false;
      return !q || [e.name, e.employeeNo, e.position].some((v) => String(v || '').toLowerCase().includes(q));
    }).sort((a, b) => a.name.localeCompare(b.name, 'id'));

    const active = store.employees.filter((e) => e.status === 'aktif');
    const flaggedCount = active.filter((e) => e.livenessFlagged).length;
    $('#empSub').textContent = `${active.length} aktif · ${active.filter((e) => e.uid).length} sudah memakai aplikasi${flaggedCount ? ` · ${flaggedCount} ditandai liveness` : ''}`;
    if (!store.ready.employees) { $('#empRows').innerHTML = '<tr><td colspan="5" class="empty">Memuat…</td></tr>'; return; }
    if (!list.length) {
      $('#empRows').innerHTML = `<tr><td colspan="5" class="empty">${store.employees.length ? 'Tidak ada karyawan yang cocok.' : 'Belum ada karyawan. Klik “Tambah karyawan”.'}</td></tr>`;
      return;
    }
    $('#empRows').innerHTML = list.map((e) => {
      const projects = (e.projectIds || []).map((id) => projectById(id)?.name).filter(Boolean);
      const sup = e.supervisorId ? employeeById(e.supervisorId) : null;
      return `<tr class="click" data-id="${esc(e.id)}">
        <td><div class="who-cell"><div class="avatar">${esc(initials(e.name))}</div><div><div class="name">${esc(e.name)}${e.livenessFlagged ? ' <span class="badge off">Indikasi liveness</span>' : ''}</div><div class="tiny muted">${esc([e.employeeNo, e.position].filter(Boolean).join(' · '))}${e.isMandor ? ' <span class="badge plain">Mandor</span>' : ''}</div></div></div></td>
        <td>${projects.length ? esc(projects.slice(0, 2).join(', ')) + (projects.length > 2 ? ` <span class="muted">+${projects.length - 2}</span>` : '') : '<span class="faint">—</span>'}</td>
        <td>${sup ? esc(sup.name) : '<span class="badge warn">Tanpa atasan</span>'}</td>
        <td>${esc(POLICY_LABEL[e.policy] || e.policy)}<div class="tiny muted">${e.policy === 'none' ? '' : `${esc(e.scheduleStart)}–${esc(e.scheduleEnd)}`}</div></td>
        <td>${accountBadge(e)}</td>
      </tr>`;
    }).join('');
  },
};

function activeInvite(e) {
  return store.invites.find((i) => i.type === 'employee' && i.employeeId === e.id && !i.usedBy && toDate(i.expiresAt) > new Date());
}

function accountBadge(e) {
  if (e.status !== 'aktif') return '<span class="badge off">Nonaktif</span>';
  if (e.uid) return '<span class="badge ok">Tertaut</span>';
  if (activeInvite(e)) return '<span class="badge blue">Kode terkirim</span>';
  return '<span class="badge plain">Belum diundang</span>';
}

// ------------------------------------------------------------ detail

export function openDetail(id) {
  const e = employeeById(id);
  if (!e) return;
  const projects = (e.projectIds || []).map((pid) => projectById(pid)?.name).filter(Boolean);
  const sup = e.supervisorId ? employeeById(e.supervisorId) : null;
  const team = store.employees.filter((x) => x.supervisorId === e.id && x.status === 'aktif');
  const inv = activeInvite(e);
  const days = (e.workDays || []).map((d) => DAYS_SHORT[d - 1]).join(', ');

  const facts = [
    ['Nomor karyawan', e.employeeNo || '—'], ['Jabatan', e.position || '—'], ['Nomor HP', e.phone || '—'], ['Email', e.email || '—'],
    ['Proyek / lokasi', projects.join(', ') || '—'], ['Atasan', sup ? sup.name : 'Tidak ada (pengajuan ke admin)'],
    ['Bawahan', team.length ? team.map((t) => t.name).join(', ') : '—'],
    ['Presensi', `${POLICY_LABEL[e.policy]}${e.policy === 'none' ? '' : ` · ${e.scheduleStart}–${e.scheduleEnd}${e.scheduleEnd < e.scheduleStart ? ' (shift malam)' : ''}`}`],
    ['Hari kerja', days || '—'],
    ['Mandor', e.isMandor ? 'Ya · mencatat kru harian di aplikasi (catatan pribadi mandor)' : 'Tidak'],
    ['Akun aplikasi', e.uid ? `${e.linkedEmail || 'Tertaut'} · sejak ${fmtDate(toDate(e.linkedAt))}` : inv ? `Kode ${formatCode(inv.id)} berlaku s.d. ${fmtDateTime(toDate(inv.expiresAt))}` : 'Belum tertaut'],
    ['Wajah', e.faceRegistered ? `Terdaftar ${fmtDate(toDate(e.faceRegisteredAt))}` : 'Belum terdaftar'],
    ['Keamanan liveness', e.livenessFlagged
      ? `Ditandai (${e.livenessExploitCount || 0} percobaan${e.livenessFlaggedAt ? ` · sejak ${fmtDateTime(toDate(e.livenessFlaggedAt))}` : ''})`
      : (e.livenessExploitCount > 0 ? `${e.livenessExploitCount} peringatan gerakan tidak sesuai` : 'Normal')],
    ['Status', e.status === 'aktif' ? 'Aktif' : 'Nonaktif'],
  ];

  const actions = [];
  actions.push(['edit', 'Ubah data', 'Jabatan, proyek, atasan, jadwal dan kebijakan presensi.', 'Ubah', '']);
  if (e.livenessFlagged || (e.livenessExploitCount || 0) > 0) {
    actions.push(['clearFlag', 'Hapus tanda liveness', 'Reset penghitung indikasi kecurangan liveness dan hapus penanda pada akun ini setelah ditinjau.', 'Hapus tanda', '']);
  }
  if (!e.uid && e.status === 'aktif') {
    actions.push(['invite', inv ? 'Kode undangan' : 'Buat kode undangan', inv ? 'Tampilkan atau kirim ulang kode yang masih berlaku.' : 'Karyawan memasukkan kode ini di aplikasi untuk menautkan akunnya.', inv ? 'Tampilkan' : 'Buat kode', 'primary']);
  }
  if (e.uid) {
    actions.push(['face', 'Reset wajah', 'Hapus data wajah & pertanyaan keamanan bila karyawan lupa jawaban pertanyaan keamanannya.', 'Reset', '', !e.faceRegistered]);
    actions.push(['unlink', 'Lepas akun', 'Memutus akun dari data karyawan ini (mis. salah orang atau berhenti). Riwayat presensi tetap tersimpan.', 'Lepas', 'danger']);
  }
  actions.push(['status', e.status === 'aktif' ? 'Nonaktifkan' : 'Aktifkan kembali', e.status === 'aktif' ? 'Karyawan tidak bisa presensi atau mengajukan izin. Data tetap tersimpan.' : 'Karyawan bisa presensi lagi.', e.status === 'aktif' ? 'Nonaktifkan' : 'Aktifkan', e.status === 'aktif' ? 'danger' : '']);
  if (!e.uid) actions.push(['delete', 'Hapus karyawan', 'Hanya untuk data yang salah input. Karyawan yang pernah memakai aplikasi cukup dinonaktifkan.', 'Hapus', 'danger']);

  openDialog({
    title: e.name,
    sub: [e.employeeNo, e.position].filter(Boolean).join(' · '),
    body: `<div class="dlg-body">
      ${e.livenessFlagged ? `<div class="error" style="margin-bottom:14px"><b>Indikasi kecurangan liveness:</b> ${esc(String(e.livenessExploitCount || 0))} percobaan gerakan tidak sesuai.${e.livenessLastExploitReason ? ` Terakhir: ${esc(e.livenessLastExploitReason)}` : ''}${e.livenessLastExploitAt ? ` (${esc(fmtDateTime(toDate(e.livenessLastExploitAt)))})` : ''}.</div>` : ''}
      <dl class="facts">${facts.map(([k, v]) => `<dt>${esc(k)}</dt><dd>${esc(v)}</dd>`).join('')}</dl>
      <div class="section-title">Aksi</div>
      <div class="actions">${actions.map(([key, t, d, label, cls, disabled]) => `
        <div class="action"><div class="txt"><b>${esc(t)}</b><span>${esc(d)}</span></div>
        <button class="btn small ${cls}" data-act="${key}" ${disabled ? 'disabled' : ''}>${esc(label)}</button></div>`).join('')}</div>
      <p class="small" style="margin-top:14px"><a href="#/rekap?e=${esc(e.id)}" data-close>Lihat rekap presensi →</a></p>
    </div>`,
    onMount(el, close) {
      el.querySelector('.actions').onclick = async (ev) => {
        const b = ev.target.closest('button[data-act]');
        if (!b) return;
        const act = b.dataset.act;
        if (act === 'edit') { close(); return openForm(e); }
        if (act === 'clearFlag') return run(close, b, 'Hapus tanda liveness?', `Penanda dan penghitung indikasi kecurangan liveness pada akun ${esc(e.name)} akan direset ke 0.`, 'Hapus tanda',
          () => updateDoc(doc(db, path(e.id)), {
            livenessFlagged: false,
            livenessExploitCount: 0,
            livenessFlaggedAt: null,
            livenessLastExploitAt: null,
            livenessLastExploitReason: null,
            updatedAt: serverTimestamp(),
          }), 'Tanda liveness dihapus.');
        if (act === 'invite') { close(); return inv ? showInvite(e, inv) : createInvite(e); }
        if (act === 'face') return run(close, b, 'Reset wajah?', `${esc(e.name)} akan mengatur ulang pertanyaan keamanan dan merekam wajah lagi saat membuka aplikasi.`, 'Reset wajah',
          () => {
            const b2 = writeBatch(db);
            b2.update(doc(db, path(e.id)), { faceRegistered: false, faceRegisteredAt: null, updatedAt: serverTimestamp() });
            b2.delete(doc(db, `companies/${store.cid}/faceVaults/${e.id}`));
            return b2.commit();
          }, 'Wajah dan pertanyaan keamanan direset.');
        if (act === 'unlink') return run(close, b, 'Lepas akun?', `Akun ${esc(e.linkedEmail || '')} tidak lagi terhubung ke data ${esc(e.name)}. Data wajah dan pertanyaan keamanan ikut dihapus. Riwayat presensi tetap tersimpan, dan Anda bisa membuat kode undangan baru.`, 'Lepas akun',
          () => {
            const b2 = writeBatch(db);
            b2.update(doc(db, path(e.id)), {
              uid: null, linkedVia: null, linkedEmail: null, linkedAt: null,
              faceRegistered: false, faceRegisteredAt: null,
              livenessFlagged: false, livenessExploitCount: 0, livenessFlaggedAt: null, livenessLastExploitAt: null, livenessLastExploitReason: null,
              updatedAt: serverTimestamp(),
            });
            b2.delete(doc(db, `companies/${store.cid}/faceVaults/${e.id}`));
            return b2.commit();
          }, 'Akun dilepas.', true);
        if (act === 'status') {
          const off = e.status === 'aktif';
          return run(close, b, off ? 'Nonaktifkan karyawan?' : 'Aktifkan kembali?', off ? `${esc(e.name)} tidak bisa presensi atau mengajukan izin sampai diaktifkan lagi.${team.length ? ` Atasan ${team.length} bawahannya perlu diganti.` : ''}` : `${esc(e.name)} bisa presensi lagi.`, off ? 'Nonaktifkan' : 'Aktifkan',
            () => updateDoc(doc(db, path(e.id)), { status: off ? 'nonaktif' : 'aktif', updatedAt: serverTimestamp() }), off ? 'Karyawan dinonaktifkan.' : 'Karyawan diaktifkan.', off);
        }
        if (act === 'delete') return run(close, b, 'Hapus karyawan?', `Data ${esc(e.name)} dihapus permanen.${team.length ? ` ${team.length} bawahannya akan menjadi tanpa atasan.` : ''}`, 'Hapus permanen', () => deleteEmployee(e), 'Karyawan dihapus.', true);
      };
    },
  });
}

const path = (id) => `companies/${store.cid}/employees/${id}`;

async function run(closeDetail, btn, title, html, ok, fn, done, danger = false) {
  if (!(await confirmDialog({ title, html, ok, danger }))) return;
  try {
    await busy(btn, fn);
    toast(done);
    closeDetail();
  } catch (e) { toast(errorText(e), 'err'); }
}

async function deleteEmployee(e) {
  const b = writeBatch(db);
  for (const sub of store.employees.filter((x) => x.supervisorId === e.id)) b.update(doc(db, path(sub.id)), { supervisorId: null, supervisorName: null, updatedAt: serverTimestamp() });
  for (const inv of store.invites.filter((i) => i.employeeId === e.id && !i.usedBy)) b.delete(doc(db, 'invites', inv.id));
  b.delete(doc(db, `companies/${store.cid}/faceVaults/${e.id}`));
  b.delete(doc(db, path(e.id)));
  await b.commit();
}

// ------------------------------------------------------------ kode undangan

async function createInvite(e) {
  const old = store.invites.filter((i) => i.type === 'employee' && i.employeeId === e.id && !i.usedBy);
  for (let attempt = 0; attempt < 3; attempt++) {
    const code = newInviteCode();
    try {
      const b = writeBatch(db);
      old.forEach((i) => b.delete(doc(db, 'invites', i.id)));
      b.set(doc(db, 'invites', code), {
        companyId: store.cid, companyName: store.company?.name || '', type: 'employee', employeeId: e.id, employeeName: e.name,
        createdBy: store.user.uid, createdAt: serverTimestamp(), expiresAt: Timestamp.fromMillis(Date.now() + 7 * 86400000),
        usedBy: null, usedAt: null,
      });
      await b.commit();
      return showInvite(e, { id: code, expiresAt: Timestamp.fromMillis(Date.now() + 7 * 86400000) });
    } catch (ex) {
      if (attempt === 2) toast(errorText(ex), 'err');
    }
  }
}

export function inviteMessage(name, companyName, code, expires) {
  return `Halo ${name}, Anda diundang bergabung dengan ${companyName} di aplikasi presensi Presentia.\n\n`
    + `1. Pasang aplikasi Presentia di HP Anda.\n2. Daftar atau masuk dengan Google / email.\n3. Masukkan kode undangan: ${formatCode(code)}\n\n`
    + `Kode berlaku sampai ${fmtDateTime(expires)} dan hanya bisa dipakai sekali.`;
}

function waNumber(phone) {
  const d = String(phone || '').replace(/\D/g, '');
  if (!d) return '';
  return d.startsWith('0') ? `62${d.slice(1)}` : d;
}

function showInvite(e, inv) {
  const expires = toDate(inv.expiresAt);
  const msg = inviteMessage(e.name, store.company?.name || '', inv.id, expires);
  const wa = `https://wa.me/${waNumber(e.phone)}?text=${encodeURIComponent(msg)}`;
  openDialog({
    title: 'Kode undangan',
    sub: e.name,
    body: `<div class="dlg-body stack">
      <div class="code">${esc(formatCode(inv.id))}</div>
      <p class="small muted" style="margin:0">Berlaku sampai <b>${esc(fmtDateTime(expires))}</b>, sekali pakai. Kirimkan langsung ke ${esc(e.name)}; siapa pun yang memasukkan kode ini akan ditautkan ke data karyawan ini.</p>
      <div class="field"><span class="label">Pesan</span><textarea readonly rows="7">${esc(msg)}</textarea></div>
    </div>
    <div class="dlg-foot">
      <button class="btn danger left" data-revoke>Cabut kode</button>
      <button class="btn" data-copy-code>Salin kode</button>
      <button class="btn" data-copy-msg>Salin pesan</button>
      <a class="btn primary" href="${esc(wa)}" target="_blank" rel="noopener">Kirim lewat WhatsApp</a>
    </div>`,
    onMount(el, close) {
      const copy = async (text, label) => { try { await navigator.clipboard.writeText(text); toast(`${label} disalin.`); } catch { toast('Tidak bisa menyalin otomatis. Salin secara manual.', 'err'); } };
      el.querySelector('[data-copy-code]').onclick = () => copy(inv.id, 'Kode');
      el.querySelector('[data-copy-msg]').onclick = () => copy(msg, 'Pesan');
      el.querySelector('[data-revoke]').onclick = async (ev) => {
        if (!(await confirmDialog({ title: 'Cabut kode?', html: 'Kode ini tidak bisa dipakai lagi. Anda bisa membuat kode baru kapan saja.', ok: 'Cabut', danger: true }))) return;
        try { await busy(ev.target, () => deleteDoc(doc(db, 'invites', inv.id))); toast('Kode dicabut.'); close(); } catch (ex) { toast(errorText(ex), 'err'); }
      };
    },
  });
}

// ------------------------------------------------------------ form

function supervisorChainHas(startId, targetId) {
  const seen = new Set();
  let cur = startId;
  while (cur && !seen.has(cur)) {
    if (cur === targetId) return true;
    seen.add(cur);
    cur = employeeById(cur)?.supervisorId || null;
  }
  return false;
}

export function openForm(e) {
  const edit = !!e;
  const v = e || { name: '', employeeNo: '', position: '', phone: '', email: '', supervisorId: null, projectIds: [], policy: 'onsite', scheduleStart: '', scheduleEnd: '', workDays: [1, 2, 3, 4, 5, 6], status: 'aktif' };
  const candidates = store.employees.filter((x) => x.status === 'aktif' && (!e || (x.id !== e.id && !supervisorChainHas(x.id, e.id))))
    .sort((a, b) => a.name.localeCompare(b.name, 'id'));
  const projects = [...store.projects].sort((a, b) => (a.status === b.status ? a.name.localeCompare(b.name, 'id') : a.status === 'aktif' ? -1 : 1));

  openDialog({
    title: edit ? `Ubah ${e.name}` : 'Tambah karyawan',
    wide: true,
    body: `<form id="empForm" novalidate>
      <div class="dlg-body">
        <div class="error" data-err hidden></div>
        <div class="form-grid">
          <div class="field"><label for="eName">Nama lengkap</label><input id="eName" value="${esc(v.name)}" required></div>
          <div class="field"><label for="eNo">Nomor karyawan</label><input id="eNo" value="${esc(v.employeeNo)}"><div class="help">Nomor induk / ID karyawan di perusahaan Anda.</div></div>
          <div class="field"><label for="ePos">Jabatan</label><input id="ePos" list="posList" value="${esc(v.position)}"><datalist id="posList">${POSITIONS.map((p) => `<option value="${esc(p)}"></option>`).join('')}</datalist></div>
          <div class="field"><label for="eSup">Atasan langsung</label>
            <select id="eSup"><option value="">Tidak ada (pengajuan ke admin)</option>${candidates.map((x) => `<option value="${esc(x.id)}" ${x.id === v.supervisorId ? 'selected' : ''}>${esc(x.name)}${x.position ? ` · ${esc(x.position)}` : ''}</option>`).join('')}</select>
            <div class="help">Menyetujui izin, sakit, absen darurat dan lembur karyawan ini di aplikasi.</div></div>
          <div class="field"><label for="ePhone">Nomor HP</label><input id="ePhone" inputmode="tel" value="${esc(v.phone)}"><div class="help">Untuk mengirim kode undangan lewat WhatsApp.</div></div>
          <div class="field"><label for="eEmail">Email</label><input id="eEmail" type="email" value="${esc(v.email)}"></div>
          <div class="field full"><span class="label">Proyek / lokasi presensi</span>
            ${projects.length ? `<div class="check-list">${projects.map((p) => `<label><input type="checkbox" value="${esc(p.id)}" ${(v.projectIds || []).includes(p.id) ? 'checked' : ''}> ${esc(p.name)} <span class="tiny muted">${p.type === 'kantor' ? 'Kantor' : 'Proyek'}${p.status === 'selesai' ? ' · selesai' : ''}</span></label>`).join('')}</div>`
              : '<div class="notice warn">Belum ada proyek. Tambahkan di menu Proyek, lalu kembali ke sini.</div>'}
            <div class="help">Karyawan bisa presensi di semua lokasi yang dicentang dan berpindah antarlokasi dalam satu hari.</div></div>
          <div class="field"><label for="ePolicy">Kebijakan presensi</label>
            <select id="ePolicy">
              <option value="onsite" ${v.policy === 'onsite' ? 'selected' : ''}>Di lokasi (wajah + dalam radius)</option>
              <option value="flexible" ${v.policy === 'flexible' ? 'selected' : ''}>Fleksibel (wajah, lokasi bebas)</option>
              <option value="none" ${v.policy === 'none' ? 'selected' : ''}>Tidak wajib presensi</option>
            </select>
            <div class="help">Fleksibel: surveyor, purchasing, sopir. Tidak wajib: direksi atau tenaga ahli tidak tetap.</div></div>
          <div class="field"><span class="label">Hari kerja</span>
            <div class="checks" id="eDays">${DAYS_SHORT.map((d, i) => `<label class="check"><input type="checkbox" value="${i + 1}" ${(v.workDays || []).includes(i + 1) ? 'checked' : ''}>${d}</label>`).join('')}</div></div>
          <div class="field"><label for="eStart">Jam masuk</label><input id="eStart" type="time" value="${esc(v.scheduleStart)}"></div>
          <div class="field"><label for="eEnd">Jam pulang</label><input id="eEnd" type="time" value="${esc(v.scheduleEnd)}"><div class="help">Lebih awal dari jam masuk berarti shift malam (pulang besok).</div></div>
          <div class="field full"><span class="label">Mandor</span>
            <div class="checks"><label class="check"><input type="checkbox" id="eMandor" ${v.isMandor ? 'checked' : ''}>Mengelola kru harian (tukang, kenek, laden)</label></div>
            <div class="help">Membuka menu Kru Saya di aplikasi untuk mencatat absensi krunya sendiri, pengganti daftar hadir kertas. Catatan kru milik mandor dan tidak tampil di panel.</div></div>
        </div>
      </div>
      <div class="dlg-foot"><button type="button" class="btn" data-close>Batal</button><button type="submit" class="btn primary">${edit ? 'Simpan perubahan' : 'Tambah karyawan'}</button></div>
    </form>`,
    onMount(el, close) {
      el.querySelector('#empForm').onsubmit = async (ev) => {
        ev.preventDefault();
        const err = el.querySelector('[data-err]');
        const data = {
          name: el.querySelector('#eName').value.trim(),
          employeeNo: el.querySelector('#eNo').value.trim(),
          position: el.querySelector('#ePos').value.trim(),
          supervisorId: el.querySelector('#eSup').value || null,
          phone: el.querySelector('#ePhone').value.trim(),
          email: el.querySelector('#eEmail').value.trim(),
          projectIds: [...el.querySelectorAll('.check-list input:checked')].map((i) => i.value),
          policy: el.querySelector('#ePolicy').value,
          workDays: [...el.querySelectorAll('#eDays input:checked')].map((i) => Number(i.value)),
          scheduleStart: el.querySelector('#eStart').value,
          scheduleEnd: el.querySelector('#eEnd').value,
          isMandor: el.querySelector('#eMandor').checked,
        };
        // Nama atasan disalin agar aplikasi karyawan bisa menampilkannya (karyawan tidak bisa membaca data atasan).
        data.supervisorName = data.supervisorId ? employeeById(data.supervisorId)?.name || null : null;
        if (!data.name) return showError(err, 'Isi nama lengkap.');
        if (!data.scheduleStart || !data.scheduleEnd) return showError(err, 'Isi jam masuk dan jam pulang.');
        if (data.scheduleStart === data.scheduleEnd) return showError(err, 'Jam masuk dan jam pulang tidak boleh sama.');
        if (data.policy === 'onsite' && !data.projectIds.length) return showError(err, 'Pilih minimal satu proyek / lokasi untuk presensi di lokasi.');
        if (data.policy !== 'none' && !data.workDays.length) return showError(err, 'Pilih minimal satu hari kerja.');
        if (data.employeeNo && store.employees.some((x) => x.employeeNo === data.employeeNo && (!e || x.id !== e.id))) return showError(err, `Nomor karyawan ${data.employeeNo} sudah dipakai.`);
        await busy(ev.submitter, async () => {
          try {
            if (edit) {
              const b = writeBatch(db);
              b.update(doc(db, path(e.id)), { ...data, updatedAt: serverTimestamp() });
              if (data.name !== e.name) {
                for (const sub of store.employees.filter((x) => x.supervisorId === e.id)) b.update(doc(db, path(sub.id)), { supervisorName: data.name, updatedAt: serverTimestamp() });
              }
              await b.commit();
              toast('Data karyawan disimpan.');
            } else {
              const ref = doc(collection(db, `companies/${store.cid}/employees`));
              await setDoc(ref, {
                ...data, status: 'aktif', uid: null, linkedEmail: null, linkedAt: null, linkedVia: null,
                faceRegistered: false, faceRegisteredAt: null, createdAt: serverTimestamp(), updatedAt: serverTimestamp(),
              });
              toast(`${data.name} ditambahkan.`);
              close();
              return openDetail(ref.id);
            }
            close();
          } catch (ex) { showError(err, errorText(ex)); }
        });
      };
    },
  });
}
