import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/social/phone_topics.dart';
import '../../domain/social/social_ops.dart';
import '../chat/chat_thread_screen.dart';
import '../shared/soft_widgets.dart';
import 'call_screen.dart';

/// iOS Telefon benzeri uygulama: altta "Son Aramalar" (sol) ve "Kişiler"
/// sekmeleri; kişi listesi, arama geçmişi ve arama sayfası.
class PhoneAppScreen extends ConsumerStatefulWidget {
  const PhoneAppScreen({super.key, required this.session});

  final GameSession session;

  @override
  ConsumerState<PhoneAppScreen> createState() => _PhoneAppScreenState();
}

class _PhoneAppScreenState extends ConsumerState<PhoneAppScreen> {
  int _tab = 0; // 0: Son Aramalar (sol), 1: Kişiler

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull ?? widget.session;
    return Column(
      children: [
        Expanded(child: _tab == 0 ? _callsTab(context, session) : _contactsTab(context, session)),
        _PhoneBottomNav(
          selectedIndex: _tab,
          onChanged: (i) => setState(() => _tab = i),
        ),
      ],
    );
  }

  Widget _guidanceCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          const Icon(Icons.phone_in_talk_rounded, size: 18, color: Color(0xFF2BB24C)),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'Aile ve arkadaşlarını arayabilirsin; bir arama 1 zaman bloğu harcar.',
              style: AppText.small.copyWith(color: AppColors.textSecondary, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _callsTab(BuildContext context, GameSession session) {
    final content = session.content;
    final state = session.state;
    final calls = state.phone.calls;
    return ListView(
      key: const Key('phone_calls_list'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _guidanceCard(),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
          child: Text('Son Aramalar · ${calls.length}', style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
        ),
        if (calls.isEmpty)
          Container(
            key: const Key('phone_calls_empty'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 26),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                const Icon(Icons.history_rounded, size: 30, color: AppColors.textMuted),
                const SizedBox(height: 8),
                Text('Henüz arama yok', style: AppText.bodyStrong, textAlign: TextAlign.center),
                const SizedBox(height: 3),
                Text(
                  'Kişiler sekmesinden birini arayabilirsin.',
                  style: AppText.small.copyWith(color: AppColors.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                for (var i = 0; i < calls.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 62, color: AppColors.divider),
                  Builder(builder: (context) {
                    final call = calls[calls.length - 1 - i];
                    final npc = content.npcOrUniverse(call.npcId);
                    if (npc == null) return const SizedBox.shrink();
                    return InkWell(
                      key: Key('call_log_${call.id}'),
                      onTap: () => _openContact(context, npc.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            InitialsAvatar(name: npc.name, size: 38),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(npc.name, style: AppText.bodyStrong.copyWith(color: call.missed ? const Color(0xFFD64545) : AppColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  Text(
                                    '${session.clock.shortDateForDayNumber(call.day == 0 ? 1 : call.day)} · ${call.missed ? 'cevapsız arama' : call.outgoing ? 'giden arama' : 'gelen arama'}',
                                    style: AppText.small.copyWith(color: call.missed ? const Color(0xFFD64545) : AppColors.textSecondary),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              call.missed ? Icons.call_missed_rounded : (call.outgoing ? Icons.call_made_rounded : Icons.call_received_rounded),
                              size: 15,
                              color: call.missed ? const Color(0xFFD64545) : const Color(0xFF2BB24C),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              call.missed ? 'Cevapsız' : formatCallDuration(call.durationSeconds),
                              style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: call.missed ? const Color(0xFFD64545) : AppColors.text),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _contactsTab(BuildContext context, GameSession session) {
    final content = session.content;
    final state = session.state;
    final npcs = SocialOps.visibleNpcs(content, state);
    final categories = SocialOps.categoryOrder.where((c) => npcs.any((n) => n.category == c)).toList();
    final sorted = [...npcs]..sort((a, b) {
        final ia = SocialOps.categoryOrder.indexOf(a.category);
        final ib = SocialOps.categoryOrder.indexOf(b.category);
        return ia == ib ? 0 : ia.compareTo(ib);
      });
    return ListView(
      key: const Key('phone_contacts_list'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _guidanceCard(),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              const Icon(Icons.person_add_alt_1_rounded, size: 22, color: Color(0xFF2BB24C)),
              const SizedBox(width: 9),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Yeni biriyle tanış', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.text)),
                    Text('Tanıştıktan sonra rehberine eklenir ve WhattApp’tan yazabilirsin.', style: AppText.small, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              FilledButton(
                key: const Key('phone_meet_people_button'),
                onPressed: () => showSoftSheet<void>(context: context, builder: (_) => const _MeetPeopleSheet()),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF2BB24C),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 38),
                ),
                child: const Text('Tanış', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
        for (final c in categories) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
            child: Text('${SocialOps.categoryLabel(c)} · ${npcs.where((n) => n.category == c).length}', style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
          ),
          Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                for (var i = 0; i < sorted.where((n) => n.category == c).length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 62, color: AppColors.divider),
                  Builder(builder: (context) {
                    final npc = sorted.where((n) => n.category == c).toList()[i];
                    final npcState = SocialOps.viewNpc(state, npc);
                    return InkWell(
                      key: Key('contact_${npc.id}'),
                      onTap: () => _openContact(context, npc.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            InitialsAvatar(name: npc.name, size: 40),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(npc.name, style: AppText.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  Text(npc.phone.isEmpty ? npc.role : '${npc.role} · ${npc.phone}', style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            Text('%${npcState.relationship}', style: AppText.small.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w700)),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right_rounded, size: 19, color: AppColors.textMuted),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Tanışılmamış evren NPC'lerini gösterir; seçilenle tanışılınca rehber ve
/// WhattApp listesine eklenir.
class _MeetPeopleSheet extends ConsumerStatefulWidget {
  const _MeetPeopleSheet();

  @override
  ConsumerState<_MeetPeopleSheet> createState() => _MeetPeopleSheetState();
}

class _MeetPeopleSheetState extends ConsumerState<_MeetPeopleSheet> {
  int _page = 0;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final people = SocialOps.strangers(session.content, session.state, count: 5, page: _page);
    return SoftSheetBody(
      key: const Key('meet_people_sheet'),
      title: 'Yeni İnsanlarla Tanış',
      subtitle: 'Evrenden henüz tanışmadığın kişiler. Tanıştıkların rehberine ve WhattApp’a eklenir; mesaj ancak tanışınca atılabilir.',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: people.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text('Şu an tanışılacak yeni biri kalmadı.', style: AppText.meta, textAlign: TextAlign.center),
              )
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final person in people) ...[
                      Container(
                        key: Key('stranger_${person.id}'),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFDDE5F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                InitialsAvatar(name: person.name, size: 40),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(person.name, style: AppText.bodyStrong.copyWith(fontSize: 14), maxLines: 1, overflow: TextOverflow.ellipsis),
                                      Text(
                                        '${person.role} · ${person.occupationGroup}',
                                        style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: AppColors.textSecondary),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                FilledButton(
                                  key: Key('meet_npc_${person.id}'),
                                  onPressed: _busy ? null : () => _meet(person.id),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF2BB24C),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    minimumSize: const Size(0, 36),
                                  ),
                                  child: const Text('Tanış', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${person.phone}  ·  ${person.id}${person.brand.isEmpty ? '' : '  ·  ${person.brand}'}',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF5B6B7C)),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(person.bio, style: AppText.small.copyWith(height: 1.35), maxLines: 3, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                    Align(
                      alignment: Alignment.center,
                      child: TextButton.icon(
                        key: const Key('meet_people_refresh'),
                        onPressed: _busy ? null : () => setState(() => _page++),
                        icon: const Icon(Icons.refresh_rounded, size: 17),
                        label: const Text('Başkalarını Göster', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _meet(String npcId) async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await ref.read(gameSessionProvider.notifier).meetNpc(npcId);
    if (!mounted) return;
    setState(() => _busy = false);
    showAppSnack(context, result.message, error: !result.ok);
  }
}

/// Telefon uygulamasının alt navigasyonu: solda Son Aramalar, sağda Kişiler.
class _PhoneBottomNav extends StatelessWidget {
  const _PhoneBottomNav({required this.selectedIndex, required this.onChanged});

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = [
      (key: const Key('phone_tab_calls'), label: 'Son Aramalar', icon: Icons.history_rounded),
      (key: const Key('phone_tab_contacts'), label: 'Kişiler', icon: Icons.people_alt_rounded),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      decoration: BoxDecoration(
        color: AppColors.bgTop.withValues(alpha: 0.96),
        border: const Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [BoxShadow(color: Color(0x12506B8F), blurRadius: 20, offset: Offset(0, 8))],
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: GestureDetector(
                  key: items[i].key,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    height: 44,
                    decoration: BoxDecoration(
                      color: selectedIndex == i ? const Color(0xFFE3F8E9) : Colors.transparent,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          items[i].icon,
                          size: 18,
                          color: selectedIndex == i ? const Color(0xFF2BB24C) : AppColors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            items[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: selectedIndex == i ? FontWeight.w800 : FontWeight.w600,
                              color: selectedIndex == i ? const Color(0xFF1F8A3D) : AppColors.textSecondary,
                            ),
                          ),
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

void _openContact(BuildContext context, String npcId) {
  showSoftSheet<void>(context: context, builder: (_) => _ContactCallSheet(npcId: npcId));
}

class _ContactCallSheet extends ConsumerWidget {
  const _ContactCallSheet({required this.npcId});

  final String npcId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final def = session.content.npcOrUniverse(npcId);
    if (def == null) return const SizedBox.shrink();
    final state = session.state;
    final npc = SocialOps.viewNpc(state, def);
    final canCall = def.category == 'aile' || def.category == 'sosyal';
    final noTime = state.social.player.timeSlotsLeft <= 0;
    final rootContext = Navigator.of(context).context;
    final topics = callTopicsFor(state: state, content: session.content, def: def);

    Future<void> call() async {
      final navigator = Navigator.of(context);
      navigator.pop();
      final summary = await navigator.push<String>(
        MaterialPageRoute<String>(builder: (_) => CallScreen(npcId: npcId)),
      );
      if (rootContext.mounted && summary != null) {
        showAppSnack(rootContext, summary, error: !summary.contains('görüşüldü'));
      }
    }

    Future<void> callTopic(CallTopic topic) async {
      final navigator = Navigator.of(context);
      navigator.pop();
      final summary = await navigator.push<String>(
        MaterialPageRoute<String>(
          builder: (_) => CallScreen(npcId: npcId, topicId: topic.id, topicLabel: topic.label),
        ),
      );
      if (rootContext.mounted && summary != null) {
        showAppSnack(rootContext, summary, error: !summary.contains('görüşüldü'));
      }
    }

    return SoftSheetBody(
      title: def.name,
      subtitle: '${def.role} · ${def.phone.isNotEmpty ? def.phone : SocialOps.categoryLabel(def.category)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: InitialsAvatar(name: def.name, size: 74)),
          const SizedBox(height: 12),
          Text(def.bio, style: AppText.small.copyWith(height: 1.4), textAlign: TextAlign.center),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: ProgressStat(label: 'Güven', progress: npc.trust / 100, valueText: '${npc.trust}')),
              const SizedBox(width: 12),
              Expanded(child: ProgressStat(label: 'İlişki', progress: npc.relationship / 100, valueText: '${npc.relationship}')),
            ],
          ),
          const SizedBox(height: 16),
          SoftButton(
            key: Key('call_button_$npcId'),
            label: !canCall ? 'Sesli görüşme bu kişi için uygun değil' : (noTime ? 'Bugün için zamanın kalmadı' : 'Sesli Ara · 1 zaman bloğu'),
            icon: Icons.call_rounded,
            busy: false,
            onPressed: canCall && !noTime && !session.busy ? call : null,
            expand: true,
          ),
          if (topics.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Şu konuda konuş', style: AppText.label),
            const SizedBox(height: 8),
            for (final topic in topics) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SoftButton(
                  key: Key('call_topic_${def.id}_${topic.id}'),
                  label: topic.label,
                  icon: Icons.support_agent_rounded,
                  dense: true,
                  variant: SoftButtonVariant.secondary,
                  onPressed: noTime || session.busy ? null : () => callTopic(topic),
                  expand: true,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Text(topic.description, style: AppText.small),
              ),
            ],
          ],
          const SizedBox(height: 4),
          SoftButton(
            key: Key('whatsapp_from_contact_$npcId'),
            label: 'WhattApp’ten Yaz',
            icon: Icons.chat_bubble_outline_rounded,
            dense: true,
            variant: SoftButtonVariant.secondary,
            onPressed: () {
              Navigator.of(context).pop();
              openChatThread(rootContext, npcId);
            },
            expand: true,
          ),
        ],
      ),
    );
  }
}
