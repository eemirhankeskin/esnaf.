import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../modules/reports_screen.dart';

/// iOS Mail benzeri uygulama: bildirim listesi (gelen kutusu) ve rapor özeti.
class MailAppScreen extends ConsumerStatefulWidget {
  const MailAppScreen({super.key, required this.session, required this.onOpenTarget, this.initialTab = 0});

  final GameSession session;
  final ValueChanged<String> onOpenTarget;
  final int initialTab;

  @override
  ConsumerState<MailAppScreen> createState() => _MailAppScreenState();
}

class _MailAppScreenState extends ConsumerState<MailAppScreen> {
  late int _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final s = session.state;
    final unread = s.inbox.where((m) => !m.read).length;
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: _MailTab(
                  key: const Key('mail_tab_inbox'),
                  label: 'Gelen Kutusu',
                  badge: unread,
                  selected: _tab == 0,
                  onTap: () => setState(() => _tab = 0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MailTab(
                  key: const Key('mail_tab_reports'),
                  label: 'Raporlar',
                  selected: _tab == 1,
                  onTap: () => setState(() => _tab = 1),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _tab == 0 ? _inbox(session) : _reports(session)),
      ],
    );
  }

  Widget _inbox(GameSession session) {
    final s = session.state;
    final clock = session.clock;
    if (s.inbox.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text('Mail kutun boş. Yeni gelişmelerde bildirimler buraya düşecek.', style: AppText.meta, textAlign: TextAlign.center),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 28),
      itemCount: s.inbox.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 74, color: AppColors.divider),
      itemBuilder: (context, index) {
        final m = s.inbox[index];
        final warn = m.severity == 'warning' || m.severity == 'danger';
        final accent = warn ? AppColors.warning : (m.severity == 'success' ? AppColors.success : AppColors.primary);
        return Material(
          color: m.read ? Colors.white : const Color(0xFFEEF5FF),
          child: InkWell(
            key: Key('mail_item_${m.id}'),
            onTap: () async {
              if (!m.read) {
                await ref.read(gameSessionProvider.notifier).markRead(m.id);
              }
              if (!mounted) return;
              if (m.target != 'none') widget.onOpenTarget(m.target);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), shape: BoxShape.circle),
                    child: Icon(_iconFor(m.category), size: 20, color: accent),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (!m.read) ...[
                              Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle)),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                _labelFor(m.category),
                                style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: accent),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(clock.shortDateForDayNumber(m.day == 0 ? 1 : m.day), style: AppText.small.copyWith(color: AppColors.textMuted)),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(m.title, style: AppText.bodyStrong.copyWith(fontWeight: m.read ? FontWeight.w600 : FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text(m.body, style: AppText.small.copyWith(height: 1.35), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _reports(GameSession session) => const ReportsScreen(embedded: true);


  static IconData _iconFor(String category) {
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

  static String _labelFor(String category) {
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
}

class _MailTab extends StatelessWidget {
  const _MailTab({super.key, required this.label, required this.selected, required this.onTap, this.badge = 0});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: selected ? const Color(0xFF2F6FED) : const Color(0xFFF0F3F8), borderRadius: BorderRadius.circular(11)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.textSecondary))),
            if (badge > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: selected ? Colors.white : const Color(0xFF2F6FED), borderRadius: BorderRadius.circular(99)),
                child: Text('$badge', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: selected ? const Color(0xFF2F6FED) : Colors.white)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
