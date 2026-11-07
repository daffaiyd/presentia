// Kinerja kehadiran di halaman Rekap: kartu metrik (dengan perubahan dari bulan lalu), peta panas
// karyawan × hari, tren harian, sebaran jam masuk, jam kerja per lokasi, dan daftar paling sering telat.
// Semua dihitung dari shift dan rekap yang sama dengan tabel di bawahnya (tabel = tampilan tabelnya).
import { esc, dateKey, fmtDate, fmtMinutes, fmtTime, isoWeekday, parseKey, toDate, DAYS_SHORT, MONTHS_SHORT } from '../lib/ui.js';
import { covers, daysOfMonth } from '../lib/attendance.js';

/** Status harian. Warna = status (Wash-Rule-Ink), selalu ditemani legenda, tooltip dan tabel. */
export const STATUS = {
  ontime: { label: 'Tepat waktu', cls: 's-ok' },
  late: { label: 'Telat', cls: 's-late' },
  leave: { label: 'Izin / sakit', cls: 's-leave' },
  absent: { label: 'Tidak hadir', cls: 's-absent' },
  off: { label: 'Libur', cls: 's-off' },
  none: { label: 'Belum berjalan', cls: 's-none' },
};
const LEGEND = ['ontime', 'late', 'leave', 'absent', 'off'];

const minutesOfDay = (d) => d.getHours() * 60 + d.getMinutes();
const hhmm = (m) => `${String(Math.floor(((m % 1440) + 1440) % 1440 / 60)).padStart(2, '0')}.${String(Math.round(((m % 60) + 60) % 60)).padStart(2, '0')}`;
const schedMin = (s) => { const [h, m] = (s || '07:30').split(':').map(Number); return h * 60 + m; };
const pct = (n) => `${Math.round(n * 100)}%`;
const hours = (min) => Math.round(min / 6) / 10; // satu desimal
const fmtHours = (min) => `${String(hours(min)).replace('.', ',')} jam`;

/** Status satu karyawan pada satu tanggal. */
function statusOf(emp, shift, key, approved, todayKey) {
  if (shift) return shift.lateMinutes > 0 ? 'late' : 'ontime';
  if (approved.some((r) => (r.type === 'izin' || r.type === 'sakit') && covers(r, key))) return 'leave';
  const workDays = emp.workDays && emp.workDays.length ? emp.workDays : [1, 2, 3, 4, 5, 6];
  if (!workDays.includes(isoWeekday(parseKey(key)))) return 'off';
  const start = emp.createdAt ? dateKey(toDate(emp.createdAt)) : '0000-00-00';
  if (key >= todayKey || key < start || emp.policy === 'none') return 'none';
  return 'absent';
}

/** Metrik satu bulan dari baris rekap ({emp, shifts, r}). */
export function metrics(rows) {
  let present = 0, absent = 0, shiftsN = 0, lateN = 0, inSum = 0, inN = 0, offSum = 0, workSum = 0, workN = 0, overtime = 0, noCheckout = 0;
  for (const { emp, shifts, r } of rows) {
    present += r.present; absent += r.absentDays; overtime += r.overtimeMinutes; noCheckout += r.noCheckout;
    for (const s of shifts) {
      shiftsN++;
      if (s.lateMinutes > 0) lateN++;
      if (s.masuk) {
        const t = minutesOfDay(toDate(s.masuk.time));
        inSum += t; inN++;
        let off = t - schedMin(emp.scheduleStart);
        if (off > 720) off -= 1440; if (off < -720) off += 1440; // shift malam
        offSum += off;
      }
      if (s.masuk && s.pulang) {
        const m = (toDate(s.pulang.time) - toDate(s.masuk.time)) / 60000;
        if (m > 0 && m < 24 * 60) { workSum += m; workN++; }
      }
    }
  }
  return {
    rate: present + absent ? present / (present + absent) : null,
    present, expected: present + absent,
    onTime: shiftsN ? (shiftsN - lateN) / shiftsN : null, shiftsN, lateN,
    avgIn: inN ? inSum / inN : null, avgOffset: inN ? offSum / inN : null,
    avgWork: workN ? workSum / workN : null, workN,
    overtime, noCheckout,
  };
}

const ARROW_UP = '<svg viewBox="0 0 12 12" width="10" height="10" aria-hidden="true"><path d="M6 2.5 10 7.5H2z" fill="currentColor"/></svg>';
const ARROW_DOWN = '<svg viewBox="0 0 12 12" width="10" height="10" aria-hidden="true"><path d="M6 9.5 2 4.5h8z" fill="currentColor"/></svg>';

/** Perubahan dari bulan lalu; warna mengikuti apakah naik itu baik. */
let vsLabel = 'bulan lalu';
function delta(cur, prev, { upGood = true, fmt, zero = 0.5 } = {}) {
  if (cur == null || prev == null) return `<span class="kpi-delta muted">Tanpa data ${esc(vsLabel)}</span>`;
  const d = cur - prev;
  if (Math.abs(d) < zero) return `<span class="kpi-delta muted">Sama vs ${esc(vsLabel)}</span>`;
  const good = upGood ? d > 0 : d < 0;
  return `<span class="kpi-delta ${good ? 'is-good' : 'is-bad'}">${d > 0 ? ARROW_UP : ARROW_DOWN}${esc(fmt(Math.abs(d)))} vs ${esc(vsLabel)}</span>`;
}

function tiles(m, p) {
  const t = [
    // Konteks hanya bila menambah sesuatu yang tidak terlihat dari angkanya.
    ['Tingkat kehadiran', m.rate == null ? '—' : pct(m.rate), m.expected ? `${m.present}/${m.expected} hari` : '',
      delta(m.rate == null ? null : m.rate * 100, p?.rate == null ? null : p.rate * 100, { fmt: (v) => `${Math.round(v)} poin` })],
    ['Tepat waktu', m.onTime == null ? '—' : pct(m.onTime), m.lateN ? `${m.lateN}× telat` : '',
      delta(m.onTime == null ? null : m.onTime * 100, p?.onTime == null ? null : p.onTime * 100, { fmt: (v) => `${Math.round(v)} poin` })],
    ['Rata-rata jam masuk', m.avgIn == null ? '—' : hhmm(m.avgIn),
      m.avgOffset == null || Math.round(m.avgOffset) === 0 ? '' : `${fmtMinutes(Math.abs(m.avgOffset))} ${m.avgOffset < 0 ? 'sebelum' : 'setelah'} jadwal`,
      delta(m.avgOffset, p?.avgOffset, { upGood: false, fmt: (v) => fmtMinutes(v), zero: 1 })],
    ['Rata-rata jam kerja', m.avgWork == null ? '—' : fmtHours(m.avgWork), '',
      delta(m.avgWork, p?.avgWork, { fmt: (v) => fmtMinutes(v), zero: 5 })],
    ['Lembur disetujui', m.overtime ? fmtHours(m.overtime) : '0 jam', '',
      delta(m.overtime, p?.overtime, { upGood: false, fmt: (v) => fmtMinutes(v), zero: 5 })],
    ['Tanpa absen pulang', String(m.noCheckout), '',
      delta(m.noCheckout, p?.noCheckout, { upGood: false, fmt: (v) => `${v} shift` })],
  ];
  return `<div class="kpis">${t.map(([label, value, ctx, d]) => `
    <div class="card kpi"><div class="kpi-label">${esc(label)}</div><div class="kpi-value">${esc(value)}</div>
      ${ctx ? `<div class="kpi-ctx">${esc(ctx)}</div>` : ''}${d}</div>`).join('')}</div>`;
}

const legend = (keys) => `<ul class="ins-legend">${keys.map((k) => `<li><span class="ins-key ${STATUS[k].cls}"></span>${esc(STATUS[k].label)}</li>`).join('')}</ul>`;

function heatmap(rows, days, cells, todayKey) {
  const head = days.map((d) => {
    const key = dateKey(d);
    return `<span class="hm-day${isoWeekday(d) === 7 ? ' is-sun' : ''}${key === todayKey ? ' is-today' : ''}" title="${esc(`${DAYS_SHORT[isoWeekday(d) - 1]}, ${fmtDate(d)}`)}">${d.getDate()}</span>`;
  }).join('');
  const body = rows.map(({ emp, r }) => {
    const row = cells.get(emp.id);
    const rate = r.present + r.absentDays ? Math.round((r.present / (r.present + r.absentDays)) * 100) : null;
    return `<button type="button" class="hm-name" data-emp="${esc(emp.id)}" title="Rincian harian ${esc(emp.name)}">${esc(emp.name)}</button>${
      row.map((c) => `<span class="hm-c ${STATUS[c.st].cls}${c.key === todayKey ? ' is-today' : ''}" data-emp="${esc(emp.id)}" data-key="${c.key}"></span>`).join('')
    }<span class="hm-rate num">${rate == null ? '—' : `${rate}%`}</span>`;
  }).join('');
  return `<div class="card ins-card ins-hm" style="view-transition-name: rk-hm">
    <div class="ins-head"><div><h3>Peta kehadiran</h3></div>${legend(LEGEND)}</div>
    <div class="hm-scroll"><div class="hm" style="--days:${days.length}">
      <span class="hm-corner tiny muted">Karyawan</span>${head}<span class="hm-rate-h tiny muted">Hadir</span>
      ${body}
    </div></div>
  </div>`;
}

function trend(days, cells, rows, todayKey) {
  const cols = days.map((d) => {
    const key = dateKey(d);
    const c = { ontime: 0, late: 0, leave: 0, absent: 0 };
    for (const { emp } of rows) { const st = cells.get(emp.id).find((x) => x.key === key)?.st; if (st in c) c[st]++; }
    return { d, key, c, total: c.ontime + c.late + c.leave + c.absent };
  });
  const max = Math.max(1, ...cols.map((x) => x.total));
  const ticks = [0, Math.ceil(max / 2), max];
  const order = ['ontime', 'late', 'leave', 'absent'];
  return `<div class="card ins-card" style="view-transition-name: rk-trend">
    <div class="ins-head"><div><h3>Kehadiran harian</h3></div>${legend(order)}</div>
    <div class="tr-plot">
      <div class="tr-y tiny muted">${ticks.slice().reverse().map((t) => `<span>${t}</span>`).join('')}</div>
      <div class="tr-area">
        <div class="tr-grid">${ticks.map(() => '<i></i>').join('')}</div>
        <div class="tr-cols">${cols.map((x) => `
          <div class="tr-col" data-key="${x.key}" data-tip="${esc(`${DAYS_SHORT[isoWeekday(x.d) - 1]}, ${fmtDate(x.d)}`)}|${x.c.ontime}|${x.c.late}|${x.c.leave}|${x.c.absent}">
            <div class="tr-stack" style="height:${(x.total / max) * 100}%">${order.filter((k) => x.c[k]).map((k) => `<span class="${STATUS[k].cls}" style="flex-grow:${x.c[k]}"></span>`).join('')}</div>
          </div>`).join('')}
        </div>
      </div>
      <div></div>
      <div class="tr-x tiny muted">${cols.map((x) => `<span>${x.d.getDate() === 1 || x.d.getDate() % 5 === 0 ? x.d.getDate() : ''}</span>`).join('')}</div>
    </div>
  </div>`;
}

function distribution(rows) {
  // Selisih jam masuk dari jadwal, per 5 menit, dari 30 menit sebelum sampai 60 menit sesudah.
  const LO = -30, HI = 60, STEP = 5;
  const bins = [];
  for (let b = LO; b < HI; b += STEP) bins.push({ from: b, to: b + STEP, n: 0 });
  let total = 0;
  for (const { emp, shifts } of rows) {
    for (const s of shifts) {
      if (!s.masuk) continue;
      let off = minutesOfDay(toDate(s.masuk.time)) - schedMin(emp.scheduleStart);
      if (off > 720) off -= 1440; if (off < -720) off += 1440;
      const i = Math.min(bins.length - 1, Math.max(0, Math.floor((off - LO) / STEP)));
      bins[i].n++; total++;
    }
  }
  const max = Math.max(1, ...bins.map((b) => b.n));
  const peak = bins.reduce((a, b) => (b.n > a.n ? b : a), bins[0]);
  const label = (b) => {
    const edge = b.from === LO ? `${Math.abs(LO)} mnt atau lebih awal` : b.to === HI ? `telat ${HI - STEP} mnt atau lebih` : b.to <= 0 ? `${Math.abs(b.to)}–${Math.abs(b.from)} mnt lebih awal` : `telat ${Math.max(0, b.from)}–${b.to} mnt`;
    return edge;
  };
  const zeroAt = ((0 - LO) / (HI - LO)) * 100;
  return `<div class="card ins-card" style="view-transition-name: rk-dist">
    <div class="ins-head"><div><h3>Sebaran jam masuk</h3><div class="tiny muted">Selisih dari jadwal masuk</div></div>${legend(['ontime', 'late'])}</div>
    ${total ? `<div class="ds-plot">
      <div class="ds-bars">${bins.map((b) => `<div class="ds-col" data-tip="${esc(label(b))}|${b.n}">
        ${b === peak && b.n ? `<span class="ds-peak tiny">${b.n}</span>` : ''}
        <span class="ds-bar ${b.from >= 0 ? 's-late' : 's-ok'}" style="height:${(b.n / max) * 100}%"></span></div>`).join('')}</div>
      <span class="ds-zero" style="left:${zeroAt}%"><span class="tiny">Jadwal</span></span>
      <div class="ds-x tiny muted"><span>−30 mnt</span><span style="left:${zeroAt}%">0</span><span style="left:${((30 - LO) / (HI - LO)) * 100}%">+30</span><span>+60 mnt</span></div>
    </div>` : '<div class="empty">Belum ada presensi.</div>'}
  </div>`;
}

function sites(rows, projects, project) {
  const mins = new Map();
  for (const { shifts } of rows) {
    for (const s of shifts) {
      for (const v of s.visits) {
        if (!v.end || (project && v.projectId !== project)) continue;
        const m = (toDate(v.end) - toDate(v.start)) / 60000;
        if (m <= 0 || m > 24 * 60) continue;
        const name = v.projectName || projects.find((p) => p.id === v.projectId)?.name || 'Lokasi bebas';
        mins.set(name, (mins.get(name) || 0) + m);
      }
    }
  }
  const list = [...mins.entries()].sort((a, b) => b[1] - a[1]);
  const max = Math.max(1, ...list.map((x) => x[1]));
  return `<div class="card ins-card" style="view-transition-name: rk-sites">
    <div class="ins-head"><div><h3>Jam kerja per lokasi</h3></div></div>
    ${list.length ? `<ul class="hb">${list.map(([name, m]) => `<li><span class="hb-label">${esc(name)}</span>
      <span class="hb-track"><span class="hb-bar s-ok" style="width:calc((100% - 110px) * ${(m / max).toFixed(4)})"></span><span class="hb-val num">${esc(String(Math.round(m / 60)))} jam</span></span></li>`).join('')}</ul>`
      : '<div class="empty">Belum ada shift selesai.</div>'}
  </div>`;
}

function lateness(rows) {
  const list = rows.filter(({ r }) => r.lateCount).sort((a, b) => b.r.lateMinutes - a.r.lateMinutes).slice(0, 5);
  const max = Math.max(1, ...list.map(({ r }) => r.lateMinutes));
  return `<div class="card ins-card" style="view-transition-name: rk-late">
    <div class="ins-head"><div><h3>Paling sering telat</h3></div></div>
    ${list.length ? `<ul class="hb">${list.map(({ emp, r }) => `<li>
      <button type="button" class="hb-label hb-link" data-emp="${esc(emp.id)}">${esc(emp.name)}</button>
      <span class="hb-track"><span class="hb-bar s-late" style="width:calc((100% - 110px) * ${(r.lateMinutes / max).toFixed(4)})"></span><span class="hb-val">${r.lateCount}× · ${esc(fmtMinutes(r.lateMinutes))}</span></span></li>`).join('')}</ul>`
      : '<div class="ins-clear"><svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="m8 12 3 3 5-6"/></svg>Tidak ada yang telat.</div>'}
  </div>`;
}

/** Menggambar semua kartu ke el. rows = [{emp, shifts, r}] bulan ini; prevRows = bulan lalu (atau null). */
export function renderInsights(el, { month, rows, prevRows, requests, projects, project, animate }) {
  const todayKey = dateKey(new Date());
  const days = daysOfMonth(month);
  const pm = parseKey(`${month}-01`); pm.setMonth(pm.getMonth() - 1);
  vsLabel = MONTHS_SHORT[pm.getMonth()];
  const cells = new Map(rows.map(({ emp, shifts }) => {
    const byDate = new Map(shifts.map((s) => [s.date, s]));
    const approved = requests.filter((r) => r.employeeId === emp.id && r.status === 'disetujui');
    return [emp.id, days.map((d) => { const key = dateKey(d); const s = byDate.get(key); return { key, s, st: statusOf(emp, s, key, approved, todayKey) }; })];
  }));
  const html = !rows.length ? '' : `
    <div style="view-transition-name: rk-kpis">${tiles(metrics(rows), prevRows && prevRows.some((x) => x.shifts.length) ? metrics(prevRows) : null)}</div>
    ${heatmap(rows, days, cells, todayKey)}
    <div class="ins-grid">${trend(days, cells, rows, todayKey)}${distribution(rows)}</div>
    <div class="ins-grid">${sites(rows, projects, project)}${lateness(rows)}</div>`;
  const paint = () => { el.innerHTML = html; el.classList.remove('is-loading'); };
  // Satu momen gerak: kartu berpindah mulus saat bulan atau lokasi diganti (View Transitions bila tersedia).
  if (animate && document.startViewTransition && !matchMedia('(prefers-reduced-motion: reduce)').matches) document.startViewTransition(paint);
  else paint();
  el._cells = cells;
}

/** Tooltip bersama untuk peta panas dan grafik; dipasang sekali per wadah. */
export function bindTooltip(el, employeeById) {
  // Satu elemen tooltip untuk seluruh panel; dipakai ulang setiap kali halaman Rekap dibuka.
  let tip = document.querySelector('.ins-tip');
  if (!tip) {
    tip = document.createElement('div');
    tip.className = 'ins-tip';
    tip.setAttribute('role', 'tooltip');
    document.body.appendChild(tip);
    addEventListener('hashchange', () => { tip.hidden = true; });
  }
  tip.hidden = true;
  const show = (target, html) => {
    tip.innerHTML = html;
    tip.hidden = false;
    const r = target.getBoundingClientRect();
    const w = tip.offsetWidth, h = tip.offsetHeight;
    let x = r.left + r.width / 2 - w / 2;
    x = Math.max(8, Math.min(innerWidth - w - 8, x));
    const y = r.top - h - 8 < 8 ? r.bottom + 8 : r.top - h - 8;
    tip.style.transform = `translate(${Math.round(x)}px, ${Math.round(y)}px)`;
  };
  const row = (cls, label, value) => `<div class="tip-row"><span class="ins-key ${cls}"></span><span>${esc(label)}</span><b class="num">${esc(String(value))}</b></div>`;
  el.addEventListener('mouseover', (e) => {
    const c = e.target.closest('.hm-c');
    if (c) {
      const emp = employeeById(c.dataset.emp);
      const cell = el._cells?.get(c.dataset.emp)?.find((x) => x.key === c.dataset.key);
      if (!emp || !cell) return;
      const d = parseKey(cell.key);
      const s = cell.s;
      const lines = [];
      if (s?.masuk) lines.push(`Masuk ${fmtTime(toDate(s.masuk.time))}${s.lateMinutes ? ` · telat ${fmtMinutes(s.lateMinutes)}` : ''}`);
      if (s) lines.push(s.pulang ? `Pulang ${fmtTime(toDate(s.pulang.time))}` : 'Belum absen pulang');
      if (s?.visits?.length) lines.push(s.visits.map((v) => v.projectName || 'Lokasi bebas').join(' → '));
      return show(c, `<div class="tip-title">${esc(emp.name)}</div><div class="tip-sub">${esc(`${DAYS_SHORT[isoWeekday(d) - 1]}, ${fmtDate(d)}`)}</div>
        <div class="tip-row"><span class="ins-key ${STATUS[cell.st].cls}"></span><span>${esc(STATUS[cell.st].label)}</span></div>${lines.map((l) => `<div class="tip-line">${esc(l)}</div>`).join('')}`);
    }
    const t = e.target.closest('[data-tip]');
    if (t) {
      const [title, ...vals] = t.dataset.tip.split('|');
      if (t.classList.contains('ds-col')) return show(t, `<div class="tip-title">${esc(title)}</div><div class="tip-line">${esc(vals[0])} kali masuk</div>`);
      return show(t, `<div class="tip-title">${esc(title)}</div>${row('s-ok', 'Tepat waktu', vals[0])}${row('s-late', 'Telat', vals[1])}${row('s-leave', 'Izin / sakit', vals[2])}${row('s-absent', 'Tidak hadir', vals[3])}`);
    }
    tip.hidden = true;
  });
  el.addEventListener('mouseleave', () => { tip.hidden = true; });
  el.addEventListener('scroll', () => { tip.hidden = true; }, { passive: true, capture: true });
  addEventListener('scroll', () => { tip.hidden = true; }, { passive: true });
}
