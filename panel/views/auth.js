// Halaman masuk / daftar admin (Google atau email + password), dan lupa password.
import {
  auth, signInWithEmailAndPassword, createUserWithEmailAndPassword, signInWithPopup, GoogleAuthProvider,
  sendPasswordResetEmail, updateProfile, sendEmailVerification, errorText,
} from '../lib/firebase.js';
import { $, showError, busy, toast } from '../lib/ui.js';
import { markSvg } from '../app.js';
import { markVerificationSent } from './verify.js';

const GOOGLE_SVG = '<svg width="18" height="18" viewBox="0 0 48 48"><path fill="#FFC107" d="M43.6 20.5H42V20H24v8h11.3C33.7 32.7 29.2 36 24 36c-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.2-.1-2.3-.4-3.5z"/><path fill="#FF3D00" d="m6.3 14.7 6.6 4.8C14.7 15.1 19 12 24 12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 16.3 4 9.7 8.3 6.3 14.7z"/><path fill="#4CAF50" d="M24 44c5.2 0 9.9-2 13.4-5.2l-6.2-5.2C29.2 35.1 26.7 36 24 36c-5.2 0-9.6-3.3-11.3-7.9l-6.5 5C9.5 39.6 16.2 44 24 44z"/><path fill="#1976D2" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.2-2.2 4.2-4.1 5.6l6.2 5.2C37 39.2 44 34 44 24c0-1.2-.1-2.3-.4-3.5z"/></svg>';

// Tautan "Daftarkan perusahaan" di halaman depan membuka panel dengan #daftar.
let mode = location.hash === '#daftar' ? 'register' : 'login'; // login | register | reset

export function renderAuth() {
  document.title = 'Masuk · Presentia Admin';
  $('#root').innerHTML = `
    <div class="auth">
      <section class="auth-hero">
        <div class="brand" style="color:#fff">${markSvg(34)}<b style="font-size:19px">presentia</b><span class="auth-tag">Panel Admin</span></div>
        <div>
          <h1>Presensi karyawan proyek, terverifikasi wajah dan lokasi.</h1>
        </div>
        <div class="small" style="color:rgba(255,255,255,.72)">Aplikasi karyawan tersedia di Android.</div>
        <div class="ring"></div><div class="ring r2"></div>
      </section>
      <section class="auth-main"><div class="auth-card" id="authCard"></div></section>
    </div>`;
  draw();
}

function draw() {
  const card = $('#authCard');
  if (mode === 'reset') {
    card.innerHTML = `
      <h2>Atur ulang password</h2>
      <p class="muted">Kami kirimkan tautan untuk membuat password baru ke email Anda.</p>
      <form class="stack" id="resetForm" novalidate>
        <div class="error" id="err" hidden></div>
        <div class="field"><label for="email">Email</label><input id="email" type="email" autocomplete="email" required></div>
        <button class="btn primary block" type="submit">Kirim tautan</button>
        <button class="link-btn" type="button" id="back">Kembali ke halaman masuk</button>
      </form>`;
    $('#back').onclick = () => { mode = 'login'; draw(); };
    $('#resetForm').onsubmit = async (e) => {
      e.preventDefault();
      const btn = e.submitter;
      await busy(btn, async () => {
        try {
          await sendPasswordResetEmail(auth, $('#email').value.trim());
          toast('Tautan atur ulang password sudah dikirim. Periksa email Anda.');
          mode = 'login';
          draw();
        } catch (err) { showError($('#err'), errorText(err)); }
      });
    };
    return;
  }

  const register = mode === 'register';
  card.innerHTML = `
    <h2>${register ? 'Buat akun admin' : 'Masuk ke panel admin'}</h2>
    <p class="muted">${register ? 'Setelah mendaftar, buat profil perusahaan atau gabung dengan kode admin.' : 'Kelola presensi karyawan perusahaan Anda.'}</p>
    <div class="tabs" role="tablist">
      <button type="button" class="${register ? '' : 'active'}" data-mode="login">Masuk</button>
      <button type="button" class="${register ? 'active' : ''}" data-mode="register">Daftar</button>
    </div>
    <button class="btn block" id="google" type="button">${GOOGLE_SVG} Lanjutkan dengan Google</button>
    <div class="or">atau dengan email</div>
    <form class="stack" id="authForm" novalidate>
      <div class="error" id="err" hidden></div>
      ${register ? '<div class="field"><label for="name">Nama lengkap</label><input id="name" autocomplete="name" required></div>' : ''}
      <div class="field"><label for="email">Email</label><input id="email" type="email" autocomplete="email" required></div>
      <div class="field"><label for="password">Password</label><input id="password" type="password" autocomplete="${register ? 'new-password' : 'current-password'}" required>
        ${register ? '<div class="help">Minimal 8 karakter.</div>' : ''}</div>
      <button class="btn primary block" type="submit">${register ? 'Daftar' : 'Masuk'}</button>
      ${register ? '' : '<button class="link-btn" type="button" id="forgot">Lupa password?</button>'}
    </form>`;

  card.querySelectorAll('[data-mode]').forEach((b) => { b.onclick = () => { mode = b.dataset.mode; draw(); }; });
  if (!register) $('#forgot').onclick = () => { mode = 'reset'; draw(); };
  $('#google').onclick = (e) => busy(e.currentTarget, async () => {
    try { await signInWithPopup(auth, new GoogleAuthProvider()); } catch (err) { showError($('#err'), errorText(err)); }
  });
  $('#authForm').onsubmit = async (e) => {
    e.preventDefault();
    const email = $('#email').value.trim();
    const password = $('#password').value;
    if (register) {
      const name = $('#name').value.trim();
      if (!name) return showError($('#err'), 'Isi nama lengkap.');
      if (password.length < 8) return showError($('#err'), 'Password minimal 8 karakter.');
    }
    await busy(e.submitter, async () => {
      try {
        if (register) {
          // Dokumen akun (users/{uid}) baru dibuat setelah email terverifikasi; lihat app.js.
          // Ambil nama sebelum membuat akun: begitu akun dibuat, layar verifikasi menggantikan formulir ini.
          const name = $('#name').value.trim();
          const cred = await createUserWithEmailAndPassword(auth, email, password);
          await updateProfile(cred.user, { displayName: name });
          auth.languageCode = 'id';
          await sendEmailVerification(cred.user);
          markVerificationSent(cred.user.uid);
        } else {
          await signInWithEmailAndPassword(auth, email, password);
        }
      } catch (err) {
        // Setelah akun dibuat formulir ini sudah diganti layar verifikasi; tampilkan galat sebagai toast.
        const el = $('#err');
        if (el) showError(el, errorText(err)); else toast(errorText(err));
      }
    });
  };
}
