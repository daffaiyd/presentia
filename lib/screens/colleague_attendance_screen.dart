import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/repository.dart';
import '../data/session.dart';
import '../models/models.dart';
import '../services/face_vault.dart';
import '../widgets/common.dart';
import 'face_scan_screen.dart';
import 'security_questions_screen.dart';

/// Presensi Rekan: karyawan lain di perusahaan yang sama dapat melakukan presensi
/// lewat HP rekan tanpa keluar/masuk akun.
///
/// Alur:
/// 1. Masukkan email atau nomor karyawan rekan.
/// 2. Jawab 1 dari 10 pertanyaan keamanan (bukan 3 pertanyaan pilihan saja).
/// 3. Liveness + scan wajah memakai template terenkripsi rekan (hanya di memori, tidak disimpan).
class ColleagueAttendanceScreen extends StatefulWidget {
  const ColleagueAttendanceScreen({super.key});

  @override
  State<ColleagueAttendanceScreen> createState() => _ColleagueAttendanceScreenState();
}

class _ColleagueAttendanceScreenState extends State<ColleagueAttendanceScreen> {
  final _identifier = TextEditingController();
  final _answer = TextEditingController();

  FaceVault? _colleague;
  String? _questionId;
  String? _error;
  bool _busy = false;
  int _failures = 0;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _identifier.dispose();
    _answer.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = 30);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        t.cancel();
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _lookup() async {
    FocusScope.of(context).unfocus();
    final q = _identifier.text.trim();
    if (q.isEmpty) {
      setState(() => _error = 'Masukkan email atau nomor karyawan rekan.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final v = await context.read<Session>().findColleagueVault(q);
      if (!mounted) return;
      if (v == null) {
        setState(() => _error = 'Rekan tidak ditemukan atau belum mendaftarkan wajah & pertanyaan keamanan.');
        return;
      }
      if (v.policy == 'none') {
        setState(() => _error = 'Presensi tidak diwajibkan untuk ${v.name}.');
        return;
      }
      setState(() {
        _colleague = v;
        _questionId = null;
        _answer.clear();
        _failures = 0;
      });
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Gagal mencari data rekan. Periksa koneksi internet.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickQuestion() async {
    final chosen = await showQuestionPicker(context, selectedId: _questionId);
    if (chosen != null && mounted) {
      setState(() {
        _questionId = chosen;
        _error = null;
      });
    }
  }

  Future<void> _verifyAndScan() async {
    FocusScope.of(context).unfocus();
    if (_cooldownSeconds > 0 || _busy || _colleague == null) return;
    if (_questionId == null) {
      setState(() => _error = 'Pilih salah satu pertanyaan keamanan.');
      return;
    }
    if (normalizeSecurityAnswer(_answer.text).isEmpty) {
      setState(() => _error = 'Masukkan jawaban pertanyaan keamanan.');
      return;
    }

    final s = context.read<Session>();
    final col = _colleague!;
    final action = s.nextActionForColleague(col);
    if (action == null) {
      setState(() => _error = 'Anda berada di luar radius lokasi kerja ${col.name}. Mendekatlah ke lokasi kerja rekan.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final unlocked = await FaceVaultCrypto.unlock(col, _questionId!, _answer.text);
      if (!mounted) return;
      if (unlocked == null) {
        _failures++;
        if (_failures >= 5) {
          _failures = 0;
          _startCooldown();
        }
        setState(() => _error = 'Pertanyaan atau jawaban tidak cocok.');
        return;
      }
      // Bersihkan input jawaban dari memori sebelum pindah ke layar pemindaian.
      _answer.clear();
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => FaceScanScreen(
            action: action,
            colleagueVault: col,
            colleagueUnlocked: unlocked,
          ),
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'Gagal membuka verifikasi rekan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final s = context.watch<Session>();
    final col = _colleague;
    final action = col == null ? null : s.nextActionForColleague(col);
    final sites = col == null ? const <Project>[] : s.projectsForIds(col.projectIds);

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(
            title: 'Presensi Rekan',
            subtitle: s.company?.name ?? 'Satu perusahaan tanpa keluar akun',
            back: true,
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 20), children: [
              if (col == null) ...[
                Text('Cari rekan satu perusahaan', style: T.h2),
                const SizedBox(height: 6),
                Text(
                  'Rekan dapat melakukan presensi dari HP ini dengan verifikasi pertanyaan keamanan dan pemindaian wajah, tanpa perlu masuk akun.',
                  style: T.bodyMuted,
                ),
                const SizedBox(height: 16),
                Text('Email atau Nomor Karyawan rekan', style: T.label),
                const SizedBox(height: 6),
                TextField(
                  controller: _identifier,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _lookup(),
                  style: T.body,
                  decoration: fieldDecoration(),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
                const SizedBox(height: 8),
                Text('Masukkan email akun Presentia atau nomor karyawan milik rekan di perusahaan yang sama.', style: T.small),
              ] else ...[
                AppCard(
                  color: AppColors.primaryTint,
                  borderColor: AppColors.primaryLine,
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    AvatarInitials(col.name, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(col.name, style: T.title),
                        const SizedBox(height: 2),
                        Text([col.employeeNo, col.position].where((x) => x.isNotEmpty).join(' · '), style: T.small),
                      ]),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => setState(() { _colleague = null; _error = null; }),
                      child: Text('Ganti', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
                const SizedBox(height: 10),
                if (action != null)
                  InfoBanner(
                    'Aksi berikutnya: ${action.label}${action.project == null ? '' : ' · ${action.project!.name}'}.',
                    icon: Icons.how_to_reg_outlined,
                  )
                else
                  InfoBanner(
                    'Lokasi saat ini di luar radius lokasi kerja ${col.name}${sites.isEmpty ? '' : ' (${sites.map((p) => p.name).join(', ')})'}.',
                    tone: Tone.warning,
                    icon: Icons.location_searching_rounded,
                  ),
                const SizedBox(height: 16),
                Text('Verifikasi pertanyaan keamanan rekan', style: T.h3),
                const SizedBox(height: 4),
                Text(
                  'Minta ${col.name} memilih 1 dari 10 pertanyaan yang pernah diatur dan mengisi jawabannya.',
                  style: T.bodyMuted,
                ),
                const SizedBox(height: 14),
                Text('Pertanyaan keamanan', style: T.label),
                const SizedBox(height: 6),
                QuestionSelectorButton(questionId: _questionId, onTap: _pickQuestion, hasError: _error != null && _questionId == null),
                const SizedBox(height: 12),
                Text('Jawaban', style: T.label),
                const SizedBox(height: 6),
                TextField(
                  controller: _answer,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _verifyAndScan(),
                  style: T.body,
                  decoration: fieldDecoration(),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
                if (_cooldownSeconds > 0) ...[
                  const SizedBox(height: 10),
                  InfoBanner('Terlalu banyak percobaan gagal. Coba lagi dalam $_cooldownSeconds detik.', tone: Tone.warning, icon: Icons.timer_outlined),
                ],
                const SizedBox(height: 10),
                Text('Data wajah rekan tidak disimpan di HP ini dan langsung dihapus dari memori setelah presensi selesai.', style: T.tiny),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                InfoBanner(_error!, tone: Tone.danger, icon: Icons.error_outline_rounded),
              ],
            ]),
          ),
          BottomActions(children: [
            if (col == null)
              PrimaryButton(
                label: 'Cari rekan',
                icon: Icons.search_rounded,
                loading: _busy,
                onPressed: _lookup,
              )
            else
              PrimaryButton(
                label: _cooldownSeconds > 0 ? 'Tunggu $_cooldownSeconds dtk' : 'Verifikasi & Scan Wajah',
                icon: Icons.face_retouching_natural_rounded,
                loading: _busy,
                onPressed: (_cooldownSeconds > 0 || action == null) ? null : _verifyAndScan,
              ),
          ]),
        ]),
      ),
    );
  }
}
