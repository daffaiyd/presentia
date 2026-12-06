import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../services/update_service.dart';
import 'common.dart';

/// Kartu pemberitahuan pembaruan di Beranda.
class UpdateBanner extends StatelessWidget {
  final AppUpdate update;
  final VoidCallback onTap;
  const UpdateBanner({super.key, required this.update, required this.onTap});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return AppCard(
      color: AppColors.primaryTint,
      borderColor: AppColors.primaryLine,
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        IconBox(Icons.system_update_rounded, size: 36, bg: AppColors.surface),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Pembaruan v${update.latestVersion} tersedia', style: T.label),
            const SizedBox(height: 2),
            Text('Ketuk untuk melihat perubahan dan mengunduh', style: T.small),
          ]),
        ),
        const SizedBox(width: 8),
        const Pill('Unduh', tone: Tone.success),
      ]),
    );
  }
}

/// Lembar bawah pemberitahuan pembaruan aplikasi.
Future<void> showUpdateSheet(
  BuildContext context,
  AppUpdate update, {
  VoidCallback? onDismissed,
}) async {
  var downloaded = false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    barrierColor: const Color(0x8C0B1715),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 16),
          Row(children: [
            const IconBox(Icons.system_update_rounded, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Pembaruan tersedia', style: T.h3),
                const SizedBox(height: 4),
                Pill('v${update.currentVersion} → v${update.latestVersion}', tone: Tone.success),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          if (update.notes.isNotEmpty)
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 180),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Yang baru di versi ${update.latestVersion}', style: T.label),
                  const SizedBox(height: 6),
                  Text(update.notes, style: T.bodyMuted),
                ]),
              ),
            )
          else
            Text('Versi terbaru Presentia tersedia. Unduh pembaruan untuk perbaikan dan peningkatan terbaru.', style: T.bodyMuted),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Unduh pembaruan',
            icon: Icons.download_rounded,
            onPressed: () async {
              downloaded = true;
              final ok = await UpdateService.openDownload(update);
              if (c.mounted) {
                Navigator.pop(c);
                if (!ok && context.mounted) {
                  showSnack(context, 'Tidak dapat membuka tautan unduhan.');
                }
              }
            },
          ),
          const SizedBox(height: 10),
          SecondaryButton(
            label: 'Nanti',
            onPressed: () => Navigator.pop(c),
          ),
        ]),
      ),
    ),
  );
  if (!downloaded) onDismissed?.call();
}
