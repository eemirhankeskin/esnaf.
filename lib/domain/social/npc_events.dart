import '../content/content_models.dart';
import '../entities/game_state.dart';
import '../entities/social.dart';
import 'social_ops.dart';

/// Oyundaki önemli olayları ilgili NPC'nin kalıcı hafızasına önem puanıyla yazar.
abstract final class NpcEvents {
  static NpcState? linked(GameState state, GameContent content, String linkedId, String dialogueKind) {
    for (final def in content.npcs) {
      if (def.linkedId == linkedId && def.dialogueKind == dialogueKind) {
        return SocialOps.ensureNpc(state, def);
      }
    }
    return null;
  }

  static NpcState? employeeNpc(GameState state, GameContent content, String employeeName) {
    NpcDef? fallback;
    for (final def in content.npcs) {
      if (def.dialogueKind != 'employee') continue;
      fallback ??= def;
      if (def.name == employeeName) return SocialOps.ensureNpc(state, def);
    }
    return fallback == null ? null : SocialOps.ensureNpc(state, fallback);
  }

  static void record(
    GameState state,
    NpcState npc, {
    required int day,
    required String text,
    required int importance,
    String kind = 'event',
    int relationshipDelta = 0,
    int trustDelta = 0,
    int loyaltyDelta = 0,
    int needDelta = 0,
  }) {
    npc.addMemory(NpcMemory(day: day, text: text, kind: kind, importance: importance));
    if (relationshipDelta != 0) npc.relationship = (npc.relationship + relationshipDelta).clamp(0, 100);
    if (trustDelta != 0) npc.trust = (npc.trust + trustDelta).clamp(0, 100);
    if (loyaltyDelta != 0) npc.loyalty = (npc.loyalty + loyaltyDelta).clamp(0, 100);
    if (needDelta != 0) npc.needLevel = (npc.needLevel + needDelta).clamp(0, 100);
  }

  static void supplierOrdered({
    required GameState state,
    required GameContent content,
    required String supplierId,
    required String productName,
    required int quantity,
  }) {
    final npc = linked(state, content, supplierId, 'supplier');
    if (npc == null) return;
    final day = state.currentDayNumber;
    final lastOrderDay = npc.topicLastUsedAt['supplier_order_day'];
    npc.topicLastUsedAt['supplier_order_day'] = day;
    npc.needLevel = (npc.needLevel - 25).clamp(0, 100);
    if (lastOrderDay == day) return;
    record(
      state,
      npc,
      day: day,
      text: 'Senden $quantity adet $productName siparişi aldı.',
      importance: 35,
      relationshipDelta: 1,
      trustDelta: 1,
    );
  }

  static void salaryChanged({
    required GameState state,
    required GameContent content,
    required String employeeName,
    required bool raised,
  }) {
    final npc = employeeNpc(state, content, employeeName);
    if (npc == null) return;
    final day = state.currentDayNumber;
    if (raised) {
      record(
        state,
        npc,
        day: day,
        text: 'Maaşına zam yaptın.',
        importance: 55,
        relationshipDelta: 3,
        trustDelta: 2,
        loyaltyDelta: 2,
        needDelta: -40,
      );
    } else {
      record(
        state,
        npc,
        day: day,
        text: 'Maaşını düşürdün.',
        importance: 70,
        relationshipDelta: -5,
        trustDelta: -4,
        loyaltyDelta: -5,
        needDelta: 25,
      );
    }
  }

  static void loanLate({required GameState state, required GameContent content, required String bankId}) {
    final npc = linked(state, content, bankId, 'bank');
    if (npc == null) return;
    record(
      state,
      npc,
      day: state.currentDayNumber,
      text: 'Ödemeyi geciktirdin (kredi taksidi).',
      importance: 85,
      relationshipDelta: -3,
      trustDelta: -4,
      needDelta: 15,
    );
  }

  /// Maaş ödemesi yapılamadığında çalışan NPC'lerin hafızasına yazılır (3 günde bir).
  static void wagesUnpaid({
    required GameState state,
    required GameContent content,
    required List<String> employeeNames,
  }) {
    final day = state.currentDayNumber;
    for (final name in employeeNames) {
      final npc = employeeNpc(state, content, name);
      if (npc == null) continue;
      final last = npc.topicLastUsedAt['event:wages_unpaid'];
      if (last != null && day - last < 3) continue;
      npc.topicLastUsedAt['event:wages_unpaid'] = day;
      record(
        state,
        npc,
        day: day,
        text: 'Maaşını ödemedin.',
        importance: 90,
        relationshipDelta: -4,
        trustDelta: -5,
        loyaltyDelta: -4,
        needDelta: 20,
      );
    }
  }

  static void loanPaid({
    required GameState state,
    required GameContent content,
    required String bankId,
    required bool onTime,
  }) {
    final npc = linked(state, content, bankId, 'bank');
    if (npc == null) return;
    record(
      state,
      npc,
      day: state.currentDayNumber,
      text: onTime ? 'Kredi taksitini zamanında ödedin.' : 'Gecikmeli de olsa taksitini ödedin.',
      importance: onTime ? 55 : 45,
      relationshipDelta: 1,
      trustDelta: onTime ? 2 : 1,
      needDelta: -10,
    );
  }
}
