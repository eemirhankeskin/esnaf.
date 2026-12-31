import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/repositories/game_repositories.dart';
import '../session/start_profile_sheet.dart';
import '../shared/soft_widgets.dart';

class SavesScreen extends ConsumerStatefulWidget {
  const SavesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<SavesScreen> createState() => _SavesScreenState();
}

class _SavesScreenState extends ConsumerState<SavesScreen> {
  int? _busySlot;

  Future<void> _activate(int slotId, SaveSlotSummary? summary) async {
    if (_busySlot != null) return;
    StartProfile? profile;
    if (summary == null) {
      final ng = ref.read(gameSessionProvider).valueOrNull?.content.newGame;
      final startDate = ng == null ? DateTime.now() : DateTime.utc(ng.startYear, ng.startMonth, ng.startDay);
      profile = await showStartProfileSheet(context: context, gameStartDate: startDate);
      if (profile == null || !mounted) return;
    }
    setState(() => _busySlot = slotId);
    final controller = ref.read(gameSessionProvider.notifier);
    final result = summary == null
        ? await controller.newGame(
            slotId,
            name: profile!.fullName,
            firstName: profile.firstName,
            lastName: profile.lastName,
            birthDate: profile.birthDateIso,
          )
        : await controller.loadSlot(slotId);
    if (!mounted) return;
    setState(() => _busySlot = null);
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _deleteSlot(SaveSlotSummary summary, bool isActive) async {
    if (_busySlot != null) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Kayıt silinsin mi?',
      body: '“${summary.name}” kalıcı olarak silinecek. Bu işlem geri alınamaz.',
      confirmLabel: 'Sil',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busySlot = summary.slotId);
    final navigator = Navigator.of(context);
    final result = await ref.read(gameSessionProvider.notifier).deleteSlot(summary.slotId);
    if (!mounted) return;
    setState(() => _busySlot = null);
    if (isActive) {
      navigator.popUntil((route) => route.isFirst);
      return;
    }
    showAppSnack(context, result.message, error: !result.ok);
  }

  Future<void> _backToMenu() async {
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    await ref.read(gameSessionProvider.notifier).closeSession();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final slotsAsync = ref.watch(saveSlotsProvider);
    final s = session.state;

    return SubPageScaffold(
      embedded: widget.embedded,
      title: 'Kayıtlar',
      eyebrow: 'Kayıt yuvaları ve otomatik kayıt',
      trailing: const SoftPill('3 yuva'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SoftCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(16)),
                      child: const Icon(Icons.cloud_done_outlined, color: AppColors.primary, size: 23),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(session.name, style: AppText.cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text('${session.clock.upcomingShortDate(s.day)}  ·  ${formatMoney(s.finance.balance('asset.cash'), whole: true)} kasa', style: AppText.small),
                        ],
                      ),
                    ),
                    const SoftPill.success('Aktif', fontSize: 11),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Her komut ve gün sonu otomatik kaydedilir. Kayıtlar cihazda Hive veritabanında tutulur; bozuk bir başlık olursa önceki güne ait yedek otomatik denenir.',
                  style: AppText.small,
                ),
              ],
            ),
          ),
          const SectionHeader(title: 'Kayıt yuvaları'),
          slotsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.primary)),
            ),
            error: (error, _) => SoftCard(
              child: SoftEmptyState(
                icon: Icons.folder_off_outlined,
                title: 'Kayıtlar okunamadı',
                body: error.toString(),
                action: SoftButton(label: 'Tekrar Dene', variant: SoftButtonVariant.secondary, dense: true, onPressed: () => ref.invalidate(saveSlotsProvider)),
              ),
            ),
            data: (slots) {
              final bySlot = {for (final s in slots) s.slotId: s};
              return Column(
                children: [
                  for (var id = 1; id <= 3; id++) ...[
                    _SlotTile(
                      slotId: id,
                      summary: bySlot[id],
                      active: session.slotId == id,
                      busy: _busySlot == id,
                      disabled: _busySlot != null && _busySlot != id,
                      onActivate: () => _activate(id, bySlot[id]),
                      onDelete: bySlot[id] == null ? null : () => _deleteSlot(bySlot[id]!, session.slotId == id),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          SoftButton(
            label: 'Ana Menüye Dön',
            icon: Icons.logout_rounded,
            variant: SoftButtonVariant.secondary,
            onPressed: _backToMenu,
            expand: true,
          ),
          const SizedBox(height: 8),
          const Text('Ana menüye dönmek aktif oyunu silmez; “Devam Et” ile kaldığın yerden sürdürebilirsin.', style: AppText.small, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _SlotTile extends StatelessWidget {
  const _SlotTile({
    required this.slotId,
    required this.summary,
    required this.active,
    required this.busy,
    required this.disabled,
    required this.onActivate,
    required this.onDelete,
  });

  final int slotId;
  final SaveSlotSummary? summary;
  final bool active;
  final bool busy;
  final bool disabled;
  final VoidCallback onActivate;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return SoftCard(
      color: active ? const Color(0xFFF3F7FF) : AppColors.surface,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: s != null ? AppColors.primarySoft : AppColors.surfaceMuted, borderRadius: BorderRadius.circular(15)),
                child: Icon(s != null ? Icons.storefront_rounded : Icons.add_rounded, color: s != null ? AppColors.primary : AppColors.textSecondary, size: 22),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s?.name ?? 'Boş kayıt yuvası', style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(
                      s != null
                          ? '${s.dateLabel.isNotEmpty ? s.dateLabel : 'Gün ${s.day + 1}'}  ·  ${formatMoney(s.cashKurus, whole: true)} kasa'
                          : 'Yeni bir işletme kur',
                      style: AppText.small,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (active)
                const SoftPill.success('Aktif', icon: Icons.check_rounded, fontSize: 11)
              else
                SoftButton(
                  label: s != null ? 'Yükle' : 'Yeni Oyun',
                  dense: true,
                  variant: s != null ? SoftButtonVariant.secondary : SoftButtonVariant.primary,
                  busy: busy,
                  onPressed: disabled ? null : onActivate,
                ),
            ],
          ),
          if (s != null) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('Yuva $slotId', style: AppText.small.copyWith(color: AppColors.textMuted)),
                const SizedBox(width: 8),
                SoftButton(
                  label: 'Sil',
                  icon: Icons.delete_outline_rounded,
                  dense: true,
                  variant: SoftButtonVariant.danger,
                  onPressed: disabled || busy ? null : onDelete,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
