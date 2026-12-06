// Panel admin Presentia: status masuk, pemilihan perusahaan, data langsung (onSnapshot) dan navigasi.
import {
  auth, db, onAuthStateChanged, signOut, doc, getDoc, getDocs, setDoc, collection, collectionGroup, query, where,
  onSnapshot, serverTimestamp,
} from './lib/firebase.js';
import { $, esc, initials, toast } from './lib/ui.js';
import { initTheme, renderThemeSwitch, bindThemeSwitch } from './lib/theme.js';
import { EMULATOR } from './config.js';

initTheme();
import { renderAuth } from './views/auth.js';
import { renderOnboarding, openCompanyPicker } from './views/onboarding.js';
import { renderVerify, needsVerification } from './views/verify.js';
import overview from './views/overview.js';
import employees from './views/employees.js';
import projects from './views/projects.js';
import requests from './views/requests.js';
import recap from './views/recap.js';
import company from './views/company.js';

const ROUTES = { ringkasan: overview, karyawan: employees, proyek: projects, pengajuan: requests, rekap: recap, perusahaan: company };

const ICONS = {
  ringkasan: '<path d="M4 13h6V4H4v9Zm10 7h6V11h-6v9ZM4 20h6v-4H4v4Zm10-12h6V4h-6v4Z"/>',
  karyawan: '<path d="M16 19v-1a4 4 0 0 0-4-4H7a4 4 0 0 0-4 4v1M9.5 10a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7ZM21 19v-1a4 4 0 0 0-3-3.87M15.5 3.13a3.5 3.5 0 0 1 0 6.75"/>',
  proyek: '<path d="M12 21s-7-6.2-7-11.5a7 7 0 1 1 14 0C19 14.8 12 21 12 21Z"/><circle cx="12" cy="9.5" r="2.5"/>',
  pengajuan: '<path d="M8 4h8M8 4a2 2 0 0 0-2 2v13a1 1 0 0 0 1 1h10a1 1 0 0 0 1-1V6a2 2 0 0 0-2-2M8 4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2M9 11h6M9 15h4"/>',
  rekap: '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
  perusahaan: '<path d="M3 21h18M5 21V7l7-4 7 4v14M9 21v-5h6v5M9 10h.01M15 10h.01"/>',
};
const LABELS = { ringkasan: 'Ringkasan', karyawan: 'Karyawan', proyek: 'Proyek', pengajuan: 'Pengajuan', rekap: 'Rekap', perusahaan: 'Perusahaan' };

// ------------------------------------------------------------ store

export const store = {
  user: null,        // Firebase user
  profile: null,     // users/{uid}
  companies: [],     // [{ id, name, role }]
  cid: null,
  company: null,
  role: null,        // 'owner' | 'admin'
  employees: [],
  projects: [],
  requests: [],
  invites: [],
  admins: [],
  ready: { employees: false, projects: false, requests: false },
};
let unsubs = [];
let currentView = null;
let currentRoute = null;

export const employeeById = (id) => store.employees.find((e) => e.id === id);
export const projectById = (id) => store.projects.find((p) => p.id === id);
export const isOwner = () => store.role === 'owner';

function notify() {
  renderNavCounts();
  if (currentView && currentView.update) currentView.update(store);
}

// ------------------------------------------------------------ akun

async function ensureProfile(user) {
  const ref = doc(db, 'users', user.uid);
  const snap = await getDoc(ref);
  if (snap.exists()) return snap.data();
  const data = { name: user.displayName || (user.email || '').split('@')[0], email: user.email || '', createdAt: serverTimestamp(), employment: null };
  await setDoc(ref, data);
  return data;
}

export async function loadCompanies() {
  const snap = await getDocs(query(collectionGroup(db, 'admins'), where('uid', '==', store.user.uid)));
  const list = await Promise.all(snap.docs.map(async (d) => {
    const cid = d.ref.parent.parent.id;
    const c = await getDoc(doc(db, 'companies', cid));
    return { id: cid, name: c.exists() ? c.data().name : cid, role: d.data().role };
  }));
  list.sort((a, b) => a.name.localeCompare(b.name, 'id'));
  store.companies = list;
  return list;
}

export async function selectCompany(cid) {
  unsubs.forEach((u) => u());
  unsubs = [];
  const entry = store.companies.find((c) => c.id === cid);
  if (!entry) return renderOnboarding();
  store.cid = cid;
  store.role = entry.role;
  store.company = null;
  store.employees = []; store.projects = []; store.requests = []; store.invites = []; store.admins = [];
  store.ready = { employees: false, projects: false, requests: false };
  try { localStorage.setItem('presentia.cid', cid); } catch {}

  const base = `companies/${cid}`;
  const sub = (q, key, map = (d) => ({ id: d.id, ...d.data() })) =>
    unsubs.push(onSnapshot(q, (s) => { store[key] = s.docs.map(map); store.ready[key] = true; notify(); },
      (e) => { console.error(key, e); toast(`Gagal memuat ${key}: ${e.code || e.message}`, 'err'); }));
  unsubs.push(onSnapshot(doc(db, base), (s) => { store.company = s.exists() ? { id: s.id, ...s.data() } : null; renderShellHeader(); notify(); }));
  sub(collection(db, `${base}/employees`), 'employees');
  sub(collection(db, `${base}/projects`), 'projects');
  sub(collection(db, `${base}/requests`), 'requests');
  sub(collection(db, `${base}/admins`), 'admins');
  sub(query(collection(db, 'invites'), where('companyId', '==', cid)), 'invites');
  renderShell();
}

export async function logout() {
  unsubs.forEach((u) => u());
  unsubs = [];
  await signOut(auth);
}

// ------------------------------------------------------------ layout

function renderShell() {
  $('#root').innerHTML = `
    <div class="shell">
      <aside class="side">
        <div class="brand">${markSvg()}<b>presentia</b>${EMULATOR ? '<span class="badge warn">emulator</span>' : ''}</div>
        <button class="company-switch" id="companySwitch" title="Ganti perusahaan">
          <span class="name" id="companyName"></span>
          <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="m7 10 5 5 5-5"/></svg>
        </button>
        <nav class="menu" id="menu">
          ${Object.keys(ROUTES).map((r) => `<a href="#/${r}" data-route="${r}"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${ICONS[r]}</svg>${LABELS[r]}<span class="count" data-count="${r}" hidden></span></a>`).join('')}
        </nav>
        <div class="grow"></div>
        ${renderThemeSwitch('sideTheme')}
        <div class="me">
          <div class="avatar">${esc(initials(store.profile?.name || store.user.email))}</div>
          <div class="who"><div><b>${esc(store.profile?.name || '')}</b></div><div class="tiny muted">${esc(store.user.email || '')}</div></div>
          <button class="btn small ghost" id="logoutBtn">Keluar</button>
        </div>
      </aside>
      <main class="page" id="page"></main>
    </div>`;
  bindThemeSwitch($('#sideTheme'));
  $('#companySwitch').onclick = () => openCompanyPicker();
  $('#logoutBtn').onclick = () => logout();
  renderShellHeader();
  route();
}

function renderShellHeader() {
  const el = $('#companyName');
  if (el) el.textContent = store.company?.name || store.companies.find((c) => c.id === store.cid)?.name || '';
}

function renderNavCounts() {
  const pending = store.requests.filter((r) => r.status === 'menunggu').length;
  const c = document.querySelector('[data-count="pengajuan"]');
  if (c) { c.textContent = pending; c.hidden = !pending; }
}

function route() {
  const page = $('#page');
  if (!page) return;
  const name = (location.hash.replace(/^#\/?/, '').split('?')[0]) || 'ringkasan';
  const r = ROUTES[name] ? name : 'ringkasan';
  document.querySelectorAll('#menu a').forEach((a) => a.classList.toggle('active', a.dataset.route === r));
  if (currentRoute !== r || !page.childElementCount) {
    currentRoute = r;
    currentView = ROUTES[r];
    // Setiap tampilan mendapat wadah sendiri: begitu pindah halaman, wadah lama terlepas dari DOM
    // sehingga listener tampilan lama (root.isConnected) berhenti memperbarui.
    page.innerHTML = '';
    const holder = document.createElement('div');
    page.appendChild(holder);
    currentView.mount(holder, store);
    document.title = `${LABELS[r]} · Presentia Admin`;
  }
  notify();
}
window.addEventListener('hashchange', () => {
  document.querySelectorAll('dialog.dlg').forEach((d) => { d.close(); d.remove(); });
  currentRoute = null;
  route();
});

export function markSvg(size = 30) {
  return `<span class="mark" style="width:${size}px;height:${size}px"><svg viewBox="0 0 32 32" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round"><path d="M8 13V8h5M19 8h5v5M8 19v5h5M19 24h5v-5"/><circle cx="16" cy="16" r="2.4" fill="#fff" stroke="none"/></svg></span>`;
}

// Kembali ke tampilan sesuai keadaan akun (dipanggil setelah membuat/bergabung perusahaan).
export async function refreshAccount(preferCid) {
  const list = await loadCompanies();
  if (!list.length) return renderOnboarding();
  let cid = preferCid;
  if (!cid) { try { cid = localStorage.getItem('presentia.cid'); } catch {} }
  if (!list.some((c) => c.id === cid)) cid = list[0].id;
  await selectCompany(cid);
}

onAuthStateChanged(auth, async (user) => {
  unsubs.forEach((u) => u());
  unsubs = [];
  currentRoute = null;
  store.user = user;
  if (!user) {
    store.profile = null;
    return renderAuth();
  }
  if (needsVerification(user)) return renderVerify(user, () => openAccount(user));
  await openAccount(user);
});

// Memuat profil dan perusahaan akun yang sudah boleh memakai panel (email terverifikasi).
async function openAccount(user) {
  try {
    store.profile = await ensureProfile(user);
    await refreshAccount();
  } catch (e) {
    console.error(e);
    $('#root').innerHTML = `<div class="splash"><div class="card pad" style="max-width:420px"><h2>Gagal memuat akun</h2><p class="muted">${esc(e.message || e)}</p><button class="btn" id="out">Keluar</button></div></div>`;
    $('#out').onclick = () => logout();
  }
}
