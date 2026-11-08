// Akun email yang belum diverifikasi: panel baru bisa dipakai setelah tautan di email verifikasi dibuka.
// Akun Google selalu sudah terverifikasi. Aturan Firestore juga menolak akun yang belum terverifikasi.
import { auth, sendEmailVerification, reload, errorText } from '../lib/firebase.js';
import { $, esc, showError, busy, toast } from '../lib/ui.js';
import { logout, markSvg } from '../app.js';

const COOLDOWN = 60; // detik antar pengiriman ulang
const sentKey = (uid) => `presentia.verifySent.${uid}`;

/** Catat waktu email verifikasi dikirim, agar tidak dikirim ulang otomatis saat halaman dimuat ulang. */
export function markVerificationSent(uid) {
  try { sessionStorage.setItem(sentKey(uid), String(Date.now())); } catch {}
}
function lastSent(uid) {
  try { return Number(sessionStorage.getItem(sentKey(uid))) || 0; } catch { return 0; }
}

/** Akun email/password yang emailnya belum diverifikasi. */
export function needsVerification(user) {
  return !!user && !user.emailVerified && user.providerData.some((p) => p.providerId === 'password');
}

let timer = 0;

/** Tampilkan layar verifikasi. onVerified() dipanggil sekali setelah email terverifikasi. */
export function renderVerify(user, onVerified) {
  document.title = 'Verifikasi email · Presentia Admin';
  clearInterval(timer);
  $('#root').innerHTML = `
    <div class="auth-main onb">
      <div class="onb-col">
        <div class="brand">${markSvg()}<b>presentia</b></div>
        <h1>Verifikasi email Anda</h1>
        <p class="muted onb-lead">Kami mengirim tautan verifikasi ke <b>${esc(user.email || '')}</b>. Buka tautan itu, lalu kembali ke halaman ini.</p>
        <section class="card pad">
          <div class="stack">
            <div class="error" id="vErr" hidden></div>
            <button class="btn primary block" type="button" id="vCheck">Saya sudah verifikasi</button>
            <button class="btn block" type="button" id="vSend">Kirim ulang email</button>
            <p class="small muted">Tidak menerima email? Periksa folder spam atau promosi. Halaman ini lanjut sendiri begitu email terverifikasi.</p>
          </div>
        </section>
        <p class="small muted onb-foot">Masuk sebagai ${esc(user.email || '')} · <button class="link-btn" id="vOut">Keluar</button></p>
      </div>
    </div>`;

  let done = false;
  const finish = async () => {
    if (done) return;
    done = true;
    clearInterval(timer);
    await user.getIdToken(true); // token baru membawa email_verified = true untuk aturan Firestore
    onVerified();
  };
  const check = async () => {
    if (auth.currentUser !== user) { clearInterval(timer); return false; }
    await reload(user);
    if (user.emailVerified) { await finish(); return true; }
    return false;
  };

  const sendBtn = $('#vSend');
  const tick = () => {
    const left = COOLDOWN - Math.floor((Date.now() - lastSent(user.uid)) / 1000);
    sendBtn.disabled = left > 0;
    sendBtn.textContent = left > 0 ? `Kirim ulang dalam ${left} detik` : 'Kirim ulang email';
  };
  const send = async () => {
    auth.languageCode = 'id';
    await sendEmailVerification(user);
    markVerificationSent(user.uid);
    tick();
  };

  $('#vCheck').onclick = (e) => busy(e.currentTarget, async () => {
    try {
      if (!(await check())) showError($('#vErr'), 'Email belum terverifikasi. Buka tautan di email Anda terlebih dahulu.');
    } catch (ex) { showError($('#vErr'), errorText(ex)); }
  });
  sendBtn.onclick = (e) => busy(e.currentTarget, async () => {
    try { await send(); toast('Email verifikasi dikirim ulang.'); } catch (ex) { showError($('#vErr'), errorText(ex)); }
    tick();
  });
  $('#vOut').onclick = () => { clearInterval(timer); logout(); };

  // Akun lama yang belum pernah diverifikasi: kirim email sekali per sesi browser.
  // Akun yang baru mendaftar sudah dikirimi email oleh formulir daftar.
  const created = Date.parse(user.metadata.creationTime || '') || 0;
  if (!lastSent(user.uid) && Date.now() - created > 2 * 60 * 1000) send().catch(() => {});
  tick();

  // Periksa berkala selama halaman terlihat, sekalian memperbarui hitung mundur.
  let n = 0;
  timer = setInterval(() => {
    tick();
    if (++n % 5 === 0 && !document.hidden) check().catch(() => {});
  }, 1000);
}
