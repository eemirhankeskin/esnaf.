import 'dart:math' as math;

import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/phone.dart';
import '../entities/social.dart';
import '../phone/phone_ops.dart';
import '../social/npc_utility_ai.dart';

/// Gün sonu yaşam güncellemesi: zaman bloklarını yeniler, enerjiyi toparlar,
/// sosyal ihtiyacı yavaşça azaltır ve ihmal edilen yakın ilişkileri zayıflatır.
abstract final class SocialEngine {
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
  }) {
    final player = state.social.player;
    player.timeSlotsLeft = PlayerState.maxTimeSlots;
    player.energy = math.min(100, player.energy + 18);
    player.socialNeed = math.max(0, player.socialNeed - 2);

    for (final def in content.npcs) {
      if (def.category != 'aile' && def.category != 'sosyal') continue;
      final npc = state.social.npcs[def.id];
      if (npc == null) continue;
      // Yeni oyunda hiç etkileşim olmadıysa ilk günü başlangıç kabul et.
      final last = npc.lastInteractionDay == 0 ? 1 : npc.lastInteractionDay;
      final gap = targetDay - last;
      if (gap >= 3) {
        npc.relationship = math.max(0, npc.relationship - 1);
        if (gap.isEven) npc.trust = math.max(0, npc.trust - 1);
      }
    }

    // İhtiyaç/hedef güncellemesi, olay hafızası ve NPC inisiyatifi (utility AI).
    NpcUtilityAi.run(state: state, content: content, targetDay: targetDay);
    _incomingCall(state, content, targetDay);
  }

  /// Üç günde bir yakın çevreden biri oyuncuyu arar; ulaşılamazsa cevapsız
  /// arama kaydı ve Telefon bildirimi oluşur (deterministik).
  static void _incomingCall(GameState state, GameContent content, int targetDay) {
    if (targetDay <= 0 || targetDay % 3 != 0) return;
    final alreadyToday = state.phone.calls.any((c) => c.day == targetDay && !c.outgoing);
    if (alreadyToday) return;
    NpcDef? caller;
    var bestGap = -1;
    for (final def in content.npcs) {
      if (def.category != 'aile' && def.category != 'sosyal') continue;
      final npc = state.social.npcs[def.id];
      final last = npc == null || npc.lastInteractionDay == 0 ? 1 : npc.lastInteractionDay;
      final gap = targetDay - last;
      if (gap > bestGap) {
        bestGap = gap;
        caller = def;
      }
    }
    if (caller == null) return;
    state.phone.calls.add(
      PhoneCall(
        id: state.allocateId('call'),
        npcId: caller.id,
        day: targetDay,
        durationSeconds: 0,
        outgoing: false,
        missed: true,
      ),
    );
    if (state.phone.calls.length > 60) {
      state.phone.calls.removeRange(0, state.phone.calls.length - 60);
    }
    PhoneOps.pushNotification(
      state,
      appId: 'phone',
      title: caller.name,
      body: 'Cevapsız arama · seni aradı.',
    );
  }
}
