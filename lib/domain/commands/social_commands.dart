import '../../core/game_exception.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/social.dart';
import '../finance/ledger.dart';
import '../social/dialogue_engine.dart';
import '../social/social_ops.dart';
import 'command_outcome.dart';

/// Sohbet ve yaşam aktiviteleri. Muhasebe etkisi yoktur; yalnızca sosyal durum değişir.
abstract final class SocialCommands {
  static CommandOutcome sendChatMessage({
    required GameState base,
    required GameContent content,
    required String npcId,
    required String optionId,
  }) {
    final def = content.npcsById[npcId];
    if (def == null) throw const GameException('Kişi bulunamadı.');
    final option = DialogueEngine.optionById(state: base, content: content, def: def, optionId: optionId);
    if (option == null) {
      throw const GameException('Bu konu şu an uygun değil; biraz zaman geçmesini bekleyebilirsin.');
    }

    final state = nextRevisionState(base);
    final npc = SocialOps.ensureNpc(state, def);
    final day = state.currentDayNumber;
    for (final m in state.social.messages) {
      if (m.npcId == npcId) m.read = true;
    }
    SocialOps.appendMessage(
      state,
      ChatMessage(id: state.allocateId('chat'), npcId: npcId, fromPlayer: true, text: option.playerText, day: day),
    );
    SocialOps.appendMessage(
      state,
      ChatMessage(id: state.allocateId('chat'), npcId: npcId, fromPlayer: false, text: option.replyText, day: day),
    );

    npc.trust = (npc.trust + option.trustDelta).clamp(0, 100);
    npc.relationship = (npc.relationship + option.relationshipDelta).clamp(0, 100);
    npc.loyalty = (npc.loyalty + option.loyaltyDelta).clamp(0, 100);
    npc.lastInteractionDay = day;
    npc.needLevel = (npc.needLevel - 15).clamp(0, 100);
    npc.topicLastUsedAt['${def.id}:${option.id}'] = day;
    if (option.memory != null) {
      npc.addMemory(NpcMemory(day: day, text: option.memory!, kind: 'chat'));
    }
    // Müşteri diyalogları şirket itibarına ve segment memnuniyetine yansır.
    if (option.reputationDelta != 0) {
      state.company.reputation = (state.company.reputation + option.reputationDelta).clamp(0, 100);
    }
    if (option.satisfactionDelta != 0) {
      for (final metric in state.customers.segments.values) {
        metric.satisfaction = (metric.satisfaction + option.satisfactionDelta).clamp(5, 98);
      }
    }
    state.social.player.socialNeed = (state.social.player.socialNeed + 1).clamp(0, 100);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: '');
  }

  /// Yakın bir kişiyle zaman geçirir: 1 zaman bloğu harcar, ilişkiyi güçlendirir.
  static CommandOutcome spendTimeWithNpc({
    required GameState base,
    required GameContent content,
    required String npcId,
  }) {
    final def = content.npcsById[npcId];
    if (def == null) throw const GameException('Kişi bulunamadı.');
    if (def.category != 'aile' && def.category != 'sosyal') {
      throw const GameException('Zaman geçirme seçeneği şimdilik aile ve arkadaşlar için geçerli.');
    }
    final basePlayer = base.social.player;
    if (basePlayer.timeSlotsLeft <= 0) {
      throw const GameException('Bugün için zamanın kalmadı. “Devam Et” ile günü kapatabilirsin.');
    }
    final state = nextRevisionState(base);
    final player = state.social.player;
    player.timeSlotsLeft -= 1;
    final npc = SocialOps.ensureNpc(state, def);
    final day = state.currentDayNumber;
    for (final m in state.social.messages) {
      if (m.npcId == npcId) m.read = true;
    }
    npc.needLevel = (npc.needLevel - 40).clamp(0, 100);
    npc.relationship = (npc.relationship + 5).clamp(0, 100);
    npc.trust = (npc.trust + 2).clamp(0, 100);
    npc.loyalty = (npc.loyalty + 1).clamp(0, 100);
    npc.lastInteractionDay = day;
    npc.addMemory(NpcMemory(day: day, text: 'Birlikte vakit geçirdiniz.', kind: 'time'));
    player.energy = (player.energy - 5).clamp(0, 100);
    player.socialNeed = (player.socialNeed + 10).clamp(0, 100);
    player.morale = (player.morale + 3).clamp(0, 100);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${def.name} ile güzel vakit geçirdin. İlişkin güçlendi.',
    );
  }

  /// Bir kişinin kendiliğinden gelen mesajlarını okundu işaretler.
  static CommandOutcome markChatRead({
    required GameState base,
    required String npcId,
  }) {
    final state = nextRevisionState(base);
    for (final m in state.social.messages) {
      if (m.npcId == npcId) m.read = true;
    }
    return CommandOutcome(state: state, journal: const [], message: '');
  }

  /// Evde dinlenir: 1 zaman bloğu harcar, enerji ve morali yükseltir.
  static CommandOutcome restAtHome({
    required GameState base,
    required GameContent content,
  }) {
    if (base.social.player.timeSlotsLeft <= 0) {
      throw const GameException('Bugün için zamanın kalmadı. “Devam Et” ile günü kapatabilirsin.');
    }
    final state = nextRevisionState(base);
    final player = state.social.player;
    player.timeSlotsLeft -= 1;
    player.energy = (player.energy + 16).clamp(0, 100);
    player.morale = (player.morale + 3).clamp(0, 100);
    player.socialNeed = (player.socialNeed - 1).clamp(0, 100);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Evde dinlendin; enerjin yükseldi.');
  }
}
