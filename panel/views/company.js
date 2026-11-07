// Perusahaan: profil & pengaturan, daftar admin, undangan admin (khusus pemilik), keluar sebagai admin.
import { db, doc, updateDoc, deleteDoc, setDoc, serverTimestamp, Timestamp, errorText } from '../lib/firebase.js';
import { $, esc, initials, toast, openDialog, confirmDialog, showError, busy, newInviteCode, formatCode, toDate, fmtDateTime } from '../lib/ui.js';
import { store, isOwner, refreshAccount } from '../app.js';

let root;

const view = {
  mount(el) {
    root = el;
    el.innerHTML = `
      <div class="page-head"><div class="titles"><h1>Perusahaan</h1><div class="sub">Profil perusahaan, pengaturan presensi, dan admin panel.</div></div></div>
      <div class="grid cols-2" style="align-items:start">
        <div class="card pad">
          <h2>Profil & pengaturan</h2>
          <form class="stack" id="coForm" novalidate style="margin-top:14px">
            <div class="error" data-err hidden></div>
            <div class="field"><label for="coName">Nama perusahaan</label><input id="coName" required></div>
            <div class="field"><label for="coAddr">Alamat</label><input id="coAddr"></div>
            <div class="form-grid">
              <div class="field"><label for="coPhone">Telepon</label><input id="coPhone" inputmode="tel"></div>
              <div class="field"><label for="coEmail">Email</label><input id="coEmail" type="email"></div>
            </div>
            <div class="field"><label for="coOt">Batas lembur (menit setelah jam pulang)</label><input id="coOt" type="number" min="0" max="240" step="5">
              <div class="help">Pulang lebih lama dari ini setelah jadwal: aplikasi menawarkan pengajuan lembur ke atasan.</div></div>
            <div><button class="btn primary" type="submit">Simpan</button></div>
          </form>
        </div>
        <div class="stack">
          <div class="card">
            <div class="card-head"><h3>Admin panel</h3><button class="btn small" id="inviteAdmin">+ Undang admin</button></div>
            <div id="adminList"></div>
          </div>
          <div class="card" id="adminInvitesCard">
            <div class="card-head"><h3>Kode admin aktif</h3></div>
            <div id="adminInvites"></div>
          </div>
          <div class="card pad" id="leaveCard">
            <h3>Keluar dari perusahaan ini</h3>
            <p class="small muted">Anda tidak lagi bisa membuka panel perusahaan ini. Data perusahaan tidak berubah.</p>
            <button class="btn danger" id="leave">Keluar sebagai admin</button>
          </div>
        </div>
      </div>`;
    fillForm();
    $('#coForm').onsubmit = async (e) => {
      e.preventDefault();
      const err = $('[data-err]', root);
      const name = $('#coName').value.trim();
      const ot = Number($('#coOt').value);
      if (!name) return showError(err, 'Isi nama perusahaan.');
      if (!Number.isInteger(ot) || ot < 0 || ot > 240) return showError(err, 'Batas lembur 0–240 menit.');
      await busy(e.submitter, async () => {
        try {
          await updateDoc(doc(db, 'companies', store.cid), {
            name, address: $('#coAddr').value.trim(), phone: $('#coPhone').value.trim(), email: $('#coEmail').value.trim(), overtimeThreshold: ot, updatedAt: serverTimestamp(),
          });
          showError(err, '');
          toast('Profil perusahaan disimpan.');
          const entry = store.companies.find((c) => c.id === store.cid);
          if (entry) entry.name = name;
        } catch (ex) { showError(err, errorText(ex)); }
      });
    };
    $('#inviteAdmin').onclick = () => createAdminInvite();
    $('#leave').onclick = async (e) => {
      if (!(await confirmDialog({ title: 'Keluar sebagai admin?', html: `Anda tidak lagi bisa mengelola ${esc(store.company?.name || '')}. Pemilik bisa mengundang Anda lagi.`, ok: 'Keluar', danger: true }))) return;
      try {
        await busy(e.target, () => deleteDoc(doc(db, `companies/${store.cid}/admins/${store.user.uid}`)));
        toast('Anda keluar dari perusahaan.');
        await refreshAccount();
      } catch (ex) { toast(errorText(ex), 'err'); }
    };
    $('#adminList').onclick = async (e) => {
      const b = e.target.closest('[data-remove]');
      if (!b) return;
      const a = store.admins.find((x) => x.id === b.dataset.remove);
      if (!(await confirmDialog({ title: 'Keluarkan admin?', html: `${esc(a.name || a.email)} tidak lagi bisa membuka panel perusahaan ini.`, ok: 'Keluarkan', danger: true }))) return;
      try { await busy(b, () => deleteDoc(doc(db, `companies/${store.cid}/admins/${a.id}`))); toast('Admin dikeluarkan.'); } catch (ex) { toast(errorText(ex), 'err'); }
    };
    $('#adminInvites').onclick = async (e) => {
      const b = e.target.closest('[data-revoke]');
      if (!b) return;
      try { await busy(b, () => deleteDoc(doc(db, 'invites', b.dataset.revoke))); toast('Kode dicabut.'); } catch (ex) { toast(errorText(ex), 'err'); }
    };
  },

  update() {
    if (!root || !root.isConnected) return;
    const owner = isOwner();
    if (!$('#coName').value && store.company) fillForm();
    $('#inviteAdmin').hidden = !owner;
    $('#leaveCard').hidden = owner;
    const admins = [...store.admins].sort((a, b) => (a.role === 'owner' ? -1 : b.role === 'owner' ? 1 : (a.name || '').localeCompare(b.name || '', 'id')));
    $('#adminList').innerHTML = `<div class="list">${admins.map((a) => `
      <div class="list-item">
        <div class="avatar">${esc(initials(a.name || a.email))}</div>
        <div class="grow"><b>${esc(a.name || '—')}</b>${a.id === store.user.uid ? ' <span class="tiny muted">(Anda)</span>' : ''}<div class="tiny muted">${esc(a.email || '')}</div></div>
        <span class="badge ${a.role === 'owner' ? 'ok' : 'plain'}">${a.role === 'owner' ? 'Pemilik' : 'Admin'}</span>
        ${owner && a.role !== 'owner' ? `<button class="btn small danger" data-remove="${esc(a.id)}">Keluarkan</button>` : ''}
      </div>`).join('')}</div>`;
    const codes = store.invites.filter((i) => i.type === 'admin' && !i.usedBy && toDate(i.expiresAt) > new Date());
    $('#adminInvitesCard').hidden = !owner || !codes.length;
    $('#adminInvites').innerHTML = `<div class="list">${codes.map((i) => `
      <div class="list-item"><div class="grow"><b style="letter-spacing:1px">${esc(formatCode(i.id))}</b><div class="tiny muted">berlaku s.d. ${esc(fmtDateTime(toDate(i.expiresAt)))}</div></div>
      <button class="btn small danger" data-revoke="${esc(i.id)}">Cabut</button></div>`).join('')}</div>`;
  },
};
export default view;

function fillForm() {
  const c = store.company;
  if (!c || !$('#coName')) return;
  $('#coName').value = c.name || '';
  $('#coAddr').value = c.address || '';
  $('#coPhone').value = c.phone || '';
  $('#coEmail').value = c.email || '';
  $('#coOt').value = c.overtimeThreshold ?? 30;
}

async function createAdminInvite() {
  for (let attempt = 0; attempt < 3; attempt++) {
    const code = newInviteCode();
    const expires = Timestamp.fromMillis(Date.now() + 7 * 86400000);
    try {
      await setDoc(doc(db, 'invites', code), {
        companyId: store.cid, companyName: store.company?.name || '', type: 'admin', createdBy: store.user.uid,
        createdAt: serverTimestamp(), expiresAt: expires, usedBy: null, usedAt: null,
      });
      const msg = `Anda diundang menjadi admin ${store.company?.name || ''} di panel Presentia.\n\n1. Buka ${location.origin}\n2. Daftar atau masuk dengan Google / email.\n3. Pilih "Gabung sebagai admin" dan masukkan kode: ${formatCode(code)}\n\nKode berlaku sampai ${fmtDateTime(toDate(expires))} dan hanya bisa dipakai sekali.`;
      openDialog({
        title: 'Kode admin',
        body: `<div class="dlg-body stack">
          <div class="code">${esc(formatCode(code))}</div>
          <p class="small muted" style="margin:0">Pemegang kode ini bisa mengelola semua karyawan, proyek dan pengajuan. Berikan hanya kepada orang yang Anda tunjuk.</p>
          <div class="field"><span class="label">Pesan</span><textarea readonly rows="7">${esc(msg)}</textarea></div>
        </div>
        <div class="dlg-foot"><button class="btn" data-copy>Salin pesan</button><button class="btn primary" data-close>Selesai</button></div>`,
        onMount(el) {
          el.querySelector('[data-copy]').onclick = async () => { try { await navigator.clipboard.writeText(msg); toast('Pesan disalin.'); } catch { toast('Salin secara manual.', 'err'); } };
        },
      });
      return;
    } catch (ex) { if (attempt === 2) toast(errorText(ex), 'err'); }
  }
}
