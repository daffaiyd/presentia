// Akun admin tanpa perusahaan: buat perusahaan baru atau gabung dengan kode admin.
// Juga pemilih perusahaan untuk admin yang mengelola beberapa perusahaan.
import { db, doc, getDoc, collection, writeBatch, serverTimestamp, errorText } from '../lib/firebase.js';
import { $, esc, showError, busy, openDialog, toast, formatCode } from '../lib/ui.js';
import { store, refreshAccount, selectCompany, logout, markSvg } from '../app.js';

export function renderOnboarding() {
  document.title = 'Mulai · Presentia Admin';
  // Satu jalur utama (buat perusahaan); kode admin tetap terlihat di bawahnya untuk yang diundang.
  $('#root').innerHTML = `
    <div class="auth-main onb">
      <div class="onb-col">
        <div class="brand">${markSvg()}<b>presentia</b></div>
        <h1>Halo, ${esc(store.profile?.name || '')}</h1>
        <p class="muted onb-lead">Buat perusahaan Anda untuk mulai mengelola presensi karyawan.</p>
        <section class="card pad" aria-labelledby="onbCreate">
          <h2 id="onbCreate">Buat perusahaan</h2>
          <p class="muted small">Anda menjadi <b>pemilik</b> dan bisa mengundang admin lain nanti.</p>
          <div id="createSlot"></div>
        </section>
        <div class="or">atau</div>
        <section class="card pad onb-join" aria-labelledby="onbJoin">
          <h3 id="onbJoin">Sudah diundang sebagai admin?</h3>
          <p class="muted small">Masukkan kode admin 8 karakter dari pemilik perusahaan.</p>
          <div id="joinSlot"></div>
        </section>
        <p class="small muted onb-foot">Masuk sebagai ${esc(store.user.email || '')} · <button class="link-btn" id="out">Keluar</button></p>
      </div>
    </div>`;
  $('#out').onclick = () => logout();
  $('#createSlot').innerHTML = createForm();
  $('#joinSlot').innerHTML = joinInline();
  wireCreate($('#createSlot'));
  wireJoin($('#joinSlot'));
}

const createForm = () => `
  <form class="stack" data-create novalidate style="margin-top:12px">
    <div class="error" data-err hidden></div>
    <div class="field"><label for="cName">Nama perusahaan</label><input id="cName" autocomplete="organization" required></div>
    <div class="field"><label for="cAddr">Alamat kantor</label><textarea id="cAddr" rows="3" autocomplete="street-address" required></textarea></div>
    <div class="field"><label for="cPhone">Telepon</label><input id="cPhone" type="tel" inputmode="tel" autocomplete="tel" required></div>
    <button class="btn primary block" type="submit">Buat perusahaan</button>
  </form>`;

/** Kode admin dalam satu baris (kolom + tombol) untuk halaman mulai. */
const joinInline = () => `
  <form class="stack" data-join novalidate style="margin-top:10px">
    <div class="error" data-err hidden></div>
    <div class="onb-join-row">
      <div class="field"><label for="jCode">Kode admin</label><input id="jCode" autocomplete="off" spellcheck="false" maxlength="9" style="text-transform:uppercase;letter-spacing:2px;font-weight:600"></div>
      <button class="btn" type="submit">Gabung</button>
    </div>
  </form>`;

const joinForm = () => `
  <form class="stack" data-join novalidate style="margin-top:12px">
    <div class="error" data-err hidden></div>
    <div class="field"><label for="jCode">Kode admin</label><input id="jCode" autocomplete="off" spellcheck="false" maxlength="9" style="text-transform:uppercase;letter-spacing:2px;font-weight:600"></div>
    <button class="btn primary block" type="submit">Gabung</button>
  </form>`;

function wireCreate(root, onDone) {
  root.querySelector('[data-create]').onsubmit = async (e) => {
    e.preventDefault();
    const err = root.querySelector('[data-err]');
    const name = root.querySelector('#cName').value.trim();
    const address = root.querySelector('#cAddr').value.trim();
    const phone = root.querySelector('#cPhone').value.trim();
    if (!name) return showError(err, 'Isi nama perusahaan.');
    if (!address) return showError(err, 'Isi alamat kantor.');
    if (!phone) return showError(err, 'Isi nomor telepon kantor.');
    if (!/^\+?[\d\s()-]+$/.test(phone) || phone.replace(/\D/g, '').length < 8) return showError(err, 'Nomor telepon tidak valid. Gunakan angka, minimal 8 digit.');
    await busy(e.submitter, async () => {
      try {
        const ref = doc(collection(db, 'companies'));
        const b = writeBatch(db);
        b.set(ref, {
          name, address, phone,
          email: store.user.email || '', overtimeThreshold: 30, createdBy: store.user.uid, createdAt: serverTimestamp(),
        });
        b.set(doc(db, `companies/${ref.id}/admins/${store.user.uid}`), {
          uid: store.user.uid, role: 'owner', name: store.profile?.name || '', email: store.user.email || '', addedAt: serverTimestamp(),
        });
        await b.commit();
        toast(`${name} dibuat. Selamat datang!`);
        onDone && onDone();
        await refreshAccount(ref.id);
        location.hash = '#/proyek';
      } catch (ex) { showError(err, errorText(ex)); }
    });
  };
}

function wireJoin(root, onDone) {
  root.querySelector('[data-join]').onsubmit = async (e) => {
    e.preventDefault();
    const err = root.querySelector('[data-err]');
    const code = root.querySelector('#jCode').value.toUpperCase().replace(/[^A-Z0-9]/g, '');
    if (!code) return showError(err, 'Isi kode admin dari pemilik perusahaan.');
    if (code.length !== 8) return showError(err, 'Kode admin terdiri dari 8 huruf/angka. Periksa lagi kodenya.');
    await busy(e.submitter, async () => {
      try {
        const snap = await getDoc(doc(db, 'invites', code));
        const inv = snap.exists() ? snap.data() : null;
        if (!inv || inv.type !== 'admin') return showError(err, 'Kode admin tidak ditemukan.');
        if (inv.usedBy) return showError(err, 'Kode ini sudah dipakai.');
        if (inv.expiresAt.toDate() < new Date()) return showError(err, 'Kode ini sudah kedaluwarsa. Minta kode baru.');
        if (store.companies.some((c) => c.id === inv.companyId)) return showError(err, 'Anda sudah menjadi admin perusahaan ini.');
        const b = writeBatch(db);
        b.update(doc(db, 'invites', code), { usedBy: store.user.uid, usedAt: serverTimestamp() });
        b.set(doc(db, `companies/${inv.companyId}/admins/${store.user.uid}`), {
          uid: store.user.uid, role: 'admin', name: store.profile?.name || '', email: store.user.email || '', invite: code, addedAt: serverTimestamp(),
        });
        await b.commit();
        toast(`Anda sekarang admin ${inv.companyName}.`);
        onDone && onDone();
        await refreshAccount(inv.companyId);
      } catch (ex) { showError(err, errorText(ex)); }
    });
  };
}

// Daftar perusahaan untuk berpindah, plus buat / gabung.
export function openCompanyPicker() {
  openDialog({
    title: 'Perusahaan Anda',
    body: `<div class="dlg-body">
      <div class="card"><div class="list">
        ${store.companies.map((c) => `
          <div class="list-item click" data-cid="${esc(c.id)}">
            <div class="avatar">${esc(c.name.slice(0, 2).toUpperCase())}</div>
            <div class="grow"><b>${esc(c.name)}</b><div class="tiny muted">${c.role === 'owner' ? 'Pemilik' : 'Admin'}</div></div>
            ${c.id === store.cid ? '<span class="badge ok">Aktif</span>' : ''}
          </div>`).join('')}
      </div></div>
      <div class="section-title">Tambah perusahaan</div>
      <div class="grid cols-2">
        <div class="card pad"><h3>Buat baru</h3>${createForm()}</div>
        <div class="card pad"><h3>Gabung dengan kode admin</h3>${joinForm()}</div>
      </div>
    </div>`,
    wide: true,
    onMount(el, close) {
      el.querySelectorAll('[data-cid]').forEach((row) => {
        row.onclick = async () => { close(); if (row.dataset.cid !== store.cid) await selectCompany(row.dataset.cid); };
      });
      wireCreate(el, close);
      wireJoin(el, close);
    },
  });
}

export { formatCode };
