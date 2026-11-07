// Utilitas tampilan: escape HTML, toast, dialog, format tanggal Bahasa Indonesia, kode undangan.

export const $ = (sel, root = document) => root.querySelector(sel);
export const $$ = (sel, root = document) => [...root.querySelectorAll(sel)];

export function esc(v) {
  return String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
}

// ------------------------------------------------------------ format

export const MONTHS = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
export const MONTHS_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
export const DAYS_SHORT = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min']; // index 0 = Senin (1)

export const two = (n) => String(n).padStart(2, '0');
export const toDate = (v) => (v == null ? null : typeof v.toDate === 'function' ? v.toDate() : v instanceof Date ? v : new Date(v));
export const dateKey = (d) => `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`;
export const monthKey = (d) => `${d.getFullYear()}-${two(d.getMonth() + 1)}`;
export const parseKey = (k) => { const [y, m, d] = k.split('-').map(Number); return new Date(y, m - 1, d || 1); };
export const fmtDate = (d) => (d ? `${d.getDate()} ${MONTHS_SHORT[d.getMonth()]} ${d.getFullYear()}` : '—');
export const fmtDateLong = (d) => (d ? `${d.getDate()} ${MONTHS[d.getMonth()]} ${d.getFullYear()}` : '—');
export const fmtTime = (d) => (d ? `${two(d.getHours())}.${two(d.getMinutes())}` : '—');
export const fmtDateTime = (d) => (d ? `${fmtDate(d)}, ${fmtTime(d)}` : '—');
export const fmtMonth = (k) => { const d = parseKey(k); return `${MONTHS[d.getMonth()]} ${d.getFullYear()}`; };
export const isoWeekday = (d) => ((d.getDay() + 6) % 7) + 1; // Senin=1 .. Minggu=7
export const fmtMinutes = (m) => {
  m = Math.round(m || 0);
  if (m < 60) return `${m} mnt`;
  const h = Math.floor(m / 60), r = m % 60;
  return r ? `${h} j ${r} mnt` : `${h} jam`;
};
export const fmtMeters = (m) => (m == null ? '—' : m >= 1000 ? `${(m / 1000).toFixed(1).replace('.', ',')} km` : `${Math.round(m)} m`);
export const initials = (name) => {
  const p = String(name || '').trim().split(/\s+/).filter(Boolean);
  return !p.length ? '?' : (p.length === 1 ? p[0][0] : p[0][0] + p[1][0]).toUpperCase();
};

// ------------------------------------------------------------ kode undangan

const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
export function newInviteCode() {
  const a = crypto.getRandomValues(new Uint32Array(8));
  return Array.from(a, (n) => CODE_ALPHABET[n % CODE_ALPHABET.length]).join('');
}
export const formatCode = (c) => `${c.slice(0, 4)}-${c.slice(4)}`;

export function newId() {
  return crypto.randomUUID ? crypto.randomUUID().replace(/-/g, '') : Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => two(b.toString(16))).join('');
}

// ------------------------------------------------------------ toast

let toastTimer;
export function toast(msg, tone = '') {
  let t = $('#toast');
  if (!t) {
    t = document.createElement('div');
    t.id = 'toast';
    t.setAttribute('role', 'status');
    document.body.appendChild(t);
  }
  t.textContent = msg;
  t.className = `toast show ${tone}`;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.remove('show'), 3200);
}

// ------------------------------------------------------------ dialog

// Membuka dialog modal. `body` adalah HTML; `onMount(el, close)` untuk memasang event.
export function openDialog({ title, sub = '', body, wide = false, onMount }) {
  const d = document.createElement('dialog');
  d.className = `dlg${wide ? ' wide' : ''}`;
  d.innerHTML = `
    <div class="dlg-head">
      <div><h2>${esc(title)}</h2>${sub ? `<div class="muted small">${esc(sub)}</div>` : ''}</div>
      <button class="icon-btn" data-close aria-label="Tutup">×</button>
    </div>
    <div class="dlg-content">${body}</div>`;
  document.body.appendChild(d);
  const close = () => { d.close(); d.remove(); };
  d.addEventListener('click', (e) => { if (e.target.closest('[data-close]')) close(); });
  d.addEventListener('cancel', (e) => { e.preventDefault(); close(); });
  d.showModal();
  onMount && onMount(d, close);
  return { el: d, close };
}

// Konfirmasi dengan tombol utama (bisa merah). Mengembalikan Promise<boolean>.
export function confirmDialog({ title, html, ok = 'Lanjutkan', danger = false }) {
  return new Promise((resolve) => {
    openDialog({
      title,
      body: `<div class="dlg-body">${html}</div>
        <div class="dlg-foot"><button class="btn" data-no>Batal</button><button class="btn ${danger ? 'danger solid' : 'primary'}" data-yes>${esc(ok)}</button></div>`,
      onMount(el, close) {
        el.querySelector('[data-no]').onclick = () => { close(); resolve(false); };
        el.querySelector('[data-yes]').onclick = () => { close(); resolve(true); };
        el.addEventListener('close', () => resolve(false), { once: true });
      },
    });
  });
}

export function showError(el, msg) {
  if (!el) return;
  el.textContent = msg || '';
  el.hidden = !msg;
}

// Tombol sibuk selama aksi async berjalan.
export async function busy(btn, fn) {
  if (btn) btn.disabled = true;
  try { return await fn(); } finally { if (btn) btn.disabled = false; }
}

export function download(filename, blob) {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
}
