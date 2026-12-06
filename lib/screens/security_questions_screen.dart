import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/session.dart';
import '../services/face_vault.dart';
import '../widgets/common.dart';

/// Pemilih pertanyaan dari 10 pertanyaan keamanan bawaan (membuka lembar bawah agar teks panjang
/// terbaca penuh tanpa terpotong).
Future<String?> showQuestionPicker(
  BuildContext context, {
  required String? selectedId,
  Set<String> excludedIds = const {},
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    barrierColor: const Color(0x8C0B1715),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.72),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 10),
          Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 8, 6),
            child: Row(children: [
              Expanded(child: Text('Pilih pertanyaan keamanan', style: T.h3)),
              IconButton(onPressed: () => Navigator.pop(c), icon: Icon(Icons.close_rounded, size: 20, color: AppColors.textMuted)),
            ]),
          ),
          Divider(height: 1, color: AppColors.divider),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 6),
              itemCount: kSecretQuestions.length,
              separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.divider),
              itemBuilder: (_, i) {
                final q = kSecretQuestions[i];
                final taken = excludedIds.contains(q.id) && q.id != selectedId;
                final selected = q.id == selectedId;
                return ListTile(
                  enabled: !taken,
                  title: Text(
                    q.text,
                    style: T.body.copyWith(
                      color: taken ? AppColors.disabledText : (selected ? AppColors.primary : AppColors.text),
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  trailing: selected
                      ? Icon(Icons.check_rounded, color: AppColors.primary, size: 20)
                      : (taken ? Text('Dipilih', style: T.tiny) : null),
                  onTap: taken ? null : () => Navigator.pop(c, q.id),
                );
              },
            ),
          ),
        ]),
      ),
    ),
  );
}

String questionTextFor(String? id) {
  for (final q in kSecretQuestions) {
    if (q.id == id) return q.text;
  }
  return '';
}

/// Tombol pemilih pertanyaan yang serasi dengan [fieldDecoration] tanpa teks placeholder di kotak input.
class QuestionSelectorButton extends StatelessWidget {
  final String? questionId;
  final VoidCallback onTap;
  final bool hasError;
  const QuestionSelectorButton({super.key, required this.questionId, required this.onTap, this.hasError = false});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final label = questionTextFor(questionId);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: hasError ? AppColors.red : AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          child: Row(children: [
            Expanded(
              child: Text(
                label.isEmpty ? 'Pilih salah satu dari 10 pertanyaan' : label,
                style: label.isEmpty ? T.bodyMuted : T.body,
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: AppColors.textMuted),
          ]),
        ),
      ),
    );
  }
}

/// Langkah 1 setelah menautkan akun ke perusahaan: memilih dan menjawab 3 dari 10 pertanyaan keamanan.
class SecurityQuestionsSetupScreen extends StatefulWidget {
  const SecurityQuestionsSetupScreen({super.key});

  @override
  State<SecurityQuestionsSetupScreen> createState() => _SecurityQuestionsSetupScreenState();
}

class _SecurityQuestionsSetupScreenState extends State<SecurityQuestionsSetupScreen> {
  final List<String?> _selected = [null, null, null];
  final List<TextEditingController> _answers = List.generate(3, (_) => TextEditingController());
  String? _error;

  @override
  void dispose() {
    for (final c in _answers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(int index) async {
    final excluded = <String>{
      for (var i = 0; i < 3; i++)
        if (i != index && _selected[i] != null) _selected[i]!,
    };
    final chosen = await showQuestionPicker(context, selectedId: _selected[index], excludedIds: excluded);
    if (chosen != null && mounted) {
      setState(() {
        _selected[index] = chosen;
        _error = null;
      });
    }
  }

  void _continue() {
    FocusScope.of(context).unfocus();
    for (var i = 0; i < 3; i++) {
      if (_selected[i] == null) {
        setState(() => _error = 'Pilih pertanyaan keamanan ${i + 1} terlebih dahulu.');
        return;
      }
      if (normalizeSecurityAnswer(_answers[i].text).length < 2) {
        setState(() => _error = 'Isi jawaban pertanyaan ${i + 1} minimal 2 karakter.');
        return;
      }
    }
    if (_selected.toSet().length != 3) {
      setState(() => _error = 'Ketiga pertanyaan keamanan harus berbeda.');
      return;
    }
    final list = [
      for (var i = 0; i < 3; i++) SecurityAnswer(questionId: _selected[i]!, answer: _answers[i].text),
    ];
    context.read<Session>().setPendingSecurityAnswers(list);
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Batalkan penyiapan?'),
        content: const Text('Pertanyaan keamanan dan perekaman wajah wajib disiapkan sebelum presensi. Anda akan keluar dari akun.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Lanjutkan')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Keluar', style: TextStyle(color: AppColors.red))),
        ],
      ),
    );
    if (ok == true && mounted) await context.read<Session>().logout();
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final companyName = context.select<Session, String>((s) => s.company?.name ?? s.person?.employment?.companyName ?? '');
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            ScreenHeader(
              title: 'Pertanyaan keamanan',
              subtitle: companyName.isEmpty ? 'Langkah 1 dari 2' : '$companyName · Langkah 1 dari 2',
              onLeading: _cancel,
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 20), children: [
                Text('Lindungi data wajah Anda', style: T.h2),
                const SizedBox(height: 6),
                Text(
                  'Pilih 3 dari 10 pertanyaan dan isi jawabannya. Pertanyaan ini dipakai saat pindah HP, memperbarui data wajah, atau presensi lewat HP rekan.',
                  style: T.bodyMuted,
                ),
                const SizedBox(height: 14),
                const InfoBanner(
                  'Ingat pertanyaan yang Anda pilih beserta jawabannya. Saat verifikasi nanti, semua 10 pertanyaan ditampilkan dan Anda cukup memilih 1 pertanyaan yang sesuai.',
                  icon: Icons.shield_outlined,
                ),
                const SizedBox(height: 14),
                for (var i = 0; i < 3; i++) ...[
                  AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Pertanyaan ${i + 1}', style: T.label),
                      const SizedBox(height: 6),
                      QuestionSelectorButton(questionId: _selected[i], onTap: () => _pick(i)),
                      const SizedBox(height: 10),
                      Text('Jawaban ${i + 1}', style: T.label),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _answers[i],
                        textCapitalization: TextCapitalization.sentences,
                        style: T.body,
                        decoration: fieldDecoration(),
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                      ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_error != null) ...[
                  InfoBanner(_error!, tone: Tone.danger, icon: Icons.error_outline_rounded),
                  const SizedBox(height: 10),
                ],
                Text('Jawaban tidak membedakan huruf besar dan kecil. Data wajah Anda dienkripsi dengan jawaban ini.', style: T.tiny),
              ]),
            ),
            BottomActions(children: [
              PrimaryButton(
                label: 'Lanjutkan ke perekaman wajah',
                icon: Icons.arrow_forward_rounded,
                onPressed: _continue,
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Layar tantangan keamanan: menampilkan SEMUA 10 pertanyaan bawaan (tanpa membocorkan 3 pilihan pengguna).
///
/// - Bila [vault] null: mode pindah perangkat (membuka `session.faceVault` dan masuk ke Beranda).
/// - Bila [vault] diisi: mode verifikasi mandiri (mengembalikan [UnlockedVault] lewat `Navigator.pop`).
class SecurityChallengeScreen extends StatefulWidget {
  final FaceVault? vault;
  final String title;
  final String subtitle;
  final String description;

  const SecurityChallengeScreen({
    super.key,
    this.vault,
    this.title = 'Verifikasi keamanan',
    this.subtitle = 'Pindah perangkat',
    this.description = 'Pilih 1 dari 10 pertanyaan yang pernah Anda atur, lalu masukkan jawabannya untuk memulihkan data wajah Anda di HP ini.',
  });

  @override
  State<SecurityChallengeScreen> createState() => _SecurityChallengeScreenState();
}

class _SecurityChallengeScreenState extends State<SecurityChallengeScreen> {
  final _answer = TextEditingController();
  String? _questionId;
  String? _error;
  bool _verifying = false;
  int _failures = 0;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  bool get _isDeviceUnlock => widget.vault == null;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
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

  Future<void> _pickQuestion() async {
    final chosen = await showQuestionPicker(context, selectedId: _questionId);
    if (chosen != null && mounted) {
      setState(() {
        _questionId = chosen;
        _error = null;
      });
    }
  }

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    if (_cooldownSeconds > 0 || _verifying) return;
    if (_questionId == null) {
      setState(() => _error = 'Pilih salah satu pertanyaan keamanan.');
      return;
    }
    if (normalizeSecurityAnswer(_answer.text).isEmpty) {
      setState(() => _error = 'Masukkan jawaban Anda.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      if (_isDeviceUnlock) {
        final ok = await context.read<Session>().unlockDeviceWithAnswer(_questionId!, _answer.text);
        if (!mounted) return;
        if (ok) return;
      } else {
        final unlocked = await FaceVaultCrypto.unlock(widget.vault!, _questionId!, _answer.text);
        if (!mounted) return;
        if (unlocked != null) {
          Navigator.of(context).pop(unlocked);
          return;
        }
      }
      _failures++;
      if (_failures >= 5) {
        _failures = 0;
        _startCooldown();
      }
      setState(() => _error = 'Pertanyaan atau jawaban tidak cocok. Pastikan Anda memilih salah satu dari 3 pertanyaan yang pernah diatur.');
    } catch (_) {
      if (mounted) setState(() => _error = 'Gagal memverifikasi. Coba lagi.');
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text('Anda akan kembali ke halaman masuk.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Keluar', style: TextStyle(color: AppColors.red))),
        ],
      ),
    );
    if (ok == true && mounted) await context.read<Session>().logout();
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(
            title: widget.title,
            subtitle: widget.subtitle,
            back: !_isDeviceUnlock,
            onLeading: _isDeviceUnlock ? _logout : null,
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 20), children: [
              const Align(alignment: Alignment.centerLeft, child: IconBox(Icons.verified_user_outlined, size: 46)),
              const SizedBox(height: 14),
              Text('Jawab 1 pertanyaan keamanan', style: T.h2),
              const SizedBox(height: 6),
              Text(widget.description, style: T.bodyMuted),
              const SizedBox(height: 16),
              Text('Pertanyaan keamanan', style: T.label),
              const SizedBox(height: 6),
              QuestionSelectorButton(questionId: _questionId, onTap: _pickQuestion, hasError: _error != null && _questionId == null),
              const SizedBox(height: 14),
              Text('Jawaban', style: T.label),
              const SizedBox(height: 6),
              TextField(
                controller: _answer,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _verify(),
                style: T.body,
                decoration: fieldDecoration(),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                InfoBanner(_error!, tone: Tone.danger, icon: Icons.error_outline_rounded),
              ],
              if (_cooldownSeconds > 0) ...[
                const SizedBox(height: 10),
                InfoBanner('Terlalu banyak percobaan gagal. Coba lagi dalam $_cooldownSeconds detik.', tone: Tone.warning, icon: Icons.timer_outlined),
              ],
              const SizedBox(height: 14),
              Text(
                'Lupa semua jawaban pertanyaan keamanan? Hubungi admin perusahaan untuk mereset wajah dan pertanyaan keamanan Anda di panel admin.',
                style: T.tiny,
              ),
            ]),
          ),
          BottomActions(children: [
            PrimaryButton(
              label: _cooldownSeconds > 0 ? 'Tunggu $_cooldownSeconds dtk' : 'Verifikasi',
              icon: Icons.lock_open_rounded,
              loading: _verifying,
              onPressed: _cooldownSeconds > 0 ? null : _verify,
            ),
            if (_isDeviceUnlock)
              SecondaryButton(
                label: 'Cek ulang status akun',
                icon: Icons.refresh_rounded,
                onPressed: _verifying ? null : () => context.read<Session>().retry(),
              ),
          ]),
        ]),
      ),
    );
  }
}
