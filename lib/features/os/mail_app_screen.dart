import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';

/// iOS Mail benzeri uygulama: yalnızca gelen kutusu (bildirimler).
/// Raporlar Şirketim uygulamasının Modüller bölümündedir.
class MailAppScreen extends ConsumerWidget {
  const MailAppScreen({super.key, required this.session, required this.onOpenTarget});

  final GameSession session;
  final ValueChanged<String> onOpenTarget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = session.state;
    final clock = session.clock;
    final unread = s.inbox.where((m) => !m.read).length;

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              const Icon(Icons.inbox_rounded, size: 20, color: Color(0xFF2F6FED)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Gelen Kutusu', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.text)),
              ),
              if (unread > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xFF2F6FED), borderRadius: BorderRadius.circular(99)),
                  child: Text('$unread yeni', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE6ECF5)),
        Expanded(
          child: s.inbox.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Text('Mail kutun boş. Yeni gelişmelerde bildirimler buraya düşecek.', style: AppText.meta, textAlign: TextAlign.center),
                  ),
                )
              : ListView.separated(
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
                          if (m.target != 'none') onOpenTarget(m.target);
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
                ),
        ),
      ],
    );
  }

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
