import 'dart:math' as math;

import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/social.dart';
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
  }
}
