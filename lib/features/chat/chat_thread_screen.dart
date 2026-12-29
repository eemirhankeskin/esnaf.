import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/social.dart';
import '../../domain/social/dialogue_engine.dart';
import '../../domain/social/npc_utility_ai.dart';
import '../../domain/social/social_ops.dart';
import '../shared/soft_widgets.dart';

/// Bir kişiyle birebir sohbet ekranını açar. Hem Sohbet hem Yaşam sekmesinden kullanılır.
Future<void> openChatThread(BuildContext context, String npcId) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ChatThreadScreen(npcId: npcId)),
  );
}

class ChatThreadScreen extends ConsumerStatefulWidget {
  const ChatThreadScreen({super.key, required this.npcId});

  final String npcId;

  @override
  ConsumerState<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends ConsumerState<ChatThreadScreen> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _textCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final session = ref.read(gameSessionProvider).valueOrNull;
      if (session == null) return;
      if (session.state.social.messages.any((m) => m.npcId == widget.npcId && !m.read)) {
        ref.read(gameSessionProvider.notifier).markChatRead(widget.npcId);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    });
  }

  Future<void> _send(String optionId) async {
    final result = await ref.read(gameSessionProvider.notifier).sendChatMessage(widget.npcId, optionId);
    if (!mounted) return;
    if (!result.ok) {
      showAppSnack(context, result.message, error: true);
      return;
    }
    _scrollToEnd();
  }

  Future<void> _spendTime() async {
    final result = await ref.read(gameSessionProvider.notifier).spendTimeWithNpc(widget.npcId);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
    if (result.ok) _scrollToEnd();
  }

  Future<void> _sendText(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    final result = await ref.read(gameSessionProvider.notifier).sendChatText(widget.npcId, text);
    if (!mounted) return;
    _textCtrl.clear();
    if (!result.ok) {
      showAppSnack(context, result.message, error: true);
      return;
    }
    _scrollToEnd();
  }

  Future<void> _runAction(ChatMessage message) async {
    final result = await ref.read(gameSessionProvider.notifier).executeChatAction(widget.npcId, message.id);
    if (!mounted) return;
    showAppSnack(context, result.message, error: !result.ok);
    if (result.ok) _scrollToEnd();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final def = content.npcsById[widget.npcId];
    if (def == null) {
      return const Scaffold(backgroundColor: AppColors.bgTop, body: Center(child: Text('Kişi bulunamadı.', style: AppText.meta)));
    }
    final state = session.state;
    final clock = session.clock;
    final npc = SocialOps.viewNpc(state, def);
    final messages = state.social.messagesFor(def.id);
    final options = DialogueEngine.optionsFor(state: state, content: content, def: def);
    final canSpendTime = def.category == 'aile' || def.category == 'sosyal';
    final canType = def.dialogueKind == 'supplier' || def.dialogueKind == 'bank' || def.dialogueKind == 'landlord';
    final busy = session.busy;
    final recentMemories = [...npc.memories]..sort((a, b) {
        final byImportance = b.importance.compareTo(a.importance);
        return byImportance != 0 ? byImportance : b.day.compareTo(a.day);
      });
    final topMemories = recentMemories.take(4).toList();
    final goal = NpcUtilityAi.goalFor(state: state, content: content, def: def, npc: npc, targetDay: state.currentDayNumber);

    return Scaffold(
      backgroundColor: AppColors.bgTop,
      body: SoftGradient(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 20, 6),
                    child: Row(
                      children: [
                        const CircleBackButton(key: Key('subpage_back')),
                        const SizedBox(width: 10),
                        InitialsAvatar(name: def.name, size: 40),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(def.name, style: AppText.cardTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(
                                '${def.role} · ${SocialOps.categoryLabel(def.category)}',
                                style: AppText.small,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                    child: SoftCard(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          Expanded(child: ProgressStat(label: 'Güven', progress: npc.trust / 100, valueText: '${npc.trust}')),
                          const SizedBox(width: 12),
                          Expanded(child: ProgressStat(label: 'İlişki', progress: npc.relationship / 100, valueText: '${npc.relationship}')),
                          const SizedBox(width: 12),
                          Expanded(child: ProgressStat(label: 'Sadakat', progress: npc.loyalty / 100, valueText: '${npc.loyalty}')),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                      children: [
                        SoftCard(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                          color: const Color(0xFFF3F7FF),
                          radius: 18,
                          child: Row(
                            children: [
                              const Icon(Icons.flag_outlined, size: 17, color: AppColors.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Gündem: ${goal.label}', style: AppText.small.copyWith(color: AppColors.text, fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 5),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(99),
                                      child: LinearProgressIndicator(
                                        value: (goal.needLevel / 100).clamp(0.0, 1.0).toDouble(),
                                        minHeight: 6,
                                        backgroundColor: const Color(0xFFE1E8F3),
                                        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('${goal.needLevel}/100', style: AppText.small),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(def.bio, style: AppText.small, textAlign: TextAlign.center),
                        if (topMemories.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          SoftCard(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                            color: const Color(0xFFF3F7FF),
                            radius: 18,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Hafıza', style: AppText.label),
                                const SizedBox(height: 4),
                                for (final m in topMemories)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      '• ${m.text} (${clock.shortDateForDayNumber(m.day == 0 ? 1 : m.day)})',
                                      style: AppText.small,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        if (messages.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            child: Text(
                              'Henüz mesaj yok. Aşağıdaki konulardan birini seçerek sohbete başla.',
                              style: AppText.meta,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        for (var i = 0; i < messages.length; i++) ...[
                          if (i == 0 || messages[i - 1].day != messages[i].day)
                            Padding(
                              padding: const EdgeInsets.only(top: 6, bottom: 8),
                              child: Center(
                                child: SoftPill.neutral(clock.shortDateForDayNumber(messages[i].day == 0 ? 1 : messages[i].day)),
                              ),
                            ),
                          if (messages[i].hasAction)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _MessageBubble(message: messages[i]),
                                const SizedBox(height: 6),
                                if (messages[i].actionDone)
                                  const Padding(
                                    padding: EdgeInsets.only(left: 4),
                                    child: SoftPill.success('Uygulandı', icon: Icons.check_circle_outline_rounded, fontSize: 11),
                                  )
                                else
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: SoftButton(
                                      key: Key('chat_action_${messages[i].id}'),
                                      label: (messages[i].actionData?['label'] as String?) ?? 'Uygula',
                                      icon: Icons.bolt_rounded,
                                      dense: true,
                                      onPressed: busy ? null : () => _runAction(messages[i]),
                                    ),
                                  ),
                              ],
                            )
                          else
                            _MessageBubble(message: messages[i]),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (canSpendTime) ...[
                          SoftButton(
                            key: const Key('chat_spend_time_button'),
                            label: state.social.player.timeSlotsLeft <= 0
                                ? 'Bugün için zamanın kalmadı'
                                : 'Birlikte vakit geçir · 1 zaman bloğu',
                            icon: Icons.hourglass_bottom_rounded,
                            dense: true,
                            variant: SoftButtonVariant.secondary,
                            onPressed: busy || state.social.player.timeSlotsLeft <= 0 ? null : _spendTime,
                          ),
                          const SizedBox(height: 8),
                        ],
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final o in options)
                              SoftButton(
                                key: Key('chat_option_${o.id}'),
                                label: o.label,
                                dense: true,
                                onPressed: busy ? null : () => _send(o.id),
                              ),
                          ],
                        ),
                        if (canType) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('chat_message_field'),
                                  controller: _textCtrl,
                                  enabled: !busy,
                                  textInputAction: TextInputAction.send,
                                  onSubmitted: _sendText,
                                  decoration: InputDecoration(
                                    hintText: def.dialogueKind == 'supplier'
                                        ? 'Ör. yarına 20 tane cips istiyorum'
                                        : (def.dialogueKind == 'bank' ? 'Ör. 10.000 TL yatır' : 'Ör. kirayı 45 bin yapalım'),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Material(
                                color: AppColors.primary,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  key: const Key('chat_send_button'),
                                  customBorder: const CircleBorder(),
                                  onTap: busy ? null : () => _sendText(_textCtrl.text),
                                  child: const SizedBox(width: 44, height: 44, child: Icon(Icons.send_rounded, color: Colors.white, size: 19)),
                                ),
                              ),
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
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromPlayer;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 285),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: mine ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 4),
              bottomRight: Radius.circular(mine ? 4 : 18),
            ),
            boxShadow: const [BoxShadow(color: Color(0x12506B8F), blurRadius: 12, offset: Offset(0, 5))],
          ),
          child: Text(
            message.text,
            style: AppText.body.copyWith(color: mine ? Colors.white : AppColors.text, fontSize: 14.5),
          ),
        ),
      ),
    );
  }
}
