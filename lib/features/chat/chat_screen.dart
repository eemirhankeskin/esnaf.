import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/content/content_models.dart';
import '../../domain/social/social_ops.dart';
import '../shared/soft_widgets.dart';
import 'chat_thread_screen.dart';

const waGreen = Color(0xFF128C4A);
const waGreenDark = Color(0xFF075E54);
const waLight = Color(0xFFDDF6E8);
const waBg = Color(0xFFF5F8F5);

/// WhatsApp tarzı sohbet uygulaması: kategori çipleri, sohbet listesi, aramalar,
/// kişiler ve bildirimler sekmeleri.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.session, this.initialNpcId});

  final GameSession session;

  /// Başka bir uygulamadan "Mesaj at" denince açılacak sohbetin kişisi.
  final String? initialNpcId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  String _category = 'all';
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    final initialNpcId = widget.initialNpcId;
    if (initialNpcId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        openChatThread(context, initialNpcId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final s = session.state;
    final content = session.content;
    final unread = s.social.messages.where((m) => !m.fromPlayer && !m.read).length;

    return ColoredBox(
      color: waBg,
      child: Column(
        children: [
          Expanded(
            child: switch (_tab) {
              1 => _CallsTab(session: session),
              2 => _ContactsTab(session: session),
              3 => _NotificationsTab(session: session),
              _ => _chatsTab(session, content),
            },
          ),
          _BottomBar(
            tab: _tab,
            unread: unread,
            onChanged: (i) => setState(() => _tab = i),
          ),
        ],
      ),
    );
  }

  Widget _chatsTab(GameSession session, GameContent content) {
    final categories = SocialOps.categoryOrder.where((c) => content.npcs.any((n) => n.category == c)).toList();
    final visible = _category == 'all' ? content.npcs : content.npcs.where((n) => n.category == _category).toList();
    final sorted = [...visible]..sort((a, b) {
        final ia = SocialOps.categoryOrder.indexOf(a.category);
        final ib = SocialOps.categoryOrder.indexOf(b.category);
        return ia == ib ? 0 : ia.compareTo(ib);
      });

    return Column(
      children: [
        Container(
          color: Colors.white,
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            children: [
              _CategoryChip(label: 'Tümü', selected: _category == 'all', onTap: () => setState(() => _category = 'all')),
              for (final c in categories)
                _CategoryChip(
                  label: SocialOps.categoryLabel(c),
                  selected: _category == c,
                  onTap: () => setState(() => _category = c),
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE6ECE6)),
        Expanded(
          child: sorted.isEmpty
              ? const Center(child: Text('Bu kategoride kimse yok.', style: AppText.meta))
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 20),
                  itemCount: sorted.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, indent: 74, color: Color(0xFFE9EEE9)),
                  itemBuilder: (context, index) {
                    final npc = sorted[index];
                    return _ChatRow(
                      npc: npc,
                      session: session,
                      onTap: () => openChatThread(context, npc.id),
                    );
                  },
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
      padding: const EdgeInsets.only(right: 7),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? waGreen : const Color(0xFFEFF3EF),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: selected ? Colors.white : const Color(0xFF5D6B60)),
          ),
        ),
      ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({required this.npc, required this.session, required this.onTap});

  final NpcDef npc;
  final GameSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state = session.state;
    final npcState = SocialOps.viewNpc(state, npc);
    final last = SocialOps.lastMessage(state, npc.id);
    final unread = state.social.unreadFor(npc.id);
    final preview = last == null ? npc.bio : '${last.fromPlayer ? 'Sen: ' : ''}${last.text}';
    final palette = avatarPalette(npc.id);

    return Material(
      color: Colors.white,
      child: InkWell(
        key: Key('chat_row_${npc.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(
            children: [
              InitialsAvatar(name: npc.name, size: 46, background: palette.$1, foreground: palette.$2),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(npc.name, style: AppText.bodyStrong.copyWith(fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          last == null
                              ? SocialOps.categoryLabel(npc.category)
                              : session.clock.shortDateForDayNumber(last.day == 0 ? 1 : last.day),
                          style: const TextStyle(fontSize: 11, color: Color(0xFF8A978C), fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('${npc.role} · ${SocialOps.categoryLabel(npc.category)}', style: const TextStyle(fontSize: 11.5, color: Color(0xFF6E7E70)), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            preview,
                            style: TextStyle(fontSize: 12.5, color: unread > 0 ? const Color(0xFF203026) : const Color(0xFF7A877C), fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.w400),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (unread > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: const Color(0xFF25D366), borderRadius: BorderRadius.circular(99)),
                            child: Text('$unread', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                          ),
                        ],
                      ],
                    ),
                    if (unread > 0) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(color: waLight, borderRadius: BorderRadius.circular(99)),
                            child: Text('$unread yeni', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: waGreen)),
                          ),
                          const SizedBox(width: 6),
                          Text('%${npcState.relationship}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF8A978C))),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallsTab extends ConsumerWidget {
  const _CallsTab({required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = session.state;
    final callable = session.content.npcs.where((n) => n.category == 'aile' || n.category == 'sosyal').toList();
    final noTime = s.social.player.timeSlotsLeft <= 0;
    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        Container(
          color: waLight,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: const Row(
            children: [
              Icon(Icons.phone_in_talk_rounded, size: 18, color: waGreen),
              SizedBox(width: 8),
              Expanded(
                child: Text('Sesli arama 1 zaman bloğu harcar; aile ve arkadaşlarla bağını güçlendirir.', style: TextStyle(fontSize: 12, color: Color(0xFF2A4A35))),
              ),
            ],
          ),
        ),
        if (callable.isEmpty)
          const Padding(padding: EdgeInsets.all(24), child: Text('Aranacak kişi yok.', style: AppText.meta, textAlign: TextAlign.center))
        else
          for (final npc in callable) ...[
            Builder(builder: (context) {
              final palette = avatarPalette(npc.id);
              final npcState = SocialOps.viewNpc(s, npc);
              return Material(
                color: Colors.white,
                child: InkWell(
                  key: Key('wa_call_${npc.id}'),
                  onTap: () async {
                    final result = await ref.read(gameSessionProvider.notifier).spendTimeWithNpc(npc.id);
                    if (context.mounted) showAppSnack(context, result.message, error: !result.ok);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        InitialsAvatar(name: npc.name, size: 42, background: palette.$1, foreground: palette.$2),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(npc.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text('${npc.role} · İlişki %${npcState.relationship}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                        Icon(Icons.call_rounded, size: 22, color: noTime ? AppColors.textMuted : waGreen),
                      ],
                    ),
                  ),
                ),
              );
            }),
            const Divider(height: 1, indent: 68, color: Color(0xFFE9EEE9)),
          ],
      ],
    );
  }
}

class _ContactsTab extends StatelessWidget {
  const _ContactsTab({required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final content = session.content;
    final categories = SocialOps.categoryOrder.where((c) => content.npcs.any((n) => n.category == c)).toList();
    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        for (final c in categories) ...[
          Container(
            color: waBg,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Text('${SocialOps.categoryLabel(c)} · ${content.npcs.where((n) => n.category == c).length}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: waGreen)),
          ),
          for (final npc in content.npcs.where((n) => n.category == c))
            Builder(builder: (context) {
              final palette = avatarPalette(npc.id);
              return Material(
                color: Colors.white,
                child: InkWell(
                  key: Key('contact_row_${npc.id}'),
                  onTap: () => openChatThread(context, npc.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    child: Row(
                      children: [
                        InitialsAvatar(name: npc.name, size: 38, background: palette.$1, foreground: palette.$2),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(npc.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(npc.role, style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                        const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Color(0xFF9AA79B)),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ],
    );
  }
}

class _NotificationsTab extends StatelessWidget {
  const _NotificationsTab({required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final s = session.state;
    final incoming = s.social.messages.where((m) => !m.fromPlayer).toList().reversed.take(30).toList();
    if (incoming.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text('Yeni WhattApp bildirimi yok. Sana yazan biri olduğunda burada görünür.', style: AppText.meta, textAlign: TextAlign.center),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: incoming.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 72, color: Color(0xFFE9EEE9)),
      itemBuilder: (context, index) {
        final m = incoming[index];
        final npc = session.content.npcsById[m.npcId];
        if (npc == null) return const SizedBox.shrink();
        final palette = avatarPalette(npc.id);
        return Material(
          color: m.read ? Colors.white : waLight.withValues(alpha: 0.5),
          child: ListTile(
            key: Key('wa_notif_${m.id}'),
            onTap: () => openChatThread(context, npc.id),
            leading: InitialsAvatar(name: npc.name, size: 40, background: palette.$1, foreground: palette.$2),
            title: Row(
              children: [
                Expanded(child: Text(npc.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis)),
                Text(session.clock.shortDateForDayNumber(m.day == 0 ? 1 : m.day), style: const TextStyle(fontSize: 11, color: Color(0xFF8A978C))),
              ],
            ),
            subtitle: Text(m.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.small.copyWith(color: const Color(0xFF3E4D41))),
          ),
        );
      },
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.tab, required this.unread, required this.onChanged});

  final int tab;
  final int unread;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Sohbetler', Icons.chat_bubble_rounded),
      ('Aramalar', Icons.call_rounded),
      ('Kişiler', Icons.people_alt_rounded),
      ('Bildirimler', Icons.notifications_rounded),
    ];
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE3EAE3))),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: GestureDetector(
                  key: Key('whatsapp_tab_$i'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(items[i].$2, size: 23, color: tab == i ? waGreen : const Color(0xFF7C8A7E)),
                            if (i == 3 && unread > 0)
                              Positioned(
                                right: -8,
                                top: -5,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(color: const Color(0xFFE5484D), borderRadius: BorderRadius.circular(99)),
                                  child: Text('$unread', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white)),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          items[i].$1,
                          style: TextStyle(fontSize: 10.5, fontWeight: tab == i ? FontWeight.w800 : FontWeight.w600, color: tab == i ? waGreen : const Color(0xFF7C8A7E)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// NPC kimliğine göre deterministik pastel avatar renkleri.
(Color, Color) avatarPalette(String id) {
  const palettes = <(Color, Color)>[
    (Color(0xFFFFDDE4), Color(0xFFC2305B)),
    (Color(0xFFDDEBFF), Color(0xFF2F6FED)),
    (Color(0xFFDDEFE3), Color(0xFF1F7A4D)),
    (Color(0xFFFFEFD2), Color(0xFFB26A00)),
    (Color(0xFFE9E0FF), Color(0xFF6A44C9)),
    (Color(0xFFD9F1F4), Color(0xFF167A8A)),
    (Color(0xFFF6E3D3), Color(0xFFA8571F)),
    (Color(0xFFF1E7D8), Color(0xFF7A5B22)),
  ];
  var hash = 0;
  for (final code in id.codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return palettes[hash % palettes.length];
}
