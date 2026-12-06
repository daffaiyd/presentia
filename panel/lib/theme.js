// Manajemen tema panel web: default mengikuti sistem (prefers-color-scheme),
// dapat diubah ke Terang atau Gelap dan disimpan di localStorage.
const KEY = 'presentia.theme';
const MODES = ['system', 'light', 'dark'];
const mq = window.matchMedia('(prefers-color-scheme: dark)');
const listeners = new Set();

export function getThemeMode() {
  try {
    const v = localStorage.getItem(KEY);
    if (MODES.includes(v)) return v;
  } catch {}
  return 'system';
}

export function resolveDark(mode = getThemeMode()) {
  if (mode === 'dark') return true;
  if (mode === 'light') return false;
  return mq.matches;
}

export function isDarkTheme() {
  return resolveDark();
}

function apply(mode) {
  const dark = resolveDark(mode);
  const root = document.documentElement;
  root.dataset.theme = mode;
  root.dataset.resolvedTheme = dark ? 'dark' : 'light';
  root.style.colorScheme = dark ? 'dark' : 'light';
  listeners.forEach((fn) => { try { fn(dark, mode); } catch {} });
}

export function setThemeMode(mode) {
  const next = MODES.includes(mode) ? mode : 'system';
  try {
    if (next === 'system') localStorage.removeItem(KEY);
    else localStorage.setItem(KEY, next);
  } catch {}
  apply(next);
}

export function onThemeChange(fn) {
  listeners.add(fn);
  return () => listeners.delete(fn);
}

export function initTheme() {
  apply(getThemeMode());
}

mq.addEventListener('change', () => {
  if (getThemeMode() === 'system') apply('system');
});

export function renderThemeSwitch(id = 'themeSwitch') {
  const cur = getThemeMode();
  const opts = [
    ['system', 'Sistem', '<circle cx="12" cy="12" r="9"/><path d="M12 3v18a9 9 0 0 0 0-18Z" fill="currentColor" stroke="none"/>'],
    ['light', 'Terang', '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M4.93 19.07l1.41-1.41M17.66 6.34l1.41-1.41"/>'],
    ['dark', 'Gelap', '<path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8Z"/>'],
  ];
  return `<div class="theme-switch" id="${id}" role="group" aria-label="Tema tampilan">${opts.map(([m, label, svg]) =>
    `<button type="button" data-theme-opt="${m}" class="${cur === m ? 'active' : ''}" aria-pressed="${cur === m}" title="Tema ${label}"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">${svg}</svg><span>${label}</span></button>`).join('')}</div>`;
}

export function bindThemeSwitch(container) {
  if (!container) return;
  const sync = () => {
    const cur = getThemeMode();
    container.querySelectorAll('[data-theme-opt]').forEach((b) => {
      const on = b.dataset.themeOpt === cur;
      b.classList.toggle('active', on);
      b.setAttribute('aria-pressed', String(on));
    });
  };
  container.onclick = (e) => {
    const b = e.target.closest('[data-theme-opt]');
    if (b) setThemeMode(b.dataset.themeOpt);
  };
  sync();
  return onThemeChange(() => { if (container.isConnected) sync(); });
}
