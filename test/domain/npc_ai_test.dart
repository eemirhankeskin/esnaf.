import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/domain/commands/market_commands.dart';
import 'package:is_simulasyonu/domain/commands/social_commands.dart';
import 'package:is_simulasyonu/domain/commands/staff_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/social_engine.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/social.dart';
import 'package:is_simulasyonu/domain/social/dialogue_engine.dart';
import 'package:is_simulasyonu/domain/social/npc_utility_ai.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('her NPC bir ihtiyaç/hedef taşır; ihtiyaç zamanla ve duruma göre değişir', () {
    final game = newTestGame(content);
    final anne = content.npc('npc_anne');
    final anneState = game.social.npcs['npc_anne']!;
    final early = NpcUtilityAi.goalFor(state: game, content: content, def: anne, npc: anneState, targetDay: 1);
    final later = NpcUtilityAi.goalFor(state: game, content: content, def: anne, npc: anneState, targetDay: 6);
    expect(later.needLevel, greaterThan(early.needLevel));
    expect(later.label, contains('vakit'));

    final supplierDef = content.npc('npc_supplier_marmara');
    final supplier = game.social.npcs['npc_supplier_marmara']!;
    final s1 = NpcUtilityAi.goalFor(state: game, content: content, def: supplierDef, npc: supplier, targetDay: 1);
    final s11 = NpcUtilityAi.goalFor(state: game, content: content, def: supplierDef, npc: supplier, targetDay: 11);
    expect(s11.needLevel, greaterThan(s1.needLevel));
    expect(s11.label, 'Sipariş bekliyor');

    final employeeDef = content.npc('npc_ayse');
    final empState = game.deepCopy();
    empState.employees.first.salaryKurus = 1500000;
    final goal = NpcUtilityAi.goalFor(
      state: empState,
      content: content,
      def: employeeDef,
      npc: empState.social.npcs['npc_ayse']!,
      targetDay: 1,
    );
    expect(goal.label, 'Zam bekliyor');
    expect(goal.needLevel, greaterThan(50));
  });

  test('utility AI: aile üyesi vakit ister, inisiyatifle okunmamış mesaj atar ve bekleme süresine uyar', () {
    final game = newTestGame(content).deepCopy();
    SocialEngine.run(state: game, content: content, targetDay: 1);
    expect(game.social.messages.where((m) => m.proactive), isEmpty, reason: 'İlk gün kimse rahatsız etmez');

    SocialEngine.run(state: game, content: content, targetDay: 3);
    final proactive = game.social.messages.where((m) => m.npcId == 'npc_anne' && m.proactive).toList();
    expect(proactive, isNotEmpty);
    expect(proactive.first.fromPlayer, isFalse);
    expect(proactive.first.read, isFalse);
    final anne = game.social.npcs['npc_anne']!;
    expect(anne.lastProactiveDay, 3);
    expect(anne.memories.any((m) => m.text == 'Seninle vakit geçirmek istedi.' && m.importance == 40), isTrue);

    // Aynı eylem bekleme süresi dolmadan tekrar seçilmez.
    final countBefore = game.social.messages.where((m) => m.npcId == 'npc_anne').length;
    SocialEngine.run(state: game, content: content, targetDay: 4);
    final countAfter = game.social.messages.where((m) => m.npcId == 'npc_anne').length;
    expect(countAfter, countBefore);

    // Cevap vermek ihtiyacı azaltır ve mesajı okundu yapar.
    final needBefore = anne.needLevel;
    final replied = SocialCommands.sendChatMessage(base: game, content: content, npcId: 'npc_anne', optionId: 'zaman').state;
    expect(replied.social.npcs['npc_anne']!.needLevel, lessThan(needBefore));
    expect(replied.social.unreadFor('npc_anne'), 0);
  });

  test('utility AI: ihmal edilen yakın küser; doğum günü unutulunca olay hafızasına yazılır', () {
    final game = newTestGame(content).deepCopy();
    final anne = game.social.npcs['npc_anne']!;
    anne.relationship = 40;
    anne.lastInteractionDay = 1;
    SocialEngine.run(state: game, content: content, targetDay: 7);
    expect(game.social.messages.any((m) => m.npcId == 'npc_anne' && m.proactive && m.text.contains('küstüm')), isTrue);
    expect(anne.relationship, 37, reason: 'İhmal aşınması −1 ve küsen NPC −2');
    expect(anne.memories.any((m) => m.text == 'Sana küstü.' && m.importance == 75), isTrue);

    // 12 Ocak = 12. gün: Nermin Hanım'ın doğum günü. Görüşülmediyse unutulmuş sayılır.
    final birthdayGame = newTestGame(content).deepCopy();
    final bAnne = birthdayGame.social.npcs['npc_anne']!;
    final relBefore = bAnne.relationship;
    SocialEngine.run(state: birthdayGame, content: content, targetDay: 12);
    expect(bAnne.memories.any((m) => m.text == 'Doğum gününü unuttun.' && m.importance == 90), isTrue);
    expect(bAnne.relationship, lessThan(relBefore));
    expect(birthdayGame.social.messages.any((m) => m.npcId == 'npc_anne' && m.proactive && m.text.contains('doğum günü')), isTrue);

    // Aynı gün görüşüldüyse kutlanmış sayılır.
    final celebrated = newTestGame(content).deepCopy();
    celebrated.social.npcs['npc_anne']!.lastInteractionDay = 12;
    SocialEngine.run(state: celebrated, content: content, targetDay: 12);
    expect(celebrated.social.npcs['npc_anne']!.memories.any((m) => m.text == 'Doğum gününü kutladın.' && m.importance == 80), isTrue);
    expect(celebrated.social.messages.any((m) => m.npcId == 'npc_anne' && m.text.contains('doğum günü')), isFalse);
  });

  test('çalışan düşük maaşta zam ister; zam yapılınca hafıza ve ihtiyaç güncellenir', () {
    final game = fundedTestGame(content).deepCopy();
    game.employees.first.salaryKurus = 1500000;
    SocialEngine.run(state: game, content: content, targetDay: 2);
    final ayse = game.social.npcs['npc_ayse']!;
    expect(game.social.messages.any((m) => m.npcId == 'npc_ayse' && m.proactive && m.text.contains('zam')), isTrue);
    expect(ayse.memories.any((m) => m.text == 'Zam istedi.' && m.importance == 60), isTrue);
    final needBefore = ayse.needLevel;

    final raised = StaffCommands.setSalary(
      base: game,
      content: content,
      employeeId: game.employees.first.id,
      newSalaryKurus: (game.employees.first.salaryKurus * 1.5).round(),
    ).state;
    final after = raised.social.npcs['npc_ayse']!;
    expect(after.memories.any((m) => m.text == 'Maaşına zam yaptın.' && m.importance == 55), isTrue);
    expect(after.needLevel, lessThan(needBefore));
    expect(after.relationship, greaterThan(ayse.relationship));
  });

  test('tedarikçi sipariş hatırlatır; sipariş verilince hafıza ve ihtiyaç güncellenir', () {
    final start = newTestGame(content);
    final borrowed = start.deepCopy();
    borrowed.finance.accounts[Accounts.cash] = 50000000;
    borrowed.finance.accounts[Accounts.capital] = -50000000;
    final offer = content.offers.firstWhere((o) => o.supplierId == 'sup_anadolu');
    final ordered = MarketCommands.placeOrder(base: borrowed, content: content, offerId: offer.id, quantity: offer.minOrderQty).state;
    final supplier = ordered.social.npcs['npc_supplier_anadolu']!;
    expect(supplier.topicLastUsedAt['supplier_order_day'], 1);
    expect(supplier.memories.any((m) => m.text.contains('siparişi aldı') && m.importance == 35), isTrue);
    expect(supplier.needLevel, lessThan(20));

    // Sipariş verilmeyen tedarikçi haftalar sonra kendiliğinden yazar.
    final waiting = newTestGame(content).deepCopy();
    SocialEngine.run(state: waiting, content: content, targetDay: 8);
    final marmara = waiting.social.npcs['npc_supplier_marmara']!;
    expect(waiting.social.messages.any((m) => m.npcId == 'npc_supplier_marmara' && m.proactive && m.text.contains('siparişini beklerim')), isTrue);
    expect(marmara.memories.any((m) => m.text == 'Senden sipariş bekliyor.' && m.importance == 30), isTrue);
  });

  test('müşteri yüksek fiyattan şikâyet eder, banka mevduat teklif eder', () {
    final expensive = newTestGame(content).deepCopy();
    for (final p in content.products) {
      final ps = expensive.products[p.id]!;
      ps.priceKurus = (ps.priceKurus * 1.08).round();
    }
    SocialEngine.run(state: expensive, content: content, targetDay: 2);
    final mehmet = expensive.social.npcs['npc_musteri_mehmet']!;
    expect(expensive.social.messages.any((m) => m.npcId == 'npc_musteri_mehmet' && m.proactive && m.text.contains('yüksek')), isTrue);
    expect(mehmet.memories.any((m) => m.text == 'Fiyatları yüksek buldu.' && m.importance == 50), isTrue);

    final cashRich = newTestGame(content).deepCopy();
    cashRich.finance.accounts[Accounts.cash] = 12000000;
    cashRich.finance.accounts[Accounts.capital] = -12000000;
    SocialEngine.run(state: cashRich, content: content, targetDay: 2);
    expect(cashRich.social.messages.any((m) => m.npcId == 'npc_banka_tarim' && m.proactive && m.text.contains('mevduat')), isTrue);
    expect(cashRich.social.npcs['npc_banka_tarim']!.memories.any((m) => m.text == 'Mevduat teklif etti.'), isTrue);
  });

  test('aynı NPC farklı günlerde farklı mesajlar yazar; ardışık mesajlar tekrar etmez', () {
    final game = newTestGame(content).deepCopy();
    for (var day = 1; day <= 15; day++) {
      SocialEngine.run(state: game, content: content, targetDay: day);
    }
    final anneMessages = game.social.messages.where((m) => m.npcId == 'npc_anne' && m.proactive).toList();
    expect(anneMessages.length, greaterThanOrEqualTo(2));
    expect(anneMessages.map((m) => m.text).toSet().length, greaterThan(1));
    for (var i = 1; i < anneMessages.length; i++) {
      expect(anneMessages[i].text, isNot(anneMessages[i - 1].text), reason: 'Ardışık mesajlar aynı olmamalı');
    }
    final proactiveTexts = game.social.messages.where((m) => m.proactive).map((m) => m.text).toList();
    expect(proactiveTexts.toSet().length, greaterThan(2), reason: 'Farklı NPC ve günler çeşitli metinler üretmeli');
  });

  test('sabit görünen sohbet yanıtları da farklı günlerde değişir', () {
    final base = newTestGame(content).deepCopy();
    final def = content.npc('npc_anne');
    final replies = <String>{};
    for (var day = 1; day <= 8; day++) {
      final state = base.deepCopy()..day = day - 1;
      final option = DialogueEngine.optionsFor(state: state, content: content, def: def).firstWhere((o) => o.id == 'isler');
      replies.add(option.replyText);
    }
    expect(replies.length, greaterThan(1));
  });

  test('olay hafızası önem puanına göre temizlenir ve önemli anılar korunur', () {
    final npc = NpcState(id: 'npc_test', trust: 50, relationship: 50, loyalty: 50);
    npc.addMemory(NpcMemory(day: 1, text: 'önemsiz', importance: 20));
    npc.addMemory(NpcMemory(day: 1, text: 'orta', importance: 50));
    npc.addMemory(NpcMemory(day: 1, text: 'çok önemli', importance: 80));
    npc.pruneMemories(70);
    expect(npc.memories.map((m) => m.text), isNot(contains('önemsiz')));
    expect(npc.memories.map((m) => m.text), containsAll(['orta', 'çok önemli']));
    npc.pruneMemories(125);
    expect(npc.memories.map((m) => m.text), ['çok önemli']);

    for (var i = 0; i < 15; i++) {
      npc.addMemory(NpcMemory(day: 125, text: 'anı $i', importance: 40 + i));
    }
    expect(npc.memories.length, 12);
    expect(npc.memories.any((m) => m.text == 'anı 0'), isFalse, reason: 'En düşük önemli anı atılır');
    expect(npc.memories.any((m) => m.text == 'çok önemli'), isTrue);
  });
}
