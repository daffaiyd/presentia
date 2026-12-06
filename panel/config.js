// Konfigurasi Firebase untuk panel web (bukan rahasia: aksesnya dijaga oleh firestore.rules).
// Di localhost panel otomatis memakai emulator (firebase emulators:start).
export const EMULATOR = ['localhost', '127.0.0.1'].includes(location.hostname);

export const firebaseConfig = EMULATOR
  ? { apiKey: 'demo-key', authDomain: 'localhost', projectId: 'demo-presentia', appId: 'demo-app' }
  : {
      apiKey: 'AIzaSyBe3PGpBz0zZAxqLt7coACiSHrgF0sLjx0',
      authDomain: 'presentia-app-zpkqm.firebaseapp.com',
      projectId: 'presentia-app-zpkqm',
      storageBucket: 'presentia-app-zpkqm.firebasestorage.app',
      messagingSenderId: '183681052738',
      appId: '1:183681052738:web:b8bdc3734bf8483e2c3ddb',
    };

// Kunci Google Maps JavaScript API untuk peta & pencarian alamat di panel web.
// Aktifkan Maps JavaScript API (+ Places API / Geocoding API untuk pencarian alamat) di Google Cloud Console
// dan batasi kunci berdasarkan HTTP referrer (mis. admin.presentia.my.id/* dan localhost/*).
export const GOOGLE_MAPS_API_KEY = 'AIzaSyBRC0itp3ZLsHQ477WgZH4a6VMuuwd6NVw';
