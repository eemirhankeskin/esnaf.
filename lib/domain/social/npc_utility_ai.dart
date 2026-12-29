import '../../core/money.dart';
import '../content/content_models.dart';
import '../engine/market_math.dart';
import '../entities/finance.dart';
import '../entities/game_state.dart';
import '../entities/operations.dart';
import '../entities/social.dart';
import '../finance/bank_math.dart';
import '../finance/ledger.dart';
import 'npc_events.dart';
import 'social_ops.dart';

/// NPC'nin puanladığı tek bir eylem adayı.
class NpcAction {
  const NpcAction({
    required this.id,
    required this.score,
    required this.message,
    this.memoryText,
    this.memoryImportance = 30,
    this.cooldownDays = 4,
    this.relationshipDelta = 0,
    this.trustDelta = 0,
    this.loyaltyDelta = 0,
    this.needDelta = 0,
    this.actionKind,
    this.actionData,
  });

  final String id;
  final double score;
  final String message;
  final String? memoryText;
  final int memoryImportance;
  final int cooldownDays;
  final int relationshipDelta;
  final int trustDelta;
  final int loyaltyDelta;
  final int needDelta;

  /// Mesaja bağlanacak işlem türü (`order`, `discount`) ve parametreleri.
  final String? actionKind;
  final Map<String, dynamic>? actionData;
}

class NpcGoalInfo {
  const NpcGoalInfo(this.label, this.needLevel);
  final String label;
  final int needLevel;
}

class _NpcContext {
  const _NpcContext(this.label, this.need, this.actions);
  final String label;
  final int need;
  final List<NpcAction> actions;
}

/// Deterministik utility AI: her NPC'nin ihtiyacı hesaplanır, olası eylemler puanlanır,
/// eşiği geçen en yüksek puanlı eylem seçilir. NPC gerekirse kendiliğinden mesaj atar.
abstract final class NpcUtilityAi {
  static const int decisionThreshold = 45;

  /// Arayüzde gösterilecek gündem etiketi ve ihtiyaç seviyesi.
  static NpcGoalInfo goalFor({
    required GameState state,
    required GameContent content,
    required NpcDef def,
    required NpcState npc,
    required int targetDay,
  }) {
    final ctx = _context(state, content, def, npc, targetDay);
    return NpcGoalInfo(ctx.label, ctx.need);
  }

  /// Günlük sosyal fazda çağrılır: doğum günü olayları, ihtiyaç güncellemesi, inisiyatif.
  static void run({
    required GameState state,
    required GameContent content,
    required int targetDay,
  }) {
    final date = state.clock.dateForDayNumber(targetDay);
    for (final def in content.npcs) {
      final npc = SocialOps.ensureNpc(state, def);
      final birthdayMessageSent = _checkBirthday(state, def, npc, targetDay, date);
      final ctx = _context(state, content, def, npc, targetDay);
      npc.needLevel = ctx.need;
      if (!birthdayMessageSent) {
        NpcAction? best;
        for (final action in ctx.actions) {
          if (_onCooldown(npc, action.id, action.cooldownDays, targetDay)) continue;
          if (best == null || action.score > best.score) best = action;
        }
        if (best != null && best.score >= decisionThreshold) {
          _execute(state, def, npc, best, targetDay);
        }
      }
      npc.pruneMemories(targetDay);
    }
  }

  static bool _checkBirthday(GameState state, NpcDef def, NpcState npc, int targetDay, DateTime date) {
    if (!def.hasBirthday || date.month != def.birthdayMonth || date.day != def.birthdayDay) return false;
    final already = npc.memories.any((m) => m.day == targetDay && (m.text == 'Doğum gününü unuttun.' || m.text == 'Doğum gününü kutladın.'));
    if (already) return false;
    if (npc.lastInteractionDay == targetDay) {
      NpcEvents.record(
        state,
        npc,
        day: targetDay,
        text: 'Doğum gününü kutladın.',
        importance: 80,
        relationshipDelta: 3,
        trustDelta: 2,
        loyaltyDelta: 2,
      );
      return false;
    }
    NpcEvents.record(
      state,
      npc,
      day: targetDay,
      text: 'Doğum gününü unuttun.',
      importance: 90,
      relationshipDelta: -3,
      trustDelta: -2,
      needDelta: 15,
    );
    SocialOps.appendMessage(
      state,
      ChatMessage(
        id: state.allocateId('chat'),
        npcId: def.id,
        fromPlayer: false,
        text: 'Bugün benim doğum günümdü... Sen de aramadın, kutlamadın. Biraz kırıldım.',
        day: targetDay,
        read: false,
        proactive: true,
      ),
    );
    npc.topicLastUsedAt['auto:birthday_ignored'] = targetDay;
    npc.lastProactiveDay = targetDay;
    return true;
  }

  static bool _onCooldown(NpcState npc, String actionId, int cooldownDays, int targetDay) {
    final last = npc.topicLastUsedAt['auto:$actionId'];
    return last != null && targetDay - last < cooldownDays;
  }

  static void _execute(GameState state, NpcDef def, NpcState npc, NpcAction action, int targetDay) {
    SocialOps.appendMessage(
      state,
      ChatMessage(
        id: state.allocateId('chat'),
        npcId: def.id,
        fromPlayer: false,
        text: action.message,
        day: targetDay,
        read: false,
        proactive: true,
        actionKind: action.actionKind,
        actionData: action.actionData,
      ),
    );
    if (action.memoryText != null) {
      npc.addMemory(NpcMemory(day: targetDay, text: action.memoryText!, kind: 'event', importance: action.memoryImportance));
    }
    if (action.relationshipDelta != 0) npc.relationship = (npc.relationship + action.relationshipDelta).clamp(0, 100);
    if (action.trustDelta != 0) npc.trust = (npc.trust + action.trustDelta).clamp(0, 100);
    if (action.loyaltyDelta != 0) npc.loyalty = (npc.loyalty + action.loyaltyDelta).clamp(0, 100);
    if (action.needDelta != 0) npc.needLevel = (npc.needLevel + action.needDelta).clamp(0, 100);
    npc.topicLastUsedAt['auto:${action.id}'] = targetDay;
    npc.lastProactiveDay = targetDay;
  }

  static _NpcContext _context(GameState state, GameContent content, NpcDef def, NpcState npc, int targetDay) {
    switch (def.dialogueKind) {
      case 'family':
      case 'friend':
        return _closeRelationContext(def, npc, targetDay);
      case 'employee':
        return _employeeContext(state, content, def, npc);
      case 'supplier':
        return _supplierContext(state, content, def, npc, targetDay);
      case 'customer':
        return _customerContext(state, content, npc);
      case 'bank':
        return _bankContext(state, content, def, npc);
      default:
        return const _NpcContext('Beklemede', 20, []);
    }
  }

  static _NpcContext _closeRelationContext(NpcDef def, NpcState npc, int targetDay) {
    final last = npc.lastInteractionDay == 0 ? 1 : npc.lastInteractionDay;
    final gap = (targetDay - last) < 0 ? 0 : targetDay - last;
    final need = (gap * 14 + ((100 - npc.relationship) * 0.25).round()).clamp(0, 100).toInt();
    final sulky = gap >= 5 && npc.relationship < 50;
    final label = sulky ? 'Sana küskün' : (need >= 55 ? 'Seninle vakit geçirmek istiyor' : 'Seni merak ediyor');
    final actions = <NpcAction>[
      NpcAction(
        id: 'ask_time',
        score: 18 + need * 0.55 + npc.relationship * 0.15,
        message: _pick(
          def,
          targetDay,
          def.dialogueKind == 'family'
              ? [
                  'Evladım, kaç gündür sesini duymadım. Bu hafta sonu biraz zaman ayırabilir misin?',
                  'Bir çayımızı içmeye gelmez misin? Seni çok özledim.',
                  'Akşamları hep işle uğraşıyorsun; kendine de dikkat et, bir uğra bakalım.',
                ]
              : [
                  'Uzun zamandır görüşemedik. Bu hafta sonu bir kahve içelim mi?',
                  'Dükkân nasıl gidiyor? Müsait olduğunda bir uğrayayım mı?',
                  'Sesin çıkmıyor, iyi misin? Bir ara görüşelim.',
                ],
        ),
        memoryText: 'Seninle vakit geçirmek istedi.',
        memoryImportance: 40,
        cooldownDays: 3,
      ),
      if (sulky)
        NpcAction(
          id: 'sulk',
          score: 75 + (50 - npc.relationship) * 0.6 + gap,
          message: 'Seni günlerdir aramıyorsun. Artık ben de seni aramayacağım, küstüm.',
          memoryText: 'Sana küstü.',
          memoryImportance: 75,
          cooldownDays: 6,
          relationshipDelta: -2,
          trustDelta: -1,
        ),
    ];
    return _NpcContext(label, need, actions);
  }

  static _NpcContext _employeeContext(GameState state, GameContent content, NpcDef def, NpcState npc) {
    Employee? employee;
    for (final e in state.employees) {
      if (e.name == def.name) {
        employee = e;
        break;
      }
      employee ??= e;
    }
    if (employee == null) {
      return const _NpcContext('Çalışmıyor', 0, []);
    }
    final market = MarketMath.marketSalary(state, content);
    final ratio = market <= 0 ? 1.0 : employee.salaryKurus / market;
    final payNeed = (((1.02 - ratio).clamp(0.0, 1.0)) * 400).round();
    final moodNeed = ((100 - employee.satisfaction) / 3).round();
    final need = (payNeed + moodNeed).clamp(0, 100).toInt();
    final label = ratio < 0.98 ? 'Zam bekliyor' : (employee.satisfaction < 50 ? 'Moral desteği bekliyor' : 'İşinden memnun');
    final actions = <NpcAction>[];
    if (ratio < 1.0) {
      actions.add(NpcAction(
        id: 'ask_raise',
        score: 20 + need * 0.65,
        message: 'Patron, piyasa maaşı ${formatMoney(market, whole: true)} olmuş; benim maaşım ${formatMoney(employee.salaryKurus, whole: true)}. '
            'Enflasyon karşısında zorlanıyorum, bir zam düşünür müsün?',
        memoryText: 'Zam istedi.',
        memoryImportance: 60,
        cooldownDays: 5,
      ));
    }
    if (employee.satisfaction < 50) {
      actions.add(NpcAction(
        id: 'complain',
        score: 25 + (50 - employee.satisfaction) + (100 - employee.loyalty) * 0.2,
        message: 'Patron, iş yükü ağır geliyor, moralim bozuldu. Biraz destek olur musun?',
        memoryText: 'Moralinin bozuk olduğunu söyledi.',
        memoryImportance: 55,
        cooldownDays: 5,
      ));
    }
    final reorder = _employeeReorderSuggestion(state, content);
    if (reorder != null) actions.add(reorder);
    final discount = _employeeDiscountSuggestion(state, content);
    if (discount != null) actions.add(discount);
    return _NpcContext(label, need, actions);
  }

  static NpcAction? _employeeReorderSuggestion(GameState state, GameContent content) {
    final weekly = <String, int>{};
    final reports = state.reports.length > 7 ? state.reports.sublist(state.reports.length - 7) : state.reports;
    for (final r in reports) {
      for (final p in r.topProducts) {
        weekly[p.productId] = (weekly[p.productId] ?? 0) + p.units;
      }
    }
    String? bestId;
    var bestSold = 0;
    var bestNeeded = 0;
    weekly.forEach((productId, sold) {
      if (sold <= 0 || productId == content.bakery.productId) return;
      final ps = state.products[productId];
      final offers = content.offersByProduct[productId];
      if (ps == null || offers == null || offers.isEmpty) return;
      final incoming = state.orders.where((o) => o.productId == productId).fold<int>(0, (a, o) => a + o.quantity);
      final target = ps.minStock * 2 > sold * 2 ? ps.minStock * 2 : sold * 2;
      final needed = target - ps.stockUnits - incoming;
      if (needed <= 0) return;
      if (sold > bestSold) {
        bestSold = sold;
        bestId = productId;
        bestNeeded = needed;
      }
    });
    final chosenId = bestId;
    if (chosenId == null) return null;
    final product = content.product(chosenId);
    final ps = state.products[chosenId]!;
    final offers = [...content.offersByProduct[chosenId]!]..sort((a, b) {
        final byLead = a.leadTimeDays.compareTo(b.leadTimeDays);
        return byLead != 0 ? byLead : a.baseUnitPriceKurus.compareTo(b.baseUnitPriceKurus);
      });
    final offer = offers.first;
    final qty = bestNeeded > offer.minOrderQty ? bestNeeded : offer.minOrderQty;
    if (qty > content.balance.maxOrderQty) return null;
    if (state.reservedCapacityUnits + qty > state.store.capacityUnits) return null;
    final total = MarketMath.offerPrice(state, offer) * qty;
    if (LedgerMath.cash(state) < total) return null;
    return NpcAction(
      id: 'suggest_reorder',
      score: 52 + (bestSold > 12 ? 12 : bestSold * 1.0),
      message: 'Patron, bu hafta $bestSold adet ${product.name} sattık. Şu an stokta ${ps.stockUnits} adet var; $qty adet sipariş verelim mi?',
      memoryText: 'Sipariş önerisi verdi.',
      memoryImportance: 40,
      cooldownDays: 4,
      actionKind: 'order',
      actionData: {'label': 'Sipariş Ver · $qty adet', 'offerId': offer.id, 'quantity': qty},
    );
  }

  static NpcAction? _employeeDiscountSuggestion(GameState state, GameContent content) {
    final soldIds = <String>{};
    final reports = state.reports.length > 7 ? state.reports.sublist(state.reports.length - 7) : state.reports;
    for (final r in reports) {
      for (final p in r.topProducts) {
        if (p.units > 0) soldIds.add(p.productId);
      }
    }
    ProductDef? bestDef;
    ProductState? bestPs;
    var bestNewPrice = 0;
    var bestScore = -1.0;
    for (final product in content.products) {
      if (product.id == content.bakery.productId || soldIds.contains(product.id)) continue;
      final ps = state.products[product.id]!;
      if (ps.stockUnits <= 0 || ps.stockUnits < ps.minStock) continue;
      final ref = MarketMath.referencePrice(state, product);
      if (ps.priceKurus < (ref * 96 ~/ 100) && ps.stockUnits < ps.minStock * 2) continue;
      final floor = ps.averageCostKurus > 0 ? (ps.averageCostKurus * 105 ~/ 100) : content.balance.priceMinKurus;
      var newPrice = ps.priceKurus * 90 ~/ 100;
      if (newPrice < floor) newPrice = floor;
      newPrice = (newPrice ~/ 10) * 10;
      if (newPrice >= ps.priceKurus || newPrice < content.balance.priceMinKurus) continue;
      final score = ps.stockUnits + (ps.priceKurus - ref) / 1000.0;
      if (score > bestScore) {
        bestScore = score;
        bestDef = product;
        bestPs = ps;
        bestNewPrice = newPrice;
      }
    }
    if (bestDef == null || bestPs == null) return null;
    final pct = ((bestPs.priceKurus - bestNewPrice) * 100 / bestPs.priceKurus).round();
    return NpcAction(
      id: 'suggest_discount',
      score: 50 + (bestPs.stockUnits > 20 ? 10 : bestPs.stockUnits * 0.5),
      message: 'Patron, müşteriler ${bestDef.name} ürününe pek ilgi göstermiyor; stokta ${bestPs.stockUnits} adet birikti. '
          'Fiyatı ${formatMoney(bestPs.priceKurus)} yerine ${formatMoney(bestNewPrice)} yapalım mı?',
      memoryText: 'İndirim önerisi verdi.',
      memoryImportance: 40,
      cooldownDays: 5,
      actionKind: 'discount',
      actionData: {'label': 'İndirimi Uygula · %$pct', 'productId': bestDef.id, 'newPriceKurus': bestNewPrice},
    );
  }

  static _NpcContext _supplierContext(GameState state, GameContent content, NpcDef def, NpcState npc, int targetDay) {
    final supplierId = def.linkedId;
    final offers = supplierId == null ? const <SupplierOfferDef>[] : content.offers.where((o) => o.supplierId == supplierId).toList();
    if (offers.isEmpty) return const _NpcContext('Beklemede', 20, []);
    final lastOrderDay = npc.topicLastUsedAt['supplier_order_day'] ?? 0;
    final daysSince = lastOrderDay == 0 ? targetDay : (targetDay - lastOrderDay).clamp(0, 999);
    final need = (20 + daysSince * 4).clamp(0, 100).toInt();
    final label = need >= 60 ? 'Sipariş bekliyor' : 'İşini takip ediyor';
    SupplierOfferDef best = offers.first;
    var bestSaving = -1 << 30;
    for (final offer in offers) {
      final product = content.product(offer.productId);
      final saving = product.baseWholesaleKurus - offer.baseUnitPriceKurus;
      if (saving > bestSaving) {
        bestSaving = saving;
        best = offer;
      }
    }
    final product = content.product(best.productId);
    final price = MarketMath.offerPrice(state, best);
    return _NpcContext(label, need, [
      NpcAction(
        id: 'ask_order',
        score: 20 + need * 0.5 + daysSince * 1.2,
        message: 'Merhaba! Bu hafta ${product.name} bizde ${formatMoney(price, whole: true)}. '
            'Raflarını doldurmak için siparişini beklerim.',
        memoryText: 'Senden sipariş bekliyor.',
        memoryImportance: 30,
        cooldownDays: 4,
      ),
    ]);
  }

  static _NpcContext _customerContext(GameState state, GameContent content, NpcState npc) {
    final priceIndex = MarketMath.priceIndexBps(state, content);
    final satisfaction = state.customers.averageSatisfaction;
    final need = (((priceIndex - 9700) / 25).round() + (70 - satisfaction)).clamp(0, 100).toInt();
    final label = priceIndex >= 10400
        ? 'Fiyatları yüksek buluyor'
        : (satisfaction < 50 ? 'Alışverişten memnun değil' : (satisfaction >= 68 ? 'Dükkânından memnun' : 'Fiyat ve kaliteyi değerlendiriyor'));
    final actions = <NpcAction>[];
    if (priceIndex >= 10200 || satisfaction < 50) {
      final expensive = priceIndex >= 10400;
      actions.add(NpcAction(
        id: 'complaint',
        score: 20 + need * 0.6 + (expensive ? 8 : 0),
        message: expensive
            ? 'Merhaba, fiyatlarınız diğer yerlere göre yüksek geldi. İndirim olursa daha sık gelirim.'
            : 'Bazı günler aradığım ürünü raflarda bulamıyorum. Stoklara biraz daha özen gösterir misiniz?',
        memoryText: expensive ? 'Fiyatları yüksek buldu.' : 'Raflardaki eksiklerden şikâyet etti.',
        memoryImportance: 50,
        cooldownDays: 4,
        relationshipDelta: expensive ? -1 : 0,
      ));
    }
    if (satisfaction >= 65 && priceIndex <= 10200) {
      actions.add(NpcAction(
        id: 'praise',
        score: 28 + (satisfaction - 60) * 0.4,
        message: 'Dükkânınızdan memnunum; personel ilgili, raflar düzenli. Teşekkürler!',
        memoryText: 'Seni övdü.',
        memoryImportance: 25,
        cooldownDays: 5,
        relationshipDelta: 1,
      ));
    }
    actions.add(NpcAction(
      id: 'product_request',
      score: 22 + need * 0.15,
      message: 'Taze meyve-sebze ve yeni ürün çeşitleri gelse daha sık uğrarım.',
      memoryText: 'Ürün çeşidi istedi.',
      memoryImportance: 25,
      cooldownDays: 6,
    ));
    return _NpcContext(label, need, actions);
  }

  static _NpcContext _bankContext(GameState state, GameContent content, NpcDef def, NpcState npc) {
    final bank = def.linkedId == null ? null : content.banksById[def.linkedId];
    if (bank == null) return const _NpcContext('Beklemede', 20, []);
    final cash = state.finance.balance(Accounts.cash);
    final need = state.finance.creditScore < bank.loanMinScore ? 65 : 25;
    final label = cash >= 5000000 && state.finance.deposits.isEmpty ? 'Mevduat fırsatı sunmak istiyor' : 'Müşterisini takip ediyor';
    final actions = <NpcAction>[];
    if (cash >= 5000000 && state.finance.deposits.isEmpty) {
      final rate = BankMath.depositRateBps(state, content, bank, 30);
      actions.add(NpcAction(
        id: 'offer_deposit',
        score: 35 + (cash ~/ 1000000).clamp(0, 20).toDouble(),
        message: 'Merhaba, ${bank.name} olarak birikiminizi değerlendirmenizi öneririm. '
            '30 günlük vadeli mevduat faizi ${formatRateBps(rate)}. Detay için banka ekranına bakabilirsiniz.',
        memoryText: 'Mevduat teklif etti.',
        memoryImportance: 25,
        cooldownDays: 8,
      ));
    }
    return _NpcContext(label, need, actions);
  }

  static String _pick(NpcDef def, int day, List<String> options) {
    var h = day * 31;
    for (final c in def.id.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return options[h % options.length];
  }
}

