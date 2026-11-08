// Inisialisasi Firebase JS SDK (modular, dari CDN gstatic) dan ekspor fungsi yang dipakai panel.
import { initializeApp } from 'https://www.gstatic.com/firebasejs/11.10.0/firebase-app.js';
import {
  getAuth, connectAuthEmulator, onAuthStateChanged, signInWithEmailAndPassword, createUserWithEmailAndPassword,
  signInWithPopup, GoogleAuthProvider, sendPasswordResetEmail, signOut, updateProfile, sendEmailVerification, reload,
} from 'https://www.gstatic.com/firebasejs/11.10.0/firebase-auth.js';
import {
  getFirestore, connectFirestoreEmulator, doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection,
  collectionGroup, query, where, onSnapshot, writeBatch, serverTimestamp, Timestamp, deleteField,
} from 'https://www.gstatic.com/firebasejs/11.10.0/firebase-firestore.js';
import { firebaseConfig, EMULATOR } from '../config.js';

export const app = initializeApp(firebaseConfig);
export const auth = getAuth(app);
export const db = getFirestore(app);
if (EMULATOR) {
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  connectFirestoreEmulator(db, '127.0.0.1', 8080);
}
auth.languageCode = 'id';

export {
  onAuthStateChanged, signInWithEmailAndPassword, createUserWithEmailAndPassword, signInWithPopup, GoogleAuthProvider,
  sendPasswordResetEmail, signOut, updateProfile, sendEmailVerification, reload,
  doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection, collectionGroup, query, where, onSnapshot,
  writeBatch, serverTimestamp, Timestamp, deleteField,
};

// Pesan galat Firebase dalam Bahasa Indonesia.
export function errorText(e) {
  const code = (e && e.code) || '';
  const map = {
    'auth/invalid-credential': 'Email atau password salah.',
    'auth/invalid-login-credentials': 'Email atau password salah.',
    'auth/wrong-password': 'Email atau password salah.',
    'auth/user-not-found': 'Email atau password salah.',
    'auth/email-already-in-use': 'Email sudah terdaftar. Silakan masuk.',
    'auth/invalid-email': 'Format email tidak valid.',
    'auth/weak-password': 'Password minimal 6 karakter.',
    'auth/too-many-requests': 'Terlalu banyak percobaan. Coba lagi beberapa saat lagi.',
    'auth/user-token-expired': 'Sesi berakhir. Silakan masuk lagi.',
    'auth/popup-closed-by-user': 'Jendela masuk Google ditutup.',
    'auth/network-request-failed': 'Tidak ada koneksi internet.',
    'auth/operation-not-allowed': 'Metode masuk ini belum diaktifkan di Firebase.',
    'permission-denied': 'Akses ditolak.',
    'unavailable': 'Server tidak dapat dihubungi. Periksa koneksi internet.',
  };
  return map[code] || (e && e.message) || 'Terjadi kesalahan.';
}
