import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/market_commands.dart';
import 'package:is_simulasyonu/domain/commands/message_action_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/bakery_engine.dart';
import 'package:is_simulasyonu/domain/engine/social_engine.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/game_state.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/social/chat_text_parser.dart';

import '../test_helpers.dart';

GameState _richGame(GameContent content) {
  final state = newTestGame(content);
  state.finance.accounts[Accounts.cash] = 100000000;
  state.finance.accounts[Accounts.capital] = -100000000;
  return state;
}

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('fırın her sabah ekmek stoğunu hedefe tamamlar ve bedeli borç yazar', () {
    final state = newTestGame(content).deepCopy();
    final ledger = LedgerWriter(state, txDay: 1, maxRecentTransactions: content.balance.maxRecentTransactions);
    final cost = BakeryEngine.run(state: state, content: content, targetDay: 1, ledger: ledger);
    expect(cost, 40 * 850);
    expect(state.products['p_ekmek']!.stockUnits, 40);
    expect(state.finance.balance(Accounts.inventory), 34000);
    expect(state.finance.balance(Accounts.bakeryPayable), -34000);
    expect(state.finance.balance(Accounts.otherPayable), 0);
    expect(state.inbox.any((m) => m.title == 'Mahalle Fırını ekmek getirmeye başladı'), isTrue);
    LedgerMath.assertBalanced(state);

    // Stok hedefteyse ikinci kez teslimat olmaz.
    final ledger2 = LedgerWriter(state, txDay: 2, maxRecentTransactions: content.balance.maxRecentTransactions);
    expect(BakeryEngine.run(state: state, content: content, targetDay: 2, ledger: ledger2), 0);

    // Stok azaldıysa yalnızca eksik kısım tamamlanır.
    state.products['p_ekmek']!.stockUnits = 5;
    final ledger3 = LedgerWriter(state, txDay: 3, maxRecentTransactions: content.balance.maxRecentTransactions);
    final cost3 = BakeryEngine.run(state: state, content: content, targetDay: 3, ledger: ledger3);
    expect(cost3, 35 * 850);
    expect(state.products['p_ekmek']!.stockUnits, 40);
    LedgerMath.assertBalanced(state);
  });

  test('ekmek tedarikçi siparişlerinde yer almaz; hızlı sipariş ekmek siparişi oluşturmaz', () {
    final out = MarketCommands.quickOrder(base: fundedTestGame(content), content: content);
    expect(out.state.orders.any((o) => o.productId == 'p_ekmek'), isFalse);
    expect(content.offers.any((o) => o.productId == 'p_ekmek'), isFalse);
  });

  test('tedarikçiye yazılan mesaj sipariş oluşturur; adet, koli ve minimum kuralları işler', () {
    final start = _richGame(content);
    final out = MessageActionCommands.sendChatText(
      base: start,
      content: content,
      npcId: 'npc_supplier_anadolu',
      text: 'yarına 20 tane cips istiyorum',
    );
    final s = out.state;
    expect(s.orders.length, 1);
    expect(s.orders.single.productId, 'p_cips');
    expect(s.orders.single.quantity, 20);
    expect(s.orders.single.supplierId, 'sup_anadolu');
    expect(s.social.messages.last.fromPlayer, isFalse);
    expect(s.social.messages.last.text, contains('20 adet'));
    expect(s.social.messages.last.text, contains('sipariş oluşturuldu'));
    expect(s.social.messages[s.social.messages.length - 2].fromPlayer, isTrue);
    expect(s.social.messages[s.social.messages.length - 2].text, 'yarına 20 tane cips istiyorum');
    expect(s.social.npcs['npc_supplier_anadolu']!.topicLastUsedAt['supplier_order_day'], 1);
    LedgerMath.assertBalanced(s);

    // Koli ifadesi koli adediyle çarpılır (Süt kolisi 12 adet → 2 koli = 24 adet).
    final koli = MessageActionCommands.sendChatText(
      base: s,
      content: content,
      npcId: 'npc_supplier_anadolu',
      text: '2 koli süt istiyorum',
    ).state;
    expect(koli.orders.last.productId, 'p_sut');
    expect(koli.orders.last.quantity, 24);

    // Minimum siparişin altındaki miktar minimuma yükseltilir.
    final belowMin = MessageActionCommands.sendChatText(
      base: koli,
      content: content,
      npcId: 'npc_supplier_anadolu',
      text: '5 tane cips istiyorum',
    ).state;
    expect(belowMin.orders.last.quantity, 10);
    expect(belowMin.social.messages.last.text, contains('Minimum sipariş 10 adet'));
    LedgerMath.assertBalanced(belowMin);
  });

  test('tedarikçi mesajında anlaşılmayan istek veya yetersiz nakit sohbet içinde yanıtlanır', () {
    final rich = _richGame(content);
    final unknown = MessageActionCommands.sendChatText(
      base: rich,
      content: content,
      npcId: 'npc_supplier_anadolu',
      text: 'yarına 20 tane uzay gemisi istiyorum',
    ).state;
    expect(unknown.orders, isEmpty);
    expect(unknown.social.messages.last.fromPlayer, isFalse);
    expect(unknown.social.messages.last.text, contains('anlayamadım'));
    expect(unknown.revision, rich.revision + 1);
    LedgerMath.assertBalanced(unknown);

    // Bu tedarikçinin satmadığı ürün.
    final notOffered = MessageActionCommands.sendChatText(
      base: rich,
      content: content,
      npcId: 'npc_supplier_berrak',
      text: '20 tane cips istiyorum',
    ).state;
    expect(notOffered.orders, isEmpty);
    expect(notOffered.social.messages.last.text, contains('satmıyoruz'));

    // Sıfır nakitte sipariş oluşmaz, açıklayıcı yanıt gelir.
    final broke = MessageActionCommands.sendChatText(
      base: newTestGame(content),
      content: content,
      npcId: 'npc_supplier_anadolu',
      text: '20 tane cips istiyorum',
    ).state;
    expect(broke.orders, isEmpty);
    expect(broke.social.messages.last.text, contains('Yeterli nakit yok'));
    LedgerMath.assertBalanced(broke);
  });

  test('bankaya yazılan mesajlarla para yatırma, çekme, kredi, mevduat ve POS işlemleri yapılır', () {
    const npc = 'npc_banka_tarim';
    var state = _richGame(content);
    final freeBefore = LedgerMath.freeCash(state);

    // 10.000 TL yatır (vadesiz hesap yoksa otomatik açılır).
    state = MessageActionCommands.sendChatText(base: state, content: content, npcId: npc, text: '10.000 TL yatır').state;
    expect(state.banking.hasAccount('bank_tarim'), isTrue);
    expect(state.banking.demandOf('bank_tarim'), 1000000);
    expect(LedgerMath.freeCash(state), freeBefore - 1000000);
    expect(state.social.messages.last.text, contains('yatırıldı'));
    LedgerMath.assertBalanced(state);

    // 5.000 TL çek.
    state = MessageActionCommands.sendChatText(base: state, content: content, npcId: npc, text: '5.000 TL çek').state;
    expect(state.banking.demandOf('bank_tarim'), 500000);
    expect(state.social.messages.last.text, contains('serbest nakde çekildi'));
    LedgerMath.assertBalanced(state);

    // 50 bin TL kredi, 12 ay.
    state = MessageActionCommands.sendChatText(base: state, content: content, npcId: npc, text: '50 bin TL kredi 12 ay').state;
    expect(state.finance.loans.single.principalKurus, 5000000);
    expect(state.finance.loans.single.termMonths, 12);
    expect(state.social.messages.last.text, contains('kredisi onaylandı'));
    LedgerMath.assertBalanced(state);

    // 30 gün vadeli 20 bin TL mevduat.
    state = MessageActionCommands.sendChatText(base: state, content: content, npcId: npc, text: '30 gün vadeli 20 bin TL mevduat aç').state;
    expect(state.finance.deposits.single.principalKurus, 2000000);
    expect(state.finance.deposits.single.maturityDay, 30);
    expect(state.social.messages.last.text, contains('mevduat'));
    LedgerMath.assertBalanced(state);

    // POS başvurusu.
    state = MessageActionCommands.sendChatText(base: state, content: content, npcId: npc, text: 'POS başvurusu yapmak istiyorum').state;
    expect(state.banking.posBankId, 'bank_tarim');
    expect(state.social.messages.last.text, contains('POS'));
    LedgerMath.assertBalanced(state);

    // Anlaşılmayan mesajda yardım metni döner, işlem yapılmaz.
    final help = MessageActionCommands.sendChatText(base: state, content: content, npcId: npc, text: 'merhaba').state;
    expect(help.social.messages.last.text, contains('Şunları yazabilirsin'));
    expect(help.banking.posBankId, 'bank_tarim');
    LedgerMath.assertBalanced(help);

    // Tutar ifadeleri ayrıştırılır.
    expect(ChatTextParser.parseTlAmountKurus('10.000 tl yatir'), 1000000);
    expect(ChatTextParser.parseTlAmountKurus('2,5 milyon'), 250000000);
    expect(ChatTextParser.parseTlAmountKurus('30 gun vadeli 20 bin tl mevduat'), 2000000);
  });

  test('çalışanın öneri mesajı (sipariş / indirim) düğmeyle uygulanır ve ikinci kez uygulanmaz', () {
    // 1 gün satış yap, ardından sosyal fazı çalıştır.
    final afterDay = runDays(content, stockedTestGame(content), 1).state;
    final game = afterDay.deepCopy();
    SocialEngine.run(state: game, content: content, targetDay: 2);
    final suggestion = game.social.messages.where((m) => m.npcId == 'npc_ayse' && m.hasAction).toList();
    expect(suggestion, isNotEmpty, reason: 'Çalışan satış verisine göre sipariş veya indirim önermeli');
    final msg = suggestion.last;
    expect(msg.actionKind == 'order' || msg.actionKind == 'discount', isTrue);
    expect(msg.text, contains('Patron'));
    expect(msg.read, isFalse);

    final ordersBefore = game.orders.length;
    final priceBefore = msg.actionKind == 'discount' ? game.products[(msg.actionData!['productId'] as String)]!.priceKurus : 0;
    final out = MessageActionCommands.executeChatAction(base: game, content: content, npcId: 'npc_ayse', messageId: msg.id);
    final after = out.state;
    final resolved = after.social.messages.firstWhere((m) => m.id == msg.id);
    expect(resolved.actionDone, isTrue);
    expect(after.social.messages.last.fromPlayer, isFalse);
    expect(after.social.messages.last.text, contains('patron'));
    if (msg.actionKind == 'order') {
      expect(after.orders.length, ordersBefore + 1);
      expect(after.orders.last.quantity, msg.actionData!['quantity']);
    } else {
      final pid = msg.actionData!['productId'] as String;
      expect(after.products[pid]!.priceKurus, lessThan(priceBefore));
      expect(after.products[pid]!.priceKurus, msg.actionData!['newPriceKurus']);
    }
    expect(after.social.npcs['npc_ayse']!.memories.any((m) => m.text.contains('önerisi uygulandı')), isTrue);
    LedgerMath.assertBalanced(after);

    expect(
      () => MessageActionCommands.executeChatAction(base: after, content: content, npcId: 'npc_ayse', messageId: msg.id),
      throwsA(isA<GameException>()),
      reason: 'Aynı öneri ikinci kez uygulanmaz',
    );
  });
}
