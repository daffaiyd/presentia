// Pemuat Google Maps JavaScript API, saran otomatis (Autocomplete) dan pencarian alamat untuk panel web.
import { GOOGLE_MAPS_API_KEY } from '../config.js';
import { isDarkTheme } from './theme.js';
import { esc } from './ui.js';

const DARK_MAP_STYLES = [
  { elementType: 'geometry', stylers: [{ color: '#162120' }] },
  { elementType: 'labels.text.stroke', stylers: [{ color: '#0F1615' }] },
  { elementType: 'labels.text.fill', stylers: [{ color: '#8FA39E' }] },
  { featureType: 'road', elementType: 'geometry', stylers: [{ color: '#243432' }] },
  { featureType: 'road.highway', elementType: 'geometry', stylers: [{ color: '#2C423F' }] },
  { featureType: 'water', elementType: 'geometry', stylers: [{ color: '#0D1D24' }] },
  { featureType: 'poi.park', elementType: 'geometry', stylers: [{ color: '#152A26' }] },
  { featureType: 'transit', elementType: 'geometry', stylers: [{ color: '#1D2D2B' }] },
];

export function mapThemeStyles(dark = isDarkTheme()) {
  return dark ? DARK_MAP_STYLES : [];
}

let loader = null;

export function loadGoogleMaps() {
  if (window.google && window.google.maps) return Promise.resolve(window.google.maps);
  if (loader) return loader;
  const key = (GOOGLE_MAPS_API_KEY || '').trim();
  if (!key) {
    return Promise.reject(new Error('Kunci Google Maps belum diisi di panel/config.js (GOOGLE_MAPS_API_KEY).'));
  }
  loader = new Promise((resolve, reject) => {
    const cb = '__presentiaGmapsReady';
    window[cb] = () => {
      delete window[cb];
      resolve(window.google.maps);
    };
    const prevAuthFail = window.gm_authFailure;
    window.gm_authFailure = () => {
      if (prevAuthFail) prevAuthFail();
      loader = null;
      reject(new Error('Kunci Google Maps ditolak. Periksa API key, billing, dan pembatasan referrer di Google Cloud Console.'));
    };
    const s = document.createElement('script');
    s.src = `https://maps.googleapis.com/maps/api/js?key=${encodeURIComponent(key)}&language=id&region=ID&libraries=places&callback=${cb}`;
    s.async = true;
    s.defer = true;
    s.onerror = () => {
      delete window[cb];
      loader = null;
      reject(new Error('Gagal memuat Google Maps. Periksa koneksi internet.'));
    };
    document.head.appendChild(s);
  });
  return loader;
}

export function showMapError(el, message) {
  if (!el) return;
  el.innerHTML = `<div class="small muted" style="height:100%;display:flex;align-items:center;justify-content:center;padding:16px;text-align:center">${esc(message)}</div>`;
}

// Sesi saran otomatis Places API (New) dengan AutocompleteSessionToken agar satu sesi ketik
// dan pemilihan tempat dihitung sebagai satu sesi penagihan Google Maps.
export function createPlaceSession() {
  let token = null;

  async function placesLib() {
    const gmaps = await loadGoogleMaps();
    return gmaps.importLibrary ? await gmaps.importLibrary('places') : gmaps.places;
  }

  return {
    reset() {
      token = null;
    },

    async suggest(input) {
      const lib = await placesLib();
      const AutocompleteSuggestion = lib?.AutocompleteSuggestion;
      const AutocompleteSessionToken = lib?.AutocompleteSessionToken;
      if (!AutocompleteSuggestion?.fetchAutocompleteSuggestions) return [];
      if (!token && AutocompleteSessionToken) token = new AutocompleteSessionToken();
      const req = {
        input,
        includedRegionCodes: ['id'],
        language: 'id',
        region: 'id',
      };
      if (token) req.sessionToken = token;
      const { suggestions } = await AutocompleteSuggestion.fetchAutocompleteSuggestions(req);
      return (suggestions || [])
        .map((s) => s.placePrediction)
        .filter(Boolean)
        .slice(0, 5)
        .map((p) => {
          const main = p.mainText?.text || p.text?.text || '';
          const secondary = p.secondaryText?.text || '';
          return { main, secondary, prediction: p };
        });
    },

    async resolve(item) {
      if (!item?.prediction) return item;
      const place = item.prediction.toPlace();
      await place.fetchFields({ fields: ['displayName', 'formattedAddress', 'location'] });
      token = null; // akhiri sesi autocomplete sesudah tempat dipilih
      if (!place.location) throw new Error('Koordinat lokasi tidak ditemukan.');
      const name = place.displayName || item.main || '';
      const address = place.formattedAddress || [item.main, item.secondary].filter(Boolean).join(', ');
      return {
        name,
        address,
        lat: place.location.lat(),
        lng: place.location.lng(),
      };
    },
  };
}

// Mencari tempat / alamat di Indonesia memakai Places API (New), dengan cadangan Geocoder.
export async function searchPlaces(map, query) {
  const gmaps = window.google?.maps;
  if (!gmaps) throw new Error('Peta belum siap.');

  // 1. Places API (New): Place.searchByText
  try {
    const placesLib = gmaps.importLibrary ? await gmaps.importLibrary('places') : gmaps.places;
    const Place = placesLib?.Place;
    if (Place?.searchByText) {
      const { places } = await Place.searchByText({
        textQuery: query,
        fields: ['displayName', 'formattedAddress', 'location'],
        region: 'ID',
        maxResultCount: 5,
      });
      if (places?.length) {
        return places.filter((p) => p.location).map((p) => {
          const main = p.displayName || p.formattedAddress || '';
          const address = p.formattedAddress || main;
          const secondary = address !== main ? address : '';
          return { main, secondary, name: main, address, lat: p.location.lat(), lng: p.location.lng() };
        });
      }
      return [];
    }
  } catch {
    // Lanjut ke Geocoder bila Places API (New) belum aktif.
  }

  // 2. Cadangan: Geocoding API
  return new Promise((resolve, reject) => {
    const geocoder = new gmaps.Geocoder();
    geocoder.geocode({ address: query, componentRestrictions: { country: 'ID' } }, (results, status) => {
      if (status === 'OK' && results?.length) {
        resolve(
          results.slice(0, 5).map((r) => ({
            main: r.formatted_address,
            secondary: '',
            name: r.formatted_address,
            address: r.formatted_address,
            lat: r.geometry.location.lat(),
            lng: r.geometry.location.lng(),
          })),
        );
      } else if (status === 'ZERO_RESULTS') {
        resolve([]);
      } else {
        reject(new Error('Pencarian alamat gagal. Pastikan Places API (New) atau Geocoding API dan billing aktif di Google Cloud Console.'));
      }
    });
  });
}
