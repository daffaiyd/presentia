import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../data/repository.dart';
import '../data/session.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'employment_history_screen.dart';

/// Akun belum tertaut ke perusahaan: masukkan kode undangan dari admin.
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key});

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  final _code = TextEditingController();
  InvitePreview? _preview;
  String? _error;
  String? _notice;
  bool _busy = false;
  Stream<List<EmploymentHistory>>? _history;

  @override
  void initState() {
    super.initState();
    final s = context.read<Session>();
    _notice = s.notice;
    s.notice = null;
    _history = s.repo?.watchEmploymentHistory(s.person?.uid ?? '');
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await context.read<Session>().checkInvite(_code.text);
      if (mounted) setState(() => _preview = p);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<Session>().redeemInvite(_preview!);
    } on AuthFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _preview = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Gagal menautkan akun. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final p = _preview;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 20), children: [
              const PresentiaLogo(),
              const SizedBox(height: 26),
              Text('Halo, ${s.person?.name ?? ''}', style: T.h1),
              const SizedBox(height: 6),
              const Text('Masukkan kode undangan dari admin perusahaan untuk menautkan akun Anda dengan data karyawan.', style: T.bodyMuted),
              const SizedBox(height: 18),
              if (_notice != null) ...[
                InfoBanner(_notice!, tone: Tone.warning, icon: Icons.link_off_rounded),
                const SizedBox(height: 14),
              ],
              if (p == null) ...[
                const Text('Kode undangan', style: T.label),
                const SizedBox(height: 6),
                TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  enableSuggestions: false,
                  maxLength: 9,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\-]'))],
                  style: T.h3.copyWith(letterSpacing: 3),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _check(),
                  decoration: fieldDecoration(error: _error).copyWith(counterText: ''),
                ),
                const SizedBox(height: 8),
                const Text('8 huruf/angka, contoh format: ABCD-2345. Kode berlaku 7 hari dan hanya bisa dipakai sekali.', style: T.small),
              ] else ...[
                AppCard(
                  color: AppColors.primaryTint,
                  borderColor: AppColors.primaryLine,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const IconBox(Icons.apartment_rounded, size: 40, bg: Colors.white),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.companyName, style: T.h3),
                          const SizedBox(height: 2),
                          Text('Data karyawan: ${p.employeeName}', style: T.small),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: AppColors.primaryLine),
                    const SizedBox(height: 10),
                    const Text(
                      'Akun Anda akan ditautkan ke data karyawan ini dan diikat ke HP ini. Presensi hanya bisa dilakukan dari HP ini.',
                      style: T.small,
                    ),
                  ]),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  InfoBanner(_error!, tone: Tone.danger, icon: Icons.error_outline_rounded),
                ],
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: _busy ? null : () => setState(() => _preview = null),
                    child: const Text('Bukan Anda? Masukkan kode lain', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              StreamBuilder<List<EmploymentHistory>>(
                stream: _history,
                builder: (context, snap) {
                  final list = snap.data ?? const <EmploymentHistory>[];
                  if (list.isEmpty) return const SizedBox.shrink();
                  return AppCard(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EmploymentHistoryScreen())),
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      const IconBox(Icons.history_rounded, size: 34),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Riwayat pekerjaan', style: T.label),
                          const SizedBox(height: 2),
                          Text('${list.length} perusahaan · lihat riwayat presensi', style: T.small),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                    ]),
                  );
                },
              ),
            ]),
          ),
          BottomActions(children: [
            PrimaryButton(
              label: p == null ? 'Periksa kode' : 'Gabung dengan ${p.companyName}',
              icon: p == null ? Icons.search_rounded : Icons.link_rounded,
              loading: _busy,
              onPressed: _busy ? null : (p == null ? _check : _join),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('Masuk sebagai ${s.person?.email ?? ''} · ', style: T.small),
              GestureDetector(
                onTap: () => context.read<Session>().logout(),
                child: const Text('Keluar', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.red)),
              ),
            ]),
          ]),
        ]),
      ),
    );
  }
}
