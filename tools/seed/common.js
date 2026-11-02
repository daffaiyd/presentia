/**
 * Bagian bersama untuk alat admin Presentia (seed.js dan admin.js).
 * Aturan identifier dan email harus sama dengan lib/data/firebase_repository.dart.
 */
const admin = require('firebase-admin');
const fs = require('fs');
const path = require('path');

// Di Docker, kunci dipasang saat container berjalan (lihat docker-compose.yml), tidak pernah ikut di image.
const keyPath = process.env.SERVICE_ACCOUNT_FILE || path.join(__dirname, 'service-account.json');
if (!fs.existsSync(keyPath)) {
  console.error(`File service account tidak ditemukan: ${keyPath}`);
  process.exit(1);
}
admin.initializeApp({ credential: admin.credential.cert(require(keyPath)) });
const db = admin.firestore();
const auth = admin.auth();

function normalizeIdentifier(raw) {
  const s = String(raw).trim().toUpperCase().replace(/\s/g, '');
  const digits = s.replace(/[^0-9]/g, '');
  if (/^\+?[0-9\-]+$/.test(s) && digits.length >= 8) {
    return digits.startsWith('62') ? '0' + digits.substring(2) : digits;
  }
  return s;
}

const emailFor = (workerId) => `${workerId.toLowerCase().replace(/[^a-z0-9]/g, '')}@presentia.app`;

async function uidFor(identifier) {
  const idx = await db.collection('loginIndex').doc(normalizeIdentifier(identifier)).get();
  if (!idx.exists) throw new Error(`Akun ${identifier} tidak ditemukan`);
  return (await auth.getUserByEmail(idx.data().email)).uid;
}

module.exports = { admin, db, auth, normalizeIdentifier, emailFor, uidFor };
