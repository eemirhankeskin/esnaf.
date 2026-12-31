import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import 'os_app_registry.dart';

/// Ekranın üstünden aşağı kaydırılarak (veya durum çubuğuna dokunularak) açılan
/// bildirim merkezini gösterir. Bir bildirime dokununca ilgili uygulama açılır.
Future<void> openNotificationCenter(
  BuildContext context, {
  required GameSession session,
  required void Function(String appId, {String? chatNpcId}) onOpenApp,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Bildirim merkezi',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) => NotificationCenterOverlay(
      session: session,
      dateLabel: (day) => session.clock.shortDateForDayNumber(day),
      onClose: () => Navigator.of(dialogContext).pop(),
      onOpenApp: (appId, {String? chatNpcId}) {
        Navigator.of(dialogContext).pop();
        onOpenApp(appId, chatNpcId: chatNpcId);
      },
    ),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, -0.12), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _NotifEntry {
  const _NotifEntry({
    required this.appId,
    required this.title,
    required this.body,
    required this.day,
    required this.read,
    this.inboxId,
    this.notificationId,
    this.chatNpcId,
    this.rank = 1,
  });

  final String appId;
  final String title;
  final String body;
  final int day;
  final bool read;
  final String? inboxId;
  final String? notificationId;
  final String? chatNpcId;
  final int rank;
}

/// Ekranın üstünden çekilince açılan iOS tarzı bildirim merkezi.
/// Gelen kutusu mesajları + WhatsApp'taki NPC mesajlarını uygulama ikonlarıyla listeler.
class NotificationCenterOverlay extends ConsumerWidget {
  const NotificationCenterOverlay({
    super.key,
    required this.session,
    required this.onClose,
    required this.onOpenApp,
    required this.dateLabel,
  });

  final GameSession session;
  final VoidCallback onClose;
  final void Function(String appId, {String? chatNpcId}) onOpenApp;
  final String Function(int day) dateLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = session.state;
    final entries = <_NotifEntry>[
      for (final n in s.phone.notifications)
        _NotifEntry(appId: n.appId, title: n.title, body: n.body, day: n.day, read: n.read, notificationId: n.id, rank: 0),
      for (final m in s.inbox)
        _NotifEntry(appId: 'mail', title: m.title, body: m.body, day: m.day, read: m.read, inboxId: m.id, rank: 2),
      for (final m in s.social.messages.where((m) => !m.fromPlayer).toList().reversed.take(12))
        _NotifEntry(
          appId: 'whatsapp',
          title: session.content.npcOrUniverse(m.npcId)?.name ?? 'Mesaj',
          body: m.text,
          day: m.day,
          read: m.read || m.fromPlayer,
          chatNpcId: m.npcId,
          rank: 1,
        ),
    ]..sort((a, b) {
        final byDay = b.day.compareTo(a.day);
        if (byDay != 0) return byDay;
        return a.rank.compareTo(b.rank);
      });
    final visible = entries.take(18).toList();

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onClose,
            child: Container(color: Colors.black.withValues(alpha: 0.28)),
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540, maxHeight: 520),
              child: Material(
                color: const Color(0xFFF7F8FC).withValues(alpha: 0.97),
                borderRadius: BorderRadius.circular(30),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 8),
                    Container(width: 42, height: 5, decoration: BoxDecoration(color: const Color(0xFFC8D3E2), borderRadius: BorderRadius.circular(99))),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 10, 6),
                      child: Row(
                        children: [
                          const Expanded(child: Text('Bildirimler', style: AppText.cardTitle)),
                          TextButton(
                            key: const Key('notification_close_button'),
                            onPressed: onClose,
                            child: const Text('Kapat'),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: AppColors.divider),
                    if (visible.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32, horizontal: 24),
                        child: Text('Yeni bildirim yok.', style: AppText.meta, textAlign: TextAlign.center),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          itemCount: visible.length,
                          separatorBuilder: (_, _) => const Divider(height: 1, indent: 64, color: AppColors.divider),
                          itemBuilder: (context, index) {
                            final entry = visible[index];
                            final app = osAppById(entry.appId);
                            return InkWell(
                              key: Key('notification_item_$index'),
                              onTap: () async {
                                if (entry.notificationId != null) {
                                  await ref.read(gameSessionProvider.notifier).markNotificationRead(entry.notificationId!);
                                }
                                if (entry.inboxId != null) {
                                  await ref.read(gameSessionProvider.notifier).markRead(entry.inboxId!);
                                }
                                onClose();
                                onOpenApp(entry.appId, chatNpcId: entry.chatNpcId);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: app?.background ?? AppColors.surfaceMuted,
                                        borderRadius: BorderRadius.circular(11),
                                      ),
                                      child: Icon(app?.icon ?? Icons.notifications_none_rounded, size: 19, color: app?.foreground ?? AppColors.primary),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  entry.title,
                                                  style: AppText.bodyStrong.copyWith(decoration: TextDecoration.none),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(dateLabel(entry.day == 0 ? 1 : entry.day), style: AppText.small.copyWith(color: AppColors.textMuted)),
                                              if (!entry.read) ...[
                                                const SizedBox(width: 6),
                                                Container(width: 7, height: 7, decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle)),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            entry.body,
                                            style: AppText.small.copyWith(height: 1.35, decoration: TextDecoration.none),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
