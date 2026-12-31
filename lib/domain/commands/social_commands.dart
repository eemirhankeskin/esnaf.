import '../../core/game_exception.dart';
import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/operations.dart';
import '../entities/phone.dart';
import '../entities/social.dart';
import '../finance/banking_ops.dart';
import '../finance/ledger.dart';
import '../social/dialogue_engine.dart';
import '../social/phone_topics.dart';
import '../social/social_ops.dart';
import 'command_outcome.dart';

/// Sohbet ve yaşam aktiviteleri. Muhasebe etkisi yoktur; yalnızca sosyal durum değişir.
abstract final class SocialCommands {
  /// Henüz tanışılmamış evren NPC'siyle tanışır; sosyal durumda kaydını
  /// oluşturur. Artık mesajlaşılabilir ve kişilerde görünür.
  static CommandOutcome meetNpc({
    required GameState base,
    required GameContent content,
    required String npcId,
  }) {
    final def = content.universeById[npcId];
    if (def == null) throw const GameException('Kişi bulunamadı.');
    if (base.social.npcs.containsKey(npcId)) {
      throw const GameException('Bu kişiyle zaten tanışıyorsun.');
    }
    final state = nextRevisionState(base);
    final npc = SocialOps.ensureNpc(state, def);
    final day = state.currentDayNumber;
    npc.lastInteractionDay = day;
    npc.relationship = (npc.relationship + 2).clamp(0, 100);
    npc.addMemory(NpcMemory(day: day, text: '${def.name} ile tanıştınız.', kind: 'meet', importance: 45));
    LedgerMath.assertBalanced(state);
    return CommandOutcome(
      state: state,
      journal: const [],
      message: '${def.name} ile tanıştın. Artık mesaj atabilirsin.',
    );
  }

  static CommandOutcome sendChatMessage({
    required GameState base,
    required GameContent content,
    required String npcId,
    required String optionId,
  }) {
    final def = SocialOps.npcDef(content, npcId);
    if (def == null) throw const GameException('Kişi bulunamadı.');
    if (!SocialOps.isMet(base, content, npcId)) {
      throw const GameException('Bu kişiyle henüz tanışmadın. Önce tanışman gerek.');
    }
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
    final location = option.location;
    if (location != null) {
      SocialOps.appendMessage(
        state,
        ChatMessage(
          id: state.allocateId('chat'),
          npcId: npcId,
          fromPlayer: false,
          text: 'Konum paylaştı: ${location['label']}',
          day: day,
          actionKind: 'location',
          actionData: Map<String, dynamic>.from(location),
        ),
      );
    }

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

  /// Telefonda seçilen konu hakkında görüşme yapar: 1 zaman bloğu harcar,
  /// arama kaydı oluşturur ve konuya bağlı sorunu/sosyal durumu çözer.
  static CommandOutcome callWithTopic({
    required GameState base,
    required GameContent content,
    required String npcId,
    required String topicId,
    required int durationSeconds,
  }) {
    final def = content.npcsById[npcId];
    if (def == null) throw const GameException('Kişi bulunamadı.');
    final topic = callTopicsFor(state: base, content: content, def: def).where((t) => t.id == topicId).firstOrNull;
    if (topic == null) throw const GameException('Bu konuşma konusu şu an uygun değil.');
    if (base.social.player.timeSlotsLeft <= 0) {
      throw const GameException('Bugün için zamanın kalmadı; biraz dinlenip yeni günü bekle.');
    }
    final day = base.currentDayNumber;
    final last = base.social.npcs[npcId]?.topicLastUsedAt['topic:${topic.id}'];
    if (last != null && day - last < topic.cooldownDays) {
      throw const GameException('Bu konuyu yakın zamanda konuştunuz; biraz zaman geçmesini bekle.');
    }
    final state = nextRevisionState(base);
    final player = state.social.player;
    player.timeSlotsLeft -= 1;
    state.syncClockWithSlots();
    final npc = SocialOps.ensureNpc(state, def);
    if (topic.relationshipDelta != 0) npc.relationship = (npc.relationship + topic.relationshipDelta).clamp(0, 100);
    if (topic.trustDelta != 0) npc.trust = (npc.trust + topic.trustDelta).clamp(0, 100);
    if (topic.loyaltyDelta != 0) npc.loyalty = (npc.loyalty + topic.loyaltyDelta).clamp(0, 100);
    if (topic.needDelta != 0) npc.needLevel = (npc.needLevel + topic.needDelta).clamp(0, 100);
    npc.lastInteractionDay = day;
    npc.topicLastUsedAt['topic:${topic.id}'] = day;
    npc.addMemory(
      NpcMemory(
        day: day,
        text: topic.memoryText ?? 'Telefonla ${topic.label.toLowerCase()} konuştun.',
        kind: 'call',
        importance: 45,
      ),
    );
    if (topic.satisfactionDelta != 0) {
      Employee? employee;
      for (final e in state.employees) {
        if (e.name == def.name) {
          employee = e;
          break;
        }
        employee ??= e;
      }
      if (employee != null) {
        employee.satisfaction = (employee.satisfaction + topic.satisfactionDelta).clamp(5, 98);
        employee.loyalty = (employee.loyalty + (topic.loyaltyDelta > 0 ? topic.loyaltyDelta : 1)).clamp(5, 98);
      }
    }
    if (topic.reputationDelta != 0) {
      state.company.reputation = (state.company.reputation + topic.reputationDelta).clamp(0, 100);
    }
    if (topic.segmentSatisfactionDelta != 0) {
      for (final metric in state.customers.segments.values) {
        metric.satisfaction = (metric.satisfaction + topic.segmentSatisfactionDelta).clamp(5, 98);
      }
    }
    if (topic.bankPoints != 0 && def.linkedId != null && content.banksById.containsKey(def.linkedId)) {
      BankingOps.addPoints(state, def.linkedId!, topic.bankPoints);
    }
    if (topic.breachReliefDays > 0) {
      final lease = state.contracts.activeLease;
      if (lease != null && (def.linkedId == null || lease.propertyId == def.linkedId)) {
        lease.breachDays = (lease.breachDays - topic.breachReliefDays).clamp(0, 999);
      }
    }
    for (final m in state.social.messages) {
      if (m.npcId == npcId) m.read = true;
    }
    final seconds = durationSeconds < 1 ? 1 : durationSeconds;
    state.phone.calls.add(
      PhoneCall(
        id: state.allocateId('call'),
        npcId: npcId,
        day: day,
        durationSeconds: seconds,
      ),
    );
    if (state.phone.calls.length > 60) {
      state.phone.calls.removeRange(0, state.phone.calls.length - 60);
    }
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: topic.reply);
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
      throw const GameException('Bugün için zamanın kalmadı; biraz dinlenip yeni günü bekle.');
    }
    final state = nextRevisionState(base);
    final player = state.social.player;
    player.timeSlotsLeft -= 1;
    state.syncClockWithSlots();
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
      throw const GameException('Bugün için zamanın kalmadı; biraz dinlenip yeni günü bekle.');
    }
    final state = nextRevisionState(base);
    final player = state.social.player;
    player.timeSlotsLeft -= 1;
    state.syncClockWithSlots();
    player.energy = (player.energy + 16).clamp(0, 100);
    player.morale = (player.morale + 3).clamp(0, 100);
    player.socialNeed = (player.socialNeed - 1).clamp(0, 100);
    LedgerMath.assertBalanced(state);
    return CommandOutcome(state: state, journal: const [], message: 'Evde dinlendin; enerjin yükseldi.');
  }
}
