import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/finance.dart';
import '../shared/soft_widgets.dart';

class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key, required this.session, required this.onOpenTarget});

  final GameSession session;
  final ValueChanged<String> onOpenTarget;

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  String _filter = 'all';

  static const _filters = <String, String>{
    'all': 'Tümü',
    'tedarik': 'Tedarik',
    'finans': 'Finans',
    'ekonomi': 'Ekonomi',
    'müşteri': 'Müşteri',
    'personel': 'Personel',
    'rapor': 'Rapor',
    'genel': 'Genel',
  };

  Future<void> _markRead(InboxMessage message) async {
    if (message.read) return;
    await ref.read(gameSessionProvider.notifier).markRead(message.id);
  }

  Future<void> _openTarget(InboxMessage message) async {
    await _markRead(message);
    if (!mounted) return;
    if (message.target != 'none') widget.onOpenTarget(message.target);
  }

  Future<void> _markAll() async {
    final result = await ref.read(gameSessionProvider.notifier).markAllRead();
    if (!mounted) return;
    if (!result.ok) showAppSnack(context, result.message, error: true);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.session.state;
    final all = state.inbox;
    final unread = all.where((m) => !m.read).length;
    final visible = _filter == 'all' ? all : all.where((m) => m.category == _filter).toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 170),
      children: [
        PageHeader(
          title: 'Gelen Kutusu',
          trailing: SoftPill(unread == 0 ? 'Tümü okundu' : '$unread okunmamış'),
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      unread == 0 ? 'Bildirimlerini buradan takip et.' : '$unread bildirim seni bekliyor.',
                      style: AppText.meta,
                    ),
                  ),
                  if (unread > 0)
                    SoftButton(
                      label: 'Tümünü okundu say',
                      dense: true,
                      variant: SoftButtonVariant.ghost,
                      onPressed: _markAll,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final entry in _filters.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _FilterChip(
                          label: entry.value,
                          selected: _filter == entry.key,
                          onTap: () => setState(() => _filter = entry.key),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (visible.isEmpty)
                SoftCard(
                  child: SoftEmptyState(
                    icon: Icons.mark_email_read_outlined,
                    title: 'Bu kategoride bildirim yok',
                    body: 'Yeni gelişmeler olduğunda bildirimler burada görünecek.',
                    action: _filter == 'all'
                        ? null
                        : SoftButton(
                            label: 'Tüm bildirimleri göster',
                            dense: true,
                            variant: SoftButtonVariant.secondary,
                            onPressed: () => setState(() => _filter = 'all'),
                          ),
                  ),
                )
              else
                for (final message in visible) ...[
                  _MessageCard(
                    message: message,
                    dateLabel: widget.session.clock.shortDateForDayNumber(message.day),
                    onTap: () => _markRead(message),
                    onAction: () => _openTarget(message),
                  ),
                  const SizedBox(height: 12),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 15),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [BoxShadow(color: Color(0x12506B8F), blurRadius: 14, offset: Offset(0, 6))],
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.textSecondary),
        ),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({required this.message, required this.dateLabel, required this.onTap, required this.onAction});

  final InboxMessage message;
  final String dateLabel;
  final VoidCallback onTap;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final warn = message.severity == 'warning' || message.severity == 'danger';
    final success = message.severity == 'success';
    final accent = warn ? AppColors.warning : (success ? AppColors.success : AppColors.primary);
    final soft = warn ? AppColors.warningSoft : (success ? AppColors.successSoft : AppColors.primarySoft);

    return SoftCard(
      onTap: onTap,
      color: message.read ? AppColors.surface : const Color(0xFFF3F7FF),
      padding: const EdgeInsets.fromLTRB(16, 15, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: soft, shape: BoxShape.circle),
                child: Icon(_categoryIcon(message.category), size: 17, color: accent),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  _categoryLabel(message.category),
                  style: AppText.label.copyWith(color: accent, fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(dateLabel, style: AppText.small.copyWith(color: AppColors.textMuted)),
              if (!message.read) ...[
                const SizedBox(width: 7),
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(message.title, style: AppText.cardTitle.copyWith(fontSize: 17)),
          const SizedBox(height: 5),
          Text(message.body, style: AppText.meta.copyWith(height: 1.4, color: AppColors.textSecondary)),
          if (message.target != 'none') ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: SoftButton(
                label: _targetLabel(message.target),
                icon: Icons.arrow_forward_rounded,
                dense: true,
                variant: SoftButtonVariant.secondary,
                onPressed: onAction,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static IconData _categoryIcon(String category) {
    switch (category) {
      case 'tedarik':
        return Icons.local_shipping_outlined;
      case 'finans':
        return Icons.account_balance_outlined;
      case 'ekonomi':
        return Icons.public_rounded;
      case 'müşteri':
        return Icons.sentiment_dissatisfied_outlined;
      case 'personel':
        return Icons.badge_outlined;
      case 'rapor':
        return Icons.insert_chart_outlined_rounded;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  static String _categoryLabel(String category) {
    const labels = {
      'tedarik': 'Tedarik',
      'finans': 'Finans',
      'ekonomi': 'Ekonomi',
      'müşteri': 'Müşteri',
      'personel': 'Personel',
      'rapor': 'Rapor',
      'genel': 'Genel',
    };
    return labels[category] ?? category;
  }

  static String _targetLabel(String target) {
    const labels = {
      'market': 'Pazara git',
      'finance': 'Finansı aç',
      'personnel': 'Personele git',
      'reports': 'Raporları aç',
      'saves': 'Kayıtları aç',
      'contracts': 'Sözleşmeleri aç',
      'inbox': 'Gelen kutusu',
    };
    return labels[target] ?? 'Aç';
  }
}
