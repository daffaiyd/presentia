// Logika presensi bersama panel: menyusun shift dari kejadian, dan rekap bulanan.
// Harus sejalan dengan lib/models/attendance.dart di aplikasi (lateMinutes dkk. dihitung di aplikasi).
import { toDate, dateKey, parseKey, isoWeekday } from './ui.js';

// Kejadian satu karyawan + satu tanggal shift -> ringkasan shift.
export function buildShift(events) {
  const evs = [...events].sort((a, b) => toDate(a.time) - toDate(b.time));
  const masuk = evs.find((e) => e.kind === 'masuk') || null;
  const pulang = [...evs].reverse().find((e) => e.kind === 'pulang') || null;
  const visits = [];
  for (const e of evs) {
    const open = visits.length && !visits[visits.length - 1].end ? visits[visits.length - 1] : null;
    // "masuk" kedua di lokasi yang sama (mis. kirim ulang) diabaikan; di lokasi lain dianggap pindah.
    if (e.kind === 'masuk' && open && open.projectId === e.projectId) continue;
    if (open) open.end = toDate(e.time);
    if (e.kind === 'masuk' || e.kind === 'pindah') {
      visits.push({ projectId: e.projectId, projectName: e.projectName || '', start: toDate(e.time), end: null, source: e.source });
    }
  }
  return {
    date: (masuk || evs[0]).date,
    events: evs,
    masuk,
    pulang,
    visits,
    lateMinutes: masuk ? masuk.lateMinutes || 0 : 0,
    earlyMinutes: pulang ? pulang.earlyMinutes || 0 : 0,
    overtimeMinutes: pulang ? pulang.overtimeMinutes || 0 : 0,
    sources: [...new Set(evs.map((e) => e.source))],
  };
}

// Kelompokkan kejadian per karyawan per tanggal shift.
export function shiftsByEmployee(events) {
  const map = new Map();
  for (const e of events) {
    if (!map.has(e.employeeId)) map.set(e.employeeId, new Map());
    const byDate = map.get(e.employeeId);
    if (!byDate.has(e.date)) byDate.set(e.date, []);
    byDate.get(e.date).push(e);
  }
  const out = new Map();
  for (const [eid, byDate] of map) {
    out.set(eid, [...byDate.values()].map(buildShift).sort((a, b) => a.date.localeCompare(b.date)));
  }
  return out;
}

// Apakah pengajuan izin/sakit yang disetujui mencakup tanggal (kunci yyyy-MM-dd).
export const covers = (r, key) => r.startDate && r.endDate && r.startDate <= key && key <= r.endDate;

// Tanggal-tanggal dalam bulan (kunci yyyy-MM).
export function daysOfMonth(month) {
  const first = parseKey(`${month}-01`);
  const out = [];
  for (let d = new Date(first); d.getMonth() === first.getMonth(); d.setDate(d.getDate() + 1)) out.push(new Date(d));
  return out;
}

// Rekap satu karyawan untuk satu bulan.
export function recapEmployee(emp, shifts, requests, month, today = new Date()) {
  const mine = requests.filter((r) => r.employeeId === emp.id && r.status === 'disetujui');
  const workDays = emp.workDays && emp.workDays.length ? emp.workDays : [1, 2, 3, 4, 5, 6];
  const todayKey = dateKey(today);
  const startKey = emp.createdAt ? dateKey(toDate(emp.createdAt)) : '0000-00-00';
  const shiftDates = new Set(shifts.map((s) => s.date));

  let izinDays = 0, sakitDays = 0, absentDays = 0;
  const absentList = [];
  for (const d of daysOfMonth(month)) {
    const key = dateKey(d);
    if (!workDays.includes(isoWeekday(d))) continue;
    const izin = mine.some((r) => r.type === 'izin' && covers(r, key));
    const sakit = mine.some((r) => r.type === 'sakit' && covers(r, key));
    if (izin) izinDays++;
    if (sakit) sakitDays++;
    // Tidak hadir: hari kerja yang sudah lewat, tanpa presensi dan tanpa izin/sakit.
    if (emp.policy !== 'none' && key < todayKey && key >= startKey && !shiftDates.has(key) && !izin && !sakit) {
      absentDays++;
      absentList.push(key);
    }
  }
  const late = shifts.filter((s) => s.lateMinutes > 0);
  const early = shifts.filter((s) => s.pulang && s.earlyMinutes > 0);
  const overtime = mine.filter((r) => r.type === 'lembur' && (r.date || '').startsWith(month));
  const darurat = mine.filter((r) => r.type === 'darurat' && r.eventDate && r.eventDate.startsWith(month));
  return {
    present: shifts.length,
    lateCount: late.length,
    lateMinutes: late.reduce((a, s) => a + s.lateMinutes, 0),
    earlyCount: early.length,
    earlyMinutes: early.reduce((a, s) => a + s.earlyMinutes, 0),
    overtimeMinutes: overtime.reduce((a, r) => a + (r.overtimeMinutes || 0), 0),
    izinDays,
    sakitDays,
    daruratCount: darurat.length,
    absentDays,
    absentList,
    noCheckout: shifts.filter((s) => !s.pulang && s.date < todayKey).length,
  };
}

// Status karyawan hari ini dari kejadian hari ini (tanggal shift = hari ini).
export function todayStatus(shift) {
  if (!shift) return { label: 'Belum hadir', tone: 'plain' };
  if (shift.pulang) return { label: `Pulang ${fmt(shift.pulang.time)}`, tone: 'plain' };
  const v = shift.visits[shift.visits.length - 1];
  return { label: `Di ${v ? v.projectName : 'lokasi'} sejak ${fmt(v ? v.start : shift.masuk.time)}`, tone: 'ok' };
}
const fmt = (t) => { const d = toDate(t); return `${String(d.getHours()).padStart(2, '0')}.${String(d.getMinutes()).padStart(2, '0')}`; };

export const REQUEST_LABEL = { izin: 'Izin', sakit: 'Sakit', darurat: 'Absen Darurat', lembur: 'Lembur' };
export const CATEGORY_LABEL = { keluarga: 'Keluarga', tugas_luar: 'Tugas Luar', lainnya: 'Lainnya' };
export const STATUS_LABEL = { menunggu: 'Menunggu', disetujui: 'Disetujui', ditolak: 'Ditolak', dibatalkan: 'Dibatalkan' };
export const POLICY_LABEL = { onsite: 'Di lokasi', flexible: 'Fleksibel', none: 'Tidak wajib' };
export const KIND_LABEL = { masuk: 'Masuk', pindah: 'Pindah lokasi', pulang: 'Pulang' };

// Jumlah hari kalender sebuah pengajuan izin/sakit.
export function requestDays(r) {
  if (!r.startDate || !r.endDate) return 1;
  return Math.round((parseKey(r.endDate) - parseKey(r.startDate)) / 86400000) + 1;
}
