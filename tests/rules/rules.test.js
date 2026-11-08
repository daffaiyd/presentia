// Tes aturan Firestore (firestore.rules) di emulator. Jalankan: npm test (di folder ini).
const { test, before, beforeEach, after } = require('node:test');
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
const DEV = 'android-andi-phone';

const now = () => Timestamp.now();
const inDays = (d) => Timestamp.fromMillis(Date.now() + d * 86400000);
const employeeBase = (over = {}) => ({
  employeeNo: 'K-001', name: 'Andi Pratama', phone: '', email: '', position: 'Pelaksana',
  supervisorId: null, projectIds: ['p1'], policy: 'onsite', scheduleStart: '07:30', scheduleEnd: '17:00',
  workDays: [1, 2, 3, 4, 5, 6], status: 'aktif', uid: null, deviceId: null, faceRegistered: false,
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

// Dunia awal: PT Cipta dengan owner, satu proyek, Andi (tertaut + perangkat), Budi (atasan, tertaut), Citra (belum tertaut).
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(doc(f, 'companies', CID), { name: 'PT Cipta', createdBy: 'owner', overtimeThreshold: 30 });
    await setDoc(doc(f, `companies/${CID}/admins/owner`), { uid: 'owner', role: 'owner', name: 'Owner' });
    await setDoc(doc(f, `companies/${CID}/projects/p1`), { name: 'Proyek 1', type: 'proyek', status: 'aktif', lat: -6.2, lng: 106.8, radius: 100 });
    await setDoc(doc(f, `companies/${CID}/employees/${ANDI}`), employeeBase({ supervisorId: BUDI, uid: 'andi', deviceId: DEV, faceRegistered: true }));
    await setDoc(doc(f, `companies/${CID}/employees/${BUDI}`), employeeBase({ name: 'Budi', position: 'Site Manager', uid: 'budi', deviceId: 'dev-budi' }));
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
  source: 'normal', deviceId: DEV, requestId: null, lateMinutes: 0, ...over,
});
const request = (over = {}) => ({
  type: 'izin', category: 'keluarga', employeeId: ANDI, uid: 'andi', employeeName: 'Andi', employeeNo: 'K-001', position: 'Pelaksana',
  approverId: BUDI, approverName: 'Budi', projectId: 'p1', projectName: 'Proyek 1', reason: 'Acara keluarga',
  status: 'menunggu', createdAt: now(), reviewedBy: null, hasPhoto: false, ...over,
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

function redeemBatch(f, uid, code, eid = CITRA) {
  const b = writeBatch(f);
  b.update(doc(f, `invites/${code}`), { usedBy: uid, usedAt: serverTimestamp() });
  b.update(doc(f, `companies/${CID}/employees/${eid}`), {
    uid, linkedEmail: `${uid}@x.id`, linkedAt: serverTimestamp(), linkedVia: code, deviceId: 'dev-' + uid, deviceBoundAt: serverTimestamp(),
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

test('redeeming an invite links the account, binds the device and records history', async () => {
  await makeInvite('ABCD2345');
  await assertSucceeds(redeemBatch(db('citra'), 'citra', 'ABCD2345'));
  // kode sekali pakai
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `companies/${CID}/employees/${CITRA}`), { uid: null, linkedVia: null, deviceId: null });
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

test('device binding: set once by the employee, reset only by an admin', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), `companies/${CID}/employees/${ANDI}`), { deviceId: null });
  });
  const ref = doc(db('andi'), `companies/${CID}/employees/${ANDI}`);
  await assertSucceeds(updateDoc(ref, { deviceId: 'phone-1', deviceBoundAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { deviceId: 'phone-2' }));
  await assertFails(updateDoc(ref, { supervisorId: null }));
  await assertFails(updateDoc(ref, { faceRegistered: false }));
  await assertSucceeds(updateDoc(doc(db('owner'), `companies/${CID}/employees/${ANDI}`), { deviceId: null }));
  await assertFails(updateDoc(doc(db('owner'), `companies/${CID}/employees/${ANDI}`), { deviceId: 'admin-chosen' }));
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

test('attendance: employee records from the bound phone at an assigned project', async () => {
  const f = db('andi');
  await assertSucceeds(setDoc(doc(f, `companies/${CID}/attendance/ev1`), event()));
  await assertFails(setDoc(doc(f, `companies/${CID}/attendance/ev2`), event({ deviceId: 'other-phone' })));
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
  await assertSucceeds(updateDoc(doc(db('owner'), `companies/${CID}/employees/${ANDI}`), { uid: null, linkedVia: null, deviceId: null }));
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
