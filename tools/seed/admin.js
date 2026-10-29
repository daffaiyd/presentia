/**
 * Panel admin akun Presentia (dijalankan di komputer admin, BUKAN bagian aplikasi mobile).
 *
 *   node admin.js        -> buka http://127.0.0.1:8787 di browser
 *
 * Hanya mendengarkan di 127.0.0.1. Setiap permintaan API wajib membawa token acak
 * yang dibuat saat server dinyalakan, dan header Host wajib localhost, sehingga
 * situs lain yang terbuka di browser tidak bisa memanggil API ini.
 */
const crypto = require('crypto');
const fs = require('fs');
const http = require('http');
const path = require('path');
const { exec } = require('child_process');
const { admin, db, auth, normalizeIdentifier, emailFor } = require('./common');

const PORT = Number(process.env.PORT) || 8787;
const HOST = '127.0.0.1';
const TOKEN = crypto.randomBytes(24).toString('hex');
const ALLOWED_HOSTS = [`127.0.0.1:${PORT}`, `localhost:${PORT}`];

const ROLES = ['pekerja', 'mandor', 'admin'];
const RESERVED_IDS = ['DEMO', 'DEMO-MANDOR']; // akun demo di lib/data/demo_repository.dart
const PROFILE_FIELDS = ['name', 'phone', 'role', 'position', 'company', 'projectId', 'mandorName', 'scheduleStart', 'scheduleEnd'];

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}
const bad = (message) => new HttpError(400, message);

const iso = (v) => (v && typeof v.toDate === 'function' ? v.toDate().toISOString() : null);

// ---------------------------------------------------------------- validasi

function cleanProfile(body, { partial }) {
  const out = {};
  for (const f of PROFILE_FIELDS) {
    if (body[f] === undefined) continue;
    out[f] = String(body[f]).trim();
  }
  const need = (f, label) => {
    if (!partial || out[f] !== undefined) {
      if (!out[f]) throw bad(`${label} wajib diisi.`);
    }
  };
  need('name', 'Nama');
  need('role', 'Peran');
  need('projectId', 'Proyek');
  need('scheduleStart', 'Jam masuk');
  need('scheduleEnd', 'Jam pulang');
  if (out.role !== undefined && !ROLES.includes(out.role)) throw bad('Peran tidak dikenal.');
  for (const f of ['scheduleStart', 'scheduleEnd']) {
    if (out[f] !== undefined && !/^([01]\d|2[0-3]):[0-5]\d$/.test(out[f])) throw bad('Jam harus berformat JJ:MM, mis. 07:30.');
  }
  if (out.phone) {
    if (normalizeIdentifier(out.phone).replace(/[^0-9]/g, '').length < 8 || !/^\+?[0-9\s\-]+$/.test(out.phone)) {
      throw bad('Nomor HP tidak valid.');
    }
  }
  return out;
}

function cleanWorkerId(raw) {
  const id = String(raw || '').trim().toUpperCase();
  if (!/^[A-Z0-9][A-Z0-9\-]{1,31}$/.test(id) || !/[A-Z]/.test(id)) {
    throw bad('ID Pekerja hanya boleh huruf, angka dan tanda minus, dan harus mengandung huruf (mis. PKJ-0250).');
  }
  if (RESERVED_IDS.includes(id)) throw bad(`ID ${id} dipakai akun demo.`);
  return id;
}

function cleanPassword(raw) {
  const p = String(raw || '');
  if (p.length < 8) throw bad('Password minimal 8 karakter.');
  return p;
}

async function assertProject(projectId) {
  if (!(await db.collection('projects').doc(projectId).get()).exists) throw bad('Proyek tidak ditemukan.');
}

// Kunci loginIndex boleh dipakai jika belum ada atau sudah milik email yang sama.
async function assertKeyFree(key, email, label) {
  const doc = await db.collection('loginIndex').doc(key).get();
  if (doc.exists && doc.data().email !== email) throw bad(`${label} sudah dipakai akun lain.`);
}

async function loadUser(uid) {
  const ref = db.collection('users').doc(uid);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpError(404, 'Akun tidak ditemukan.');
  return { ref, data: snap.data() };
}

// ---------------------------------------------------------------- aksi

async function listAll() {
  const [usersSnap, projectsSnap] = await Promise.all([db.collection('users').get(), db.collection('projects').get()]);
  const authInfo = {};
  const ids = usersSnap.docs.map((d) => ({ uid: d.id }));
  for (let i = 0; i < ids.length; i += 100) {
    const res = await auth.getUsers(ids.slice(i, i + 100));
    for (const u of res.users) authInfo[u.uid] = { disabled: u.disabled, lastSignIn: u.metadata.lastSignInTime || null };
  }
  const users = usersSnap.docs.map((d) => {
    const m = d.data();
    return {
      uid: d.id,
      workerId: m.workerId || '',
      name: m.name || '',
      phone: m.phone || '',
      role: m.role || 'pekerja',
      position: m.position || '',
      company: m.company || '',
      projectId: m.projectId || '',
      mandorName: m.mandorName || '',
      scheduleStart: m.scheduleStart || '07:30',
      scheduleEnd: m.scheduleEnd || '17:00',
      status: m.status || 'aktif',
      deviceBound: !!m.deviceId,
      deviceBoundAt: iso(m.deviceBoundAt),
      faceRegistered: m.faceRegistered === true,
      faceRegisteredAt: iso(m.faceRegisteredAt),
      authMissing: !authInfo[d.id],
      lastSignIn: authInfo[d.id] ? authInfo[d.id].lastSignIn : null,
    };
  });
  users.sort((a, b) => a.name.localeCompare(b.name, 'id'));
  const projects = projectsSnap.docs.map((d) => ({ id: d.id, name: d.data().name || d.id, address: d.data().address || '' }));
  projects.sort((a, b) => a.name.localeCompare(b.name, 'id'));
  return { users, projects };
}

async function createUser(body) {
  const workerId = cleanWorkerId(body.workerId);
  const password = cleanPassword(body.password);
  const profile = cleanProfile(body, { partial: false });
  await assertProject(profile.projectId);

  const email = emailFor(workerId);
  await assertKeyFree(normalizeIdentifier(workerId), email, 'ID Pekerja');
  if (profile.phone) await assertKeyFree(normalizeIdentifier(profile.phone), email, 'Nomor HP');

  let user;
  try {
    user = await auth.createUser({ email, password, displayName: profile.name });
  } catch (e) {
    if (e.code === 'auth/email-already-exists') throw bad(`ID ${workerId} bertabrakan dengan akun yang sudah ada.`);
    throw e;
  }
  await db.collection('users').doc(user.uid).set({ ...profile, workerId, status: 'aktif', faceRegistered: false });
  await db.collection('loginIndex').doc(normalizeIdentifier(workerId)).set({ email });
  if (profile.phone) await db.collection('loginIndex').doc(normalizeIdentifier(profile.phone)).set({ email });
  return { uid: user.uid };
}

async function updateUser(uid, body) {
  const { ref, data } = await loadUser(uid);
  const profile = cleanProfile(body, { partial: true });
  if (profile.projectId !== undefined) await assertProject(profile.projectId);

  const email = emailFor(data.workerId);
  if (profile.phone !== undefined) {
    const oldKey = data.phone ? normalizeIdentifier(data.phone) : null;
    const newKey = profile.phone ? normalizeIdentifier(profile.phone) : null;
    if (newKey !== oldKey) {
      if (newKey) {
        await assertKeyFree(newKey, email, 'Nomor HP');
        await db.collection('loginIndex').doc(newKey).set({ email });
      }
      if (oldKey) await db.collection('loginIndex').doc(oldKey).delete();
    }
  }
  await ref.update(profile);
  if (profile.name) await auth.updateUser(uid, { displayName: profile.name });
  return {};
}

async function setPassword(uid, body) {
  await loadUser(uid);
  await auth.updateUser(uid, { password: cleanPassword(body.password) });
  return {};
}

async function resetDevice(uid) {
  const { ref } = await loadUser(uid);
  await ref.update({ deviceId: admin.firestore.FieldValue.delete(), deviceBoundAt: admin.firestore.FieldValue.delete() });
  return {};
}

async function resetFace(uid) {
  const { ref } = await loadUser(uid);
  await ref.update({ faceRegistered: false });
  return {};
}

async function setStatus(uid, body) {
  const { ref } = await loadUser(uid);
  const status = body.status === 'nonaktif' ? 'nonaktif' : 'aktif';
  await ref.update({ status });
  // Menonaktifkan juga di Firebase Auth agar sesi yang sedang berjalan tidak bisa diperbarui.
  await auth.updateUser(uid, { disabled: status !== 'aktif' });
  return {};
}

// Menghapus login, profil dan indeks login. Riwayat presensi dan pengajuan disimpan sebagai arsip.
async function deleteUser(uid) {
  const { ref, data } = await loadUser(uid);
  const email = emailFor(data.workerId);
  const idx = await db.collection('loginIndex').where('email', '==', email).get();
  const batch = db.batch();
  idx.docs.forEach((d) => batch.delete(d.ref));
  batch.delete(ref);
  await batch.commit();
  try {
    await auth.deleteUser(uid);
  } catch (e) {
    if (e.code !== 'auth/user-not-found') throw e;
  }
  return {};
}

// ---------------------------------------------------------------- HTTP

function readJson(req) {
  return new Promise((resolve, reject) => {
    let raw = '';
    req.on('data', (c) => {
      raw += c;
      if (raw.length > 64 * 1024) {
        reject(bad('Permintaan terlalu besar.'));
        req.destroy();
      }
    });
    req.on('end', () => {
      if (!raw) return resolve({});
      try {
        resolve(JSON.parse(raw));
      } catch {
        reject(bad('JSON tidak valid.'));
      }
    });
    req.on('error', reject);
  });
}

function send(res, status, body, type = 'application/json; charset=utf-8') {
  res.writeHead(status, {
    'Content-Type': type,
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'no-referrer',
  });
  res.end(type.startsWith('application/json') ? JSON.stringify(body) : body);
}

const page = fs.readFileSync(path.join(__dirname, 'admin.html'), 'utf8').replace('__ADMIN_TOKEN__', TOKEN);
const fontsDir = path.join(__dirname, '..', '..', 'assets', 'fonts');
const FONTS = ['Inter-Regular.ttf', 'Inter-Medium.ttf', 'Inter-SemiBold.ttf', 'Inter-Bold.ttf'];

const routes = [
  ['GET', /^\/api\/data$/, () => listAll()],
  ['POST', /^\/api\/users$/, (m, b) => createUser(b)],
  ['PATCH', /^\/api\/users\/([\w-]+)$/, (m, b) => updateUser(m[1], b)],
  ['DELETE', /^\/api\/users\/([\w-]+)$/, (m) => deleteUser(m[1])],
  ['POST', /^\/api\/users\/([\w-]+)\/password$/, (m, b) => setPassword(m[1], b)],
  ['POST', /^\/api\/users\/([\w-]+)\/reset-device$/, (m) => resetDevice(m[1])],
  ['POST', /^\/api\/users\/([\w-]+)\/reset-face$/, (m) => resetFace(m[1])],
  ['POST', /^\/api\/users\/([\w-]+)\/status$/, (m, b) => setStatus(m[1], b)],
];

const server = http.createServer(async (req, res) => {
  try {
    if (!ALLOWED_HOSTS.includes(req.headers.host)) throw new HttpError(403, 'Host tidak diizinkan.');
    const url = new URL(req.url, `http://${req.headers.host}`);

    if (req.method === 'GET' && url.pathname === '/') return send(res, 200, page, 'text/html; charset=utf-8');
    const font = url.pathname.match(/^\/fonts\/([\w-]+\.ttf)$/);
    if (req.method === 'GET' && font && FONTS.includes(font[1])) {
      res.writeHead(200, { 'Content-Type': 'font/ttf', 'Cache-Control': 'max-age=86400' });
      return fs.createReadStream(path.join(fontsDir, font[1])).pipe(res);
    }

    if (!url.pathname.startsWith('/api/')) throw new HttpError(404, 'Tidak ditemukan.');
    const token = String(req.headers['x-admin-token'] || '');
    if (token.length !== TOKEN.length || !crypto.timingSafeEqual(Buffer.from(token), Buffer.from(TOKEN))) {
      throw new HttpError(403, 'Token tidak valid. Muat ulang halaman.');
    }
    for (const [method, re, fn] of routes) {
      const m = url.pathname.match(re);
      if (m && req.method === method) {
        const body = method === 'GET' || method === 'DELETE' ? {} : await readJson(req);
        return send(res, 200, await fn(m, body));
      }
    }
    throw new HttpError(404, 'Tidak ditemukan.');
  } catch (e) {
    const status = e.status || 500;
    if (status === 500) console.error(e);
    send(res, status, { error: status === 500 ? `Gagal: ${e.message}` : e.message });
  }
});

server.listen(PORT, HOST, () => {
  const url = `http://${HOST}:${PORT}`;
  console.log(`Panel admin Presentia berjalan di ${url}  (Ctrl+C untuk berhenti)`);
  if (process.platform === 'win32' && !process.env.NO_OPEN) exec(`start "" "${url}"`);
});
