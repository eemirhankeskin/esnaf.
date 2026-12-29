import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/commands/bank_commands.dart';
import 'package:is_simulasyonu/domain/commands/contract_commands.dart';
import 'package:is_simulasyonu/domain/commands/message_action_commands.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/contract_engine.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/entities/game_state.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';
import 'package:is_simulasyonu/domain/social/dialogue_engine.dart';

import '../test_helpers.dart';

GameState _richGame(GameContent content) {
  final state = newTestGame(content);
  state.finance.accounts[Accounts.cash] = 100000000;
  state.finance.accounts[Accounts.capital] = -100000000;
  return state;
}

GameState _runContractDay(GameState state, GameContent content, int targetDay) {
  final ledger = LedgerWriter(state, txDay: targetDay, maxRecentTransactions: content.balance.maxRecentTransactions);
  ContractEngine.run(state: state, content: content, targetDay: targetDay, ledger: ledger);
  return state;
}

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('Sahibinden ilanları favorilere eklenir ve çıkarılır', () {
    final start = newTestGame(content);
    final added = ContractCommands.toggleFavoriteProperty(base: start, content: content, propertyId: 'prop_semt').state;
    expect(added.contracts.isFavorite('prop_semt'), isTrue);
    expect(added.contracts.isFavorite('prop_cadde'), isFalse);
    expect(added.revision, start.revision + 1);
    expect(added.toJson()['contracts']['favorites'], contains('prop_semt'));

    final removed = ContractCommands.toggleFavoriteProperty(base: added, content: content, propertyId: 'prop_semt').state;
    expect(removed.contracts.favorites, isEmpty);
    expect(
      () => ContractCommands.toggleFavoriteProperty(base: removed, content: content, propertyId: 'prop_yok'),
      throwsA(isA<GameException>()),
    );
    LedgerMath.assertBalanced(removed);
  });

  test('mülk sahibiyle WhatsApp pazarlığı: düşük teklif reddedilir, uygun teklif ilan kirasını düşürür', () {
    final start = _richGame(content);
    const npc = 'npc_emlak_nuri'; // Sakin Sokak, ilan kirası ₺19.500 (1.950.000 kuruş)

    final landlordDef = content.npc(npc);
    final options = DialogueEngine.optionsFor(state: start, content: content, def: landlordDef);
    expect(options.map((o) => o.id), containsAll(['kira', 'sartlar', 'pazarlik']));
    expect(options.firstWhere((o) => o.id == 'kira').replyText, contains('19.500'));

    final low = MessageActionCommands.sendChatText(base: start, content: content, npcId: npc, text: 'kirayı 18 bin yapalım').state;
    expect(low.contracts.negotiatedRents['prop_semt'], isNull);
    expect(low.social.messages.last.text, contains('çok düşük'));
    expect(low.social.messages.last.text, contains('kabul ederim'));
    expect(low.revision, start.revision + 1);
    LedgerMath.assertBalanced(low);

    final ok = MessageActionCommands.sendChatText(base: start, content: content, npcId: npc, text: 'kirayı 19.200 TL yapalım').state;
    expect(ok.contracts.negotiatedRents['prop_semt'], 1920000);
    expect(ok.social.messages.last.text, contains('Anlaştık'));
    final npcState = ok.social.npcs[npc]!;
    expect(npcState.memories.any((m) => m.text == 'Kirada anlaştınız.' && m.importance == 60), isTrue);
    expect(npcState.relationship, greaterThan(start.social.npcs[npc]!.relationship));
    LedgerMath.assertBalanced(ok);

    // Anlaşılan kira sözleşme değerlendirmesinde esas alınır.
    expect(
      () => ContractCommands.signLease(
        base: ok,
        content: content,
        propertyId: 'prop_semt',
        offeredRentKurus: 1800000,
        termMonths: 12,
        annualIncreaseBps: 2000,
        depositMonths: 1,
        maintenanceResponsible: 'kiraci',
        earlyTerminationPenaltyMonths: 2,
      ),
      throwsA(isA<GameException>()),
    );
    final signed = ContractCommands.signLease(
      base: ok,
      content: content,
      propertyId: 'prop_semt',
      offeredRentKurus: 1920000,
      termMonths: 12,
      annualIncreaseBps: 2000,
      depositMonths: 1,
      maintenanceResponsible: 'kiraci',
      earlyTerminationPenaltyMonths: 2,
    ).state;
    expect(signed.contracts.activeLease!.monthlyRentKurus, 1920000);
    LedgerMath.assertBalanced(signed);

    // Mevcut dükkânın sözleşmesi sürerken indirim pazarlığı yapılmaz.
    final current = MessageActionCommands.sendChatText(
      base: start,
      content: content,
      npcId: 'npc_emlak_hasan',
      text: 'kirayı 25 bin yapalım',
    ).state;
    expect(current.social.messages.last.text, contains('devam ediyor'));
  });

  test('kira 3 gün gecikince ihtar, 7 gün gecikince hukuki tazminat ve kredi notu düşüşü gelir', () {
    final start = newTestGame(content);
    final borrowed = BankCommands.takeLoan(
      base: start,
      content: content,
      bankId: 'bank_tarim',
      amountKurus: 10000000,
      termMonths: 12,
    ).state;
    final state = ContractCommands.signLease(
      base: borrowed,
      content: content,
      propertyId: 'prop_semt',
      offeredRentKurus: 1950000,
      termMonths: 12,
      annualIncreaseBps: 2000,
      depositMonths: 1,
      maintenanceResponsible: 'kiraci',
      earlyTerminationPenaltyMonths: 2,
    ).state;
    // Ödenmemiş kira borcu oluştur (5 Ocak ödeme gününden sonra takip edilir).
    state.finance.accounts[Accounts.rent] = state.finance.balance(Accounts.rent) + 1000000;
    state.finance.accounts[Accounts.rentPayable] = -1000000;
    final nightPenaltyBefore = state.finance.balance(Accounts.contractPenalty);
    final scoreBefore = state.finance.creditScore;
    LedgerMath.assertBalanced(state);

    for (var day = 6; day <= 12; day++) {
      _runContractDay(state, content, day);
      expect(state.contracts.activeLease!.breachDays, day - 5);
      if (day == 8) {
        expect(state.inbox.any((m) => m.title == 'Kira ihlali uyarısı'), isTrue);
        final landlord = state.social.npcs['npc_emlak_nuri']!;
        expect(landlord.memories.any((m) => m.text == 'Kirayı ödemedin.' && m.importance == 85), isTrue);
        expect(state.social.messages.any((m) => m.npcId == 'npc_emlak_nuri' && m.text.contains('3 gündür')), isTrue);
      }
      if (day < 12) {
        expect(state.finance.balance(Accounts.contractPenalty), nightPenaltyBefore);
      }
    }
    // 7. ihlal günü (12 Ocak): 2 aylık hukuki tazminat borca eklenir, kredi notu 15 düşer.
    expect(state.finance.balance(Accounts.contractPenalty) - nightPenaltyBefore, 3900000);
    expect(state.finance.balance(Accounts.otherPayable), lessThanOrEqualTo(-3900000));
    expect(state.finance.creditScore, scoreBefore - 15);
    expect(state.inbox.any((m) => m.title == 'Kira ihlali: hukuki işlem başlatıldı'), isTrue);
    final landlord = state.social.npcs['npc_emlak_nuri']!;
    expect(landlord.memories.any((m) => m.text == 'Hakkında hukuki işlem başlattı.' && m.importance == 90), isTrue);
    expect(state.social.messages.any((m) => m.npcId == 'npc_emlak_nuri' && m.text.contains('hukuki işlem başlattım')), isTrue);
    LedgerMath.assertBalanced(state);

    // Kira ihlali varken taşınılırsa eski depozito iade edilmez.
    final rich = state.deepCopy();
    final topUp = 50000000 - LedgerMath.cash(rich);
    rich.finance.accounts[Accounts.cash] = LedgerMath.cash(rich) + topUp;
    rich.finance.accounts[Accounts.capital] = rich.finance.accounts[Accounts.capital]! - topUp;
    LedgerMath.assertBalanced(rich);
    final penaltyBefore = rich.finance.balance(Accounts.contractPenalty);
    final moved = ContractCommands.signLease(
      base: rich,
      content: content,
      propertyId: 'prop_cadde',
      offeredRentKurus: 4800000,
      termMonths: 12,
      annualIncreaseBps: 2000,
      depositMonths: 2,
      maintenanceResponsible: 'kiraci',
      earlyTerminationPenaltyMonths: 2,
    ).state;
    expect(moved.contracts.activeLease!.propertyId, 'prop_cadde');
    expect(moved.finance.balance(Accounts.rentDeposit), 9600000, reason: 'Yalnızca yeni depozito aktif');
    expect(moved.finance.balance(Accounts.contractPenalty) - penaltyBefore, 1950000 + 3900000);
    expect(moved.store.propertyId, 'prop_cadde');
    LedgerMath.assertBalanced(moved);
  });

  test('dönemsel bakım olayı: kiracı sorumluysa gider yazılır, malikse masrafı o öder', () {
    // Devralınan sözleşmede bakım malikte → 91. günde gider oluşmaz.
    final initial = newTestGame(content).deepCopy();
    final otherBefore = initial.finance.balance(Accounts.otherPayable);
    _runContractDay(initial, content, 91);
    expect(initial.inbox.any((m) => m.title == 'Bakım mülk sahibinden'), isTrue);
    expect(initial.finance.balance(Accounts.otherPayable), otherBefore);
    LedgerMath.assertBalanced(initial);

    // Kiracı bakımı üstlenmiş sözleşmede 91. günde yarım aylık kira gider yazılır.
    final start = newTestGame(content);
    final borrowed = BankCommands.takeLoan(
      base: start,
      content: content,
      bankId: 'bank_tarim',
      amountKurus: 10000000,
      termMonths: 12,
    ).state;
    final signed = ContractCommands.signLease(
      base: borrowed,
      content: content,
      propertyId: 'prop_semt',
      offeredRentKurus: 1950000,
      termMonths: 12,
      annualIncreaseBps: 2000,
      depositMonths: 1,
      maintenanceResponsible: 'kiraci',
      earlyTerminationPenaltyMonths: 2,
    ).state;
    final payableBefore = signed.finance.balance(Accounts.otherPayable);
    final expenseBefore = signed.finance.balance(Accounts.other);
    _runContractDay(signed, content, 91);
    expect(signed.finance.balance(Accounts.otherPayable) - payableBefore, -975000);
    expect(signed.finance.balance(Accounts.other) - expenseBefore, 975000);
    expect(signed.inbox.any((m) => m.title == 'Bakım onarım gideri'), isTrue);
    LedgerMath.assertBalanced(signed);
  });
}
