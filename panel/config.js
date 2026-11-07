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

// Ubin peta yang sama dengan aplikasi (lib/widgets/project_map.dart).
export const CARTO_KEY = 'cb1_4x10_1_82f16f8f8fc1adac18ed0aba';
export const TILE_URL = `https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png?key=${CARTO_KEY}`;
export const TILE_ATTRIBUTION = '&copy; OpenStreetMap contributors &copy; CARTO';
