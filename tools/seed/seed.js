/**
 * Alat admin Presentia (dijalankan di komputer admin, BUKAN bagian aplikasi mobile).
 *
 *   node seed.js                     -> membuat/memperbarui proyek & akun dari seed-data.json
 *   node seed.js reset-device <ID>   -> melepas ikatan perangkat akun (mis. HP pekerja hilang/rusak)
 *   node seed.js reset-face <ID>     -> mengizinkan pendaftaran ulang wajah pada login berikutnya
 *   node seed.js set-password <ID> <passwordBaru>
 *
 * Membutuhkan file service-account.json (Firebase Console > Project settings > Service accounts).
 */
const fs = require('fs');
const path = require('path');
const { admin, db, auth, normalizeIdentifier, emailFor, uidFor } = require('./common');

async function seed() {
  const data = JSON.parse(fs.readFileSync(path.join(__dirname, 'seed-data.json'), 'utf8'));

  for (const p of data.projects) {
    const { id, ...rest } = p;
    await db.collection('projects').doc(id).set(rest, { merge: true });
    console.log(`Proyek ${p.name} disimpan`);
  }

  for (const u of data.users) {
    const email = emailFor(u.workerId);
    let user;
    try {
      user = await auth.getUserByEmail(email);
      if (u.password) await auth.updateUser(user.uid, { password: u.password, displayName: u.name });
    } catch (e) {
      if (e.code !== 'auth/user-not-found') throw e;
      user = await auth.createUser({ email, password: u.password, displayName: u.name });
    }
    const { password, ...profile } = u;
    await db.collection('users').doc(user.uid).set(
      { status: 'aktif', scheduleStart: '07:30', scheduleEnd: '17:00', ...profile },
      { merge: true },
    );
    await db.collection('loginIndex').doc(normalizeIdentifier(u.workerId)).set({ email });
    if (u.phone) await db.collection('loginIndex').doc(normalizeIdentifier(u.phone)).set({ email });
    console.log(`Akun ${u.workerId} (${u.name}) siap`);
  }
}

async function main() {
  const [cmd, id, extra] = process.argv.slice(2);
  if (!cmd) return seed();
  const uid = await uidFor(id);
  const ref = db.collection('users').doc(uid);
  if (cmd === 'reset-device') {
    await ref.update({ deviceId: admin.firestore.FieldValue.delete(), deviceBoundAt: admin.firestore.FieldValue.delete() });
    console.log(`Ikatan perangkat ${id} dilepas. Login berikutnya akan mengikat perangkat baru.`);
  } else if (cmd === 'reset-face') {
    await ref.update({ faceRegistered: false });
    console.log(`Wajah ${id} dapat direkam ulang pada login berikutnya.`);
  } else if (cmd === 'set-password') {
    if (!extra) throw new Error('Password baru wajib diisi');
    await auth.updateUser(uid, { password: extra });
    console.log(`Password ${id} diperbarui.`);
  } else {
    throw new Error(`Perintah tidak dikenal: ${cmd}`);
  }
}

main().then(() => process.exit(0)).catch((e) => {
  console.error(e.message || e);
  process.exit(1);
});
