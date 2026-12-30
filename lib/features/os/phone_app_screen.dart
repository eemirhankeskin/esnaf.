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

/// iOS Telefon benzeri uygulama: kişi listesi ve arama sayfası.
class PhoneAppScreen extends StatelessWidget {
  const PhoneAppScreen({super.key, required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final content = session.content;
    final state = session.state;
    final categories = SocialOps.categoryOrder.where((c) => content.npcs.any((n) => n.category == c)).toList();
    final sorted = [...content.npcs]..sort((a, b) {
        final ia = SocialOps.categoryOrder.indexOf(a.category);
        final ib = SocialOps.categoryOrder.indexOf(b.category);
        return ia == ib ? 0 : ia.compareTo(ib);
      });

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
      children: [
        Container(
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
        ),
        const SizedBox(height: 10),
        if (state.phone.calls.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
            child: Text('Son Aramalar · ${state.phone.calls.length}', style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
          ),
          Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                for (var i = 0; i < state.phone.calls.length && i < 5; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 62, color: AppColors.divider),
                  Builder(builder: (context) {
                    final call = state.phone.calls[state.phone.calls.length - 1 - i];
                    final npc = content.npcsById[call.npcId];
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
        for (final c in categories) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
            child: Text('${SocialOps.categoryLabel(c)} · ${content.npcs.where((n) => n.category == c).length}', style: AppText.small.copyWith(fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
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
                                  Text(npc.role, style: AppText.small, maxLines: 1, overflow: TextOverflow.ellipsis),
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
    final def = session.content.npcsById[npcId];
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
      subtitle: '${def.role} · ${SocialOps.categoryLabel(def.category)}',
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
