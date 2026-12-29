import 'package:flutter_test/flutter_test.dart';
import 'package:is_simulasyonu/core/game_exception.dart';
import 'package:is_simulasyonu/domain/content/content_models.dart';
import 'package:is_simulasyonu/domain/engine/bakery_engine.dart';
import 'package:is_simulasyonu/domain/engine/daily_simulation.dart';
import 'package:is_simulasyonu/domain/engine/expense_engine.dart';
import 'package:is_simulasyonu/domain/engine/finance_engine.dart';
import 'package:is_simulasyonu/domain/entities/finance.dart';
import 'package:is_simulasyonu/domain/finance/bank_math.dart';
import 'package:is_simulasyonu/domain/finance/ledger.dart';

import '../test_helpers.dart';

void main() {
  late GameContent content;
  setUpAll(() => content = loadTestContent());

  test('fırın kredi limiti dolunca teslimat durur; kısmi limit dolunca eksik teslim eder', () {
    final limit = content.bakery.creditLimitKurus;
    expect(limit, 340000);

    // Limit tamamen dolu → teslimat yok, uyarı mesajı var.
    final full = newTestGame(content).deepCopy();
    full.finance.accounts[Accounts.bakeryPayable] = -limit;
    full.finance.accounts[Accounts.capital] = limit;
    final ledger = LedgerWriter(full, txDay: 2, maxRecentTransactions: content.balance.maxRecentTransactions);
    final cost = BakeryEngine.run(state: full, content: content, targetDay: 2, ledger: ledger);
    expect(cost, 0);
    expect(full.products['p_ekmek']!.stockUnits, 0);
    expect(full.inbox.any((m) => m.title == 'Fırın teslimatı durdu'), isTrue);
    LedgerMath.assertBalanced(full);

    // Limite 10,000 kuruş kaldı → 10.000 / 850 = 11 adet teslim edilir.
    final partial = newTestGame(content).deepCopy();
    partial.finance.accounts[Accounts.bakeryPayable] = -(limit - 10000);
    partial.finance.accounts[Accounts.capital] = limit - 10000;
    final ledger2 = LedgerWriter(partial, txDay: 2, maxRecentTransactions: content.balance.maxRecentTransactions);
    final cost2 = BakeryEngine.run(state: partial, content: content, targetDay: 2, ledger: ledger2);
    expect(cost2, 11 * content.bakery.unitPriceKurus);
    expect(partial.products['p_ekmek']!.stockUnits, 11);
    expect(partial.inbox.any((m) => m.title == 'Fırın teslimatı kısıtlandı'), isTrue);
    LedgerMath.assertBalanced(partial);
  });

  test('ödeme gününde fırın borcu nakit varsa ödenir', () {
    final state = newTestGame(content).deepCopy();
    state.day = 4; // sıradaki gün 5 Ocak (ödeme günü)
    state.finance.accounts[Accounts.cash] = 5000000;
    state.finance.accounts[Accounts.capital] = -5000000;
    state.finance.accounts[Accounts.inventory] = 34000;
    state.finance.accounts[Accounts.bakeryPayable] = -34000;
    LedgerMath.assertBalanced(state);

    final ledger = LedgerWriter(state, txDay: 5, maxRecentTransactions: content.balance.maxRecentTransactions);
    ExpenseEngine.run(
      state: state,
      content: content,
      targetDay: 5,
      date: DateTime.utc(2026, 1, 5),
      daysInMonth: 31,
      ledger: ledger,
    );
    expect(state.finance.balance(Accounts.bakeryPayable), 0);
    expect(ledger.journal.any((tx) => tx.description == 'Fırın ödemesi'), isTrue);
    expect(state.finance.overduePayableDays, 0);
    LedgerMath.assertBalanced(state);
  });

  test('ödenemeyen maaş ve giderler gecikme tazminatı, kredi notu düşüşü ve çalışan memnuniyet kaybı doğurur', () {
    final state = newTestGame(content).deepCopy();
    state.day = 4; // 5 Ocak ödeme günü
    final salaryBefore = state.employees.first.satisfaction;
    final loyaltyBefore = state.employees.first.loyalty;
    final scoreBefore = state.finance.creditScore;
    // 1.000.000 kuruş ödenmemiş maaş borcu (kasa 0).
    state.finance.accounts[Accounts.salary] = 1000000;
    state.finance.accounts[Accounts.wagesPayable] = -1000000;
    LedgerMath.assertBalanced(state);
    final targetBefore = BankMath.creditScoreTarget(state, content);

    final ledger = LedgerWriter(state, txDay: 5, maxRecentTransactions: content.balance.maxRecentTransactions);
    ExpenseEngine.run(
      state: state,
      content: content,
      targetDay: 5,
      date: DateTime.utc(2026, 1, 5),
      daysInMonth: 31,
      ledger: ledger,
    );

    expect(state.finance.overduePayableDays, 1);
    expect(state.finance.creditScore, scoreBefore - 10);
    expect(state.finance.accounts[Accounts.fees], greaterThan(0), reason: 'Günlük gecikme tazminatı gider yazılır');
    expect(state.employees.first.satisfaction, lessThan(salaryBefore));
    expect(state.employees.first.loyalty, lessThan(loyaltyBefore));
    final ayse = state.social.npcs['npc_ayse']!;
    expect(ayse.memories.any((m) => m.text == 'Maaşını ödemedin.' && m.importance == 90), isTrue);
    expect(state.inbox.any((m) => m.title == 'Ödenmemiş yükümlülükler var'), isTrue);
    expect(state.inbox.any((m) => m.title == 'Ödeme yapılamadı: Maaş ödemesi'), isTrue);
    expect(BankMath.creditScoreTarget(state, content), lessThan(targetBefore), reason: 'Gecikme kredi notu hedefini düşürür');
    LedgerMath.assertBalanced(state);

    // Nakit sağlanıp ertesi gün çalıştırılınca borçlar kapanır ve gecikme sıfırlanır.
    state.finance.accounts[Accounts.cash] = state.finance.accounts[Accounts.cash]! + 50000000;
    state.finance.accounts[Accounts.capital] = state.finance.accounts[Accounts.capital]! - 50000000;
    LedgerMath.assertBalanced(state);
    final ledger2 = LedgerWriter(state, txDay: 6, maxRecentTransactions: content.balance.maxRecentTransactions);
    ExpenseEngine.run(
      state: state,
      content: content,
      targetDay: 6,
      date: DateTime.utc(2026, 1, 6),
      daysInMonth: 31,
      ledger: ledger2,
    );
    expect(state.finance.overduePayableDays, 0);
    expect(LedgerMath.payables(state), 0);
    LedgerMath.assertBalanced(state);
  });

  test('özkaynak negatifken borç ödenemezse iflas riski uyarıları gelir ve 10. günde iflas eder', () {
    final early = runDays(content, newTestGame(content), 13).state;
    expect(early.finance.bankrupt, isFalse);
    expect(early.inbox.any((m) => m.title == 'İflas riski'), isTrue, reason: '3. günde ilk risk uyarısı');
    expect(early.inbox.any((m) => m.title == 'İflas riski büyüyor'), isTrue, reason: '6. günde kritik uyarı');

    final bankrupt = runDays(content, newTestGame(content), 14).state;
    expect(bankrupt.finance.bankrupt, isTrue);
    expect(bankrupt.finance.distressDays, greaterThanOrEqualTo(10));
    expect(bankrupt.inbox.any((m) => m.title == 'İşletme iflas etti' && m.target == 'saves'), isTrue);
    LedgerMath.assertBalanced(bankrupt);

    expect(
      () => DailySimulation.advance(base: bankrupt, content: content, newRevision: bankrupt.revision + 1),
      throwsA(isA<GameException>()),
      reason: 'İflas eden kayıtta gün ilerletilemez',
    );

    // Sermayeli oyun 30 günde iflas etmez.
    final healthy = runDays(content, fundedTestGame(content), 30).state;
    expect(healthy.finance.bankrupt, isFalse);
    expect(healthy.finance.distressDays, 0);
    expect(() => FinanceEngine.run(state: healthy, content: content, targetDay: healthy.day + 1, date: DateTime.utc(2026, 1, 31), ledger: LedgerWriter(healthy, txDay: healthy.day + 1, maxRecentTransactions: 80)), returnsNormally);
    LedgerMath.assertBalanced(healthy);
  });
}
