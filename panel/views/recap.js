// Rekap bulanan: hadir, tidak hadir, telat, pulang awal, lembur, izin, sakit, darurat per karyawan,
// rincian harian, dan ekspor Excel.
import { db, collection, query, where, getDocs, errorText } from '../lib/firebase.js';
import {
  $, esc, initials, toast, openDialog, busy, toDate, dateKey, monthKey, fmtTime, fmtMinutes, fmtMonth, fmtDate, isoWeekday,
  DAYS_SHORT, download,
} from '../lib/ui.js';
import { shiftsByEmployee, recapEmployee, covers, daysOfMonth, KIND_LABEL, POLICY_LABEL, REQUEST_LABEL } from '../lib/attendance.js';
import { store, employeeById } from '../app.js';
import { renderInsights, bindTooltip } from './recap-insights.js';

const state = { month: monthKey(new Date()), project: '', events: [], prevEvents: [], loadedFor: null, loading: false, sort: { key: 'name', dir: 1 } };

// ------------------------------------------------------------ tabel rincian (buku besar ringkas)

const COLS = [
  { key: 'name', label: 'Karyawan' },
  { key: 'rate', label: 'Kehadiran' },
  { key: 'issues', label: 'Catatan' },
  { key: 'requests', label: 'Pengajuan' },
  { key: 'overtime', label: 'Lembur', num: true },
];
const rateOf = (r) => (r.present + r.absentDays ? r.present / (r.present + r.absentDays) : null);
// Bobot catatan: tidak hadir paling berat, lalu tanpa pulang, lalu telat dan pulang awal.
const issueScore = (r) => r.absentDays * 100000 + r.noCheckout * 1000 + r.lateMinutes + r.earlyMinutes;
const SORTERS = {
  name: (a, b) => a.emp.name.localeCompare(b.emp.name, 'id'),
  rate: (a, b) => (rateOf(a.r) ?? 2) - (rateOf(b.r) ?? 2), // terendah dulu
  issues: (a, b) => issueScore(b.r) - issueScore(a.r), // terbanyak dulu
  requests: (a, b) => (b.r.izinDays + b.r.sakitDays + b.r.daruratCount) - (a.r.izinDays + a.r.sakitDays + a.r.daruratCount),
  overtime: (a, b) => b.r.overtimeMinutes - a.r.overtimeMinutes,
};
/** Meter kehadiran: isi menurut tingkat (teal ≥ 95%, ochre ≥ 85%, brick di bawahnya), angka selalu tertulis. */
const tone = (rate) => (rate == null ? 'none' : rate >= 0.95 ? 'good' : rate >= 0.85 ? 'warn' : 'bad');
const meter = (rate, present, expected) => `<div class="lg-rate">
  <span class="lg-pct num">${rate == null ? '—' : `${Math.round(rate * 100)}%`}</span>
  <span class="lg-meter m-${tone(rate)}"><span style="width:${rate == null ? 0 : Math.round(rate * 100)}%"></span></span>
  <span class="lg-days num">${expected ? `${present}/${expected} hari` : 'Belum ada hari kerja'}</span></div>`;
const chip = (cls, text) => `<span class="lg-chip ${cls}">${esc(text)}</span>`;
function issues(r) {
  const out = [];
  if (r.absentDays) out.push(chip('c-bad', `Tidak hadir ${r.absentDays}`));
  if (r.noCheckout) out.push(chip('c-warn', `Tanpa pulang ${r.noCheckout}`));
  if (r.lateCount) out.push(chip('c-warn', `Telat ${r.lateCount}× · ${fmtMinutes(r.lateMinutes)}`));
  if (r.earlyCount) out.push(chip('c-quiet', `Pulang awal ${r.earlyCount}× · ${fmtMinutes(r.earlyMinutes)}`));
  return out.length ? `<div class="lg-chips">${out.join('')}</div>` : '<span class="lg-clean">Tanpa catatan</span>';
}
function requestsText(r) {
  const parts = [r.izinDays && `Izin ${r.izinDays}`, r.sakitDays && `Sakit ${r.sakitDays}`, r.daruratCount && `Darurat ${r.daruratCount}`].filter(Boolean);
  return parts.length ? esc(parts.join(' · ')) : '<span class="lg-none">—</span>';
}
let root;
let painted = ''; // bulan+lokasi yang terakhir digambar, untuk animasi saat filter berganti

/** Kunci bulan sebelumnya (yyyy-MM). */
const prevMonth = (m) => { const [y, mo] = m.split('-').map(Number); const d = new Date(y, mo - 2, 1); return monthKey(d); };

const view = {
  mount(el) {
    root = el;
    el.classList.add('page-fill'); // catatan kaki menempel di bawah halaman
    const params = new URLSearchParams(location.hash.split('?')[1] || '');
    el.innerHTML = `
      <div class="page-head">
        <div class="titles"><h1>Rekap presensi</h1><div class="sub" id="recapSub"></div></div>
        <button class="btn" id="reload">Muat ulang</button>
        <button class="btn primary" id="export">Unduh Excel</button>
      </div>
      <div class="toolbar">
        <div class="field"><label for="rm">Bulan</label><input id="rm" type="month" value="${esc(state.month)}"></div>
        <div class="field"><label for="rp">Proyek / lokasi</label><select id="rp"></select></div>
      </div>
      <div id="insights" class="insights"></div>
      <h2 class="recap-h">Rincian per karyawan</h2>
      <div class="card"><div class="table-wrap"><table class="data ledger">
        <caption class="sr-only">Rincian presensi per karyawan. Pilih judul kolom untuk mengurutkan.</caption>
        <thead><tr id="ledgerHead"></tr></thead>
        <tbody id="recapRows"></tbody>
      </table></div></div>
      <p class="recap-note small muted">Tidak hadir: hari kerja yang lewat tanpa presensi, izin atau sakit (kecuali karyawan tidak wajib presensi). Lembur: hanya yang disetujui.</p>`;
    $('#rm').onchange = (e) => { if (e.target.value) { state.month = e.target.value; load(true); } };
    $('#rp').onchange = (e) => { state.project = e.target.value; this.update(); };
    $('#reload').onclick = (e) => busy(e.currentTarget, () => load(true));
    $('#export').onclick = () => exportExcel();
    $('#recapRows').onclick = (e) => { const tr = e.target.closest('tr[data-id]'); if (tr) openDays(tr.dataset.id); };
    $('#ledgerHead').onclick = (e) => {
      const b = e.target.closest('button[data-sort]');
      if (!b) return;
      const k = b.dataset.sort;
      // Klik pertama: nama A–Z, angka dari yang paling perlu perhatian; klik lagi membalik.
      state.sort = state.sort.key === k ? { key: k, dir: -state.sort.dir } : { key: k, dir: 1 };
      this.update();
    };
    const ins = $('#insights');
    bindTooltip(ins, employeeById);
    ins.onclick = (e) => { const t = e.target.closest('[data-emp]'); if (t) openDays(t.dataset.emp); };
    painted = '';
    load(false).then(() => { if (params.get('e')) openDays(params.get('e')); });
  },

  update() {
    if (!root || !root.isConnected) return;
    const sel = $('#rp');
    sel.innerHTML = '<option value="">Semua</option>' + store.projects.map((p) => `<option value="${esc(p.id)}">${esc(p.name)}</option>`).join('');
    sel.value = store.projects.some((p) => p.id === state.project) ? state.project : '';
    $('#recapSub').textContent = `${fmtMonth(state.month)}${state.loading ? ' · memuat…' : ''}`;
    const rows = $('#recapRows');
    const ins = $('#insights');
    if (state.loading || !store.ready.employees) {
      // Tahan gambar sebelumnya (diredupkan) daripada mengosongkannya, agar tata letak tidak melompat.
      ins.classList.add('is-loading');
      rows.innerHTML = `<tr><td colspan="${COLS.length}" class="empty">Memuat…</td></tr>`;
      return;
    }
    const data = compute();
    const key = `${state.month}|${state.project}`;
    renderInsights(ins, {
      month: state.month, rows: data, prevRows: compute(state.prevEvents, prevMonth(state.month)),
      requests: store.requests, projects: store.projects, project: state.project, animate: painted !== '' && painted !== key,
    });
    painted = key;
    const { key: sk, dir } = state.sort;
    // Nama dan kehadiran urut naik pada klik pertama; kolom lain urut turun (yang paling perlu perhatian di atas).
    const asc = (c) => ((c.key === 'name' || c.key === 'rate') ? dir === 1 : dir === -1);
    $('#ledgerHead').innerHTML = COLS.map((c) => `<th scope="col"${c.num ? ' class="num"' : ''} aria-sort="${sk === c.key ? (asc(c) ? 'ascending' : 'descending') : 'none'}">
      <button type="button" class="lg-sort${sk === c.key ? ' is-on' : ''}" data-sort="${c.key}">${esc(c.label)}<svg viewBox="0 0 12 12" width="10" height="10" aria-hidden="true"><path d="${sk === c.key && asc(c) ? 'M6 2.5 10 7.5H2z' : 'M6 9.5 2 4.5h8z'}" fill="currentColor"/></svg></button></th>`).join('');
    if (!data.length) { rows.innerHTML = `<tr><td colspan="${COLS.length}" class="empty">Belum ada karyawan.</td></tr>`; return; }
    const sorted = [...data].sort((a, b) => (SORTERS[sk](a, b) * dir) || SORTERS.name(a, b));
    rows.innerHTML = sorted.map(({ emp, r }) => `<tr class="click" data-id="${esc(emp.id)}">
      <th scope="row"><div class="who-cell"><div class="avatar">${esc(initials(emp.name))}</div><div class="lg-who">
        <button type="button" class="lg-name" title="Rincian harian ${esc(emp.name)}">${esc(emp.name)}</button>
        <div class="tiny muted">${esc([emp.employeeNo, emp.position].filter(Boolean).join(' · '))}${emp.status !== 'aktif' ? ' · nonaktif' : ''}</div></div></div></th>
      <td>${meter(rateOf(r), r.present, r.present + r.absentDays)}</td>
      <td>${issues(r)}</td>
      <td class="lg-req">${requestsText(r)}</td>
      <td class="num">${r.overtimeMinutes ? esc(fmtMinutes(r.overtimeMinutes)) : '<span class="lg-none">—</span>'}</td>
    </tr>`).join('');
  },
};
export default view;

async function load(force) {
  if (!force && state.loadedFor === `${store.cid}:${state.month}`) return view.update();
  state.loading = true;
  view.update();
  try {
    const col = collection(db, `companies/${store.cid}/attendance`);
    const [snap, prev] = await Promise.all([
      getDocs(query(col, where('month', '==', state.month))),
      getDocs(query(col, where('month', '==', prevMonth(state.month)))),
    ]);
    state.events = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
    state.prevEvents = prev.docs.map((d) => ({ id: d.id, ...d.data() }));
    state.loadedFor = `${store.cid}:${state.month}`;
  } catch (e) {
    toast(errorText(e), 'err');
  } finally {
    state.loading = false;
    view.update();
  }
}

function compute(events = state.events, month = state.month) {
  const shifts = shiftsByEmployee(events);
  return store.employees
    .filter((e) => (e.status === 'aktif' || shifts.has(e.id)) && (!state.project || (e.projectIds || []).includes(state.project)))
    .sort((a, b) => a.name.localeCompare(b.name, 'id'))
    .map((emp) => ({ emp, shifts: shifts.get(emp.id) || [], r: recapEmployee(emp, shifts.get(emp.id) || [], store.requests, month) }));
}

// ------------------------------------------------------------ rincian harian

function dayRows(emp, shifts) {
  const byDate = new Map(shifts.map((s) => [s.date, s]));
  const approved = store.requests.filter((r) => r.employeeId === emp.id && r.status === 'disetujui');
  const today = dateKey(new Date());
  const workDays = emp.workDays && emp.workDays.length ? emp.workDays : [1, 2, 3, 4, 5, 6];
  return daysOfMonth(state.month).map((d) => {
    const key = dateKey(d);
    const s = byDate.get(key);
    const izin = approved.find((r) => (r.type === 'izin' || r.type === 'sakit') && covers(r, key));
    const ot = approved.find((r) => r.type === 'lembur' && r.date === key);
    let status;
    if (s) status = 'Hadir';
    else if (izin) status = REQUEST_LABEL[izin.type];
    else if (!workDays.includes(isoWeekday(d))) status = 'Libur';
    else if (key >= today) status = '—';
    else status = emp.policy === 'none' ? '—' : 'Tidak hadir';
    return { d, key, s, status, izin, ot };
  });
}

function openDays(id) {
  const emp = employeeById(id);
  if (!emp) return;
  const shifts = shiftsByEmployee(state.events).get(emp.id) || [];
  const rows = dayRows(emp, shifts);
  const tone = { Hadir: 'ok', 'Tidak hadir': 'off', Izin: 'blue', Sakit: 'blue', Libur: 'plain', '—': 'plain' };
  openDialog({
    title: emp.name,
    sub: `${fmtMonth(state.month)} · ${POLICY_LABEL[emp.policy]} · jadwal ${emp.scheduleStart}–${emp.scheduleEnd}`,
    wide: true,
    body: `<div class="table-wrap"><table class="data">
      <thead><tr><th>Tanggal</th><th>Status</th><th>Masuk</th><th>Lokasi</th><th>Pulang</th><th class="num">Telat</th><th class="num">Lembur</th><th>Catatan</th></tr></thead>
      <tbody>${rows.map(({ d, s, status, izin, ot }) => {
        const visits = s ? s.visits.map((v) => `${esc(v.projectName || '—')} <span class="tiny muted">${fmtTime(v.start)}${v.end ? `–${fmtTime(v.end)}` : ''}</span>`).join('<br>') : '';
        const notes = [];
        if (s && s.sources.includes('darurat')) notes.push('Absen darurat');
        if (s && s.sources.includes('offline')) notes.push('Tersimpan offline');
        if (s && s.sources.includes('manual')) notes.push('Koreksi admin');
        if (s && !s.pulang && status === 'Hadir' && s.date < dateKey(new Date())) notes.push('Tanpa absen pulang');
        if (izin) notes.push(esc(izin.reason || '').slice(0, 60));
        return `<tr>
          <td class="nowrap">${DAYS_SHORT[isoWeekday(d) - 1]}, ${fmtDate(d)}</td>
          <td><span class="badge ${tone[status] || 'plain'}">${esc(status)}</span></td>
          <td>${s && s.masuk ? fmtTime(toDate(s.masuk.time)) : ''}</td>
          <td class="small">${visits}</td>
          <td>${s && s.pulang ? fmtTime(toDate(s.pulang.time)) : ''}</td>
          <td class="num">${s && s.lateMinutes ? fmtMinutes(s.lateMinutes) : ''}</td>
          <td class="num">${ot ? fmtMinutes(ot.overtimeMinutes) : ''}</td>
          <td class="small muted">${notes.join(' · ')}</td>
        </tr>`;
      }).join('')}</tbody>
    </table></div>`,
  });
}

// ------------------------------------------------------------ Excel

function exportExcel() {
  if (typeof XLSX === 'undefined') return toast('Pustaka Excel belum termuat. Periksa koneksi lalu muat ulang halaman.', 'err');
  const data = compute();
  const company = store.company?.name || '';
  const recapRows = data.map(({ emp, r }) => ({
    'Nomor karyawan': emp.employeeNo || '', Nama: emp.name, Jabatan: emp.position || '', 'Kebijakan presensi': POLICY_LABEL[emp.policy],
    'Jadwal': `${emp.scheduleStart}-${emp.scheduleEnd}`, 'Hadir (hari)': r.present, 'Tidak hadir (hari)': r.absentDays,
    'Telat (kali)': r.lateCount, 'Telat (menit)': r.lateMinutes, 'Pulang awal (kali)': r.earlyCount, 'Pulang awal (menit)': r.earlyMinutes,
    'Lembur disetujui (menit)': r.overtimeMinutes, 'Izin (hari kerja)': r.izinDays, 'Sakit (hari kerja)': r.sakitDays,
    'Absen darurat (kali)': r.daruratCount, 'Tanpa absen pulang (hari)': r.noCheckout,
  }));
  const dailyRows = [];
  for (const { emp, shifts } of data) {
    for (const { d, s, status, ot } of dayRows(emp, shifts)) {
      dailyRows.push({
        Tanggal: dateKey(d), Hari: DAYS_SHORT[isoWeekday(d) - 1], 'Nomor karyawan': emp.employeeNo || '', Nama: emp.name, Status: status,
        Masuk: s && s.masuk ? fmtTime(toDate(s.masuk.time)).replace('.', ':') : '', Pulang: s && s.pulang ? fmtTime(toDate(s.pulang.time)).replace('.', ':') : '',
        Lokasi: s ? s.visits.map((v) => v.projectName).join(' > ') : '', 'Telat (menit)': s ? s.lateMinutes : '', 'Lembur disetujui (menit)': ot ? ot.overtimeMinutes : '',
        Sumber: s ? s.sources.join(', ') : '',
      });
    }
  }
  const eventRows = [...state.events].sort((a, b) => toDate(a.time) - toDate(b.time)).map((e) => ({
    Waktu: `${dateKey(toDate(e.time))} ${fmtTime(toDate(e.time)).replace('.', ':')}`, 'Tanggal shift': e.date,
    Nama: employeeById(e.employeeId)?.name || e.employeeId, Jenis: KIND_LABEL[e.kind] || e.kind, Lokasi: e.projectName || '',
    'Jarak (m)': e.distance == null ? '' : Math.round(e.distance), 'Dalam radius': e.inRadius ? 'Ya' : 'Tidak', Sumber: e.source,
    Lintang: e.lat, Bujur: e.lng,
  }));
  const wb = XLSX.utils.book_new();
  const add = (rows, name) => {
    const ws = XLSX.utils.json_to_sheet(rows.length ? rows : [{ Info: 'Tidak ada data' }]);
    ws['!cols'] = Object.keys(rows[0] || { Info: '' }).map((k) => ({ wch: Math.max(10, Math.min(36, k.length + 4)) }));
    XLSX.utils.book_append_sheet(wb, ws, name);
  };
  add(recapRows, 'Rekap');
  add(dailyRows, 'Harian');
  add(eventRows, 'Kejadian');
  const out = XLSX.write(wb, { bookType: 'xlsx', type: 'array' });
  const safe = company.replace(/[^\w\- ]+/g, '').trim().replace(/\s+/g, '-') || 'perusahaan';
  download(`Rekap-presensi-${safe}-${state.month}.xlsx`, new Blob([out], { type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' }));
  toast('Rekap diunduh.');
}
