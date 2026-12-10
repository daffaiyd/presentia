// Tes aturan Firestore (firestore.rules) di emulator. Jalankan: npm test (di folder ini).
const { test, before, beforeEach, after } = require('node:test');
const crypto = require('node:crypto');
const fs = require('fs');
const path = require('path');
const { initializeTestEnvironment, assertSucceeds, assertFails } = require('@firebase/rules-unit-testing');
const {
  doc, getDoc, setDoc, updateDoc, deleteDoc, writeBatch, collection, collectionGroup, query, where, getDocs,
  Timestamp, serverTimestamp,
} = require('firebase/firestore');

let env;
const CID = 'cipta';
const ANDI = 'emp-andi';   // pekerja, atasannya Budi
const BUDI = 'emp-budi';   // atasan
const CITRA = 'emp-citra'; // belum punya akun

const now = () => Timestamp.now();
const inDays = (d) => Timestamp.fromMillis(Date.now() + d * 86400000);
const employeeBase = (over = {}) => ({
  employeeNo: 'K-001', name: 'Andi Pratama', phone: '', email: '', position: 'Pelaksana',
  supervisorId: null, projectIds: ['p1'], policy: 'onsite', scheduleStart: '07:30', scheduleEnd: '17:00',
  workDays: [1, 2, 3, 4, 5, 6], status: 'aktif', uid: null, faceRegistered: false,
  createdAt: now(), ...over,
});
const db = (uid) => (uid ? env.authenticatedContext(uid, { email_verified: true }).firestore() : env.unauthenticatedContext().firestore());
// Akun email yang belum membuka tautan verifikasi.
const dbUnverified = (uid) => env.authenticatedContext(uid, { email_verified: false }).firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-presentia',
    firestore: { rules: fs.readFileSync(path.join(__dirname, '..', '..', 'firestore.rules'), 'utf8') },
  });
});
after(async () => env && env.cleanup());

// Dunia awal: PT Cipta dengan owner, satu proyek, Andi (tertaut), Budi (atasan, tertaut), Citra (belum tertaut).
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(doc(f, 'companies', CID), { name: 'PT Cipta', createdBy: 'owner', overtimeThreshold: 30 });
    await setDoc(doc(f, `companies/${CID}/admins/owner`), { uid: 'owner', role: 'owner', name: 'Owner' });
    await setDoc(doc(f, `companies/${CID}/projects/p1`), { name: 'Proyek 1', type: 'proyek', status: 'aktif', lat: -6.2, lng: 106.8, radius: 100 });
    await setDoc(doc(f, `companies/${CID}/employees/${ANDI}`), employeeBase({ supervisorId: BUDI, uid: 'andi', faceRegistered: true }));
    await setDoc(doc(f, `companies/${CID}/employees/${BUDI}`), employeeBase({ name: 'Budi', position: 'Site Manager', uid: 'budi' }));
    await setDoc(doc(f, `companies/${CID}/employees/${CITRA}`), employeeBase({ name: 'Citra' }));
    await setDoc(doc(f, 'users/andi'), { name: 'Andi', email: 'andi@x.id', employment: { companyId: CID, employeeId: ANDI, companyName: 'PT Cipta' } });
    await setDoc(doc(f, 'users/budi'), { name: 'Budi', email: 'budi@x.id', employment: { companyId: CID, employeeId: BUDI, companyName: 'PT Cipta' } });
    await setDoc(doc(f, 'users/citra'), { name: 'Citra', email: 'citra@x.id', employment: null });
    await setDoc(doc(f, 'users/eve'), { name: 'Eve', email: 'eve@x.id', employment: null });
  });
});

const event = (over = {}) => ({
  employeeId: ANDI, uid: 'andi', date: '2026-11-05', month: '2026-11', kind: 'masuk', projectId: 'p1', projectName: 'Proyek 1',
  time: now(), serverTime: serverTimestamp(), lat: -6.2, lng: 106.8, accuracy: 8, distance: 12, inRadius: true,
  source: 'normal', deviceId: '', requestId: null, lateMinutes: 0, appVersion: 2, ...over,
});
const request = (over = {}) => ({
  type: 'izin', category: 'keluarga', employeeId: ANDI, uid: 'andi', employeeName: 'Andi', employeeNo: 'K-001', position: 'Pelaksana',
  approverId: BUDI, approverName: 'Budi', projectId: 'p1', projectName: 'Proyek 1', reason: 'Acara keluarga',
  status: 'menunggu', createdAt: now(), reviewedBy: null, hasPhoto: false, appVersion: 2, ...over,
});

// ------------------------------------------------------------------ verifikasi email

test('accounts with an unverified email can read and write nothing', async () => {
  const f = dbUnverified('andi');
  await assertFails(getDoc(doc(f, 'users/andi')));
  await assertFails(setDoc(doc(dbUnverified('newbie'), 'users/newbie'), { name: 'Baru', email: 'b@x.id', createdAt: now(), employment: null }));
  await assertFails(getDoc(doc(f, `companies/${CID}`)));
  await assertFails(setDoc(doc(f, `companies/${CID}/attendance/ev-unverified`), event()));
  const fe = dbUnverified('eve');
  const b = writeBatch(fe);
  b.set(doc(fe, 'companies/baru'), { name: 'CV Baru', createdBy: 'eve', overtimeThreshold: 30 });
  b.set(doc(fe, 'companies/baru/admins/eve'), { uid: 'eve', role: 'owner', name: 'Eve' });
  await assertFails(b.commit());
  // Sama persis, tetapi dengan email terverifikasi: berhasil.
  await assertSucceeds(getDoc(doc(db('andi'), 'users/andi')));
  await assertSucceeds(getDoc(doc(db('andi'), `companies/${CID}`)));
});

test('a token without the email_verified claim counts as unverified', async () => {
  await assertFails(getDoc(doc(env.authenticatedContext('andi').firestore(), 'users/andi')));
});

// ------------------------------------------------------------------ akun & perusahaan

test('user can create only their own blank account doc', async () => {
  await assertSucceeds(setDoc(doc(db('newbie'), 'users/newbie'), { name: 'Baru', email: 'b@x.id', createdAt: now(), employment: null }));
  await assertFails(setDoc(doc(db('newbie'), 'users/other'), { name: 'X', email: '', createdAt: now(), employment: null }));
  await assertFails(setDoc(doc(db('newbie2'), 'users/newbie2'), { name: 'X', email: '', createdAt: now(), employment: { companyId: CID, employeeId: CITRA } }));
});

test('user cannot point their employment at a record not linked to them', async () => {
  await assertFails(updateDoc(doc(db('eve'), 'users/eve'), { employment: { companyId: CID, employeeId: ANDI, companyName: 'PT Cipta' } }));
  await assertSucceeds(updateDoc(doc(db('andi'), 'users/andi'), { employment: null }));
});

test('anyone can create a company and becomes its owner (in one batch)', async () => {
  const f = db('eve');
  const b = writeBatch(f);
  b.set(doc(f, 'companies/baru'), { name: 'CV Baru', createdBy: 'eve', overtimeThreshold: 30 });
  b.set(doc(f, 'companies/baru/admins/eve'), { uid: 'eve', role: 'owner', name: 'Eve' });
  await assertSucceeds(b.commit());
  // tidak bisa menjadikan diri owner perusahaan yang sudah ada
  await assertFails(setDoc(doc(f, `companies/${CID}/admins/eve`), { uid: 'eve', role: 'owner', name: 'Eve' }));
});

test('admins find their companies through a collection group query on their own uid only', async () => {
  await assertSucceeds(getDocs(query(collectionGroup(db('owner'), 'admins'), where('uid', '==', 'owner'))));
  await assertFails(getDocs(query(collectionGroup(db('eve'), 'admins'), where('uid', '==', 'owner'))));
});

test('company data is visible to its admins and employees, not strangers', async () => {
  await assertSucceeds(getDoc(doc(db('owner'), `companies/${CID}`)));
  await assertSucceeds(getDoc(doc(db('andi'), `companies/${CID}`)));
  await assertFails(getDoc(doc(db('eve'), `companies/${CID}`)));
  await assertSucceeds(getDocs(collection(db('andi'), `companies/${CID}/projects`)));
  await assertFails(getDocs(collection(db('eve'), `companies/${CID}/projects`)));
});

test('only admins write projects, and the radius is bounded', async () => {
  const p = { name: 'Kantor', type: 'kantor', status: 'aktif', lat: -6.1, lng: 106.7, radius: 80 };
  await assertSucceeds(setDoc(doc(db('owner'), `companies/${CID}/projects/k1`), p));
  await assertFails(setDoc(doc(db('owner'), `companies/${CID}/projects/k2`), { ...p, radius: 5 }));
  await assertFails(setDoc(doc(db('andi'), `companies/${CID}/projects/k3`), p));
});

// ------------------------------------------------------------------ karyawan & undangan

test('admins create employees, never pre-linked', async () => {
  await assertSucceeds(setDoc(doc(db('owner'), `companies/${CID}/employees/e9`), employeeBase({ name: 'Dodi' })));
  await assertFails(setDoc(doc(db('owner'), `companies/${CID}/employees/e10`), employeeBase({ name: 'Dodi', uid: 'eve' })));
  await assertFails(setDoc(doc(db('eve'), `companies/${CID}/employees/e11`), employeeBase({ name: 'Dodi' })));
});

async function makeInvite(code, over = {}) {
  await assertSucceeds(setDoc(doc(db('owner'), `invites/${code}`), {
    companyId: CID, companyName: 'PT Cipta', type: 'employee', employeeId: CITRA, employeeName: 'Citra',
    createdBy: 'owner', createdAt: now(), expiresAt: inDays(7), usedBy: null, usedAt: null, ...over,
  }));
}

function redeemBatch(f, uid, code, eid = CITRA, empExtra = { appVersion: 2 }) {
  const b = writeBatch(f);
  b.update(doc(f, `invites/${code}`), { usedBy: uid, usedAt: serverTimestamp() });
  b.update(doc(f, `companies/${CID}/employees/${eid}`), {
    uid, linkedEmail: `${uid}@x.id`, linkedAt: serverTimestamp(), linkedVia: code, ...empExtra,
  });
  b.update(doc(f, `users/${uid}`), { employment: { companyId: CID, employeeId: eid, companyName: 'PT Cipta' } });
  b.set(doc(f, `users/${uid}/employments/${CID}_${eid}`), {
    companyId: CID, companyName: 'PT Cipta', employeeId: eid, employeeNo: 'K-003', position: 'QC', linkedAt: serverTimestamp(), endedAt: null,
  });
  return b.commit();
}

test('invites: only admins create; anyone signed in can fetch by exact code; employees cannot list', async () => {
  await makeInvite('ABCD2345');
  await assertFails(setDoc(doc(db('andi'), 'invites/QWER2345'), { companyId: CID, type: 'employee', employeeId: CITRA, createdBy: 'andi', expiresAt: inDays(7), usedBy: null }));
  await assertFails(setDoc(doc(db('owner'), 'invites/bad-code'), { companyId: CID, type: 'employee', employeeId: CITRA, createdBy: 'owner', expiresAt: inDays(7), usedBy: null }));
  await assertSucceeds(getDoc(doc(db('citra'), 'invites/ABCD2345')));
  await assertFails(getDocs(collection(db('citra'), 'invites')));
  await assertSucceeds(getDocs(query(collection(db('owner'), 'invites'), where('companyId', '==', CID))));
});

test('redeeming an invite links the account and records history', async () => {
  await makeInvite('ABCD2345');
  await assertSucceeds(redeemBatch(db('citra'), 'citra', 'ABCD2345'));
  // kode sekali pakai
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `companies/${CID}/employees/${CITRA}`), { uid: null, linkedVia: null });
  });
  await assertFails(redeemBatch(db('eve'), 'eve', 'ABCD2345'));
});

test('expired invites and invites for another employee cannot be redeemed', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'invites/OLDD2345'), { companyId: CID, type: 'employee', employeeId: CITRA, createdBy: 'owner', expiresAt: Timestamp.fromMillis(Date.now() - 1000), usedBy: null });
  });
  await assertFails(redeemBatch(db('citra'), 'citra', 'OLDD2345'));
  await makeInvite('ABCD2345');
  // kode Citra dipakai untuk menautkan rekaman Andi -> ditolak
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `companies/${CID}/employees/${ANDI}`), { uid: null });
  });
  await assertFails(redeemBatch(db('eve'), 'eve', 'ABCD2345', ANDI));
});

test('a person with an active employment cannot link a second company record', async () => {
  await makeInvite('ABCD2345');
  // Andi sudah bekerja di sini, mencoba memakai kode Citra
  await assertFails(redeemBatch(db('andi'), 'andi', 'ABCD2345'));
});

test('face registration: employee marks registered once; only admin resets face or unlinks', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `companies/${CID}/employees/${ANDI}`), { faceRegistered: false });
  });
  const ref = doc(db('andi'), `companies/${CID}/employees/${ANDI}`);
  await assertSucceeds(updateDoc(ref, { faceRegistered: true, faceRegisteredAt: serverTimestamp(), appVersion: 2 }));
  await assertFails(updateDoc(ref, { supervisorId: null }));
  await assertFails(updateDoc(ref, { faceRegistered: false }));
  await assertSucceeds(updateDoc(doc(db('owner'), `companies/${CID}/employees/${ANDI}`), { faceRegistered: false }));
  await assertFails(updateDoc(doc(db('owner'), `companies/${CID}/employees/${ANDI}`), { faceRegistered: true }));
  await assertFails(updateDoc(doc(db('owner'), `companies/${CID}/employees/${ANDI}`), { uid: 'eve' }));
});

test('employees read their own record; supervisors read their team; others nothing', async () => {
  await assertSucceeds(getDoc(doc(db('andi'), `companies/${CID}/employees/${ANDI}`)));
  await assertFails(getDoc(doc(db('andi'), `companies/${CID}/employees/${BUDI}`)));
  await assertSucceeds(getDocs(query(collection(db('budi'), `companies/${CID}/employees`), where('supervisorId', '==', BUDI))));
  await assertFails(getDocs(collection(db('budi'), `companies/${CID}/employees`)));
  await assertFails(getDoc(doc(db('eve'), `companies/${CID}/employees/${ANDI}`)));
});

// ------------------------------------------------------------------ presensi

test('attendance: employee records from any device at an assigned project', async () => {
  const f = db('andi');
  await assertSucceeds(setDoc(doc(f, `companies/${CID}/attendance/ev1`), event()));
  await assertSucceeds(setDoc(doc(f, `companies/${CID}/attendance/ev2`), event({ deviceId: 'other-phone' })));
  await assertFails(setDoc(doc(f, `companies/${CID}/attendance/ev3`), event({ projectId: 'not-mine' })));
  await assertFails(setDoc(doc(f, `companies/${CID}/attendance/ev4`), event({ employeeId: BUDI })));
  await assertFails(setDoc(doc(f, `companies/${CID}/attendance/ev5`), event({ source: 'darurat' })));
  await assertFails(setDoc(doc(f, `companies/${CID}/attendance/ev6`), event({ time: inDays(1) })));
  await assertSucceeds(setDoc(doc(f, `companies/${CID}/attendance/ev7`), event({ source: 'offline', time: inDays(-3) })));
  await assertFails(updateDoc(doc(f, `companies/${CID}/attendance/ev1`), { kind: 'pulang' }));
  await assertFails(deleteDoc(doc(f, `companies/${CID}/attendance/ev1`)));
});

test('attendance: inactive employees cannot check in', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `companies/${CID}/employees/${ANDI}`), { status: 'nonaktif' });
  });
  await assertFails(setDoc(doc(db('andi'), `companies/${CID}/attendance/ev1`), event()));
});

test('attendance: own history, supervisor sees the team, strangers nothing', async () => {
  await assertSucceeds(setDoc(doc(db('andi'), `companies/${CID}/attendance/ev1`), event()));
  await assertSucceeds(getDocs(query(collection(db('andi'), `companies/${CID}/attendance`), where('uid', '==', 'andi'), where('month', '==', '2026-11'))));
  await assertSucceeds(getDocs(query(collection(db('budi'), `companies/${CID}/attendance`), where('employeeId', '==', ANDI), where('date', '==', '2026-11-05'))));
  await assertFails(getDocs(query(collection(db('andi'), `companies/${CID}/attendance`), where('employeeId', '==', BUDI))));
  await assertFails(getDocs(query(collection(db('eve'), `companies/${CID}/attendance`), where('uid', '==', 'andi'))));
  await assertSucceeds(getDocs(query(collection(db('owner'), `companies/${CID}/attendance`), where('month', '==', '2026-11'))));
});

// ------------------------------------------------------------------ pengajuan

test('requests go to the current supervisor and are decided by them', async () => {
  await assertSucceeds(setDoc(doc(db('andi'), `companies/${CID}/requests/r1`), request()));
  await assertFails(setDoc(doc(db('andi'), `companies/${CID}/requests/r2`), request({ approverId: null })));
  await assertFails(setDoc(doc(db('andi'), `companies/${CID}/requests/r3`), request({ status: 'disetujui' })));
  await assertSucceeds(getDocs(query(collection(db('budi'), `companies/${CID}/requests`), where('approverId', '==', BUDI))));
  await assertFails(updateDoc(doc(db('andi'), `companies/${CID}/requests/r1`), { status: 'disetujui', reviewedBy: 'andi' }));
  await assertSucceeds(updateDoc(doc(db('budi'), `companies/${CID}/requests/r1`), { status: 'disetujui', reviewedBy: 'budi', reviewedByName: 'Budi', reviewedAt: serverTimestamp() }));
  // keputusan tidak bisa diubah atasan lagi, tetapi admin bisa membatalkan
  await assertFails(updateDoc(doc(db('budi'), `companies/${CID}/requests/r1`), { status: 'ditolak', reviewedBy: 'budi' }));
  await assertSucceeds(updateDoc(doc(db('owner'), `companies/${CID}/requests/r1`), { status: 'dibatalkan', reviewedBy: 'owner' }));
});

test('employees can cancel their own pending request; strangers cannot read requests', async () => {
  await assertSucceeds(setDoc(doc(db('andi'), `companies/${CID}/requests/r1`), request()));
  await assertFails(getDoc(doc(db('eve'), `companies/${CID}/requests/r1`)));
  await assertSucceeds(updateDoc(doc(db('andi'), `companies/${CID}/requests/r1`), { status: 'dibatalkan', reviewedAt: serverTimestamp() }));
});

test('requests without a supervisor go to admins (approverId null)', async () => {
  // Budi tidak punya atasan
  await assertSucceeds(setDoc(doc(db('budi'), `companies/${CID}/requests/rb`), request({ employeeId: BUDI, uid: 'budi', approverId: null })));
  await assertFails(updateDoc(doc(db('andi'), `companies/${CID}/requests/rb`), { status: 'disetujui', reviewedBy: 'andi' }));
  await assertSucceeds(updateDoc(doc(db('owner'), `companies/${CID}/requests/rb`), { status: 'disetujui', reviewedBy: 'owner' }));
});

test('approving emergency attendance writes exactly one event, by the approver only', async () => {
  await assertSucceeds(setDoc(doc(db('andi'), `companies/${CID}/requests/rd`), request({ type: 'darurat', attendanceKind: 'masuk' })));
  // tanpa persetujuan -> ditolak
  await assertFails(setDoc(doc(db('budi'), `companies/${CID}/attendance/rd`), event({ source: 'darurat', requestId: 'rd', deviceId: '' })));
  const f = db('budi');
  const b = writeBatch(f);
  b.update(doc(f, `companies/${CID}/requests/rd`), { status: 'disetujui', reviewedBy: 'budi', reviewedByName: 'Budi', reviewedAt: serverTimestamp() });
  b.set(doc(f, `companies/${CID}/attendance/rd`), event({ source: 'darurat', requestId: 'rd', deviceId: '', inRadius: false }));
  await assertSucceeds(b.commit());
  // ID lain untuk pengajuan yang sama -> ditolak
  await assertFails(setDoc(doc(f, `companies/${CID}/attendance/other`), event({ source: 'darurat', requestId: 'rd', deviceId: '' })));
});

test('photos: created with the request, readable by the approver', async () => {
  const f = db('andi');
  const b = writeBatch(f);
  b.set(doc(f, `companies/${CID}/requests/rp`), request({ type: 'sakit', hasPhoto: true }));
  b.set(doc(f, `companies/${CID}/requestPhotos/rp`), { uid: 'andi', name: 'surat.jpg', data: 'aGVsbG8=' });
  await assertSucceeds(b.commit());
  await assertSucceeds(getDoc(doc(db('budi'), `companies/${CID}/requestPhotos/rp`)));
  await assertFails(getDoc(doc(db('eve'), `companies/${CID}/requestPhotos/rp`)));
  await assertFails(setDoc(doc(db('eve'), `companies/${CID}/requestPhotos/rx`), { uid: 'eve', data: 'x' }));
});

// ------------------------------------------------------------------ admin

test('owner invites an admin; the admin joins by redeeming; only the owner manages admins', async () => {
  await assertSucceeds(setDoc(doc(db('owner'), 'invites/ADMN2345'), { companyId: CID, companyName: 'PT Cipta', type: 'admin', createdBy: 'owner', createdAt: now(), expiresAt: inDays(7), usedBy: null }));
  const f = db('eve');
  const b = writeBatch(f);
  b.update(doc(f, 'invites/ADMN2345'), { usedBy: 'eve', usedAt: serverTimestamp() });
  b.set(doc(f, `companies/${CID}/admins/eve`), { uid: 'eve', role: 'admin', name: 'Eve', email: 'eve@x.id', invite: 'ADMN2345' });
  await assertSucceeds(b.commit());
  // admin biasa tidak bisa membuat undangan admin dan tidak bisa menghapus owner
  await assertFails(setDoc(doc(db('eve'), 'invites/ADMX2345'), { companyId: CID, type: 'admin', createdBy: 'eve', expiresAt: inDays(7), usedBy: null }));
  await assertFails(deleteDoc(doc(db('eve'), `companies/${CID}/admins/owner`)));
  // admin baru bisa mengelola karyawan
  await assertSucceeds(updateDoc(doc(db('eve'), `companies/${CID}/employees/${CITRA}`), { position: 'QC' }));
  await assertSucceeds(deleteDoc(doc(db('owner'), `companies/${CID}/admins/eve`)));
  await assertFails(updateDoc(doc(db('eve'), `companies/${CID}/employees/${CITRA}`), { position: 'Logistik' }));
});

test('joining as admin without a valid invite is refused', async () => {
  await assertFails(setDoc(doc(db('eve'), `companies/${CID}/admins/eve`), { uid: 'eve', role: 'admin', name: 'Eve', invite: 'NOPE2345' }));
});

// ------------------------------------------------------------------ pelepasan tautan

test('after an admin unlinks an employee they lose access, but keep reading their own history', async () => {
  await assertSucceeds(setDoc(doc(db('andi'), `companies/${CID}/attendance/ev1`), event()));
  await assertSucceeds(updateDoc(doc(db('owner'), `companies/${CID}/employees/${ANDI}`), { uid: null, linkedVia: null }));
  await assertFails(setDoc(doc(db('andi'), `companies/${CID}/attendance/ev2`), event()));
  await assertFails(getDoc(doc(db('andi'), `companies/${CID}`)));
  await assertSucceeds(getDocs(query(collection(db('andi'), `companies/${CID}/attendance`), where('uid', '==', 'andi'))));
});

test('first-version root collections are closed', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'loginIndex/PKJ-0248'), { email: 'x' });
  });
  await assertFails(getDoc(doc(db(null), 'loginIndex/PKJ-0248')));
  await assertFails(getDoc(doc(db('andi'), 'loginIndex/PKJ-0248')));
  await assertFails(setDoc(doc(db('andi'), 'attendance/x'), { a: 1 }));
});

// ------------------------------------------------------------------ kru mandor (catatan pribadi)

const worker = (over = {}) => ({ name: 'Slamet', role: 'Tukang', phone: '', active: true, createdAt: now(), updatedAt: now(), ...over });
const crewDay = (over = {}) => ({
  date: '2026-11-05', companyId: CID, companyName: 'PT Cipta', projectId: 'p1', projectName: 'Proyek 1',
  entries: { w1: { name: 'Slamet', role: 'Tukang', status: 'hadir', overtimeHours: 2, note: '' } }, updatedAt: now(), ...over,
});

test('a mandor keeps a private crew list and daily sheets under their own account', async () => {
  const f = db('budi');
  await assertSucceeds(setDoc(doc(f, 'users/budi/crew/w1'), worker()));
  await assertSucceeds(updateDoc(doc(f, 'users/budi/crew/w1'), { active: false, updatedAt: now() }));
  await assertSucceeds(setDoc(doc(f, 'users/budi/crewDays/2026-11-05'), crewDay()));
  await assertSucceeds(getDocs(query(collection(f, 'users/budi/crewDays'), where('date', '>=', '2026-11-01'))));
  await assertSucceeds(deleteDoc(doc(f, 'users/budi/crewDays/2026-11-05')));
});

test('crew data is invisible to company admins and other users', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/budi/crew/w1'), worker());
    await setDoc(doc(ctx.firestore(), 'users/budi/crewDays/2026-11-05'), crewDay());
  });
  for (const who of ['owner', 'andi', null]) {
    await assertFails(getDoc(doc(db(who), 'users/budi/crew/w1')));
    await assertFails(getDoc(doc(db(who), 'users/budi/crewDays/2026-11-05')));
    await assertFails(getDocs(collection(db(who), 'users/budi/crew')));
  }
  await assertFails(setDoc(doc(db('owner'), 'users/budi/crew/w2'), worker()));
});

test('crew documents are validated', async () => {
  const f = db('budi');
  await assertFails(setDoc(doc(f, 'users/budi/crew/w1'), worker({ name: '' })));
  await assertFails(setDoc(doc(f, 'users/budi/crew/w1'), worker({ salary: 150000 })));
  await assertFails(setDoc(doc(f, 'users/budi/crewDays/2026-11-05'), crewDay({ date: '2026-11-06' })));
  await assertFails(setDoc(doc(f, 'users/budi/crewDays/kemarin'), crewDay({ date: 'kemarin' })));
});

test('admins can mark an employee as mandor, and the flag must be a boolean', async () => {
  await assertSucceeds(updateDoc(doc(db('owner'), `companies/${CID}/employees/${BUDI}`), { isMandor: true }));
  await assertFails(updateDoc(doc(db('owner'), `companies/${CID}/employees/${BUDI}`), { isMandor: 'ya' }));
  await assertFails(updateDoc(doc(db('budi'), `companies/${CID}/employees/${BUDI}`), { isMandor: false }));
});

// ------------------------------------------------------------------ brankas wajah & presensi rekan

const sha256B64 = (s) => crypto.createHash('sha256').update(s, 'utf8').digest('base64');
const sha256Hex = (s) => crypto.createHash('sha256').update(s, 'utf8').digest('hex');
const vaultDoc = (over = {}) => ({
  employeeId: ANDI,
  uid: 'andi',
  v: 1,
  iter: 20000,
  iv: 'dGVzdGl2MTIzNDU2',
  ciphertext: 'ZW5jcnlwdGVkLXZlY3Rvcg==',
  mac: 'dGVzdG1hYzEyMzQ1Njc4OTA=',
  slots: [
    { salt: 's1', iv: 'i1', key: 'k1', mac: 'm1' },
    { salt: 's2', iv: 'i2', key: 'k2', mac: 'm2' },
    { salt: 's3', iv: 'i3', key: 'k3', mac: 'm3' },
  ],
  secretHash: sha256B64('andi-colleague-secret'),
  name: 'Andi Pratama',
  employeeNo: 'K-001',
  position: 'Pelaksana',
  policy: 'onsite',
  projectIds: ['p1'],
  scheduleStart: '07:30',
  scheduleEnd: '17:00',
  workDays: [1, 2, 3, 4, 5, 6],
  lastShift: null,
  updatedAt: now(),
  ...over,
});

test('faceVaults: employee writes own vault; colleague can get & update lastShift only; strangers blocked; admin deletes', async () => {
  const ref = (who) => doc(db(who), `companies/${CID}/faceVaults/${ANDI}`);
  await assertSucceeds(setDoc(ref('andi'), vaultDoc()));
  // validasi slot harus 3 dan iter >= 10000
  await assertFails(setDoc(ref('andi'), vaultDoc({ slots: [{ salt: 's1', iv: 'i1', key: 'k1', mac: 'm1' }] })));
  await assertFails(setDoc(ref('andi'), vaultDoc({ iter: 100 })));
  // rekan satu perusahaan boleh get (untuk verifikasi), tidak boleh list semua brankas, tidak boleh ubah ciphertext
  await assertSucceeds(getDoc(ref('budi')));
  await assertFails(getDocs(collection(db('budi'), `companies/${CID}/faceVaults`)));
  await assertFails(setDoc(ref('budi'), vaultDoc({ employeeId: ANDI, uid: 'budi' })));
  await assertFails(updateDoc(ref('budi'), { ciphertext: 'tampered' }));
  await assertSucceeds(updateDoc(ref('budi'), { lastShift: { date: '2026-11-05', open: true, projectId: 'p1', projectName: 'Proyek 1' }, updatedAt: now() }));
  // orang luar tidak bisa baca
  await assertFails(getDoc(ref('eve')));
  // admin bisa menghapus (reset wajah / lepas akun)
  await assertSucceeds(deleteDoc(ref('owner')));
});

test('colleagueLookup: exact hash get for same-company employees, never list, strangers blocked', async () => {
  const key = `email_${sha256Hex('andi@x.id')}`;
  const data = { employeeId: ANDI, uid: 'andi', name: 'Andi', employeeNo: 'K-001', position: 'Pelaksana', updatedAt: now() };
  await assertSucceeds(setDoc(doc(db('andi'), `companies/${CID}/colleagueLookup/${key}`), data));
  await assertFails(setDoc(doc(db('andi'), `companies/${CID}/colleagueLookup/bad-key`), data));
  await assertFails(setDoc(doc(db('budi'), `companies/${CID}/colleagueLookup/${key}`), data));
  await assertSucceeds(getDoc(doc(db('budi'), `companies/${CID}/colleagueLookup/${key}`)));
  await assertFails(getDocs(collection(db('budi'), `companies/${CID}/colleagueLookup`)));
  await assertFails(getDoc(doc(db('eve'), `companies/${CID}/colleagueLookup/${key}`)));
});

test('attendance via colleague phone (source=rekan) requires valid SHA-256 rekanProof against faceVault', async () => {
  const secret = 'andi-colleague-secret';
  await assertSucceeds(setDoc(doc(db('andi'), `companies/${CID}/faceVaults/${ANDI}`), vaultDoc({ secretHash: sha256B64(secret) })));
  const rekanEv = (over = {}) => event({
    employeeId: ANDI,
    uid: 'andi',
    source: 'rekan',
    recordedByUid: 'budi',
    recordedByName: 'Budi',
    rekanProof: secret,
    ...over,
  });
  // Budi mencatat presensi Andi dengan bukti pembukaan brankas yang sah -> berhasil
  await assertSucceeds(setDoc(doc(db('budi'), `companies/${CID}/attendance/rk1`), rekanEv()));
  // bukti salah atau kosong -> ditolak
  await assertFails(setDoc(doc(db('budi'), `companies/${CID}/attendance/rk2`), rekanEv({ rekanProof: 'wrong-secret' })));
  await assertFails(setDoc(doc(db('budi'), `companies/${CID}/attendance/rk3`), rekanEv({ rekanProof: '' })));
  // tidak boleh mencatat untuk diri sendiri sebagai rekan
  await assertFails(setDoc(doc(db('andi'), `companies/${CID}/attendance/rk4`), rekanEv({ recordedByUid: 'andi' })));
  // proyek bukan milik Andi -> ditolak
  await assertFails(setDoc(doc(db('budi'), `companies/${CID}/attendance/rk5`), rekanEv({ projectId: 'not-mine' })));
  // waktu terlalu lama (> 10 menit lalu) -> ditolak
  await assertFails(setDoc(doc(db('budi'), `companies/${CID}/attendance/rk6`), rekanEv({ time: inDays(-1) })));
  // orang luar -> ditolak
  await assertFails(setDoc(doc(db('eve'), `companies/${CID}/attendance/rk7`), rekanEv({ recordedByUid: 'eve' })));
});

// ------------------------------------------------------------------ versi APK mobile & config/app

const omitAppVersion = (obj) => {
  const copy = { ...obj };
  delete copy.appVersion;
  return copy;
};

test('old mobile APK writes (missing appVersion, appVersion < 2, or non-int) are denied', async () => {
  // 1. Self attendance (normal & offline)
  const fAndi = db('andi');
  await assertFails(setDoc(doc(fAndi, `companies/${CID}/attendance/old-1`), omitAppVersion(event())));
  await assertFails(setDoc(doc(fAndi, `companies/${CID}/attendance/old-2`), event({ appVersion: 1 })));
  await assertFails(setDoc(doc(fAndi, `companies/${CID}/attendance/old-3`), event({ appVersion: '2' })));
  await assertFails(setDoc(doc(fAndi, `companies/${CID}/attendance/old-4`), event({ appVersion: null })));
  await assertFails(setDoc(doc(fAndi, `companies/${CID}/attendance/old-5`), omitAppVersion(event({ source: 'offline', time: inDays(-1) }))));
  await assertFails(setDoc(doc(fAndi, `companies/${CID}/attendance/old-6`), event({ source: 'offline', time: inDays(-1), appVersion: 1 })));

  // 2. Colleague attendance (rekan)
  const secret = 'andi-colleague-secret';
  await assertSucceeds(setDoc(doc(fAndi, `companies/${CID}/faceVaults/${ANDI}`), vaultDoc({ secretHash: sha256B64(secret) })));
  const rekanEv = (over = {}) => event({
    employeeId: ANDI, uid: 'andi', source: 'rekan',
    recordedByUid: 'budi', recordedByName: 'Budi', rekanProof: secret, ...over,
  });
  await assertFails(setDoc(doc(db('budi'), `companies/${CID}/attendance/old-rk1`), omitAppVersion(rekanEv())));
  await assertFails(setDoc(doc(db('budi'), `companies/${CID}/attendance/old-rk2`), rekanEv({ appVersion: 1 })));
  await assertFails(setDoc(doc(db('budi'), `companies/${CID}/attendance/old-rk3`), rekanEv({ appVersion: '2' })));

  // 3. Request creation
  await assertFails(setDoc(doc(fAndi, `companies/${CID}/requests/old-r1`), omitAppVersion(request())));
  await assertFails(setDoc(doc(fAndi, `companies/${CID}/requests/old-r2`), request({ appVersion: 1 })));
  await assertFails(setDoc(doc(fAndi, `companies/${CID}/requests/old-r3`), request({ appVersion: '2' })));

  // 4. Employee invite linking
  await makeInvite('APKV2345');
  await assertFails(redeemBatch(db('citra'), 'citra', 'APKV2345', CITRA, {}));
  await assertFails(redeemBatch(db('citra'), 'citra', 'APKV2345', CITRA, { appVersion: 1 }));
  await assertFails(redeemBatch(db('citra'), 'citra', 'APKV2345', CITRA, { appVersion: '2' }));
  // Versi baru (appVersion: 2) berhasil
  await assertSucceeds(redeemBatch(db('citra'), 'citra', 'APKV2345', CITRA, { appVersion: 2 }));

  // 5. Face registration update
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `companies/${CID}/employees/${ANDI}`), { faceRegistered: false });
  });
  const empRef = doc(fAndi, `companies/${CID}/employees/${ANDI}`);
  await assertFails(updateDoc(empRef, { faceRegistered: true, faceRegisteredAt: serverTimestamp() }));
  await assertFails(updateDoc(empRef, { faceRegistered: true, faceRegisteredAt: serverTimestamp(), appVersion: 1 }));
  await assertFails(updateDoc(empRef, { faceRegistered: true, faceRegisteredAt: serverTimestamp(), appVersion: '2' }));
  await assertSucceeds(updateDoc(empRef, { faceRegistered: true, faceRegisteredAt: serverTimestamp(), appVersion: 2 }));
});

test('web admin writes succeed without appVersion (manual, darurat approval, employee updates, admin invite)', async () => {
  // 1. Admin manual attendance without appVersion
  await assertSucceeds(setDoc(
    doc(db('owner'), `companies/${CID}/attendance/man-1`),
    omitAppVersion(event({ source: 'manual' })),
  ));

  // 2. Admin darurat request approval without appVersion on attendance event
  await assertSucceeds(setDoc(doc(db('andi'), `companies/${CID}/requests/rd-web`), request({ type: 'darurat', attendanceKind: 'masuk' })));
  const fOwner = db('owner');
  const bDarurat = writeBatch(fOwner);
  bDarurat.update(doc(fOwner, `companies/${CID}/requests/rd-web`), { status: 'disetujui', reviewedBy: 'owner', reviewedByName: 'Owner', reviewedAt: serverTimestamp() });
  bDarurat.set(doc(fOwner, `companies/${CID}/attendance/rd-web`), omitAppVersion(event({ source: 'darurat', requestId: 'rd-web', deviceId: '', inRadius: false })));
  await assertSucceeds(bDarurat.commit());

  // 3. Admin employee updates without appVersion (even after employee doc has appVersion: 2)
  await assertSucceeds(updateDoc(doc(fOwner, `companies/${CID}/employees/${ANDI}`), { position: 'Kepala Proyek', isMandor: true }));
  await assertSucceeds(updateDoc(doc(fOwner, `companies/${CID}/employees/${ANDI}`), { faceRegistered: false }));

  // 4. Admin invite redemption without appVersion
  await assertSucceeds(setDoc(doc(fOwner, 'invites/WEB23456'), {
    companyId: CID, companyName: 'PT Cipta', type: 'admin', createdBy: 'owner', createdAt: now(), expiresAt: inDays(7), usedBy: null,
  }));
  const fEve = db('eve');
  const bAdmin = writeBatch(fEve);
  bAdmin.update(doc(fEve, 'invites/WEB23456'), { usedBy: 'eve', usedAt: serverTimestamp() });
  bAdmin.set(doc(fEve, `companies/${CID}/admins/eve`), { uid: 'eve', role: 'admin', name: 'Eve', email: 'eve@x.id', invite: 'WEB23456' });
  await assertSucceeds(bAdmin.commit());
});

test('config/app is publicly get-readable only; list, writes, and other config docs are denied', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(doc(f, 'config/app'), {
      minVersion: '1.1.0',
      latestVersion: '1.1.0',
      downloadUrl: 'https://github.com/daffaiyd/presentia-app/releases/latest/download/presentia.apk',
      message: 'Pembaruan wajib tersedia.',
    });
    await setDoc(doc(f, 'config/other'), { secret: true });
  });

  // config/app get: diizinkan untuk publik (belum login), belum verifikasi, karyawan, dan admin
  await assertSucceeds(getDoc(doc(db(null), 'config/app')));
  await assertSucceeds(getDoc(doc(dbUnverified('andi'), 'config/app')));
  await assertSucceeds(getDoc(doc(db('andi'), 'config/app')));
  await assertSucceeds(getDoc(doc(db('owner'), 'config/app')));

  // config/{other} get: ditolak untuk semua
  for (const who of [null, 'andi', 'owner']) {
    await assertFails(getDoc(doc(db(who), 'config/other')));
  }

  // list /config dan semua write pada config/app maupun config/other: ditolak untuk semua
  for (const who of [null, 'andi', 'owner']) {
    const f = db(who);
    await assertFails(getDocs(collection(f, 'config')));
    await assertFails(setDoc(doc(f, 'config/app'), { minVersion: '0.0.1' }));
    await assertFails(updateDoc(doc(f, 'config/app'), { minVersion: '0.0.1' }));
    await assertFails(deleteDoc(doc(f, 'config/app')));
    await assertFails(setDoc(doc(f, 'config/other'), { x: 1 }));
  }
});

// ------------------------------------------------------------------ anti-spoofing liveness exploit & flagging

test('liveness exploit: active linked employee increments 0 -> 1 -> 2 -> 3 and flags account with appVersion 2', async () => {
  const empRef = doc(db('andi'), `companies/${CID}/employees/${ANDI}`);

  // 0 -> 1
  await assertSucceeds(updateDoc(empRef, {
    livenessExploitCount: 1,
    livenessLastExploitAt: serverTimestamp(),
    livenessLastExploitReason: 'photo_attack_detected',
    appVersion: 2,
  }));

  // 1 -> 2
  await assertSucceeds(updateDoc(empRef, {
    livenessExploitCount: 2,
    livenessLastExploitAt: serverTimestamp(),
    livenessLastExploitReason: 'screen_replay_detected',
    appVersion: 2,
  }));

  // 2 -> 3 dan menandai livenessFlagged: true beserta timestamp
  await assertSucceeds(updateDoc(empRef, {
    livenessExploitCount: 3,
    livenessLastExploitAt: serverTimestamp(),
    livenessLastExploitReason: 'static_face_spoof',
    livenessFlagged: true,
    livenessFlaggedAt: serverTimestamp(),
    appVersion: 2,
  }));

  // 3 -> 4 tetap boleh selama livenessFlagged tetap true
  await assertSucceeds(updateDoc(empRef, {
    livenessExploitCount: 4,
    livenessLastExploitAt: serverTimestamp(),
    livenessLastExploitReason: 'repeat_spoof_attempt',
    appVersion: 2,
  }));
});

test('liveness exploit: employee denied decreasing, jumping >1, clearing flag, missing appVersion 2, or targeting others', async () => {
  const andiRef = doc(db('andi'), `companies/${CID}/employees/${ANDI}`);

  // Tanpa appVersion / versi lama / non-int -> ditolak
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 1,
    livenessLastExploitAt: serverTimestamp(),
    livenessLastExploitReason: 'spoof',
  }));
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 1,
    livenessLastExploitAt: serverTimestamp(),
    appVersion: 1,
  }));
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 1,
    livenessLastExploitAt: serverTimestamp(),
    appVersion: '2',
  }));

  // Lompat > 1 (0 -> 5) atau non-int -> ditolak
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 5,
    livenessLastExploitAt: serverTimestamp(),
    appVersion: 2,
  }));
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: '1',
    livenessLastExploitAt: serverTimestamp(),
    appVersion: 2,
  }));

  // Menyetel livenessFlaggedAt tanpa livenessFlagged: true -> ditolak
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 1,
    livenessFlaggedAt: serverTimestamp(),
    appVersion: 2,
  }));

  // Timestamp tidak valid atau alasan melebihi 160 karakter -> ditolak
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 1,
    livenessLastExploitAt: '2026-11-05T08:00:00Z',
    appVersion: 2,
  }));
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 1,
    livenessLastExploitReason: 'x'.repeat(161),
    appVersion: 2,
  }));

  // Menyelipkan field lain di luar allowlist -> ditolak
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 1,
    supervisorId: null,
    appVersion: 2,
  }));

  // Naik sah 0 -> 1 -> 2 dengan flag aktif
  await assertSucceeds(updateDoc(andiRef, {
    livenessExploitCount: 1,
    livenessLastExploitAt: serverTimestamp(),
    appVersion: 2,
  }));
  await assertSucceeds(updateDoc(andiRef, {
    livenessExploitCount: 2,
    livenessLastExploitAt: serverTimestamp(),
    livenessFlagged: true,
    livenessFlaggedAt: serverTimestamp(),
    appVersion: 2,
  }));

  // Menurunkan penghitung (2 -> 1 atau 2 -> 0) atau tetap (2 -> 2) -> ditolak
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 1,
    appVersion: 2,
  }));
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 0,
    appVersion: 2,
  }));
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 2,
    livenessLastExploitReason: 'rewrite',
    appVersion: 2,
  }));

  // Menghapus/mengosongkan flag (true -> false) oleh karyawan -> ditolak
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 3,
    livenessFlagged: false,
    appVersion: 2,
  }));
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 3,
    livenessFlagged: null,
    appVersion: 2,
  }));
  await assertFails(updateDoc(andiRef, {
    livenessExploitCount: 3,
    livenessFlaggedAt: null,
    appVersion: 2,
  }));

  // Melaporkan eksploitasi pada dokumen karyawan lain -> ditolak
  await assertFails(updateDoc(doc(db('andi'), `companies/${CID}/employees/${BUDI}`), {
    livenessExploitCount: 1,
    livenessLastExploitAt: serverTimestamp(),
    appVersion: 2,
  }));
  await assertFails(updateDoc(doc(db('budi'), `companies/${CID}/employees/${ANDI}`), {
    livenessExploitCount: 3,
    livenessLastExploitAt: serverTimestamp(),
    appVersion: 2,
  }));
  await assertFails(updateDoc(doc(db('eve'), `companies/${CID}/employees/${ANDI}`), {
    livenessExploitCount: 3,
    livenessLastExploitAt: serverTimestamp(),
    appVersion: 2,
  }));

  // Karyawan nonaktif tidak boleh melaporkan eksploitasi
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `companies/${CID}/employees/${BUDI}`), { status: 'nonaktif' });
  });
  await assertFails(updateDoc(doc(db('budi'), `companies/${CID}/employees/${BUDI}`), {
    livenessExploitCount: 1,
    livenessLastExploitAt: serverTimestamp(),
    appVersion: 2,
  }));
});

test('liveness exploit: admin can clear livenessFlagged and reset counter to 0; employee can increment again after reset', async () => {
  const andiRef = doc(db('andi'), `companies/${CID}/employees/${ANDI}`);
  const adminRef = doc(db('owner'), `companies/${CID}/employees/${ANDI}`);

  // Karyawan ter-flag setelah 3 percobaan
  await assertSucceeds(updateDoc(andiRef, { livenessExploitCount: 1, livenessLastExploitAt: serverTimestamp(), livenessLastExploitReason: 'spoof_1', appVersion: 2 }));
  await assertSucceeds(updateDoc(andiRef, { livenessExploitCount: 2, livenessLastExploitAt: serverTimestamp(), livenessLastExploitReason: 'spoof_2', appVersion: 2 }));
  await assertSucceeds(updateDoc(andiRef, {
    livenessExploitCount: 3,
    livenessLastExploitAt: serverTimestamp(),
    livenessLastExploitReason: 'spoof_3',
    livenessFlagged: true,
    livenessFlaggedAt: serverTimestamp(),
    appVersion: 2,
  }));

  // Admin dapat membersihkan flag & mereset penghitung tanpa appVersion
  await assertSucceeds(updateDoc(adminRef, {
    livenessFlagged: false,
    livenessExploitCount: 0,
    livenessFlaggedAt: null,
    livenessLastExploitAt: null,
    livenessLastExploitReason: null,
    updatedAt: serverTimestamp(),
  }));

  // Admin tetap divalidasi tipenya oleh validEmployee
  await assertFails(updateDoc(adminRef, { livenessExploitCount: -1 }));
  await assertFails(updateDoc(adminRef, { livenessFlagged: 'false' }));
  await assertFails(updateDoc(adminRef, { livenessLastExploitReason: 'x'.repeat(161) }));

  // Setelah direset admin, karyawan bisa menaikkan lagi dari 0 -> 1
  await assertSucceeds(updateDoc(andiRef, {
    livenessExploitCount: 1,
    livenessLastExploitAt: serverTimestamp(),
    livenessLastExploitReason: 'post_reset_spoof',
    appVersion: 2,
  }));
});
