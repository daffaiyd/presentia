// Proyek & kantor: daftar, tambah/ubah dengan peta (titik + radius), penugasan karyawan.
import { db, doc, setDoc, updateDoc, collection, writeBatch, serverTimestamp, errorText } from '../lib/firebase.js';
import { $, esc, toast, openDialog, confirmDialog, showError, busy, fmtDate, parseKey } from '../lib/ui.js';
import { TILE_URL, TILE_ATTRIBUTION } from '../config.js';
import { store } from '../app.js';

let root;
let showDone = false;

export default {
  mount(el) {
    root = el;
    el.innerHTML = `
      <div class="page-head">
        <div class="titles"><h1>Proyek & lokasi</h1><div class="sub">Titik dan radius tempat karyawan melakukan presensi. Kantor pusat juga bisa didaftarkan sebagai lokasi.</div></div>
        <label class="check"><input type="checkbox" id="showDone" ${showDone ? 'checked' : ''}> Tampilkan yang selesai</label>
        <button class="btn primary" id="addProj">+ Tambah lokasi</button>
      </div>
      <div class="card"><div class="table-wrap"><table class="data">
        <thead><tr><th>Nama</th><th>Pemilik proyek</th><th>Alamat</th><th class="num">Radius</th><th class="num">Karyawan</th><th>Periode</th><th>Status</th></tr></thead>
        <tbody id="projRows"></tbody>
      </table></div></div>`;
    $('#addProj').onclick = () => openProjectForm(null);
    $('#showDone').onchange = (e) => { showDone = e.target.checked; this.update(); };
    $('#projRows').onclick = (e) => {
      const tr = e.target.closest('tr[data-id]');
      if (tr) openProjectForm(store.projects.find((p) => p.id === tr.dataset.id));
    };
  },

  update() {
    if (!root || !root.isConnected) return;
    const rows = $('#projRows');
    if (!store.ready.projects) { rows.innerHTML = '<tr><td colspan="7" class="empty">Memuat…</td></tr>'; return; }
    const list = store.projects.filter((p) => showDone || p.status !== 'selesai').sort((a, b) => a.name.localeCompare(b.name, 'id'));
    if (!list.length) {
      rows.innerHTML = `<tr><td colspan="7" class="empty">${store.projects.length ? 'Tidak ada lokasi aktif.' : 'Belum ada proyek. Tambahkan lokasi pertama Anda — proyek atau kantor.'}</td></tr>`;
      return;
    }
    rows.innerHTML = list.map((p) => {
      const n = store.employees.filter((e) => e.status === 'aktif' && (e.projectIds || []).includes(p.id)).length;
      const period = p.startDate || p.endDate ? `${p.startDate ? fmtDate(parseKey(p.startDate)) : '…'} – ${p.endDate ? fmtDate(parseKey(p.endDate)) : '…'}` : '—';
      return `<tr class="click" data-id="${esc(p.id)}">
        <td><b>${esc(p.name)}</b><div class="tiny muted">${p.type === 'kantor' ? 'Kantor' : 'Proyek'}</div></td>
        <td>${esc(p.clientName || '—')}</td>
        <td class="small">${esc(p.address || '—')}</td>
        <td class="num">${p.radius} m</td>
        <td class="num">${n}</td>
        <td class="small nowrap">${esc(period)}</td>
        <td>${p.status === 'aktif' ? '<span class="badge ok">Aktif</span>' : '<span class="badge plain">Selesai</span>'}</td>
      </tr>`;
    }).join('');
  },
};

function defaultCenter() {
  const p = store.projects[0];
  return p ? [p.lat, p.lng] : [-6.2, 106.8166];
}

export function openProjectForm(p) {
  const edit = !!p;
  const v = p || { name: '', type: 'proyek', clientName: '', address: '', radius: 100, status: 'aktif', startDate: '', endDate: '' };
  let center = edit ? [p.lat, p.lng] : null;
  const assigned = new Set(edit ? store.employees.filter((e) => (e.projectIds || []).includes(p.id)).map((e) => e.id) : []);
  const people = store.employees.filter((e) => e.status === 'aktif').sort((a, b) => a.name.localeCompare(b.name, 'id'));

  openDialog({
    title: edit ? p.name : 'Tambah lokasi',
    sub: edit ? (p.type === 'kantor' ? 'Kantor' : 'Proyek') : '',
    wide: true,
    body: `<form id="projForm" novalidate>
      <div class="dlg-body">
        <div class="error" data-err hidden></div>
        <div class="form-grid">
          <div class="field"><label for="pName">Nama</label><input id="pName" value="${esc(v.name)}" required></div>
          <div class="field"><label for="pType">Jenis</label>
            <select id="pType"><option value="proyek" ${v.type === 'proyek' ? 'selected' : ''}>Proyek</option><option value="kantor" ${v.type === 'kantor' ? 'selected' : ''}>Kantor</option></select></div>
          <div class="field"><label for="pClient">Pemilik proyek</label><input id="pClient" value="${esc(v.clientName)}"><div class="help">Pemberi tugas / owner, mis. instansi atau developer.</div></div>
          <div class="field"><label for="pAddr">Alamat</label><input id="pAddr" value="${esc(v.address)}"></div>
          <div class="field full"><label for="pSearch">Cari lokasi di peta</label>
            <div style="display:flex;gap:8px"><input id="pSearch" autocomplete="off" style="flex:1"><button type="button" class="btn" id="pFind">Cari</button><button type="button" class="btn" id="pHere">Lokasi saya</button></div>
            <div id="pResults" class="check-list" hidden></div></div>
          <div class="field full">
            <div class="map" id="pMap"></div>
            <div class="help" id="pCoord">${center ? '' : 'Klik peta untuk menentukan titik pusat lokasi.'}</div></div>
          <div class="field"><label for="pRadius">Radius presensi</label>
            <div style="display:flex;gap:10px;align-items:center"><input id="pRadius" type="range" min="20" max="1000" step="10" value="${v.radius}" style="flex:1;accent-color:var(--primary)"><b id="pRadiusVal" class="nowrap">${v.radius} m</b></div>
            <div class="help">Karyawan harus berada dalam lingkaran ini untuk presensi di lokasi.</div></div>
          <div class="field"><label for="pStatus">Status</label>
            <select id="pStatus"><option value="aktif" ${v.status === 'aktif' ? 'selected' : ''}>Aktif</option><option value="selesai" ${v.status === 'selesai' ? 'selected' : ''}>Selesai</option></select></div>
          <div class="field"><label for="pStart">Tanggal mulai</label><input id="pStart" type="date" value="${esc(v.startDate || '')}"></div>
          <div class="field"><label for="pEnd">Tanggal selesai</label><input id="pEnd" type="date" value="${esc(v.endDate || '')}"></div>
          <div class="field full"><span class="label">Karyawan yang presensi di sini</span>
            ${people.length ? `<div class="check-list">${people.map((e) => `<label><input type="checkbox" value="${esc(e.id)}" ${assigned.has(e.id) ? 'checked' : ''}> ${esc(e.name)} <span class="tiny muted">${esc(e.position || '')}</span></label>`).join('')}</div>` : '<div class="notice">Belum ada karyawan. Anda bisa menugaskan mereka nanti dari menu Karyawan.</div>'}</div>
        </div>
      </div>
      <div class="dlg-foot">
        ${edit ? '<button type="button" class="btn danger left" data-del>Hapus</button>' : ''}
        <button type="button" class="btn" data-close>Batal</button><button type="submit" class="btn primary">${edit ? 'Simpan' : 'Tambah lokasi'}</button>
      </div>
    </form>`,
    onMount(el, close) {
      const err = el.querySelector('[data-err]');
      const radiusInput = el.querySelector('#pRadius');
      const map = L.map(el.querySelector('#pMap'), { zoomControl: true }).setView(center || defaultCenter(), center ? 17 : 12);
      L.tileLayer(TILE_URL, { maxZoom: 20, attribution: TILE_ATTRIBUTION }).addTo(map);
      let marker = null, circle = null;
      const draw = () => {
        if (!center) return;
        const r = Number(radiusInput.value);
        if (!marker) {
          marker = L.marker(center, { draggable: true }).addTo(map);
          marker.on('dragend', () => { const ll = marker.getLatLng(); center = [ll.lat, ll.lng]; draw(); });
          circle = L.circle(center, { radius: r, color: '#0E6B63', weight: 1.6, fillColor: '#0E6B63', fillOpacity: 0.15 }).addTo(map);
        }
        marker.setLatLng(center);
        circle.setLatLng(center).setRadius(r);
        el.querySelector('#pCoord').textContent = `Titik pusat: ${center[0].toFixed(6)}, ${center[1].toFixed(6)} · geser penanda atau klik peta untuk memindahkan.`;
      };
      const setCenter = (lat, lng, zoom) => { center = [lat, lng]; draw(); map.setView(center, zoom || Math.max(map.getZoom(), 17)); };
      map.on('click', (e) => setCenter(e.latlng.lat, e.latlng.lng, map.getZoom()));
      setTimeout(() => { map.invalidateSize(); draw(); if (center) map.fitBounds(circle.getBounds(), { padding: [24, 24] }); }, 50);
      radiusInput.oninput = () => { el.querySelector('#pRadiusVal').textContent = `${radiusInput.value} m`; draw(); };

      // Pencarian alamat lewat Nominatim (OpenStreetMap).
      const results = el.querySelector('#pResults');
      const find = async () => {
        const q = el.querySelector('#pSearch').value.trim();
        if (!q) return;
        results.hidden = false;
        results.innerHTML = '<div class="small muted" style="padding:6px 8px">Mencari…</div>';
        try {
          const r = await fetch(`https://nominatim.openstreetmap.org/search?format=json&limit=5&countrycodes=id&accept-language=id&q=${encodeURIComponent(q)}`);
          const list = await r.json();
          results.innerHTML = list.length ? list.map((x, i) => `<label data-i="${i}" style="display:block">${esc(x.display_name)}</label>`).join('') : '<div class="small muted" style="padding:6px 8px">Tidak ditemukan. Coba kata kunci lain atau klik langsung di peta.</div>';
          results.querySelectorAll('[data-i]').forEach((row) => {
            row.onclick = () => {
              const x = list[Number(row.dataset.i)];
              setCenter(Number(x.lat), Number(x.lon), 17);
              if (!el.querySelector('#pAddr').value.trim()) el.querySelector('#pAddr').value = x.display_name;
              results.hidden = true;
            };
          });
        } catch { results.innerHTML = '<div class="small muted" style="padding:6px 8px">Pencarian gagal. Periksa koneksi internet.</div>'; }
      };
      el.querySelector('#pFind').onclick = find;
      el.querySelector('#pSearch').onkeydown = (e) => { if (e.key === 'Enter') { e.preventDefault(); find(); } };
      el.querySelector('#pHere').onclick = () => {
        if (!navigator.geolocation) return toast('Browser tidak mendukung lokasi.', 'err');
        navigator.geolocation.getCurrentPosition(
          (pos) => setCenter(pos.coords.latitude, pos.coords.longitude, 18),
          () => toast('Lokasi tidak bisa diambil. Izinkan akses lokasi di browser.', 'err'),
          { enableHighAccuracy: true, timeout: 15000 },
        );
      };

      if (edit) {
        el.querySelector('[data-del]').onclick = async () => {
          const users = store.employees.filter((e) => (e.projectIds || []).includes(p.id));
          if (!(await confirmDialog({ title: 'Hapus lokasi?', html: `${esc(p.name)} dihapus${users.length ? ` dan dilepas dari ${users.length} karyawan` : ''}. Riwayat presensi di lokasi ini tetap tersimpan. Untuk proyek yang sudah rampung, cukup ubah status menjadi <b>Selesai</b>.`, ok: 'Hapus', danger: true }))) return;
          try {
            const b = writeBatch(db);
            users.forEach((e) => b.update(doc(db, `companies/${store.cid}/employees/${e.id}`), { projectIds: e.projectIds.filter((x) => x !== p.id), updatedAt: serverTimestamp() }));
            b.delete(doc(db, `companies/${store.cid}/projects/${p.id}`));
            await b.commit();
            toast('Lokasi dihapus.');
            close();
          } catch (ex) { toast(errorText(ex), 'err'); }
        };
      }

      el.querySelector('#projForm').onsubmit = async (ev) => {
        ev.preventDefault();
        const data = {
          name: el.querySelector('#pName').value.trim(),
          type: el.querySelector('#pType').value,
          clientName: el.querySelector('#pClient').value.trim(),
          address: el.querySelector('#pAddr').value.trim(),
          radius: Number(radiusInput.value),
          status: el.querySelector('#pStatus').value,
          startDate: el.querySelector('#pStart').value,
          endDate: el.querySelector('#pEnd').value,
        };
        if (!data.name) return showError(err, 'Isi nama lokasi.');
        if (!center) return showError(err, 'Tentukan titik lokasi: klik peta, cari alamat, atau pakai lokasi Anda.');
        if (data.startDate && data.endDate && data.endDate < data.startDate) return showError(err, 'Tanggal selesai sebelum tanggal mulai.');
        const chosen = new Set([...el.querySelectorAll('.check-list input:checked')].map((i) => i.value).filter((id) => people.some((e) => e.id === id)));
        await busy(ev.submitter, async () => {
          try {
            const ref = edit ? doc(db, `companies/${store.cid}/projects/${p.id}`) : doc(collection(db, `companies/${store.cid}/projects`));
            const b = writeBatch(db);
            const payload = { ...data, lat: center[0], lng: center[1], updatedAt: serverTimestamp() };
            if (edit) b.update(ref, payload); else b.set(ref, { ...payload, createdAt: serverTimestamp() });
            for (const e of people) {
              const has = (e.projectIds || []).includes(ref.id);
              if (chosen.has(e.id) && !has) b.update(doc(db, `companies/${store.cid}/employees/${e.id}`), { projectIds: [...(e.projectIds || []), ref.id], updatedAt: serverTimestamp() });
              if (!chosen.has(e.id) && has) b.update(doc(db, `companies/${store.cid}/employees/${e.id}`), { projectIds: e.projectIds.filter((x) => x !== ref.id), updatedAt: serverTimestamp() });
            }
            await b.commit();
            toast(edit ? 'Lokasi disimpan.' : `${data.name} ditambahkan.`);
            close();
          } catch (ex) { showError(err, errorText(ex)); }
        });
      };
    },
  });
}

export { setDoc, updateDoc };
