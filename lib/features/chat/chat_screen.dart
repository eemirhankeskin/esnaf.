import 'package:flutter/material.dart';

import '../../application/session/game_session.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/social/social_ops.dart';
import '../shared/soft_widgets.dart';
import 'chat_thread_screen.dart';

/// WhatsApp benzeri sohbet uygulaması: kişi kategorileri ve birebir sohbetler.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.session});

  final GameSession session;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  String _category = 'all';

  @override
  Widget build(BuildContext context) {
    return _buildChats(context, widget.session.content);
  }

  Widget _buildChats(BuildContext context, GameContent content) {
    final s = widget.session.state;
    final categories = SocialOps.categoryOrder
        .where((c) => content.npcs.any((n) => n.category == c))
        .toList();
    final visible = _category == 'all'
        ? content.npcs
        : content.npcs.where((n) => n.category == _category).toList();
    final sorted = [...visible]..sort((a, b) {
        final ia = SocialOps.categoryOrder.indexOf(a.category);
        final ib = SocialOps.categoryOrder.indexOf(b.category);
        return ia == ib ? 0 : ia.compareTo(ib);
      });
    final chatCount = s.social.messages.map((m) => m.npcId).toSet().length;

    return ListView(
      padding: const EdgeInsets.only(bottom: 170),
      children: [
        PageHeader(
          eyebrow: '${s.company.name} · ${widget.session.clock.dayWithWeekday(widget.session.clock.dateForUpcoming(s.day))}',
          title: 'Sohbet',
          trailing: SoftPill(chatCount == 0 ? 'Yeni sohbet' : '$chatCount kişiyle yazışma'),
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 10),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _CategoryChip(
                      label: 'Tümü',
                      selected: _category == 'all',
                      onTap: () => setState(() => _category = 'all'),
                    ),
                    for (final c in categories)
                      _CategoryChip(
                        label: SocialOps.categoryLabel(c),
                        selected: _category == c,
                        onTap: () => setState(() => _category = c),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (sorted.isEmpty)
                const SoftCard(
                  child: SoftEmptyState(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'Bu kategoride kimse yok',
                    body: 'Yeni kişiler oyuna eklendiğinde burada görünecek.',
                  ),
                )
              else
                for (final npc in sorted) ...[
                  _NpcCard(
                    npc: npc,
                    session: widget.session,
                    onTap: () => openChatThread(context, npc.id),
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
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
      ),
    );
  }
}

class _NpcCard extends StatelessWidget {
  const _NpcCard({required this.npc, required this.session, required this.onTap});

  final NpcDef npc;
  final GameSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state = session.state;
    final npcState = SocialOps.viewNpc(state, npc);
    final last = SocialOps.lastMessage(state, npc.id);
    final unread = state.social.unreadFor(npc.id);
    final preview = last == null
        ? npc.bio
        : '${last.fromPlayer ? 'Sen: ' : ''}${last.text}';

    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Row(
        children: [
          InitialsAvatar(name: npc.name, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(npc.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      last == null
                          ? SocialOps.categoryLabel(npc.category)
                          : session.clock.shortDateForDayNumber(last.day == 0 ? 1 : last.day),
                      style: AppText.small.copyWith(color: AppColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text('${npc.role} · ${SocialOps.categoryLabel(npc.category)}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(preview, style: AppText.small.copyWith(color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (unread > 0)
                SoftPill('$unread yeni', icon: Icons.mark_chat_unread_outlined, padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), fontSize: 11)
              else
                SoftPill('%${npcState.relationship}', padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), fontSize: 11),
              const SizedBox(height: 4),
              const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMuted),
            ],
          ),
        ],
      ),
    );
  }
}
