// Contoh satu hari kerja di layar ponsel dan pilihan tangkapan layar panel.
(() => {
  const CARTO_KEY = 'cb1_4x10_1_82f16f8f8fc1adac18ed0aba';
  const TILE_URL = `https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png?key=${CARTO_KEY}`;
  const TILE_ATTRIBUTION = '&copy; OpenStreetMap contributors &copy; CARTO';

  const SITES = {
    gudang: { name: 'Proyek Kalasan', at: [-7.7655, 110.475], radius: 120 },
    prambanan: { name: 'Proyek Prambanan', at: [-7.7585, 110.4815], radius: 150 },
  };
  const AT_GUDANG = [-7.76525, 110.47522];
  const AT_PRAMBANAN = [-7.75865, 110.48135];

  const STEPS = [
    { site: 'gudang', pos: AT_GUDANG, dist: '38 m dari titik', badge: 'Sedang bekerja', out: '—', where: 'Proyek Kalasan sejak 07.12', btn: 'Absen Pulang', note: false, done: false },
    { site: 'prambanan', pos: AT_PRAMBANAN, dist: '22 m dari titik', badge: 'Sedang bekerja', out: '—', where: 'Proyek Prambanan sejak 11.40 · 2 lokasi hari ini', btn: 'Absen Pulang', note: true, done: false },
    { site: 'prambanan', pos: AT_PRAMBANAN, dist: '31 m dari titik', badge: 'Selesai', out: '17.04', where: '9 j 52 mnt di dua lokasi', btn: 'Presensi selesai', note: false, done: true },
  ];

  const $ = (id) => document.getElementById(id);
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const hasMap = typeof L !== 'undefined';

  const baseMap = (el) => {
    const map = L.map(el, {
      zoomControl: false, dragging: false, scrollWheelZoom: false, doubleClickZoom: false, touchZoom: false,
      boxZoom: false, keyboard: false, zoomSnap: 0, fadeAnimation: false,
    });
    map.attributionControl.setPrefix(false);
    map.setView(SITES.gudang.at, 15);
    L.tileLayer(TILE_URL, { attribution: TILE_ATTRIBUTION, maxZoom: 19 }).addTo(map);
    return map;
  };
  const mark = (at, html, z = 0) => L.marker(at, { interactive: false, keyboard: false, zIndexOffset: z, icon: L.divIcon({ className: '', iconSize: [0, 0], html }) });
  const fence = (s) => L.circle(s.at, { radius: s.radius, color: '#0E6B63', weight: 1.5, fillColor: '#0E6B63', fillOpacity: 0.16, interactive: false });

  // Peta kecil di layar ponsel
  let phoneMap = null;
  let phoneDot = null;
  if (hasMap) {
    phoneMap = baseMap('pMap');
    for (const s of Object.values(SITES)) {
      fence(s).addTo(phoneMap);
      mark(s.at, '<span class="site-tile sm" style="display:block"></span>').addTo(phoneMap);
    }
    phoneDot = mark(AT_GUDANG, '<div class="dot"></div>', 1000).addTo(phoneMap);
    phoneMap.setView(SITES.gudang.at, 15.6, { animate: false });
  }

  // Satu hari di ponsel: Masuk, Pindah, Pulang berganti sendiri selama ponsel terlihat.
  let current = 0;
  const show = (i) => {
    current = i;
    const s = STEPS[i];
    $('pSite').textContent = SITES[s.site].name;
    $('pDist').textContent = s.dist;
    $('pBadge').textContent = s.badge;
    $('pOut').textContent = s.out;
    $('pWhere').textContent = s.where;
    $('pBtn').textContent = s.btn;
    $('pBtn').classList.toggle('done', s.done);
    $('pNote').hidden = !s.note;
    $('pTiles').hidden = s.note;
    if (!reduced) {
      for (const id of ['pSite', 'pDist', 'pBadge', 'pOut', 'pWhere', 'pBtn', 'pNote', 'pTiles']) {
        $(id).animate([{ opacity: 0.15, transform: 'translateY(3px)' }, { opacity: 1, transform: 'none' }], { duration: 360, easing: 'cubic-bezier(.16, 1, .3, 1)' });
      }
    }
    if (phoneMap) {
      phoneDot.setLatLng(s.pos);
      phoneMap.setView(SITES[s.site].at, 15.6, { animate: !reduced, duration: 0.8 });
    }
  };
  let phoneVisible = true;
  if ('IntersectionObserver' in window) new IntersectionObserver(([e]) => { phoneVisible = e.isIntersecting; }).observe(document.querySelector('.phone'));
  // Sebelum tiap langkah ponsel membuka layar Scan Wajah: kedip, gerakan kepala, bingkai berubah hijau, lalu
  // Beranda menampilkan hasilnya. Jendela kamera tetap gelap tanpa gambar orang, sama seperti di aplikasi.
  const ACTIONS = ['Absen Masuk', 'Pindah ke Proyek Prambanan', 'Absen Pulang'];
  const scan = $('pScan');
  const chip = $('scChip');
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const whenVisible = async () => { while (document.hidden || !phoneVisible) await wait(400); };
  const setChip = (text) => {
    chip.textContent = text;
    chip.animate([{ opacity: 0, transform: 'translate(-50%, 4px)' }, { opacity: 1, transform: 'translate(-50%, 0)' }], { duration: 240, easing: 'ease-out' });
  };
  const scanTo = async (i) => {
    const s = STEPS[i];
    const btn = $('pBtn');
    btn.classList.remove('done');
    btn.textContent = ACTIONS[i];
    btn.animate([{ opacity: 0.2 }, { opacity: 1 }], { duration: 300, easing: 'ease-out' });
    await wait(700);
    btn.animate([{ transform: 'none' }, { transform: 'scale(.96)' }, { transform: 'none' }], { duration: 220, easing: 'ease-in-out' });
    await wait(200);
    $('scSub').textContent = `${ACTIONS[i]} · 7 Nov`;
    $('scRadius').textContent = `Dalam radius · ${s.dist.replace(' dari titik', '')}`;
    $('scSite').textContent = `${SITES[s.site].name} · Radius ${SITES[s.site].radius} m`;
    scan.classList.remove('ok');
    chip.textContent = 'Lihat lurus ke kamera';
    scan.hidden = false;
    await scan.animate([{ transform: 'translateY(100%)' }, { transform: 'none' }], { duration: 340, easing: 'cubic-bezier(.16, 1, .3, 1)' }).finished;
    await wait(500);
    setChip('Kedipkan mata perlahan');
    await wait(950);
    setChip('Tolehkan kepala perlahan');
    await wait(950);
    scan.classList.add('ok');
    setChip('Wajah cocok');
    await wait(800);
    show(i);
    await scan.animate([{ transform: 'none' }, { transform: 'translateY(100%)' }], { duration: 260, easing: 'cubic-bezier(.4, 0, 1, 1)' }).finished;
    scan.hidden = true;
  };
  if (!reduced) {
    (async () => {
      await wait(2400);
      for (;;) {
        await whenVisible();
        await scanTo((current + 1) % STEPS.length);
        await wait(3400);
      }
    })();
  }

  // Tangkapan layar panel
  const SHOT_TEXT = {
    ringkasan: 'Panel web menampilkan siapa yang sudah hadir di lokasi mana, dan apa yang perlu ditindak hari ini.',
    pengajuan: 'Izin, sakit, lembur dan Absen Darurat ada dalam satu daftar. Atasan memutuskan di aplikasi, admin di panel.',
    rekap: 'Kehadiran sebulan per karyawan tersusun dari absen harian dan siap diunduh ke Excel.',
  };
  const shots = [...document.querySelectorAll('[data-shot]')];
  shots.forEach((btn) => {
    btn.onclick = () => {
      shots.forEach((b) => b.setAttribute('aria-pressed', String(b === btn)));
      document.querySelectorAll('[data-shot-img]').forEach((img) => { img.hidden = img.dataset.shotImg !== btn.dataset.shot; });
      $('shotText').textContent = SHOT_TEXT[btn.dataset.shot];
    };
  });

  // "Cara mulai pakai Presentia": kartu membuka ke bawah dari tautannya, langkah-langkahnya menyusul satu per satu.
  // Tanpa JavaScript atau dengan gerak dikurangi, <details> tetap bekerja seperti biasa.
  const howto = $('mulai');
  const summary = howto.querySelector('summary');
  const steps = [...howto.querySelectorAll('li')];
  const EASE = 'cubic-bezier(.16, 1, .3, 1)';
  let sizeAnim = null;
  const setHowto = (open) => {
    if (reduced) { howto.open = open; return; }
    if (open === howto.open && !howto.classList.contains('is-closing')) return;
    const from = howto.offsetHeight;
    sizeAnim?.cancel();
    howto.classList.add('is-moving');
    howto.classList.toggle('is-closing', !open);
    if (open) howto.open = true;
    const to = open ? howto.scrollHeight : summary.offsetHeight;
    sizeAnim = howto.animate([{ height: `${from}px` }, { height: `${to}px` }], { duration: open ? 340 : 200, easing: open ? EASE : 'cubic-bezier(.4, 0, 1, 1)' });
    if (open) {
      steps.forEach((li, i) => li.animate([{ opacity: 0, transform: 'translateY(-4px)' }, { opacity: 1, transform: 'none' }], { duration: 260, delay: 80 + (i % 3) * 40 + Math.floor(i / 3) * 20, easing: EASE, fill: 'backwards' }));
    }
    sizeAnim.onfinish = () => {
      howto.classList.remove('is-moving', 'is-closing');
      if (!open) howto.open = false;
      sizeAnim = null;
    };
  };
  summary.addEventListener('click', (e) => {
    e.preventDefault();
    setHowto(!howto.open || howto.classList.contains('is-closing') ? true : false);
  });
  // Tautan "Mulai" membuka langkah-langkah di hero.
  const openFromHash = () => { if (location.hash === '#mulai') setHowto(true); };
  addEventListener('hashchange', openFromHash);
  openFromHash();
  document.querySelectorAll('a[href="#mulai"]').forEach((a) => a.addEventListener('click', () => setHowto(true)));
})();