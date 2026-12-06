// Pengajuan: semua izin, sakit, absen darurat dan lembur. Admin bisa memutuskan, mengubah keputusan
// atau membatalkan. Menyetujui absen darurat mencatat kehadirannya (satu kejadian per pengajuan).
import { db, doc, getDoc, writeBatch, serverTimestamp, errorText } from '../lib/firebase.js';
import {
  $, esc, initials, toast, openDialog, showError, busy, toDate, fmtDate, fmtDateTime, fmtTime, fmtMinutes, fmtMeters, parseKey,
} from '../lib/ui.js';
import { REQUEST_LABEL, CATEGORY_LABEL, STATUS_LABEL, KIND_LABEL, requestDays } from '../lib/attendance.js';
import { loadGoogleMaps, showMapError, mapThemeStyles } from '../lib/maps.js';
import { onThemeChange } from '../lib/theme.js';
import { store, employeeById } from '../app.js';

const filters = { status: 'menunggu', type: '', q: '' };
let root;

export function requestWhen(r) {
  if (r.type === 'darurat') return `${KIND_LABEL[r.attendanceKind] || 'Masuk'} · ${fmtDateTime(toDate(r.eventTime || r.createdAt))}`;
  if (r.type === 'lembur') return `${fmtDate(r.date ? parseKey(r.date) : toDate(r.createdAt))} · ${fmtMinutes(r.overtimeMinutes)}`;
  if (!r.startDate) return '—';
  const a = parseKey(r.startDate), b = parseKey(r.endDate || r.startDate);
  return r.startDate === r.endDate || !r.endDate ? fmtDate(a) : `${fmtDate(a)} – ${fmtDate(b)} (${requestDays(r)} hari)`;
}

export function statusBadge(s) {
  const tone = { menunggu: 'warn', disetujui: 'ok', ditolak: 'off', dibatalkan: 'plain' }[s] || 'plain';
  return `<span class="badge ${tone}">${esc(STATUS_LABEL[s] || s)}</span>`;
}

export const typeLabel = (r) => REQUEST_LABEL[r.type] + (r.type === 'izin' && r.category ? ` · ${CATEGORY_LABEL[r.category] || r.category}` : '');

export default {
  mount(el) {
    root = el;
    el.innerHTML = `
      <div class="page-head"><div class="titles"><h1>Pengajuan</h1><div class="sub">Pengajuan biasanya diputuskan atasan di aplikasi. Yang tanpa atasan masuk ke admin.</div></div></div>
      <div class="toolbar">
        <div class="field grow"><label for="rq">Cari nama karyawan</label><input id="rq" type="search" autocomplete="off" value="${esc(filters.q)}"></div>
        <div class="field"><label for="rs">Status</label><select id="rs">
          <option value="menunggu">Menunggu</option><option value="admin">Menunggu admin</option><option value="disetujui">Disetujui</option>
          <option value="ditolak">Ditolak</option><option value="dibatalkan">Dibatalkan</option><option value="">Semua</option></select></div>
        <div class="field"><label for="rt">Jenis</label><select id="rt">
          <option value="">Semua jenis</option><option value="izin">Izin</option><option value="sakit">Sakit</option><option value="darurat">Absen darurat</option><option value="lembur">Lembur</option></select></div>
      </div>
      <div class="card"><div class="table-wrap"><table class="data">
        <thead><tr><th>Karyawan</th><th>Jenis</th><th>Tanggal</th><th>Diajukan</th><th>Peninjau</th><th>Status</th></tr></thead>
        <tbody id="reqRows"></tbody>
      </table></div></div>`;
    $('#rs').value = filters.status;
    $('#rt').value = filters.type;
    $('#rq').oninput = (e) => { filters.q = e.target.value; this.update(); };
    $('#rs').onchange = (e) => { filters.status = e.target.value; this.update(); };
    $('#rt').onchange = (e) => { filters.type = e.target.value; this.update(); };
    $('#reqRows').onclick = (e) => { const tr = e.target.closest('tr[data-id]'); if (tr) openRequest(tr.dataset.id); };
  },

  update() {
    if (!root || !root.isConnected) return;
    const rows = $('#reqRows');
    if (!store.ready.requests) { rows.innerHTML = '<tr><td colspan="6" class="empty">Memuat…</td></tr>'; return; }
    const q = filters.q.trim().toLowerCase();
    const list = store.requests.filter((r) => {
      if (filters.status === 'admin') { if (r.status !== 'menunggu' || r.approverId) return false; } else if (filters.status && r.status !== filters.status) return false;
      if (filters.type && r.type !== filters.type) return false;
      return !q || String(r.employeeName || '').toLowerCase().includes(q);
    }).sort((a, b) => toDate(b.createdAt) - toDate(a.createdAt));
    if (!list.length) { rows.innerHTML = '<tr><td colspan="6" class="empty">Tidak ada pengajuan.</td></tr>'; return; }
    rows.innerHTML = list.map((r) => `<tr class="click" data-id="${esc(r.id)}">
      <td><div class="who-cell"><div class="avatar">${esc(initials(r.employeeName))}</div><div><div class="name">${esc(r.employeeName)}</div><div class="tiny muted">${esc(r.position || '')}</div></div></div></td>
      <td>${esc(typeLabel(r))}</td>
      <td class="small">${esc(requestWhen(r))}</td>
      <td class="small nowrap">${esc(fmtDateTime(toDate(r.createdAt)))}</td>
      <td class="small">${r.approverId ? esc(r.approverName || employeeById(r.approverId)?.name || '—') : '<span class="badge blue">Admin</span>'}</td>
      <td>${statusBadge(r.status)}</td>
    </tr>`).join('');
  },
};

// ------------------------------------------------------------ detail & keputusan

export function openRequest(id) {
  const r = store.requests.find((x) => x.id === id);
  if (!r) return;
  const facts = [
    ['Karyawan', `${r.employeeName}${r.employeeNo ? ` (${r.employeeNo})` : ''}`],
    ['Jabatan', r.position || '—'],
    ['Jenis', typeLabel(r)],
    ['Tanggal', requestWhen(r)],
    ['Proyek / lokasi', r.projectName || '—'],
    ['Diajukan', fmtDateTime(toDate(r.createdAt))],
    ['Peninjau', r.approverId ? (r.approverName || '—') : 'Admin (tanpa atasan)'],
  ];
  if (r.type === 'darurat') facts.push(['Jarak dari titik', `${fmtMeters(r.distance)} (radius ${r.radius || '—'} m) · GPS ±${Math.round(r.accuracy || 0)} m`]);
  if (r.type === 'lembur') facts.push(['Jadwal pulang / pulang', `${r.scheduleEnd || '—'} / ${fmtTime(toDate(r.checkoutTime))}`]);
  if (r.status !== 'menunggu' && r.reviewedByName) facts.push([r.status === 'dibatalkan' ? 'Dibatalkan oleh' : 'Diputuskan oleh', `${r.reviewedByName} · ${fmtDateTime(toDate(r.reviewedAt))}`]);
  if (r.reviewNote) facts.push(['Catatan peninjau', r.reviewNote]);

  const pending = r.status === 'menunggu';
  openDialog({
    title: typeLabel(r),
    sub: r.employeeName,
    wide: r.type === 'darurat',
    body: `<div class="dlg-body">
      <div style="margin-bottom:12px">${statusBadge(r.status)}</div>
      <dl class="facts">${facts.map(([k, v]) => `<dt>${esc(k)}</dt><dd>${esc(v)}</dd>`).join('')}</dl>
      <div class="section-title">Alasan</div>
      <p style="margin:0;white-space:pre-wrap">${esc(r.reason || '—')}</p>
      ${r.hasPhoto ? '<div class="section-title">Foto pendukung</div><div id="rPhoto" class="small muted">Memuat foto…</div>' : ''}
      ${r.type === 'darurat' && r.lat != null ? '<div class="section-title">Lokasi saat pengajuan</div><div class="map small" id="rMap"></div>' : ''}
      <div class="field" style="margin-top:16px"><label for="rNote">Catatan untuk karyawan</label><textarea id="rNote" rows="2"></textarea><div class="help">Opsional, terlihat oleh karyawan di aplikasi.</div></div>
      ${!pending ? '<div class="notice" style="margin-top:12px">Pengajuan ini sudah diputuskan. Sebagai admin Anda tetap bisa mengubah keputusan atau membatalkannya.</div>' : ''}
      <div class="error" data-err hidden style="margin-top:12px"></div>
    </div>
    <div class="dlg-foot">
      ${r.status !== 'dibatalkan' ? '<button class="btn left" data-set="dibatalkan">Batalkan pengajuan</button>' : ''}
      ${r.status !== 'ditolak' ? '<button class="btn danger" data-set="ditolak">Tolak</button>' : ''}
      ${r.status !== 'disetujui' ? '<button class="btn primary" data-set="disetujui">Setujui</button>' : ''}
    </div>`,
    async onMount(el, close) {
      if (r.type === 'darurat' && r.lat != null) {
        const mapEl = el.querySelector('#rMap');
        loadGoogleMaps().then((gmaps) => {
          if (!el.isConnected) return;
          const userPos = { lat: r.lat, lng: r.lng };
          const map = new gmaps.Map(mapEl, {
            center: userPos,
            zoom: 16,
            styles: mapThemeStyles(),
            mapTypeControl: false,
            streetViewControl: false,
            fullscreenControl: false,
          });
          const unsubTheme = onThemeChange((dark) => {
            if (!el.isConnected) return unsubTheme();
            map.setOptions({ styles: mapThemeStyles(dark) });
          });
          new gmaps.Marker({
            position: userPos,
            map,
            title: 'Posisi karyawan',
            icon: {
              path: gmaps.SymbolPath.CIRCLE,
              scale: 7,
              fillColor: '#2F6BE0',
              fillOpacity: 1,
              strokeColor: '#FFFFFF',
              strokeWeight: 3,
            },
          });
          if (r.projectLat != null && r.projectLng != null) {
            const projPos = { lat: r.projectLat, lng: r.projectLng };
            const circle = new gmaps.Circle({
              map,
              center: projPos,
              radius: r.radius || 100,
              strokeColor: '#0E6B63',
              strokeOpacity: 0.75,
              strokeWeight: 1.6,
              fillColor: '#0E6B63',
              fillOpacity: 0.15,
            });
            const bounds = new gmaps.LatLngBounds();
            bounds.extend(userPos);
            bounds.union(circle.getBounds());
            map.fitBounds(bounds, 32);
            gmaps.event.addListenerOnce(map, 'idle', () => {
              if (map.getZoom() > 17) map.setZoom(17);
            });
          }
        }).catch((e) => showMapError(mapEl, e.message));
      }
      el.querySelector('.dlg-foot').onclick = async (ev) => {
        const b = ev.target.closest('[data-set]');
        if (!b) return;
        await busy(b, async () => {
          try {
            await decide(r, b.dataset.set, el.querySelector('#rNote').value.trim());
            toast(`Pengajuan ${STATUS_LABEL[b.dataset.set].toLowerCase()}.`);
            close();
          } catch (ex) { showError(el.querySelector('[data-err]'), errorText(ex)); }
        });
      };
      if (r.hasPhoto) {
        try {
          const snap = await getDoc(doc(db, `companies/${store.cid}/requestPhotos/${r.id}`));
          const slot = el.querySelector('#rPhoto');
          if (slot) slot.outerHTML = snap.exists() ? `<img class="photo" alt="Foto pendukung ${esc(r.photoName || '')}" src="data:image/jpeg;base64,${snap.data().data}">` : '<div class="small muted">Foto tidak ditemukan.</div>';
        } catch { const slot = el.querySelector('#rPhoto'); if (slot) slot.textContent = 'Foto tidak bisa dimuat.'; }
      }
    },
  });
}

async function decide(r, status, note) {
  const base = `companies/${store.cid}`;
  const b = writeBatch(db);
  b.update(doc(db, `${base}/requests/${r.id}`), {
    status, reviewedBy: store.user.uid, reviewedByName: `${store.profile?.name || 'Admin'} (admin)`, reviewedAt: serverTimestamp(), reviewNote: note || null,
  });
  if (r.type === 'darurat') {
    const evRef = doc(db, `${base}/attendance/${r.id}`);
    const exists = (await getDoc(evRef)).exists();
    if (status === 'disetujui' && !exists) b.set(evRef, emergencyEvent(r));
    if (status !== 'disetujui' && exists) b.delete(evRef);
  }
  await b.commit();
}

// Kejadian presensi dari absen darurat yang disetujui (ID = ID pengajuan).
export function emergencyEvent(r) {
  const date = r.eventDate;
  return {
    employeeId: r.employeeId, uid: r.uid, date, month: date.slice(0, 7), kind: r.attendanceKind || 'masuk',
    projectId: r.projectId || null, projectName: r.projectName || '', time: r.eventTime || r.createdAt, serverTime: serverTimestamp(),
    lat: r.lat, lng: r.lng, accuracy: r.accuracy || 0, distance: r.distance ?? null, inRadius: false, source: 'darurat', deviceId: '',
    requestId: r.id, lateMinutes: r.lateMinutes || 0, earlyMinutes: r.earlyMinutes || 0, overtimeMinutes: r.overtimeMinutes || 0,
  };
}
