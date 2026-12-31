import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/session/game_session.dart';
import '../../application/session/providers.dart';
import '../../core/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/social.dart';
import '../../domain/social/dialogue_engine.dart';
import '../../domain/social/npc_utility_ai.dart';
import '../../domain/social/social_ops.dart';
import '../os/os_router.dart';
import '../shared/soft_widgets.dart';
import 'chat_screen.dart' show avatarPalette, waGreen, waGreenDark, waLight;

/// Mesaj kimliğinden deterministik saat üretir (08:00–21:00 arası).
String messageTimeLabel(ChatMessage message) {
  var h = 0;
  for (final c in message.id.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  final minutes = 8 * 60 + (h % (13 * 60));
  final hh = (minutes ~/ 60).toString().padLeft(2, '0');
  final mm = (minutes % 60).toString().padLeft(2, '0');
  return '$hh:$mm';
}

/// Bir kişiyle birebir sohbet ekranını açar. WhattApp içindeyken doğrudan sohbet
/// sayfasını açar; diğer uygulamalardan çağrıldığında WhattApp uygulamasını bu
/// kişinin sohbetiyle başlatır (mesajlaşma her zaman WhattApp'da yürür).
Future<void> openChatThread(BuildContext context, String npcId) {
  if (OsAppScope.of(context) == 'whatsapp') {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ChatThreadScreen(npcId: npcId)),
    );
  }
  if (OsRouter.isReady) {
    OsRouter.openChat(npcId);
    return Future.value();
  }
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

  void _openMapLocation(ChatMessage message) {
    final data = message.actionData ?? const <String, dynamic>{};
    final lat = (data['lat'] as num?)?.toDouble();
    final lon = (data['lon'] as num?)?.toDouble();
    if (lat == null || lon == null) return;
    OsRouter.openMap(MapOpenTarget(
      id: (data['targetId'] as String?) ?? 'location_${message.id}',
      name: (data['label'] as String?) ?? 'Konum',
      lat: lat,
      lon: lon,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(gameSessionProvider).valueOrNull;
    if (session == null) return const SizedBox.shrink();
    final content = session.content;
    final def = SocialOps.npcDef(content, widget.npcId);
    if (def == null) {
      return const Scaffold(backgroundColor: Colors.white, body: Center(child: Text('Kişi bulunamadı.', style: AppText.meta)));
    }
    final state = session.state;
    if (!SocialOps.isMet(state, content, def.id)) {
      return Scaffold(
        backgroundColor: const Color(0xFFE9F1EA),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                key: const Key('chat_not_met'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline_rounded, size: 42, color: Colors.grey.shade600),
                  const SizedBox(height: 10),
                  Text('${def.name} ile henüz tanışmadın', style: AppText.cardTitle, textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  const Text('Mesaj atabilmek için önce biriyle tanışman gerek.', style: AppText.meta, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final clock = session.clock;
    final npc = SocialOps.viewNpc(state, def);
    final messages = state.social.messagesFor(def.id);
    final options = DialogueEngine.optionsFor(state: state, content: content, def: def);
    final canSpendTime = def.category == 'aile' || def.category == 'sosyal';
    final canType = def.dialogueKind == 'supplier' ||
        def.dialogueKind == 'bank' ||
        def.dialogueKind == 'landlord' ||
        def.dialogueKind == 'mechanic';
    final busy = session.busy;
    final goal = NpcUtilityAi.goalFor(state: state, content: content, def: def, npc: npc, targetDay: state.currentDayNumber);
    final palette = avatarPalette(def.id);

    return Scaffold(
      backgroundColor: const Color(0xFFE9F1EA),
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          // WhatsApp yeşil başlığı
          Container(
            color: waGreen,
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  SizedBox(
                    height: 22,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          const Spacer(),
                          Icon(Icons.wifi_rounded, size: 13, color: Colors.white.withValues(alpha: 0.9)),
                          const SizedBox(width: 5),
                          Icon(Icons.battery_full_rounded, size: 15, color: Colors.white.withValues(alpha: 0.9)),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 2, 6, 8),
                    child: Row(
                      children: [
                        IconButton(
                          key: const Key('subpage_back'),
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 24),
                          tooltip: 'Geri',
                        ),
                        InitialsAvatar(name: def.name, size: 38, background: palette.$1, foreground: palette.$2),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                def.name,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white, decoration: TextDecoration.none),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${def.role} · ${npc.lastInteractionDay >= state.day || state.day == 0 ? 'çevrimiçi' : 'son görülme ${clock.shortDateForDayNumber(npc.lastInteractionDay)}'}',
                                style: const TextStyle(fontSize: 11.5, color: Color(0xFFD6F5E2)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.call_outlined, color: Colors.white, size: 21),
                        const SizedBox(width: 16),
                        const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.more_vert_rounded, color: Colors.white, size: 21)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Gündem şeridi (güven/ilişki barları yalnızca Telefon uygulamasında gösterilir)
          Container(
            color: const Color(0xFF1D9A5B),
            padding: const EdgeInsets.fromLTRB(14, 7, 14, 8),
            child: Row(
              children: [
                const Icon(Icons.flag_outlined, size: 13, color: Color(0xFFD6F5E2)),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Gündem: ${goal.label} · ${goal.needLevel}/100',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
              children: [
                if (messages.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 24),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        decoration: BoxDecoration(color: const Color(0xFFFFF3C4), borderRadius: BorderRadius.circular(10)),
                        child: const Text(
                          'Henüz mesaj yok. Aşağıdaki hazır yanıtlardan birini seçerek sohbete başla.',
                          style: TextStyle(fontSize: 12, color: Color(0xFF5C4B00)),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                for (var i = 0; i < messages.length; i++) ...[
                  if (i == 0 || messages[i - 1].day != messages[i].day)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 10),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(color: const Color(0xFFFFFFFF).withValues(alpha: 0.85), borderRadius: BorderRadius.circular(8)),
                          child: Text(clock.shortDateForDayNumber(messages[i].day == 0 ? 1 : messages[i].day), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF66756A))),
                        ),
                      ),
                    ),
                  _MessageBubble(message: messages[i], mineColor: const Color(0xFFD9FDD3)),
                  if (messages[i].hasAction) ...[
                    const SizedBox(height: 6),
                    if (messages[i].actionKind == 'location')
                      Align(
                        alignment: Alignment.centerLeft,
                        child: GestureDetector(
                          key: Key('chat_go_${messages[i].id}'),
                          onTap: () => _openMapLocation(messages[i]),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(color: waGreen, borderRadius: BorderRadius.circular(10)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.location_on_rounded, size: 15, color: Colors.white),
                                const SizedBox(width: 4),
                                Text(
                                  'Git · ${messages[i].actionData?['label'] ?? 'Konum'}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                    Align(
                      alignment: messages[i].fromPlayer ? Alignment.centerRight : Alignment.centerLeft,
                      child: messages[i].actionDone
                          ? Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(color: waLight, borderRadius: BorderRadius.circular(99)),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.check_circle_outline_rounded, size: 14, color: waGreen),
                                  SizedBox(width: 4),
                                  Text('Uygulandı', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: waGreen)),
                                ],
                              ),
                            )
                          : GestureDetector(
                              key: Key('chat_action_${messages[i].id}'),
                              onTap: busy ? null : () => _runAction(messages[i]),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(color: waGreen, borderRadius: BorderRadius.circular(10)),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.bolt_rounded, size: 15, color: Colors.white),
                                    const SizedBox(width: 4),
                                    Text(
                                      (messages[i].actionData?['label'] as String?) ?? 'Uygula',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ],
                  const SizedBox(height: 4),
                ],
                if (def.dialogueKind == 'supplier') _OrderSummaryCard(session: session, supplierId: def.linkedId),
              ],
            ),
          ),
          // Hızlı yanıtlar + mesaj kutusu
          Container(
            decoration: const BoxDecoration(color: Color(0xFFF3F7F3)),
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canSpendTime)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: GestureDetector(
                      key: const Key('chat_spend_time_button'),
                      onTap: busy || state.social.player.timeSlotsLeft <= 0 ? null : _spendTime,
                      child: Container(
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: const Color(0xFFCFE3D4)),
                        ),
                        child: Text(
                          state.social.player.timeSlotsLeft <= 0
                              ? 'Bugün için zamanın kalmadı'
                              : 'Birlikte vakit geçir · 1 zaman bloğu',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: waGreen),
                        ),
                      ),
                    ),
                  ),
                if (options.isNotEmpty)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 150),
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final o in options)
                            GestureDetector(
                              key: Key('chat_option_${o.id}'),
                              onTap: busy ? null : () => _send(o.id),
                              child: Container(
                                height: 32,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: const Color(0xFFB9DFC5)),
                                ),
                                child: Text(
                                  o.label,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: waGreenDark, decoration: TextDecoration.none),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (canType) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: const Color(0xFFE0E8E0)),
                          ),
                          child: Row(
                            children: [
                              const SizedBox(width: 6),
                              const Icon(Icons.emoji_emotions_outlined, size: 21, color: Color(0xFF7E8E81)),
                              Expanded(
                                child: TextField(
                                  key: const Key('chat_message_field'),
                                  controller: _textCtrl,
                                  enabled: !busy,
                                  textInputAction: TextInputAction.send,
                                  onSubmitted: _sendText,
                                  style: const TextStyle(fontSize: 14),
                                  decoration: InputDecoration(
                                    hintText: def.dialogueKind == 'supplier'
                                        ? 'Mesaj yaz · ör. yarına 20 tane cips'
                                        : def.dialogueKind == 'bank'
                                            ? 'Mesaj yaz · ör. 10.000 TL yatır'
                                            : def.dialogueKind == 'mechanic'
                                                ? 'Mesaj yaz · ör. bakım yap / tamir et'
                                                : 'Mesaj yaz · ör. kirayı 45 bin yapalım',
                                    hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF93A096)),
                                    isDense: true,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        key: const Key('chat_send_button'),
                        onTap: busy ? null : () => _sendText(_textCtrl.text),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(color: waGreen, shape: BoxShape.circle, boxShadow: [BoxShadow(color: waGreen.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 3))]),
                          child: const Icon(Icons.send_rounded, color: Colors.white, size: 19),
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
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.mineColor});

  final ChatMessage message;
  final Color mineColor;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromPlayer;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 292),
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 8, 10, 6),
          decoration: BoxDecoration(
            color: mine ? mineColor : Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(12),
              topRight: const Radius.circular(12),
              bottomLeft: Radius.circular(mine ? 12 : 3),
              bottomRight: Radius.circular(mine ? 3 : 12),
            ),
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 2, offset: Offset(0, 1))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(message.text, style: const TextStyle(fontSize: 14, height: 1.32, color: Color(0xFF17251B), decoration: TextDecoration.none)),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(messageTimeLabel(message), style: const TextStyle(fontSize: 9.5, color: Color(0xFF8C9A8F), decoration: TextDecoration.none)),
                  if (mine) ...[
                    const SizedBox(width: 3),
                    Icon(message.read ? Icons.done_all_rounded : Icons.done_rounded, size: 13, color: message.read ? const Color(0xFF53BDEB) : const Color(0xFF8C9A8F)),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tedarikçi sohbetlerinde bekleyen siparişin özet kartı (ürün, teslim, tutar).
class _OrderSummaryCard extends StatelessWidget {
  const _OrderSummaryCard({required this.session, required this.supplierId});

  final GameSession session;
  final String? supplierId;

  @override
  Widget build(BuildContext context) {
    if (supplierId == null) return const SizedBox.shrink();
    final state = session.state;
    final orders = state.orders.where((o) => o.supplierId == supplierId).toList();
    if (orders.isEmpty) return const SizedBox.shrink();
    final order = orders.last;
    final content = session.content;
    final productName = content.productName(order.productId);
    final clock = session.clock;
    final arrival = clock.shortDateForDayNumber(order.arrivalDay);
    final qtyText = '${order.quantity} adet';

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFCDE8D4)),
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: waLight, borderRadius: BorderRadius.circular(99)),
                    child: const Text('Sipariş özeti', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: waGreen)),
                  ),
                  const Spacer(),
                  const Icon(Icons.local_shipping_outlined, size: 17, color: waGreen),
                ],
              ),
              const SizedBox(height: 8),
              Text(productName, style: AppText.bodyStrong),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: _SummaryCell(label: 'Miktar', value: qtyText)),
                  Expanded(child: _SummaryCell(label: 'Teslim', value: arrival)),
                  Expanded(child: _SummaryCell(label: 'Tutar', value: formatMoney(order.totalCostKurus, whole: true))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Color(0xFF7D8C82), fontWeight: FontWeight.w600)),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1E2B21))),
        ),
      ],
    );
  }
}
